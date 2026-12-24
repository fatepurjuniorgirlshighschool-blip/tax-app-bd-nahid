import 'package:flutter/material.dart';
import '../db/app_database.dart';
import '../models/app_models.dart';
import 'reader_screen.dart';
import 'pdf_reader_screen.dart';
import '../services/sync_service.dart';

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});
  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}
class _LibraryScreenState extends State<LibraryScreen> {
  final search = TextEditingController();
  List<Publication> items = [];
  bool loading = true;
  @override
  void initState() { super.initState(); SyncService.instance.dataRevision.addListener(load); load(); }
  @override
  void dispose() { SyncService.instance.dataRevision.removeListener(load); search.dispose(); super.dispose(); }
  Future<void> load() async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query('publications', where: 'is_active=1', orderBy: 'year_label DESC, id DESC');
    if (!mounted) return;
    setState(() { items = rows.map(Publication.fromMap).toList(); loading = false; });
  }
  Future<void> open(Publication p) async {
    if (!p.hasText && p.hasPdf) {
      Navigator.push(context, MaterialPageRoute(
        builder: (_) => PdfReaderScreen(publication: p),
      ));
      return;
    }
    final db = await AppDatabase.instance.database;
    final rows = await db.query('sections', where: 'publication_id=? AND parent_id IS NULL',
      whereArgs: [p.id], orderBy: 'sort_order,id');
    final sections = rows.map(LawSection.fromMap).toList();
    if (!mounted) return;
    Navigator.push(context, MaterialPageRoute(builder: (_) => TocScreen(publication: p, sections: sections)));
  }
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('আইন ও প্রকাশনা')),
    body: loading ? const Center(child: CircularProgressIndicator()) : Column(children: [
      Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 12), child: TextField(controller: search,
        decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded), hintText: 'আইন / পরিপত্র / নির্দেশিকা খুঁজুন'),
        onChanged: (_) => setState(() {}))),
      Expanded(child: items.isEmpty ? const Center(child: Text('এখনো কোনো প্রকাশনা Sync হয়নি')) :
        Builder(builder: (context) {
          final filtered = items.where((p) => p.title.toLowerCase().contains(search.text.toLowerCase())).toList();
          if (filtered.isEmpty) return const Center(child: Text('কোনো ফলাফল পাওয়া যায়নি'));
          return ListView.separated(padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), itemCount: filtered.length,
            separatorBuilder: (_, __) => const SizedBox(height: 9),
            itemBuilder: (_, i) {
              final p = filtered[i];
              return Card(child: ListTile(contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 8),
                leading: Container(width: 42, height: 42, decoration: BoxDecoration(color: const Color(0xFFE8F1FF), borderRadius: BorderRadius.circular(13)), child: const Icon(Icons.menu_book_rounded, color: Color(0xFF2864C5))),
                title: Text(p.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Padding(padding: const EdgeInsets.only(top: 4), child: Text('${p.type.toUpperCase()} • ${p.yearLabel} • ${p.contentMode == 'both' ? 'Text + PDF' : p.contentMode == 'pdf' ? 'PDF' : 'Text'}')),
                trailing: const Icon(Icons.chevron_right_rounded), onTap: () => open(p)));
            });
        }))
    ]),
  );
}

class TocScreen extends StatefulWidget {
  final Publication publication;
  final List<LawSection> sections;
  const TocScreen({super.key, required this.publication, required this.sections});
  @override
  State<TocScreen> createState() => _TocScreenState();
}
class _TocScreenState extends State<TocScreen> {
  late List<LawSection> sections;
  @override
  void initState() { super.initState(); sections = widget.sections; SyncService.instance.dataRevision.addListener(_reload); }
  @override
  void dispose() { SyncService.instance.dataRevision.removeListener(_reload); super.dispose(); }
  Future<void> _reload() async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query('sections', where: 'publication_id=? AND parent_id IS NULL',
      whereArgs: [widget.publication.id], orderBy: 'sort_order,id');
    if (mounted) setState(() => sections = rows.map(LawSection.fromMap).toList());
  }
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.publication.title),
      actions: [
        if (widget.publication.hasPdf)
          IconButton(
            tooltip: 'সম্পূর্ণ PDF',
            onPressed: () => Navigator.push(context, MaterialPageRoute(
              builder: (_) => PdfReaderScreen(publication: widget.publication),
            )),
            icon: const Icon(Icons.picture_as_pdf_rounded, color: Colors.red),
          ),
      ],
    ),
    body: sections.isEmpty ? const Center(child: Text('এই প্রকাশনায় কোনো অধ্যায় পাওয়া যায়নি')) :
      ListView(children: sections.map((s) => ExpansionTile(
        key: ValueKey('toc-${s.id}-${s.title}'),
        title: Text('${s.sectionNo} — ${s.title}'),
        children: [
          FutureBuilder<List<Map<String,Object?>>>(
            future: AppDatabase.instance.database.then((db) => db.query('sections',
              where: 'parent_id=?', whereArgs: [s.id], orderBy: 'sort_order,id')),
            builder: (context, snap) {
              if (!snap.hasData) return const Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator());
              return Column(children: snap.data!.map((m) {
                final child = LawSection.fromMap(m);
                return ListTile(title: Text('${child.sectionNo} — ${child.title}'),
                  subtitle: Text(child.status == 'amended' ? 'সংশোধিত' : child.status == 'repealed' ? 'রহিত' : 'কার্যকর'),
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ReaderScreen(section: child))));
              }).toList());
            },
          ),
          ListTile(leading: const Icon(Icons.article), title: const Text('অধ্যায়ের বিষয়বস্তু খুলুন'),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ReaderScreen(section: s)))),
        ],
      )).toList()),
  );
}
