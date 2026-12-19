import 'package:flutter/material.dart';
import '../db/app_database.dart';
import '../models/app_models.dart';
import 'reader_screen.dart';

class GlobalSearchScreen extends StatefulWidget {
  const GlobalSearchScreen({super.key});
  @override
  State<GlobalSearchScreen> createState() => _GlobalSearchScreenState();
}

class _GlobalSearchScreenState extends State<GlobalSearchScreen> {
  final controller = TextEditingController();
  List<Map<String, dynamic>> results = [];
  bool loading = false;
  String searched = '';

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  Future<void> search(String value) async {
    searched = value.trim();
    if (searched.isEmpty) {
      setState(() { results = []; loading = false; });
      return;
    }
    setState(() => loading = true);
    final found = await AppDatabase.instance.searchAll(searched);
    if (!mounted) return;
    setState(() { results = found; loading = false; });
  }

  String clean(String value) => value
      .replaceAll(RegExp(r'<[^>]*>'), ' ')
      .replaceAll(RegExp(r'&nbsp;|&#160;'), ' ')
      .replaceAll(RegExp(r'&amp;'), '&')
      .replaceAll(RegExp(r'\\s+'), ' ')
      .trim();

  void openResult(Map<String, dynamic> item) {
    if (item['result_type'] == 'section') {
      final section = LawSection.fromMap(item);
      Navigator.push(context,
        MaterialPageRoute(builder: (_) => ReaderScreen(section: section)));
    } else {
      final payload = clean('${item['payload_json'] ?? ''}');
      showDialog<void>(context: context, builder: (context) => AlertDialog(
        title: Text('${item['title'] ?? 'রেফারেন্স'}'),
        content: SingleChildScrollView(child: SelectableText(payload)),
        actions: [TextButton(onPressed: () => Navigator.pop(context),
          child: const Text('বন্ধ করুন'))],
      ));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('সবকিছু খুঁজুন')),
    body: Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
        child: TextField(
          controller: controller,
          autofocus: true,
          textInputAction: TextInputAction.search,
          onSubmitted: search,
          onChanged: (v) { if (v.trim().isEmpty) search(''); },
          decoration: InputDecoration(
            hintText: 'ধারা, আইন, শব্দ বা রেট লিখুন',
            prefixIcon: const Icon(Icons.search_rounded),
            suffixIcon: IconButton(
              tooltip: 'খুঁজুন',
              onPressed: () => search(controller.text),
              icon: const Icon(Icons.arrow_forward_rounded),
            ),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
          ),
        ),
      ),
      Expanded(child: loading
        ? const Center(child: CircularProgressIndicator())
        : searched.isEmpty
          ? const Center(child: Text('পুরো ডাটাবেজে খুঁজতে কোনো শব্দ লিখুন'))
          : results.isEmpty
            ? const Center(child: Text('কোনো ফলাফল পাওয়া যায়নি'))
            : ListView.separated(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
                itemCount: results.length,
                separatorBuilder: (_, __) => const SizedBox(height: 5),
                itemBuilder: (context, index) {
                  final item = results[index];
                  final isSection = item['result_type'] == 'section';
                  final title = isSection
                    ? '${item['section_no'] ?? ''} — ${item['title'] ?? ''}'
                    : '${item['title'] ?? item['rule_key'] ?? ''}';
                  final subtitle = isSection
                    ? '${item['publication_title'] ?? ''} • ${item['publication_year'] ?? ''}\\n${clean('${item['content_html'] ?? ''}')}'
                    : 'ক্যালকুলেটর / রেফারেন্স • ${item['rule_key'] ?? ''}';
                  return Card(
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: isSection ? const Color(0xFFE8F1FF) : const Color(0xFFE8F8F2),
                        child: Icon(isSection ? Icons.menu_book_rounded : Icons.calculate_rounded,
                          color: isSection ? const Color(0xFF2864C5) : const Color(0xFF13866B)),
                      ),
                      title: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text(subtitle, maxLines: 3, overflow: TextOverflow.ellipsis),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => openResult(item),
                    ),
                  );
                },
              )),
    ]),
  );
}
