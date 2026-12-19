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
          ListView(children: snap.data!.map((m)=>ListTile(title:Text('${m['section_no'] ?? ''} — ${m['title'] ?? 'বিষয়'}'),subtitle:Text('${m['note']}'))).toList()),
      )
    ]),
  );
}
