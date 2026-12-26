import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../db/app_database.dart';
import '../services/sync_service.dart';
import '../services/formatters.dart';
import 'library_screen.dart';
import 'calculators_screen.dart';
import 'reference_screen.dart';
import 'global_search_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String lastUpdated = 'এখনো Sync হয়নি';
  bool onlineSyncing = false;
  int pubCount = 0, sectionCount = 0;
  @override
  void initState() {
    super.initState();
    SyncService.instance.dataRevision.addListener(load);
    load();
  }
  @override
  void dispose() { SyncService.instance.dataRevision.removeListener(load); super.dispose(); }
  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final stamp = prefs.getString('last_updated_at');
    final db = await AppDatabase.instance.database;
    final p = (await db.rawQuery('SELECT COUNT(*) c FROM publications WHERE is_active=1')).first['c'] as int? ?? 0;
    final s = (await db.rawQuery('SELECT COUNT(*) c FROM sections')).first['c'] as int? ?? 0;
    if (!mounted) return;
    final parsedStamp = stamp == null ? null : DateTime.tryParse(stamp);
    setState(() { lastUpdated = stamp == null ? 'এখনো Sync হয়নি' : (parsedStamp == null ? 'সর্বশেষ Sync: অজানা' : bengaliDateTime(parsedStamp)); pubCount = p; sectionCount = s; });
  }
  Future<void> sync() async {
    if (onlineSyncing) return;
    setState(() => onlineSyncing = true);
    final ok = await SyncService.instance.syncAll();
    await load();
    if (!mounted) return;
    setState(() => onlineSyncing = false);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ok ? 'সর্বশেষ তথ্য Sync হয়েছে' : 'Sync হয়নি: ${SyncService.instance.lastError ?? 'ইন্টারনেট পরীক্ষা করুন'}')));
  }
  void open(Widget page) => Navigator.push(context, MaterialPageRoute(builder: (_) => page));

  @override
  Widget build(BuildContext context) {
    final quick = <_QuickItem>[
      _QuickItem('আইন / পরিপত্র / নির্দেশিকা', 'প্রকাশনা ও আইনি রেফারেন্স', Icons.menu_book_rounded, const Color(0xFFE8F1FF), const Color(0xFF2864C5), () => open(const LibraryScreen())),
      _QuickItem('ক্যালকুলেটর', 'কর হিসাব ও অন্যান্য টুল', Icons.calculate_rounded, const Color(0xFFE8F8F2), const Color(0xFF13866B), () => open(const CalculatorsScreen())),
      _QuickItem('কর হার', 'করবর্ষ অনুযায়ী করের স্ল্যাব', Icons.percent_rounded, const Color(0xFFFFF3E5), const Color(0xFFE18A25), () => open(const ReferenceScreen(kind: ReferenceKind.taxRate))),
      _QuickItem('সারচার্জ', 'করবর্ষ অনুযায়ী সারচার্জ', Icons.account_balance_wallet_rounded, const Color(0xFFF2ECFF), const Color(0xFF8055C8), () => open(const ReferenceScreen(kind: ReferenceKind.surcharge))),
      _QuickItem('জিপি রেট', 'প্রাসঙ্গিক রেট ও রেফারেন্স', Icons.show_chart_rounded, const Color(0xFFFFEDEF), const Color(0xFFD44D68), () => open(const ReferenceScreen(kind: ReferenceKind.gpRate))),
      _QuickItem('অডিট তালিকা', 'অডিট সংক্রান্ত তালিকা', Icons.fact_check_rounded, const Color(0xFFE9F6FA), const Color(0xFF2585A0), () => open(const ReferenceScreen(kind: ReferenceKind.audit))),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('Income Tax Law'), actions: [
        IconButton(tooltip: 'Sync', onPressed: onlineSyncing ? null : sync, icon: const Icon(Icons.sync_rounded)),
        const SizedBox(width: 4),
      ]),
      body: RefreshIndicator(
        onRefresh: sync,
        child: ListView(physics: const BouncingScrollPhysics(), padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: [Color(0xFF172554), Color(0xFF155E75), Color(0xFF0F766E)], begin: Alignment.topLeft, end: Alignment.bottomRight),
              borderRadius: BorderRadius.circular(22),
              boxShadow: [BoxShadow(color: const Color(0xFF176C75).withValues(alpha: .16), blurRadius: 20, offset: const Offset(0, 9))],
            ),
            child: Row(children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('সর্বশেষ আপডেট', style: TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w600)),
                const SizedBox(height: 6),
                Text(lastUpdated, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800)),
                const SizedBox(height: 12),
                FilledButton.tonalIcon(
                  style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: const Color(0xFF155B66), visualDensity: VisualDensity.compact),
                  onPressed: onlineSyncing ? null : sync,
                  icon: onlineSyncing ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.sync_rounded, size: 18),
                  label: Text(onlineSyncing ? 'Sync হচ্ছে...' : 'এখন Sync করুন'),
                ),
              ])),
              Container(width: 64, height: 64, decoration: BoxDecoration(
                  gradient: LinearGradient(colors: [Colors.white.withValues(alpha: .28), Colors.white.withValues(alpha: .08)], begin: Alignment.topLeft, end: Alignment.bottomRight),
                  borderRadius: BorderRadius.circular(20), border: Border.all(color: Colors.white.withValues(alpha: .35))),
                child: const Icon(Icons.cloud_sync_rounded, color: Colors.white, size: 34)),
            ]),
          ),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(child: _StatCard(label: 'প্রকাশনা', value: '$pubCount', icon: Icons.library_books_rounded, color: const Color(0xFF2864C5))),
            const SizedBox(width: 10),
            Expanded(child: _StatCard(label: 'ধারা / বিষয়', value: '$sectionCount', icon: Icons.article_rounded, color: const Color(0xFF13866B))),
          ]),
          const SizedBox(height: 18),
          Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => open(const GlobalSearchScreen()),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 15),
                decoration: BoxDecoration(border: Border.all(color: const Color(0xFFE3EAF3)), borderRadius: BorderRadius.circular(16)),
                child: Row(children: [
                  const Icon(Icons.search_rounded, color: Color(0xFF2864C5)),
                  const SizedBox(width: 11),
                  Expanded(child: Text('আইন, ধারা, রেট বা যেকোনো বিষয় খুঁজুন', style: TextStyle(color: Colors.blueGrey.shade500, fontSize: 13))),
                  const Icon(Icons.arrow_forward_ios_rounded, size: 15, color: Color(0xFF8292A8)),
                ]),
              ),
            ),
          ),
          const SizedBox(height: 22),
          Row(children: [
            const Expanded(child: Text('কুইক এক্সেস', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: Color(0xFF172554)))),
            Text('দ্রুত প্রয়োজনীয় সেবা', style: TextStyle(fontSize: 11, color: Colors.blueGrey.shade500)),
          ]),
          const SizedBox(height: 12),
          GridView.builder(
            shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
            itemCount: quick.length, gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, crossAxisSpacing: 11, mainAxisSpacing: 11, childAspectRatio: 1.16),
            itemBuilder: (context, index) => _QuickCard(item: quick[index]),
          ),
          const SizedBox(height: 18),
          Container(padding: const EdgeInsets.all(14), decoration: BoxDecoration(color: const Color(0xFFEFF4FA), borderRadius: BorderRadius.circular(16)),
            child: const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.info_outline_rounded, color: Color(0xFF526B89), size: 19), SizedBox(width: 9),
              Expanded(child: Text('আইন, কর হার ও অন্যান্য রেফারেন্স ব্যবহারের আগে সংশ্লিষ্ট করবর্ষের সর্বশেষ আইন ও প্রজ্ঞাপন যাচাই করুন।', style: TextStyle(color: Color(0xFF526B89), fontSize: 12, height: 1.45))),
            ])),
        ]),
      ),
    );
  }
}

class _QuickItem {
  final String title, subtitle; final IconData icon; final Color bg, color; final VoidCallback onTap;
  const _QuickItem(this.title, this.subtitle, this.icon, this.bg, this.color, this.onTap);
}
class _QuickCard extends StatelessWidget {
  final _QuickItem item;
  const _QuickCard({required this.item});
  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white, borderRadius: BorderRadius.circular(19), clipBehavior: Clip.antiAlias,
    child: InkWell(onTap: item.onTap, child: Container(
      padding: const EdgeInsets.all(14), decoration: BoxDecoration(border: Border.all(color: const Color(0xFFE8EDF5)), borderRadius: BorderRadius.circular(19)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(width: 46, height: 46, decoration: BoxDecoration(gradient: LinearGradient(colors: [item.bg, item.color.withValues(alpha: .16)], begin: Alignment.topLeft, end: Alignment.bottomRight), borderRadius: BorderRadius.circular(15), border: Border.all(color: item.color.withValues(alpha: .22))), child: Icon(item.icon, color: item.color, size: 25)),
        const Spacer(), Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: Color(0xFF172554))),
        const SizedBox(height: 3), Text(item.subtitle, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10.5, height: 1.25, color: Colors.blueGrey.shade500)),
      ]),
    )),
  );
}
class _StatCard extends StatelessWidget {
  final String label, value; final IconData icon; final Color color;
  const _StatCard({required this.label, required this.value, required this.icon, required this.color});
  @override
  Widget build(BuildContext context) => Card(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12), child: Row(children: [
    Container(width: 44, height: 44, decoration: BoxDecoration(gradient: LinearGradient(colors: [color.withValues(alpha: .18), color.withValues(alpha: .06)], begin: Alignment.topLeft, end: Alignment.bottomRight), borderRadius: BorderRadius.circular(14), border: Border.all(color: color.withValues(alpha: .20))), child: Icon(icon, color: color, size: 22)),
    const SizedBox(width: 10), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Color(0xFF172554))), Text(label, style: TextStyle(fontSize: 11, color: Colors.blueGrey.shade500))])),
  ])));
}
