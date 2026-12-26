import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

class AppDatabase {
  AppDatabase._();
  static final AppDatabase instance = AppDatabase._();
  /// Bumped whenever bookmarks or notes change anywhere in the app, so
  /// the Saved tab (kept alive by IndexedStack) reloads fresh data
  /// instead of showing a stale snapshot until the app is restarted.
  static final ValueNotifier<int> savedDataRevision = ValueNotifier<int>(0);
  Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    final path = p.join(await getDatabasesPath(), 'income_tax_law.db');
    _db = await openDatabase(path, version: 4, onCreate: (db, version) async {
      await db.execute('''
        CREATE TABLE publications(
          id INTEGER PRIMARY KEY, title TEXT NOT NULL, type TEXT NOT NULL,
          year_label TEXT NOT NULL, content_mode TEXT NOT NULL DEFAULT 'text',
          pdf_available INTEGER NOT NULL DEFAULT 0, pdf_version INTEGER NOT NULL DEFAULT 0,
          pdf_size INTEGER NOT NULL DEFAULT 0, pdf_sha256 TEXT, pdf_original_name TEXT,
          version INTEGER NOT NULL DEFAULT 1, is_active INTEGER NOT NULL DEFAULT 1, updated_at TEXT
        )''');
      await db.execute('''
        CREATE TABLE sections(
          id INTEGER PRIMARY KEY, publication_id INTEGER NOT NULL,
          parent_id INTEGER, section_no TEXT NOT NULL, title TEXT NOT NULL,
          content_html TEXT NOT NULL, tags TEXT, sort_order INTEGER DEFAULT 0,
          status TEXT DEFAULT 'active', version INTEGER DEFAULT 1, updated_at TEXT
        )''');
      await db.execute('''
        CREATE TABLE calculator_rules(
          id INTEGER PRIMARY KEY, rule_key TEXT UNIQUE NOT NULL,
          title TEXT NOT NULL, payload_json TEXT NOT NULL,
          version INTEGER DEFAULT 1, is_active INTEGER DEFAULT 1, updated_at TEXT
        )''');
      await db.execute('''
        CREATE TABLE app_meta(key TEXT PRIMARY KEY, value TEXT)
      ''');
      await db.execute('''
        CREATE TABLE bookmarks(
          id INTEGER PRIMARY KEY AUTOINCREMENT, section_id INTEGER UNIQUE NOT NULL,
          created_at TEXT DEFAULT CURRENT_TIMESTAMP
        )''');
      await db.execute('''
        CREATE TABLE notes(
          id INTEGER PRIMARY KEY AUTOINCREMENT, section_id INTEGER NOT NULL,
          note TEXT NOT NULL, updated_at TEXT DEFAULT CURRENT_TIMESTAMP
        )''');
      await db.execute('''
        CREATE TABLE local_feedback(
          id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT, phone TEXT, email TEXT,
          type TEXT, section_ref TEXT, message TEXT, created_at TEXT DEFAULT CURRENT_TIMESTAMP,
          synced INTEGER DEFAULT 0
        )''');
      await db.execute('''CREATE TABLE sync_state(module_name TEXT PRIMARY KEY, version INTEGER NOT NULL DEFAULT 0, updated_at TEXT)''');
      await _createReferenceTables(db);
      await _createPdfTables(db);
      await _createIncomeTaxTables(db);
    }, onUpgrade: (db, oldVersion, newVersion) async {
      if (oldVersion < 2) await _createReferenceTables(db);
      if (oldVersion < 3) {
        await db.execute("ALTER TABLE publications ADD COLUMN content_mode TEXT NOT NULL DEFAULT 'text'");
        await db.execute('ALTER TABLE publications ADD COLUMN pdf_available INTEGER NOT NULL DEFAULT 0');
        await db.execute('ALTER TABLE publications ADD COLUMN pdf_version INTEGER NOT NULL DEFAULT 0');
        await db.execute('ALTER TABLE publications ADD COLUMN pdf_size INTEGER NOT NULL DEFAULT 0');
        await db.execute('ALTER TABLE publications ADD COLUMN pdf_sha256 TEXT');
        await db.execute('ALTER TABLE publications ADD COLUMN pdf_original_name TEXT');
        await _createPdfTables(db);
      }
      if (oldVersion < 4) await _createIncomeTaxTables(db);
    });
    return _db!;
  }


  Future<void> _createIncomeTaxTables(DatabaseExecutor db) async {
    await db.execute('''CREATE TABLE IF NOT EXISTS income_tax_years(
      tax_year TEXT PRIMARY KEY, data_json TEXT NOT NULL, version INTEGER NOT NULL DEFAULT 1, updated_at TEXT)''');
  }

  Future<void> replaceIncomeTaxSnapshot(List<dynamic> records, int version) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('income_tax_years');
      for (final raw in records) {
        final row = Map<String, dynamic>.from(raw as Map);
        final year = row['tax_year']?.toString() ?? '';
        if (year.isEmpty) continue;
        await txn.insert('income_tax_years', {
          'tax_year': year,
          'data_json': jsonEncode(row),
          'version': (row['version'] as num?)?.toInt() ?? 1,
          'updated_at': row['updated_at']?.toString(),
        });
      }
      await txn.insert('sync_state', {
        'module_name': 'income_tax_rules', 'version': version,
        'updated_at': DateTime.now().toIso8601String(),
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    });
  }

  Future<void> _createPdfTables(DatabaseExecutor db) async {
    await db.execute('''CREATE TABLE IF NOT EXISTS pdf_downloads(
      publication_id INTEGER PRIMARY KEY, pdf_version INTEGER NOT NULL,
      local_path TEXT NOT NULL, file_size INTEGER NOT NULL DEFAULT 0,
      sha256 TEXT, downloaded_at TEXT)''');
    await db.execute('''CREATE TABLE IF NOT EXISTS pdf_reading_state(
      publication_id INTEGER PRIMARY KEY, pdf_version INTEGER NOT NULL DEFAULT 0,
      last_page INTEGER NOT NULL DEFAULT 1, bookmarks_json TEXT NOT NULL DEFAULT '[]',
      updated_at TEXT)''');
  }

  Future<void> _createReferenceTables(DatabaseExecutor db) async {
    await db.execute('''CREATE TABLE IF NOT EXISTS reference_records(
      module_name TEXT NOT NULL, record_id INTEGER NOT NULL, title TEXT NOT NULL,
      year_label TEXT, description TEXT, sort_order INTEGER DEFAULT 0,
      version INTEGER DEFAULT 1, tables_json TEXT NOT NULL DEFAULT '[]', updated_at TEXT,
      PRIMARY KEY(module_name, record_id))''');
    await db.execute('''CREATE TABLE IF NOT EXISTS gp_rates(
      id INTEGER PRIMARY KEY, business_type TEXT NOT NULL, rate REAL NOT NULL,
      sort_order INTEGER DEFAULT 0, version INTEGER DEFAULT 1, updated_at TEXT)''');
  }

  Future<void> replaceReferenceSnapshot(String module, List<dynamic> records, int version) async {
    final db = await database;
    await db.transaction((txn) async {
      if (module == 'gp_rates') {
        await txn.delete('gp_rates');
        for (final raw in records) {
          final m = Map<String, dynamic>.from(raw as Map);
          await txn.insert('gp_rates', {'id': m['id'], 'business_type': m['business_type'] ?? '',
            'rate': (m['rate'] as num?)?.toDouble() ?? 0, 'sort_order': m['sort_order'] ?? 0,
            'version': m['version'] ?? 1, 'updated_at': m['updated_at']});
        }
      } else {
        await txn.delete('reference_records', where: 'module_name=?', whereArgs: [module]);
        for (final raw in records) {
          final m = Map<String, dynamic>.from(raw as Map);
          await txn.insert('reference_records', {'module_name': module, 'record_id': m['id'],
            'title': m['title'] ?? '', 'year_label': m['tax_year'] ?? '',
            'description': m['description'] ?? '', 'sort_order': m['sort_order'] ?? 0,
            'version': m['version'] ?? 1, 'tables_json': jsonEncode(m['tables'] ?? []),
            'updated_at': m['updated_at']});
        }
      }
      await txn.insert('sync_state', {'module_name': module, 'version': version,
        'updated_at': DateTime.now().toIso8601String()}, conflictAlgorithm: ConflictAlgorithm.replace);
    });
  }

  Future<void> upsertModule(String module, List<dynamic> records, int version) async {
    final db = await database;
    await db.transaction((txn) async {
      final purgeIds = <int>[];
      for (final raw in records) {
        final m = Map<String, dynamic>.from(raw as Map);
        if (module == 'publications') {
          await txn.insert('publications', {
            ...m, 'content_mode': m['content_mode'] ?? 'text',
            'pdf_available': (m['pdf_available'] == true || m['pdf_available'] == 1) ? 1 : 0,
            'pdf_version': m['pdf_version'] ?? 0, 'pdf_size': m['pdf_size'] ?? 0,
            'pdf_sha256': m['pdf_sha256'], 'pdf_original_name': m['pdf_original_name'],
            'is_active': (m['is_active'] == true || m['is_active'] == 1) ? 1 : 0
          }, conflictAlgorithm: ConflictAlgorithm.replace);
        } else if (module == 'sections') {
          await txn.insert('sections', m, conflictAlgorithm: ConflictAlgorithm.replace);
          final sid = int.tryParse('${m['id']}');
          if (sid != null) purgeIds.add(sid);
        } else if (module == 'calculator_rules') {
          final payload = m['payload'] ?? m['payload_json'] ?? {};
          await txn.insert('calculator_rules', {
            'id': m['id'], 'rule_key': m['rule_key'], 'title': m['title'],
            'payload_json': payload is String ? payload : jsonEncode(payload),
            'version': m['version'] ?? 1,
            'is_active': (m['is_active'] == true || m['is_active'] == 1) ? 1 : 0,
            'updated_at': m['updated_at']
          }, conflictAlgorithm: ConflictAlgorithm.replace);
          final rid = int.tryParse('${m['id']}');
          if (rid != null) purgeIds.add(rid);
        }
      }
      // Sections/calculator_rules are fetched as full snapshots: drop locally
      // cached rows that no longer exist on the server (deleted/deactivated).
      if ((module == 'sections' || module == 'calculator_rules') && purgeIds.isNotEmpty) {
        await txn.delete(module, where: 'id NOT IN (${purgeIds.join(',')})');
      }
      await txn.insert('sync_state', {
        'module_name': module, 'version': version,
        'updated_at': DateTime.now().toIso8601String()
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    });
  }


  Future<void> replacePublicationSnapshot(List<dynamic> records, int version) async {
    final db = await database;
    await db.transaction((txn) async {
      final serverIds = <int>[];
      for (final raw in records) {
        final m = Map<String, dynamic>.from(raw as Map);
        final id = int.tryParse('${m['id']}');
        if (id == null) {
          throw FormatException('Invalid publication id in server snapshot');
        }
        serverIds.add(id);
        await txn.insert('publications', {
          ...m,
          'id': id,
          'content_mode': m['content_mode'] ?? 'text',
          'pdf_available': (m['pdf_available'] == true || m['pdf_available'] == 1) ? 1 : 0,
          'pdf_version': m['pdf_version'] ?? 0,
          'pdf_size': m['pdf_size'] ?? 0,
          'pdf_sha256': m['pdf_sha256'],
          'pdf_original_name': m['pdf_original_name'],
          'is_active': (m['is_active'] == true || m['is_active'] == 1) ? 1 : 0,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }

      // Never interpret an empty/possibly incomplete response as an instruction
      // to erase every local publication. Reconcile only a non-empty snapshot.
      if (serverIds.isNotEmpty) {
        final marks = List.filled(serverIds.length, '?').join(',');
        final stalePublications = await txn.query(
          'publications',
          columns: ['id'],
          where: 'id NOT IN ($marks)',
          whereArgs: serverIds,
        );
        final stalePublicationIds = stalePublications
            .map((row) => (row['id'] as num).toInt())
            .toList();

        if (stalePublicationIds.isNotEmpty) {
          final publicationMarks =
              List.filled(stalePublicationIds.length, '?').join(',');
          final staleSections = await txn.query(
            'sections',
            columns: ['id'],
            where: 'publication_id IN ($publicationMarks)',
            whereArgs: stalePublicationIds,
          );
          final sectionIds = staleSections
              .map((row) => (row['id'] as num).toInt())
              .toList();

          if (sectionIds.isNotEmpty) {
            final sectionMarks = List.filled(sectionIds.length, '?').join(',');
            await txn.delete('bookmarks',
                where: 'section_id IN ($sectionMarks)', whereArgs: sectionIds);
            await txn.delete('notes',
                where: 'section_id IN ($sectionMarks)', whereArgs: sectionIds);
            await txn.delete('sections',
                where: 'id IN ($sectionMarks)', whereArgs: sectionIds);
          }
          await txn.delete('publications',
              where: 'id IN ($publicationMarks)', whereArgs: stalePublicationIds);
        }
      }

      await txn.insert('sync_state', {
        'module_name': 'publications',
        'version': version,
        'updated_at': DateTime.now().toIso8601String(),
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    });
  }


  Future<List<Map<String, dynamic>>> searchAll(String query) async {
    final db = await database;
    final q = query.trim();
    if (q.isEmpty) return [];
    final like = '%$q%';
    final sections = await db.rawQuery('''
      SELECT s.*, p.title AS publication_title, p.type AS publication_type,
             p.year_label AS publication_year, 'section' AS result_type
      FROM sections s
      INNER JOIN publications p ON p.id = s.publication_id
      WHERE p.is_active = 1 AND (
        s.section_no LIKE ? OR s.title LIKE ? OR s.content_html LIKE ?
        OR COALESCE(s.tags, '') LIKE ? OR p.title LIKE ?
        OR p.type LIKE ? OR p.year_label LIKE ?
      )
      ORDER BY p.year_label DESC, s.sort_order, s.id
      LIMIT 150
    ''', [like, like, like, like, like, like, like]);
    final rules = await db.rawQuery('''
      SELECT id, rule_key, title, payload_json, version,
             'rule' AS result_type
      FROM calculator_rules
      WHERE is_active = 1 AND (
        title LIKE ? OR rule_key LIKE ? OR payload_json LIKE ?
      )
      ORDER BY title
      LIMIT 50
    ''', [like, like, like]);
    return [...sections, ...rules];
  }

  Future<int> moduleVersion(String module) async {
    final db = await database;
    final rows = await db.query('sync_state', where: 'module_name=?', whereArgs: [module]);
    return rows.isEmpty ? 0 : (rows.first['version'] as int? ?? 0);
  }
}
