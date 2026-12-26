import 'package:flutter/material.dart';
import '../db/app_database.dart';
import '../models/app_models.dart';
import 'reader_screen.dart';

class SavedScreen extends StatefulWidget {
  const SavedScreen({super.key});
  @override
  State<SavedScreen> createState() => _SavedScreenState();
}
class _SavedScreenState extends State<SavedScreen> with SingleTickerProviderStateMixin {
  late TabController tabs;
  @override
  void initState() { super.initState(); tabs = TabController(length: 2, vsync: this); }
  @override void dispose() { tabs.dispose(); super.dispose(); }

  Future<void> _editNote(Map<String, Object?> m) async {
    final controller = TextEditingController(text: '${m['note'] ?? ''}');
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('নোট সম্পাদনা'),
        content: TextField(controller: controller, minLines: 3, maxLines: 6, autofocus: true,
          decoration: const InputDecoration(hintText: 'নোট লিখুন')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('বাতিল')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('সংরক্ষণ')),
        ],
      ),
    );
    if (ok != true) { controller.dispose(); return; }
    final db = await AppDatabase.instance.database;
    await db.rawUpdate('UPDATE notes SET note=?, updated_at=CURRENT_TIMESTAMP WHERE id=?', [controller.text.trim(), m['id']]);
    controller.dispose();
    if (mounted) setState(() {});
  }

  Future<void> _deleteNote(Map<String, Object?> m) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('নোট মুছবেন?'),
        content: const Text('এই নোটটি মুছে ফেলা হবে। এটি পূর্বাবস্থায় ফেরানো যাবে না।'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('বাতিল')),
          TextButton(style: TextButton.styleFrom(foregroundColor: Colors.red),
            onPressed: () => Navigator.pop(dialogContext, true), child: const Text('মুছুন')),
        ],
      ),
    );
    if (ok != true) return;
    final db = await AppDatabase.instance.database;
    await db.delete('notes', where: 'id=?', whereArgs: [m['id']]);
    if (mounted) setState(() {});
  }
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('সংরক্ষিত বিষয়'), bottom: TabBar(controller: tabs, tabs: const [Tab(text:'বুকমার্ক'),Tab(text:'নোট')])),
    body: TabBarView(controller: tabs, children: [
      FutureBuilder<List<Map<String,Object?>>>(
        future: AppDatabase.instance.database.then((db) => db.rawQuery('SELECT s.* FROM sections s INNER JOIN bookmarks b ON b.section_id=s.id ORDER BY b.created_at DESC')),
        builder: (context,snap) => !snap.hasData ? const Center(child:CircularProgressIndicator()) :
          snap.data!.isEmpty ? const Center(child:Text('কোনো বুকমার্ক নেই')) :
          ListView(children: snap.data!.map((m) { final s=LawSection.fromMap(m); return ListTile(title:Text('${s.sectionNo} — ${s.title}'),onTap:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>ReaderScreen(section:s)))); }).toList()),
      ),
      FutureBuilder<List<Map<String,Object?>>>(
        future: AppDatabase.instance.database.then((db) => db.rawQuery('SELECT n.*, s.section_no, s.title FROM notes n LEFT JOIN sections s ON s.id=n.section_id ORDER BY n.updated_at DESC')),
        builder: (context,snap) => !snap.hasData ? const Center(child:CircularProgressIndicator()) :
          snap.data!.isEmpty ? const Center(child:Text('কোনো নোট নেই')) :
          ListView(children: snap.data!.map((m)=>ListTile(
            title: Text('${m['section_no'] ?? ''} — ${m['title'] ?? 'বিষয়'}'),
            subtitle: Text('${m['note']}', maxLines: 3, overflow: TextOverflow.ellipsis),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              IconButton(icon: const Icon(Icons.edit_outlined), tooltip: 'সম্পাদনা', onPressed: () => _editNote(m)),
              IconButton(icon: const Icon(Icons.delete_outline), tooltip: 'মুছুন', onPressed: () => _deleteNote(m)),
            ]),
          )).toList()),
      )
    ]),
  );
}
