import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../db/app_database.dart';
import '../models/app_models.dart';
import 'sync_service.dart';

class PdfLocalCopy {
  final File file;
  final int version;
  const PdfLocalCopy({required this.file, required this.version});
}

class PdfDownloadCancelled implements Exception {
  const PdfDownloadCancelled();
}

class PdfReadingData {
  final int lastPage;
  final Set<int> bookmarks;
  const PdfReadingData({required this.lastPage, required this.bookmarks});
}

class PdfService {
  PdfService._();
  static final instance = PdfService._();

  final Map<int, http.Client> _clients = {};
  final Set<int> _cancelled = {};

  Future<PdfLocalCopy?> localCopy(int publicationId) async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query('pdf_downloads',
        where: 'publication_id=?', whereArgs: [publicationId], limit: 1);
    if (rows.isEmpty) return null;
    final row = rows.first;
    final file = File('${row['local_path']}');
    if (!await file.exists()) {
      await db.delete('pdf_downloads',
          where: 'publication_id=?', whereArgs: [publicationId]);
      return null;
    }
    return PdfLocalCopy(
      file: file,
      version: (row['pdf_version'] as num?)?.toInt() ?? 0,
    );
  }

  Future<File> download(
    Publication publication, {
    required void Function(int receivedBytes, int totalBytes) onProgress,
  }) async {
    if (!publication.hasPdf) {
      throw Exception('এই প্রকাশনার জন্য PDF প্রকাশিত হয়নি।');
    }
    final appDir = await getApplicationSupportDirectory();
    final pdfDir = Directory(p.join(appDir.path, 'publication_pdfs'));
    if (!await pdfDir.exists()) await pdfDir.create(recursive: true);

    final stem = 'publication_${publication.id}_v${publication.pdfVersion}';
    final partial = File(p.join(pdfDir.path, '$stem.part'));
    final finalFile = File(p.join(pdfDir.path, '$stem.pdf'));
    var existing = await partial.exists() ? await partial.length() : 0;
    if (publication.pdfSize > 0 && existing > publication.pdfSize) {
      await partial.delete();
      existing = 0;
    }

    if (publication.pdfSize > 0 && existing == publication.pdfSize) {
      if (publication.pdfSha256.isNotEmpty) {
        final digest = await sha256.bind(partial.openRead()).first;
        if (digest.toString().toLowerCase() != publication.pdfSha256.toLowerCase()) {
          await partial.delete();
          existing = 0;
        }
      }
      if (existing == publication.pdfSize) {
        if (await finalFile.exists()) await finalFile.delete();
        final completed = await partial.rename(finalFile.path);
        final db = await AppDatabase.instance.database;
        await db.insert('pdf_downloads', {
          'publication_id': publication.id,
          'pdf_version': publication.pdfVersion,
          'local_path': completed.path,
          'file_size': publication.pdfSize,
          'sha256': publication.pdfSha256,
          'downloaded_at': DateTime.now().toIso8601String(),
        }, conflictAlgorithm: ConflictAlgorithm.replace);
        return completed;
      }
    }

    _cancelled.remove(publication.id);
    final client = http.Client();
    _clients[publication.id] = client;
    final request = http.Request(
      'GET',
      Uri.parse('${SyncService.baseUrl}pdf.php').replace(
        queryParameters: {
          'id': '${publication.id}',
          'version': '${publication.pdfVersion}',
        },
      ),
    );
    if (existing > 0) request.headers['Range'] = 'bytes=$existing-';

    RandomAccessFile? sink;
    try {
      final response = await client.send(request).timeout(
        const Duration(minutes: 3),
      );

      if (response.statusCode == 416) {
        throw Exception('অসম্পূর্ণ PDF-এর Range অনুরোধ গ্রহণ করা হয়নি। আবার চেষ্টা করুন।');
      }
      if (response.statusCode != 200 && response.statusCode != 206) {
        throw Exception('PDF download HTTP ${response.statusCode}');
      }

      final append = response.statusCode == 206 && existing > 0;
      if (response.statusCode == 206 && existing > 0) {
        final contentRange = response.headers['content-range'] ?? '';
        final match = RegExp(r'^bytes (\d+)-').firstMatch(contentRange);
        if (match == null || int.parse(match.group(1)!) != existing) {
          throw Exception('Server returned an unexpected PDF byte range.');
        }
      }
      if (!append) existing = 0;
      sink = await partial.open(
        mode: append ? FileMode.append : FileMode.write,
      );

      final total = publication.pdfSize > 0
          ? publication.pdfSize
          : (response.contentLength == null
              ? 0
              : existing + response.contentLength!);
      var received = existing;
      onProgress(received, total);

      await for (final chunk in response.stream.timeout(const Duration(minutes: 2))) {
        if (_cancelled.contains(publication.id)) {
          throw const PdfDownloadCancelled();
        }
        await sink.writeFrom(chunk);
        received += chunk.length;
        onProgress(received, total);
      }
      await sink.flush();
      await sink.close();
      sink = null;

      if (_cancelled.contains(publication.id)) {
        throw const PdfDownloadCancelled();
      }

      final actualSize = await partial.length();
      if (publication.pdfSize > 0 && actualSize != publication.pdfSize) {
        throw Exception('PDF download অসম্পূর্ণ। আবার চেষ্টা করলে বাকি অংশ ডাউনলোড হবে।');
      }
      if (actualSize < 8) throw Exception('ডাউনলোড করা PDF ফাইলটি খালি বা অসম্পূর্ণ।');

      if (publication.pdfSha256.isNotEmpty) {
        final digest = await sha256.bind(partial.openRead()).first;
        if (digest.toString().toLowerCase() != publication.pdfSha256.toLowerCase()) {
          await partial.delete();
          throw Exception('PDF Checksum মেলেনি। ফাইলটি আবার ডাউনলোড করুন।');
        }
      }

      if (await finalFile.exists()) await finalFile.delete();
      final completed = await partial.rename(finalFile.path);

      final db = await AppDatabase.instance.database;
      final oldRows = await db.query('pdf_downloads',
          where: 'publication_id=?', whereArgs: [publication.id], limit: 1);
      final oldPath = oldRows.isEmpty ? '' : '${oldRows.first['local_path']}';
      await db.insert('pdf_downloads', {
        'publication_id': publication.id,
        'pdf_version': publication.pdfVersion,
        'local_path': completed.path,
        'file_size': actualSize,
        'sha256': publication.pdfSha256,
        'downloaded_at': DateTime.now().toIso8601String(),
      }, conflictAlgorithm: ConflictAlgorithm.replace);

      // Keep the previous version on disk until the new file has been verified
      // and the database points to it. It can be cleaned up after the viewer swaps.
      if (oldPath.isNotEmpty && oldPath != completed.path) {
        // The reader screen removes the old file after it has switched viewers.
      }
      return completed;
    } catch (error) {
      if (sink != null) {
        try {
          await sink.close();
        } catch (_) {}
      }
      if (error is PdfDownloadCancelled ||
          _cancelled.contains(publication.id)) {
        if (await partial.exists()) await partial.delete();
        throw const PdfDownloadCancelled();
      }
      // Keep a partial file after network interruptions so the next attempt can
      // resume with an HTTP Range request.
      rethrow;
    } finally {
      client.close();
      _clients.remove(publication.id);
      _cancelled.remove(publication.id);
    }
  }

  void cancelDownload(int publicationId) {
    _cancelled.add(publicationId);
    _clients[publicationId]?.close();
  }

  Future<PdfReadingData> loadReadingData(int publicationId, int version) async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query('pdf_reading_state',
        where: 'publication_id=?', whereArgs: [publicationId], limit: 1);
    if (rows.isEmpty || (rows.first['pdf_version'] as num).toInt() != version) {
      await db.insert('pdf_reading_state', {
        'publication_id': publicationId,
        'pdf_version': version,
        'last_page': 1,
        'bookmarks_json': '[]',
        'updated_at': DateTime.now().toIso8601String(),
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      return const PdfReadingData(lastPage: 1, bookmarks: {});
    }
    final row = rows.first;
    List<int> pages = [];
    try {
      pages = (jsonDecode('${row['bookmarks_json'] ?? '[]'}') as List)
          .map((value) => (value as num).toInt())
          .where((page) => page > 0)
          .toSet()
          .toList();
    } catch (_) {}
    return PdfReadingData(
      lastPage: ((row['last_page'] as num?)?.toInt() ?? 1).clamp(1, 1000000).toInt(),
      bookmarks: pages.toSet(),
    );
  }

  Future<void> saveLastPage(int publicationId, int version, int page) async {
    final data = await loadReadingData(publicationId, version);
    final db = await AppDatabase.instance.database;
    await db.insert('pdf_reading_state', {
      'publication_id': publicationId,
      'pdf_version': version,
      'last_page': page < 1 ? 1 : page,
      'bookmarks_json': jsonEncode(data.bookmarks.toList()..sort()),
      'updated_at': DateTime.now().toIso8601String(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<Set<int>> toggleBookmark(
      int publicationId, int version, int page) async {
    final data = await loadReadingData(publicationId, version);
    final bookmarks = Set<int>.from(data.bookmarks);
    if (!bookmarks.add(page)) bookmarks.remove(page);
    final db = await AppDatabase.instance.database;
    await db.insert('pdf_reading_state', {
      'publication_id': publicationId,
      'pdf_version': version,
      'last_page': data.lastPage,
      'bookmarks_json': jsonEncode(bookmarks.toList()..sort()),
      'updated_at': DateTime.now().toIso8601String(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    AppDatabase.savedDataRevision.value++;
    return bookmarks;
  }
}
