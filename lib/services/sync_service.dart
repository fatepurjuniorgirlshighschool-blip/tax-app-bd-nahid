import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../db/app_database.dart';

class FeedbackSubmitResult {
  final bool sent;
  FeedbackSubmitResult({required this.sent});
}

class SyncService {
  SyncService._();
  static final instance = SyncService._();
  static const baseUrl = 'https://bdincometax.com/taxapp/api/v1/';
  final ValueNotifier<int> dataRevision = ValueNotifier<int>(0);
  bool syncing = false;
  String? lastError;

  Future<bool> syncAll({bool silent = false}) async {
    if (syncing) return false;
    syncing = true;
    lastError = null;
    var changed = false;
    try {
      final response = await http.get(Uri.parse('${baseUrl}manifest.php'))
          .timeout(const Duration(seconds: 25));
      if (response.statusCode != 200) throw Exception('Manifest HTTP ${response.statusCode}');
      final manifest = jsonDecode(response.body) as Map<String, dynamic>;
      if (manifest['success'] != true) throw Exception(manifest['message'] ?? 'Manifest error');
      final modules = manifest['modules'] as Map<String, dynamic>? ?? {};

      // Always fetch the complete active publication list (since_version=0).
      // This removes the app's original demo publications that are not on the server.
      final pubInfo = modules['publications'];
      if (pubInfo != null) {
        final uri = Uri.parse('${baseUrl}download.php').replace(queryParameters: {
          'module': 'publications', 'since_version': '0',
        });
        final r = await http.get(uri).timeout(const Duration(seconds: 45));
        if (r.statusCode != 200) throw Exception('publications download HTTP ${r.statusCode}');
        final data = jsonDecode(r.body) as Map<String, dynamic>;
        if (data['success'] != true) throw Exception(data['message'] ?? 'Publications download failed');
        final records = data['records'] as List<dynamic>? ?? [];
        final version = (data['version'] as num?)?.toInt() ?? (pubInfo['version'] as num?)?.toInt() ?? 0;
        await AppDatabase.instance.replacePublicationSnapshot(records, version);
        changed = true;
      }

      for (final module in ['sections', 'calculator_rules']) {
        final info = modules[module];
        if (info == null) continue;
        final serverVersion = (info['version'] as num?)?.toInt() ?? 0;
        final localVersion = await AppDatabase.instance.moduleVersion(module);
        // Fetch a full section snapshot each time so devices that already cached
        // the old HTML payload receive the new plain-text response as well.
        if (module != 'sections' && serverVersion <= localVersion) continue;
        final uri = Uri.parse('${baseUrl}download.php').replace(queryParameters: {
          'module': module, 'since_version': module == 'sections' ? '0' : '$localVersion',
        });
        final r = await http.get(uri).timeout(const Duration(seconds: 45));
        if (r.statusCode != 200) throw Exception('$module download HTTP ${r.statusCode}');
        final data = jsonDecode(r.body) as Map<String, dynamic>;
        if (data['success'] != true) throw Exception(data['message'] ?? 'Download failed');
        final records = data['records'] as List<dynamic>? ?? [];
        final version = (data['version'] as num?)?.toInt() ?? serverVersion;
        await AppDatabase.instance.upsertModule(module, records, version);
        changed = true;
      }

      final incomeTaxInfo = modules['income_tax_rules'];
      if (incomeTaxInfo != null) {
        final serverVersion = (incomeTaxInfo['version'] as num?)?.toInt() ?? 0;
        final localVersion = await AppDatabase.instance.moduleVersion('income_tax_rules');
        if (serverVersion > localVersion) {
          final uri = Uri.parse('\${baseUrl}download.php').replace(queryParameters: {
            'module': 'income_tax_rules', 'since_version': '$localVersion',
          });
          final r = await http.get(uri).timeout(const Duration(seconds: 45));
          if (r.statusCode != 200) throw Exception('income_tax_rules download HTTP \${r.statusCode}');
          final data = jsonDecode(r.body) as Map<String, dynamic>;
          if (data['success'] != true) throw Exception(data['message'] ?? 'Income tax rules download failed');
          final records = data['records'] as List<dynamic>? ?? [];
          final version = (data['version'] as num?)?.toInt() ?? serverVersion;
          await AppDatabase.instance.replaceIncomeTaxSnapshot(records, version);
          changed = true;
        }
      }

      for (final module in ['tax_rates', 'surcharges', 'gp_rates']) {
        final info = modules[module];
        if (info == null) continue;
        final serverVersion = (info['version'] as num?)?.toInt() ?? 0;
        final localVersion = await AppDatabase.instance.moduleVersion(module);
        if (serverVersion <= localVersion) continue;
        final uri = Uri.parse('${baseUrl}download.php').replace(queryParameters: {
          'module': module, 'since_version': '$localVersion',
        });
        final r = await http.get(uri).timeout(const Duration(seconds: 45));
        if (r.statusCode != 200) throw Exception('$module download HTTP ${r.statusCode}');
        final data = jsonDecode(r.body) as Map<String, dynamic>;
        if (data['success'] != true) throw Exception(data['message'] ?? '$module download failed');
        final records = data['records'] as List<dynamic>? ?? [];
        final version = (data['version'] as num?)?.toInt() ?? serverVersion;
        await AppDatabase.instance.replaceReferenceSnapshot(module, records, version);
        changed = true;
      }

      await _sendPendingFeedback();
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('last_updated_at', DateTime.now().toIso8601String());
      return true;
    } catch (e) {
      lastError = e.toString();
      return false;
    } finally {
      if (changed) dataRevision.value++;
      syncing = false;
    }
  }

  Future<FeedbackSubmitResult> submitFeedback(Map<String, String> values) async {
    final payload = <String, String>{
      'name': values['name'] ?? '',
      'phone': values['phone'] ?? '',
      'email': values['email'] ?? '',
      'type': values['type'] ?? 'contact',
      'section_ref': values['section_ref'] ?? '',
      'message': values['message'] ?? '',
    };
    try {
      final response = await http.post(
        Uri.parse('${baseUrl}feedback.php'),
        headers: {'Content-Type': 'application/json; charset=utf-8'},
        body: jsonEncode(payload),
      ).timeout(const Duration(seconds: 20));
      final result = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode >= 200 && response.statusCode < 300 && result['success'] == true) {
        return FeedbackSubmitResult(sent: true);
      }
      throw Exception(result['message'] ?? 'Feedback HTTP ${response.statusCode}');
    } catch (_) {
      final db = await AppDatabase.instance.database;
      await db.insert('local_feedback', {
        ...payload,
        'created_at': DateTime.now().toIso8601String(),
        'synced': 0,
      });
      return FeedbackSubmitResult(sent: false);
    }
  }

  Future<void> _sendPendingFeedback() async {
    final db = await AppDatabase.instance.database;
    final pending = await db.query('local_feedback', where: 'synced=0', orderBy: 'id ASC', limit: 20);
    for (final row in pending) {
      try {
        final payload = {
          'name': '${row['name'] ?? ''}', 'phone': '${row['phone'] ?? ''}',
          'email': '${row['email'] ?? ''}', 'type': '${row['type'] ?? 'contact'}',
          'section_ref': '${row['section_ref'] ?? ''}', 'message': '${row['message'] ?? ''}',
        };
        final response = await http.post(
          Uri.parse('${baseUrl}feedback.php'),
          headers: {'Content-Type': 'application/json; charset=utf-8'},
          body: jsonEncode(payload),
        ).timeout(const Duration(seconds: 15));
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        if (response.statusCode >= 200 && response.statusCode < 300 && data['success'] == true) {
          await db.update('local_feedback', {'synced': 1}, where: 'id=?', whereArgs: [row['id']]);
        }
      } catch (_) {
        // Keep the item queued for the next successful sync.
      }
    }
  }
}
