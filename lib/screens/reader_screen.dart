import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../db/app_database.dart';
import '../models/app_models.dart';
import '../services/sync_service.dart';

class ReaderScreen extends StatefulWidget {
  final LawSection section;
  const ReaderScreen({super.key, required this.section});
  @override
  State<ReaderScreen> createState() => _ReaderScreenState();
}
class _ReaderScreenState extends State<ReaderScreen> {
  double fontSize = 16;
  bool bookmarked = false;
  late LawSection currentSection;
  final note = TextEditingController();
  @override
  void initState() {
    super.initState();
    currentSection = widget.section;
    SyncService.instance.dataRevision.addListener(_refreshSection);
    load();
    _loadFontSize();
  }
  @override
  void dispose() {
    SyncService.instance.dataRevision.removeListener(_refreshSection);
    note.dispose();
    super.dispose();
  }
  Future<void> _refreshSection() async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query('sections', where: 'id=?', whereArgs: [widget.section.id], limit: 1);
    if (!mounted || rows.isEmpty) return;
    setState(() => currentSection = LawSection.fromMap(rows.first));
  }
  Future<void> _loadFontSize() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getDouble('reader_font_size');
    if (!mounted || saved == null) return;
    setState(() => fontSize = saved < 13 ? 13 : (saved > 25 ? 25 : saved));
  }
  Future<void> load() async {
    final db = await AppDatabase.instance.database;
    final b = await db.query('bookmarks', where: 'section_id=?', whereArgs: [widget.section.id]);
    final n = await db.query('notes', where: 'section_id=?', whereArgs: [widget.section.id], orderBy: 'id DESC', limit: 1);
    if (!mounted) return;
    setState(() { bookmarked = b.isNotEmpty; if (n.isNotEmpty) note.text = '${n.first['note']}'; });
  }
  Future<void> toggleBookmark() async {
    final db = await AppDatabase.instance.database;
    if (bookmarked) {
      await db.delete('bookmarks', where: 'section_id=?', whereArgs: [widget.section.id]);
    } else {
      await db.insert('bookmarks', {'section_id': widget.section.id});
    }
    setState(() => bookmarked = !bookmarked);
    AppDatabase.savedDataRevision.value++;
  }
  Future<void> saveNote() async {
    final db = await AppDatabase.instance.database;
    final text = note.text.trim();
    final existing = await db.query('notes', where: 'section_id=?', whereArgs: [widget.section.id], orderBy: 'id DESC', limit: 1);
    if (existing.isEmpty) {
      await db.insert('notes', {'section_id': widget.section.id, 'note': text});
    } else {
      final keepId = existing.first['id'];
      await db.rawUpdate('UPDATE notes SET note=?, updated_at=CURRENT_TIMESTAMP WHERE id=?', [text, keepId]);
      // Remove any older duplicate notes for this section.
      await db.delete('notes', where: 'section_id=? AND id!=?', whereArgs: [widget.section.id, keepId]);
    }
    AppDatabase.savedDataRevision.value++;
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('নোট সংরক্ষণ হয়েছে')));
  }
  @override
  Widget build(BuildContext context) {
    final s = currentSection;
    return Scaffold(
      appBar: AppBar(title: Text('${s.sectionNo} • ${s.title}'), actions: [
        IconButton(onPressed: toggleBookmark, icon: Icon(bookmarked ? Icons.bookmark : Icons.bookmark_border)),
        IconButton(onPressed: () => Share.share('${s.sectionNo} — ${s.title}\n${s.contentHtml}'), icon: const Icon(Icons.share)),
      ]),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 28), children: [
        Wrap(spacing: 8, children: [
          Chip(
            backgroundColor: s.status == 'amended' ? const Color(0xFFFFF3CD) : s.status == 'repealed' ? const Color(0xFFFDECEA) : const Color(0xFFE6F4EA),
            side: BorderSide(color: s.status == 'amended' ? const Color(0xFFE8B93E) : s.status == 'repealed' ? const Color(0xFFE57373) : const Color(0xFF7FBF8E)),
            labelStyle: TextStyle(color: s.status == 'amended' ? const Color(0xFF7A5200) : s.status == 'repealed' ? const Color(0xFFB3261E) : const Color(0xFF137333), fontWeight: FontWeight.w700),
            label: Text(s.status == 'amended' ? 'সংশোধিত' : s.status == 'repealed' ? 'রহিত' : 'কার্যকর'),
          ),
          if (s.tags.isNotEmpty) Chip(
            backgroundColor: const Color(0xFFE8EEF9),
            side: const BorderSide(color: Color(0xFFA9BEDD)),
            labelStyle: const TextStyle(color: Color(0xFF172554), fontWeight: FontWeight.w600),
            label: Text(s.tags),
          ),
        ]),
        Row(children: [
          const Text('লেখার আকার'), Expanded(child: Slider(value: fontSize, min: 13, max: 25,
            onChanged: (v) { setState(() => fontSize = v); SharedPreferences.getInstance().then((p) => p.setDouble('reader_font_size', v)); })),
        ]),
        SelectableText(s.contentHtml, textAlign: TextAlign.justify,
          style: TextStyle(fontSize: fontSize, height: 1.65, color: Theme.of(context).colorScheme.onSurface)),
        const Divider(height: 32),
        const Text('ব্যক্তিগত নোট', style: TextStyle(fontWeight: FontWeight.bold)),
        TextField(controller: note, minLines: 3, maxLines: 6, decoration: const InputDecoration(hintText: 'এই ধারার জন্য আপনার নোট লিখুন', border: OutlineInputBorder())),
        const SizedBox(height: 8),
        FilledButton.icon(onPressed: saveNote, icon: const Icon(Icons.save), label: const Text('নোট সংরক্ষণ')),
      ]),
    );
  }
}
