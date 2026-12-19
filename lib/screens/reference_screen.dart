import 'dart:convert';
import 'package:flutter/material.dart';
import '../db/app_database.dart';
import '../services/sync_service.dart';

enum ReferenceKind { taxRate, surcharge, gpRate, audit }

class ReferenceScreen extends StatefulWidget {
  final ReferenceKind kind;
  const ReferenceScreen({super.key, required this.kind});
  @override
  State<ReferenceScreen> createState() => _ReferenceScreenState();
}

class _ReferenceScreenState extends State<ReferenceScreen> {
  List<Map<String, Object?>> records = [];
  bool loading = true;
  String get heading => switch (widget.kind) {
    ReferenceKind.taxRate => 'কর হার',
    ReferenceKind.surcharge => 'সারচার্জ',
    ReferenceKind.gpRate => 'জিপি রেট',
    ReferenceKind.audit => 'অডিট তালিকা',
  };
  List<String> get prefixes => switch (widget.kind) {
    ReferenceKind.taxRate => ['tax_rate', 'taxrate', 'করহার'],
    ReferenceKind.surcharge => ['surcharge', 'সারচার্জ'],
    ReferenceKind.gpRate => ['gp_rate', 'gprate', 'gp-rate'],
    ReferenceKind.audit => ['audit', 'অডিট'],
  };
  @override
  void initState() { super.initState(); SyncService.instance.dataRevision.addListener(load); load(); }
  @override
  void dispose() { SyncService.instance.dataRevision.removeListener(load); super.dispose(); }
  Future<void> load() async {
    final db = await AppDatabase.instance.database;
    final clauses = prefixes.map((_) => 'LOWER(rule_key) LIKE ?').join(' OR ');
    final args = prefixes.map((p) => '${p.toLowerCase()}%').toList();
    final rows = await db.query('calculator_rules', where: 'is_active=1 AND ($clauses)', whereArgs: args, orderBy: 'title COLLATE NOCASE');
    if (mounted) setState(() { records = rows; loading = false; });
  }
  String yearOf(Map<String, Object?> row) {
    try {
      final p = jsonDecode('${row['payload_json'] ?? '{}'}');
      if (p is Map) {
        for (final key in ['year_label', 'tax_year', 'assessment_year', 'year', 'করবর্ষ']) {
          final v = p[key]; if (v != null && '$v'.trim().isNotEmpty) return '$v';
        }
      }
    } catch (_) {}
    final title = '${row['title'] ?? ''}';
    final match = RegExp(r'(20\d{2}\s*[-–/]\s*\d{2,4}|20\d{2})').firstMatch(title);
    return match?.group(0) ?? title;
  }
  @override
  Widget build(BuildContext context) {
    final grouped = <String, List<Map<String, Object?>>>{};
    for (final row in records) { grouped.putIfAbsent(yearOf(row), () => []).add(row); }
    final years = grouped.keys.toList()..sort((a,b) => b.compareTo(a));
    return Scaffold(
      appBar: AppBar(title: Text(heading), actions: [IconButton(onPressed: load, tooltip: 'রিফ্রেশ', icon: const Icon(Icons.refresh_rounded))]),
      body: loading ? const Center(child: CircularProgressIndicator()) : records.isEmpty
        ? _EmptyReference(title: heading)
        : ListView(padding: const EdgeInsets.all(16), children: [
            Text('করবর্ষ নির্বাচন করুন', style: TextStyle(color: Colors.blueGrey.shade600, fontSize: 13, fontWeight: FontWeight.w600)),
            const SizedBox(height: 10),
            ...years.map((year) => Padding(padding: const EdgeInsets.only(bottom: 10), child: Card(child: ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
              leading: Container(width: 42, height: 42, decoration: BoxDecoration(color: const Color(0xFFE8F1FF), borderRadius: BorderRadius.circular(13)), child: const Icon(Icons.calendar_month_rounded, color: Color(0xFF2864C5))),
              title: Text(year.isEmpty ? 'অন্যান্য রেফারেন্স' : year, style: const TextStyle(fontWeight: FontWeight.w800)),
              subtitle: Text('${grouped[year]!.length}টি তথ্য'), trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 16),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ReferenceDetailScreen(title: heading, rows: grouped[year]!))),
            )))),
          ]),
    );
  }
}

class ReferenceDetailScreen extends StatelessWidget {
  final String title;
  final List<Map<String, Object?>> rows;
  const ReferenceDetailScreen({super.key, required this.title, required this.rows});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: ListView(padding: const EdgeInsets.all(16), children: [
      ...rows.map((row) {
        dynamic payload;
        try { payload = jsonDecode('${row['payload_json'] ?? '{}'}'); } catch (_) { payload = '${row['payload_json'] ?? ''}'; }
        return Padding(padding: const EdgeInsets.only(bottom: 12), child: Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${row['title'] ?? title}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: Color(0xFF172554))),
          const SizedBox(height: 12),
          _PayloadView(value: payload),
        ]))));
      }),
      const Padding(padding: EdgeInsets.only(top: 8), child: Text('তথ্যটি সংশ্লিষ্ট করবর্ষের প্রকাশিত ডেটাবেজ থেকে দেখানো হচ্ছে। প্রয়োগের আগে মূল আইন ও প্রজ্ঞাপন যাচাই করুন।', style: TextStyle(fontSize: 12, color: Colors.blueGrey))),
    ]),
  );
}

class _PayloadView extends StatelessWidget {
  final dynamic value;
  const _PayloadView({required this.value});
  @override
  Widget build(BuildContext context) {
    if (value is Map) {
      final entries = (value as Map).entries.where((e) => !['year_label','tax_year','assessment_year','year'].contains('${e.key}')).toList();
      return Column(children: entries.map((e) => Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(flex: 4, child: Text(_label('${e.key}'), style: TextStyle(fontSize: 13, color: Colors.blueGrey.shade600, fontWeight: FontWeight.w600))),
        const SizedBox(width: 8), Expanded(flex: 6, child: _ValueText(value: e.value)),
      ]))).toList());
    }
    if (value is List) return Column(crossAxisAlignment: CrossAxisAlignment.start, children: (value as List).map((v) => Padding(padding: const EdgeInsets.only(bottom: 7), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [const Text('•  '), Expanded(child: _PayloadView(value: v))]))).toList());
    return _ValueText(value: value);
  }
  String _label(String s) => s.replaceAll('_', ' ').replaceAll('-', ' ').trim();
}
class _ValueText extends StatelessWidget {
  final dynamic value;
  const _ValueText({required this.value});
  @override
  Widget build(BuildContext context) {
    final text = value is Map || value is List ? const JsonEncoder.withIndent('  ').convert(value) : '$value';
    return SelectableText(text, style: const TextStyle(fontSize: 13, height: 1.45, color: Color(0xFF25344D)));
  }
}
class _EmptyReference extends StatelessWidget {
  final String title;
  const _EmptyReference({required this.title});
  @override
  Widget build(BuildContext context) => Center(child: Padding(padding: const EdgeInsets.all(28), child: Column(mainAxisSize: MainAxisSize.min, children: [
    Container(width: 64, height: 64, decoration: BoxDecoration(color: const Color(0xFFEAF0F8), borderRadius: BorderRadius.circular(20)), child: const Icon(Icons.inbox_outlined, size: 30, color: Color(0xFF60758F))),
    const SizedBox(height: 14), Text('$title-এর তথ্য পাওয়া যায়নি', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
    const SizedBox(height: 7), const Text('এই বিভাগের তথ্য সার্ভারের ডেটাবেজে যোগ ও Sync হলে এখানে করবর্ষ অনুযায়ী দেখা যাবে।', textAlign: TextAlign.center, style: TextStyle(color: Colors.blueGrey, height: 1.4)),
  ])));
}
