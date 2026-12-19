import 'dart:convert';
import 'package:flutter/material.dart';
import '../db/app_database.dart';
import '../models/app_models.dart';
import '../services/sync_service.dart';

class CalculatorsScreen extends StatefulWidget {
  const CalculatorsScreen({super.key});
  @override
  State<CalculatorsScreen> createState() => _CalculatorsScreenState();
}
class _CalculatorsScreenState extends State<CalculatorsScreen> {
  List<CalculatorRule> rules = [];
  @override
  void initState() { super.initState(); SyncService.instance.dataRevision.addListener(load); load(); }
  @override
  void dispose() { SyncService.instance.dataRevision.removeListener(load); super.dispose(); }
  Future<void> load() async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query('calculator_rules', where: 'is_active=1');
    if (mounted) setState(() => rules = rows.map(CalculatorRule.fromMap).toList());
  }
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('কর ক্যালকুলেটর')),
    body: ListView(padding: const EdgeInsets.all(16), children: [
      const Card(child: Padding(padding: EdgeInsets.all(14), child: Text('সার্ভারে প্রকাশিত নিয়ম অনুযায়ী হিসাব করুন। ফলাফল যাচাইসাপেক্ষ।'))),
      const SizedBox(height: 12),
      if (rules.isEmpty)
        const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('কোনো Calculator Rule পাওয়া যায়নি'))),
      ...rules.map((r) => Padding(
        padding: const EdgeInsets.only(bottom: 9),
        child: Card(child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 7),
          leading: Container(width: 42, height: 42,
            decoration: BoxDecoration(color: const Color(0xFFE8F8F2), borderRadius: BorderRadius.circular(13)),
            child: const Icon(Icons.calculate_rounded, color: Color(0xFF13866B))),
          title: Text(r.title, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(r.key),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => DynamicTaxCalculator(rule: r))),
        )),
      )),
    ]),
  );
}

class DynamicTaxCalculator extends StatefulWidget {
  final CalculatorRule rule;
  const DynamicTaxCalculator({super.key, required this.rule});
  @override
  State<DynamicTaxCalculator> createState() => _DynamicTaxCalculatorState();
}
class _DynamicTaxCalculatorState extends State<DynamicTaxCalculator> {
  final income = TextEditingController();
  String category = 'general';
  double tax = 0;
  String note = '';
  Map<String,dynamic> payload = {};
  @override
  void initState() { super.initState(); try { payload = jsonDecode(widget.rule.payloadJson); note = '${payload['note'] ?? ''}'; } catch (_) {} }
  void calculate() {
    final amount = double.tryParse(income.text.replaceAll(',', '')) ?? 0;
    final cats = payload['categories'] as Map<String,dynamic>? ?? {};
    final selected = cats[category] as Map<String,dynamic>? ??
        (cats.isEmpty ? null : cats.values.first as Map<String,dynamic>);
    if (selected == null) { setState(() => tax = 0); return; }
    final exemption = (selected['exemption'] as num?)?.toDouble() ?? 0;
    final slabs = payload['slabs'] as List<dynamic>? ?? [];
    var remaining = (amount - exemption).clamp(0, double.infinity).toDouble();
    var calculated = 0.0;
    for (final raw in slabs) {
      final slab = raw as Map<String,dynamic>;
      final next = slab['next'] == null ? remaining : (slab['next'] as num).toDouble();
      final taxable = remaining < next ? remaining : next;
      calculated += taxable * ((slab['rate'] as num).toDouble());
      remaining -= taxable;
      if (remaining <= 0) break;
    }
    final minTax = (selected['min_tax_other'] as num?)?.toDouble() ?? 0;
    setState(() => tax = calculated < minTax && amount > exemption ? minTax : calculated);
  }
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.rule.title)),
    body: ListView(padding: const EdgeInsets.all(16), children: [
      TextField(controller: income, keyboardType: TextInputType.number,
        decoration: const InputDecoration(labelText: 'বার্ষিক মোট আয় (টাকা)', border: OutlineInputBorder())),
      const SizedBox(height: 12),
      DropdownButtonFormField<String>(value: category, decoration: const InputDecoration(labelText: 'করদাতার শ্রেণি'),
        items: (payload['categories'] as Map<String,dynamic>? ?? {'general': {'label':'সাধারণ'}}).entries.map((e) =>
          DropdownMenuItem(value: e.key, child: Text('${e.value['label'] ?? e.key}'))).toList(),
        onChanged: (v) => setState(() => category = v ?? 'general')),
      const SizedBox(height: 12),
      FilledButton(onPressed: calculate, child: const Text('হিসাব করুন')),
      const SizedBox(height: 18),
      Card(child: Padding(padding: const EdgeInsets.all(18), child: Column(children: [
        const Text('আনুমানিক কর', style: TextStyle(fontSize: 16)),
        Text('৳ ${tax.toStringAsFixed(2)}', style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold))
      ]))),
      Text(note, style: const TextStyle(color: Colors.black54)),
      const SizedBox(height: 12),
      const Text('আইনগত সতর্কতা: এটি কেবল প্রদত্ত JSON configuration অনুসারে একটি আনুমানিক হিসাব। প্রযোজ্য করবর্ষ, করদাতার ধরন, ন্যূনতম কর, সারচার্জ, বিনিয়োগ রেয়াত, উৎসে কর ও অন্যান্য বিধান যাচাই ছাড়া এই ফলাফলকে চূড়ান্ত কর দায় হিসেবে ব্যবহার করবেন না.')
    ]),
  );
}
