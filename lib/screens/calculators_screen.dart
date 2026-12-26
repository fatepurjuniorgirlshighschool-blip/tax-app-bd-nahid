import 'dart:convert';
import 'package:flutter/material.dart';
import '../db/app_database.dart';
import '../services/formatters.dart';
import '../services/sync_service.dart';

class CalculatorsScreen extends StatefulWidget {
  const CalculatorsScreen({super.key});
  @override
  State<CalculatorsScreen> createState() => _CalculatorsScreenState();
}

class _CalculatorsScreenState extends State<CalculatorsScreen> {
  final income = TextEditingController();
  final rebate = TextEditingController();
  final childCount = TextEditingController(text: '0');
  List<Map<String, dynamic>> years = [];
  Map<String, dynamic>? selected;
  String category = 'general';
  String area = 'other';
  bool guardian = false, newTaxpayer = false, reverseMode = false;
  bool calculated = false;
  String error = '';
  Map<String, String> result = {};

  static const labels = <String, String>{
    'general': 'সাধারণ করদাতা',
    'female_senior': 'মহিলা / ৬৫ বছর বা তদূর্ধ্ব',
    'third_gender': 'তৃতীয় লিঙ্গ',
    'disabled': 'প্রতিবন্ধী ব্যক্তি',
    'war_wounded': 'যুদ্ধাহত মুক্তিযোদ্ধা / জুলাই যোদ্ধা',
  };

  double n(dynamic v) => v is num ? v.toDouble() : double.tryParse(v?.toString() ?? '') ?? 0;

  @override
  void initState() {
    super.initState();
    SyncService.instance.dataRevision.addListener(load);
    load();
  }

  @override
  void dispose() {
    SyncService.instance.dataRevision.removeListener(load);
    income.dispose();
    rebate.dispose();
    childCount.dispose();
    super.dispose();
  }

  Future<void> load() async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query('income_tax_years', orderBy: 'tax_year DESC');
    final items = <Map<String, dynamic>>[];
    for (final row in rows) {
      try {
        items.add(Map<String, dynamic>.from(jsonDecode(row['data_json'].toString()) as Map));
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() {
      years = items;
      if (selected == null || !years.any((e) => e['tax_year'] == selected!['tax_year'])) {
        selected = years.isEmpty ? null : years.first;
      }
      ensureCategory();
    });
  }

  Map<String, String> availableCategories() {
    final y = selected;
    if (y == null) return {};
    final result = <String, String>{};
    if (y['general_exemption'] != null) result['general'] = labels['general']!;
    if (y['female_senior_exemption'] != null) result['female_senior'] = labels['female_senior']!;
    if (y['third_gender_exemption'] != null) result['third_gender'] = labels['third_gender']!;
    if (y['disabled_exemption'] != null) result['disabled'] = labels['disabled']!;
    if (y['war_wounded_exemption'] != null) result['war_wounded'] = labels['war_wounded']!;
    return result;
  }

  void ensureCategory() {
    final options = availableCategories();
    if (!options.containsKey(category) && options.isNotEmpty) category = options.keys.first;
  }

  double exemption() {
    final y = selected!;
    final key = switch (category) {
      'female_senior' => 'female_senior_exemption',
      'third_gender' => 'third_gender_exemption',
      'disabled' => 'disabled_exemption',
      'war_wounded' => 'war_wounded_exemption',
      _ => 'general_exemption',
    };
    var amount = n(y[key]);
    if (guardian) {
      final count = int.tryParse(childCount.text.trim()) ?? 0;
      amount += count.clamp(0, 100).toDouble() * n(y['disabled_child_extra']);
    }
    return amount;
  }

  double slabTax(double totalIncome, double freeLimit) {
    var remaining = (totalIncome - freeLimit).clamp(0, double.infinity).toDouble();
    var tax = 0.0;
    final slabs = selected!['slabs'] as List<dynamic>? ?? [];
    for (final item in slabs) {
      if (remaining <= 0) break;
      final slab = Map<String, dynamic>.from(item as Map);
      final rate = n(slab['rate']);
      if (slab['is_remaining'] == true || slab['amount_limit'] == null) {
        tax += remaining * rate;
        remaining = 0;
      } else {
        final width = n(slab['amount_limit']);
        final taxable = remaining < width ? remaining : width;
        if (width > 0) {
          tax += taxable * rate;
          remaining -= taxable;
        }
      }
    }
    return tax;
  }

  double? incomeFromSlabTax(double targetTax, double freeLimit) {
    if (targetTax <= 0) return null;
    var remainingTax = targetTax;
    var consumedIncome = 0.0;
    final slabs = selected!['slabs'] as List<dynamic>? ?? [];
    for (final item in slabs) {
      final slab = Map<String, dynamic>.from(item as Map);
      final rate = n(slab['rate']);
      if (rate <= 0) continue;
      if (slab['is_remaining'] == true || slab['amount_limit'] == null) {
        return freeLimit + consumedIncome + remainingTax / rate;
      }
      final width = n(slab['amount_limit']);
      if (width <= 0) continue;
      final slabTaxAmount = width * rate;
      if (remainingTax <= slabTaxAmount) {
        return freeLimit + consumedIncome + remainingTax / rate;
      }
      remainingTax -= slabTaxAmount;
      consumedIncome += width;
    }
    return null;
  }

  double minimumTax() {
    final y = selected!;
    if (y['min_tax_mode'] == 'flat') {
      if (newTaxpayer && y['min_tax_new_taxpayer'] != null) return n(y['min_tax_new_taxpayer']);
      return n(y['min_tax_flat']);
    }
    if (area == 'metro') return n(y['min_tax_dhaka_chattogram']);
    if (area == 'city') return n(y['min_tax_other_city']);
    return n(y['min_tax_other_area']);
  }

  String money(double value) {
    final digits = value.round().toString();
    final out = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) out.write(',');
      out.write(digits[i]);
    }
    return '৳ ' + bengaliDigits(out.toString());
  }

  void calculate() {
    final y = selected;
    final amount = double.tryParse(income.text.replaceAll(',', '').trim());
    final rebateAmount = double.tryParse(rebate.text.replaceAll(',', '').trim()) ?? 0;
    if (y == null) return;
    if (amount == null || !amount.isFinite || amount < 0 ||
        (!reverseMode && (!rebateAmount.isFinite || rebateAmount < 0))) {
      setState(() { error = reverseMode ? 'কর সঠিকভাবে লিখুন।' : 'আয় ও কর রেয়াতের অঙ্ক সঠিকভাবে লিখুন।'; calculated = false; });
      return;
    }
    final free = exemption();
    if (reverseMode) {
      if (amount == 0) {
        setState(() {
          error = '';
          calculated = true;
          result = {
            'করবর্ষ': selected!['tax_year'].toString().replaceAll('-', '–'),
            'করমুক্ত সীমা': money(free),
            'সম্ভাব্য আয়': 'কর শূন্য হলে আয় করমুক্ত সীমার মধ্যে হতে পারে; নির্দিষ্ট আয় নির্ণয় সম্ভব নয়।',
          };
        });
        return;
      }
      final estimatedIncome = incomeFromSlabTax(amount, free);
      if (estimatedIncome == null || !estimatedIncome.isFinite) {
        setState(() { error = 'প্রদত্ত করের জন্য স্ল্যাবে আয় নির্ণয় করা যাচ্ছে না। করবর্ষের স্ল্যাব যাচাই করুন।'; calculated = false; });
        return;
      }
      setState(() {
        error = '';
        calculated = true;
        result = {
          'করবর্ষ': selected!['tax_year'].toString().replaceAll('-', '–'),
          'করদাতার শ্রেণি': labels[category] ?? '',
          'করমুক্ত সীমা': money(free),
          'স্ল্যাব কর': money(amount),
          'সম্ভাব্য বার্ষিক আয়': money(estimatedIncome),
        };
      });
      return;
    }
    final beforeRebate = slabTax(amount, free);
    final afterRebate = (beforeRebate - rebateAmount).clamp(0, double.infinity).toDouble();
    final minimum = amount > free ? minimumTax() : 0;
    final payable = afterRebate > minimum ? afterRebate : minimum;
    final applied = minimum > afterRebate;
    setState(() {
      error = '';
      calculated = true;
      result = {
        'করবর্ষ': selected!['tax_year'].toString().replaceAll('-', '–'),
        'করদাতার শ্রেণি': labels[category] ?? '',
        'করমুক্ত সীমা': money(free),
        'স্ল্যাব অনুযায়ী কর': money(beforeRebate),
        'বিনিয়োগ রেয়াত': money(rebateAmount),
        'রেয়াতের পর কর': money(afterRebate),
        'ন্যূনতম কর': amount > free ? money(minimum.toDouble()) : 'প্রযোজ্য নয়',
        'চূড়ান্ত প্রদেয় কর': money(payable.toDouble()),
      };
      if (applied) result['প্রয়োগ'] = 'রেয়াতের পর কর ন্যূনতম করের কম হওয়ায় ন্যূনতম কর প্রযোজ্য হয়েছে।';
    });
  }

  @override
  Widget build(BuildContext context) {
    final y = selected;
    final options = availableCategories();
    final flat = y?['min_tax_mode'] == 'flat';
    final hasNewMinimum = y?['min_tax_new_taxpayer'] != null;
    return Scaffold(
      appBar: AppBar(title: const Text('আয়কর ক্যালকুলেটর')),
      body: years.isEmpty
          ? ListView(padding: const EdgeInsets.all(24), children: [
              const Icon(Icons.cloud_download_outlined, size: 48),
              const SizedBox(height: 12),
              const Text('ক্যালকুলেটরের নিয়ম এখনো Sync হয়নি।', textAlign: TextAlign.center, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              const Text('ইন্টারনেট চালু করে Sync করুন। এরপর অফলাইনেও হিসাব করতে পারবেন।', textAlign: TextAlign.center),
              const SizedBox(height: 18),
              FilledButton.icon(onPressed: () async { await SyncService.instance.syncAll(); await load(); }, icon: const Icon(Icons.sync), label: const Text('এখন Sync করুন')),
            ])
          : ListView(padding: const EdgeInsets.all(16), children: [
              Row(children: [
                Expanded(child: RadioListTile<bool>(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('আয় থেকে কর', style: TextStyle(fontSize: 13)),
                  value: false,
                  groupValue: reverseMode,
                  onChanged: (v) => setState(() { reverseMode = v ?? false; calculated = false; error = ''; }),
                )),
                Expanded(child: RadioListTile<bool>(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('কর থেকে আয়', style: TextStyle(fontSize: 13)),
                  value: true,
                  groupValue: reverseMode,
                  onChanged: (v) => setState(() { reverseMode = v ?? false; calculated = false; error = ''; }),
                )),
              ]),
              const Text('করবর্ষ', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 7),
              DropdownButtonFormField<String>(
                value: y!['tax_year'].toString(),
                isExpanded: true,
                decoration: const InputDecoration(border: OutlineInputBorder(), prefixIcon: Icon(Icons.calendar_month)),
                items: years.map((item) => DropdownMenuItem<String>(value: item['tax_year'].toString(), child: Text(item['tax_year'].toString().replaceAll('-', '–')))).toList(),
                onChanged: (value) => setState(() { selected = years.firstWhere((item) => item['tax_year'] == value); ensureCategory(); calculated = false; }),
              ),
              const SizedBox(height: 16),
              const Text('করদাতার শ্রেণি', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 7),
              DropdownButtonFormField<String>(
                value: options.containsKey(category) ? category : null,
                isExpanded: true,
                decoration: const InputDecoration(border: OutlineInputBorder(), prefixIcon: Icon(Icons.person_outline)),
                items: options.entries.map((e) => DropdownMenuItem<String>(value: e.key, child: Text(e.value))).toList(),
                onChanged: (v) => setState(() { category = v ?? 'general'; calculated = false; }),
              ),
              const SizedBox(height: 10),
              SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('প্রতিবন্ধী সন্তানের অভিভাবক'), value: guardian, onChanged: (v) => setState(() { guardian = v; calculated = false; })),
              if (guardian) ...[
                const Text('প্রতিবন্ধী সন্তান / পোষ্যের সংখ্যা'),
                const SizedBox(height: 6),
                TextField(controller: childCount, keyboardType: TextInputType.number, decoration: const InputDecoration(border: OutlineInputBorder(), hintText: 'যেমন ১'), onChanged: (_) => setState(() => calculated = false)),
              ],
              const SizedBox(height: 14),
              Text(reverseMode ? 'স্ল্যাব অনুযায়ী কর (টাকা)' : 'বার্ষিক মোট আয় (টাকা)', style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 7),
              TextField(controller: income, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(border: const OutlineInputBorder(), prefixText: '৳ ', hintText: reverseMode ? 'কর লিখুন' : 'মোট আয় লিখুন'), onChanged: (_) => setState(() => calculated = false)),
              if (reverseMode)
                const Padding(padding: EdgeInsets.only(top: 5), child: Text('রেয়াত ও ন্যূনতম করের আগের স্ল্যাব কর লিখুন।', style: TextStyle(fontSize: 11, color: Colors.black54))),
              if (!reverseMode) ...[
              const SizedBox(height: 14),
              const Text('বিনিয়োগজনিত কর রেয়াত (টাকা)', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 7),
              TextField(controller: rebate, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(border: OutlineInputBorder(), prefixText: '৳ ', hintText: 'না থাকলে ০ লিখুন'), onChanged: (_) => setState(() => calculated = false)),
              if (flat && !reverseMode) ...[
                const SizedBox(height: 10),
                SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('আমি নতুন করদাতা'), value: newTaxpayer, onChanged: hasNewMinimum ? (v) => setState(() { newTaxpayer = v; calculated = false; }) : null),
              ] else if (!reverseMode) ...[
                const SizedBox(height: 14),
                const Text('ন্যূনতম করের এলাকার ধরন', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 7),
                DropdownButtonFormField<String>(
                  value: area,
                  decoration: const InputDecoration(border: OutlineInputBorder(), prefixIcon: Icon(Icons.location_city)),
                  items: const [
                    DropdownMenuItem(value: 'metro', child: Text('ঢাকা উত্তর/দক্ষিণ ও চট্টগ্রাম সিটি কর্পোরেশন')),
                    DropdownMenuItem(value: 'city', child: Text('অন্যান্য সিটি কর্পোরেশন')),
                    DropdownMenuItem(value: 'other', child: Text('সিটি কর্পোরেশন ব্যতীত অন্যান্য এলাকা')),
                  ],
                  onChanged: (v) => setState(() { area = v ?? 'other'; calculated = false; }),
                ),
              ],
              ],
              const SizedBox(height: 16),
              SizedBox(height: 48, child: FilledButton.icon(onPressed: calculate, icon: const Icon(Icons.calculate), label: Text(reverseMode ? 'আয় নির্ণয় করুন' : 'কর হিসাব করুন'))),
              if (error.isNotEmpty) ...[
                const SizedBox(height: 14),
                Container(padding: const EdgeInsets.all(14), decoration: BoxDecoration(color: Colors.orange.shade50, borderRadius: BorderRadius.circular(12)), child: Text(error, style: TextStyle(color: Colors.orange.shade900))),
              ],
              if (calculated) ...[
                const SizedBox(height: 18),
                Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('হিসাবের ফলাফল', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  ...result.entries.map((e) => Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(flex: 5, child: Text(e.key, style: const TextStyle(color: Colors.black54))),
                    const SizedBox(width: 8),
                    Expanded(flex: 5, child: Text(e.value, textAlign: TextAlign.end, style: TextStyle(fontWeight: e.key == 'চূড়ান্ত প্রদেয় কর' ? FontWeight.w800 : FontWeight.w600, color: e.key == 'চূড়ান্ত প্রদেয় কর' ? Theme.of(context).colorScheme.primary : null))),
                  ]))),
                ]))),
              ],
              const SizedBox(height: 10),
              const Text('হিসাবটি স্ল্যাব অনুযায়ী; উৎসে কর ও সারচার্জ অন্তর্ভুক্ত নয়।', style: TextStyle(fontSize: 11, color: Colors.black54)),
            ]),
    );
  }
}
