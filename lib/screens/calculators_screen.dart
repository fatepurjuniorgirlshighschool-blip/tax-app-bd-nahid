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
  void initState() {
    super.initState();
    SyncService.instance.dataRevision.addListener(load);
    load();
  }

  @override
  void dispose() {
    SyncService.instance.dataRevision.removeListener(load);
    super.dispose();
  }

  Future<void> load() async {
    final db = await AppDatabase.instance.database;
    final rows = await db.query('calculator_rules',
        where: 'is_active=1', orderBy: 'title COLLATE NOCASE');
    if (mounted) setState(() => rules = rows.map(CalculatorRule.fromMap).toList());
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('কর ক্যালকুলেটর')),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Card(
              child: Padding(
                padding: EdgeInsets.all(14),
                child: Text(
                  'করবর্ষ ও করদাতার শ্রেণি নির্বাচন করে আয় থেকে কর অথবা কর থেকে প্রয়োজনীয় আয় হিসাব করুন।',
                ),
              ),
            ),
            const SizedBox(height: 12),
            if (rules.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: Text('কোনো Calculator Rule পাওয়া যায়নি')),
              ),
            ...rules.map((rule) => Padding(
                  padding: const EdgeInsets.only(bottom: 9),
                  child: Card(
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 15, vertical: 7),
                      leading: Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: const Color(0xFFE8F8F2),
                          borderRadius: BorderRadius.circular(13),
                        ),
                        child: const Icon(Icons.calculate_rounded,
                            color: Color(0xFF13866B)),
                      ),
                      title: Text(rule.title,
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text(rule.key),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => DynamicTaxCalculator(rule: rule),
                        ),
                      ),
                    ),
                  ),
                )),
          ],
        ),
      );
}

class DynamicTaxCalculator extends StatefulWidget {
  final CalculatorRule rule;
  const DynamicTaxCalculator({super.key, required this.rule});

  @override
  State<DynamicTaxCalculator> createState() => _DynamicTaxCalculatorState();
}

class _DynamicTaxCalculatorState extends State<DynamicTaxCalculator> {
  final amountController = TextEditingController();
  Map<String, dynamic> payload = {};
  Map<String, dynamic> yearData = {};
  String selectedYear = '';
  String category = '';
  String calculationType = 'income_to_tax';
  String location = 'other';
  bool hasCalculated = false;
  String resultTitle = '';
  String resultValue = '';
  String resultDetails = '';
  String error = '';

  Map<String, dynamic> _asMap(dynamic value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) return Map<String, dynamic>.from(value);
    return {};
  }

  double _number(dynamic value, [double fallback = 0]) {
    if (value is num) return value.toDouble();
    return double.tryParse('${value ?? ''}') ?? fallback;
  }

  Map<String, dynamic> get _years => _asMap(payload['years']);

  List<String> get _yearKeys {
    if (_years.isNotEmpty) {
      return _years.keys.toList()
        ..sort((a, b) => b.compareTo(a));
    }
    final configuredYear = '${payload['assessment_year'] ?? ''}'.trim();
    return [configuredYear.isEmpty ? 'default' : configuredYear];
  }

  Map<String, dynamic> get _categories {
    final categories = _asMap(yearData['categories']);
    if (categories.isNotEmpty) return categories;
    final freeLimits = _asMap(yearData['free_limits']);
    if (freeLimits.isNotEmpty) {
      const categoryLabels = {
        'male': 'পুরুষ',
        'female': 'মহিলা',
        'shemale': 'তৃতীয় লিঙ্গ',
        'special': 'বিশেষ শ্রেণি',
      };
      return {
        for (final entry in freeLimits.entries)
          entry.key: {
            'label': categoryLabels[entry.key] ?? entry.key,
            'exemption': entry.value,
          }
      };
    }
    return {};
  }

  double get _exemption {
    final selected = _asMap(_categories[category]);
    if (selected.containsKey('exemption')) {
      return _number(selected['exemption']);
    }
    return _number(_asMap(yearData['free_limits'])[category]);
  }

  double get _minimumTax {
    final selected = _asMap(_categories[category]);
    final key = location == 'metro'
        ? 'min_tax_metro'
        : location == 'city'
            ? 'min_tax_other_city'
            : 'min_tax_other';
    return _number(selected[key], _number(yearData[key]));
  }

  List<dynamic> get _slabs =>
      yearData['slabs'] is List ? yearData['slabs'] as List<dynamic> : [];

  double get _topRate {
    final configured = _number(yearData['top_rate']);
    if (configured > 0) return configured;
    for (final raw in _slabs.reversed) {
      final slab = _asMap(raw);
      if (slab['next'] == null && slab['limit'] == null) {
        return _number(slab['rate']);
      }
    }
    return 0;
  }

  @override
  void initState() {
    super.initState();
    try {
      payload = _asMap(jsonDecode(widget.rule.payloadJson));
      final years = _yearKeys;
      selectedYear = years.isNotEmpty ? years.first : 'default';
      _selectYear(selectedYear, rebuild: false);
    } catch (_) {
      error = 'ক্যালকুলেটরের কনফিগারেশন পড়া যায়নি।';
    }
  }

  void _selectYear(String year, {bool rebuild = true}) {
    selectedYear = year;
    yearData = _years.isNotEmpty ? _asMap(_years[year]) : payload;
    if (_categories.isNotEmpty && !_categories.containsKey(category)) {
      category = _categories.keys.first;
    }
    hasCalculated = false;
    if (rebuild && mounted) setState(() {});
  }

  @override
  void dispose() {
    amountController.dispose();
    super.dispose();
  }

  double _progressiveTax(double income) {
    var remaining = (income - _exemption).clamp(0, double.infinity).toDouble();
    var tax = 0.0;
    for (final raw in _slabs) {
      if (remaining <= 0) break;
      final slab = _asMap(raw);
      final widthValue = slab.containsKey('next') ? slab['next'] : slab['limit'];
      final rate = _number(slab['rate']);
      if (widthValue == null) {
        tax += remaining * rate;
        remaining = 0;
        break;
      }
      final width = _number(widthValue);
      if (width <= 0 || rate < 0) continue;
      final taxable = remaining < width ? remaining : width;
      tax += taxable * rate;
      remaining -= taxable;
    }
    if (remaining > 0 && _topRate > 0) tax += remaining * _topRate;
    return tax;
  }

  double _payableTax(double income) {
    final progressive = _progressiveTax(income);
    if (income > _exemption && _minimumTax > 0) {
      return progressive < _minimumTax ? _minimumTax : progressive;
    }
    return progressive;
  }

  String _money(double value) {
    final fixed = value.toStringAsFixed(2);
    final parts = fixed.split('.');
    final digits = parts[0];
    final buffer = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(',');
      buffer.write(digits[i]);
    }
    return '${buffer.toString()}.${parts[1]}';
  }

  void _calculate() {
    final amount = double.tryParse(
          amountController.text.replaceAll(',', '').trim(),
        ) ??
        -1;
    if (amount < 0 || !amount.isFinite) {
      setState(() {
        error = 'সঠিক টাকার পরিমাণ লিখুন।';
        hasCalculated = false;
      });
      return;
    }
    if (_categories.isEmpty || _slabs.isEmpty) {
      setState(() {
        error = 'এই করবর্ষের শ্রেণি বা কর স্ল্যাবের তথ্য পাওয়া যায়নি।';
        hasCalculated = false;
      });
      return;
    }
    if (_topRate <= 0 &&
        _slabs.every((raw) =>
            _asMap(raw)['next'] != null || _asMap(raw)['limit'] != null)) {
      setState(() {
        error = 'সর্বোচ্চ করহার (top_rate) কনফিগার করা নেই।';
        hasCalculated = false;
      });
      return;
    }

    final exemption = _exemption;
    if (calculationType == 'income_to_tax') {
      final progressive = _progressiveTax(amount);
      final payable = _payableTax(amount);
      final minimumApplied = amount > exemption &&
          _minimumTax > 0 &&
          progressive < _minimumTax;
      setState(() {
        error = '';
        hasCalculated = true;
        resultTitle = 'প্রদেয় আনুমানিক কর';
        resultValue = '৳ ${_money(payable)}';
        resultDetails =
            'করবর্ষ: ${_yearLabel(selectedYear)}\nমোট আয়: ৳ ${_money(amount)}\nকরমুক্ত সীমা: ৳ ${_money(exemption)}\n'
            '${minimumApplied ? 'ন্যূনতম কর প্রযোজ্য: ৳ ${_money(_minimumTax)}' : 'স্ল্যাব অনুযায়ী কর: ৳ ${_money(progressive)}'}';
      });
    } else {
      final targetTax = amount;
      if (targetTax <= 0) {
        setState(() {
          error = 'ট্যাক্সের পরিমাণ শূন্যের বেশি হতে হবে।';
          hasCalculated = false;
        });
        return;
      }
      if (_minimumTax > 0 && targetTax < _minimumTax) {
        setState(() {
          error = 'নির্বাচিত শ্রেণি ও এলাকার ন্যূনতম কর ৳ ${_money(_minimumTax)}। এর চেয়ে কম করের লক্ষ্য ধরে আয় নির্ণয় করা যাবে না।';
          hasCalculated = false;
        });
        return;
      }
      if (_minimumTax > 0 && targetTax == _minimumTax) {
        setState(() {
          error = '';
          hasCalculated = true;
          resultTitle = 'ন্যূনতম কর প্রযোজ্য হওয়ার আয়সীমা';
          resultValue = '৳ ${_money(exemption + 1)}';
          resultDetails =
              'করবর্ষ: ${_yearLabel(selectedYear)}\\nলক্ষ্যমাত্রা কর: ৳ ${_money(targetTax)}\\nকরমুক্ত সীমা: ৳ ${_money(exemption)}\\nন্যূনতম করের কারণে এই কর একাধিক আয়স্তরে প্রযোজ্য হতে পারে।';
        });
        return;
      }
      var low = exemption;
      var high = exemption + 1000000;
      var guard = 0;
      while (_payableTax(high) < targetTax && guard < 100) {
        high = high * 2 + 1;
        guard++;
      }
      if (_payableTax(high) < targetTax) {
        setState(() {
          error = 'এই ট্যাক্সের জন্য আয় নির্ণয় করা সম্ভব হয়নি। করহার যাচাই করুন।';
          hasCalculated = false;
        });
        return;
      }
      for (var i = 0; i < 120; i++) {
        final mid = (low + high) / 2;
        if (_payableTax(mid) >= targetTax) {
          high = mid;
        } else {
          low = mid;
        }
      }
      final income = high;
      final actualTax = _payableTax(income);
      setState(() {
        error = '';
        hasCalculated = true;
        resultTitle = 'প্রয়োজনীয় আনুমানিক মোট আয়';
        resultValue = '৳ ${_money(income)}';
        resultDetails =
            'করবর্ষ: ${_yearLabel(selectedYear)}\nলক্ষ্যমাত্রা কর: ৳ ${_money(targetTax)}\nএই আয়ে হিসাবকৃত কর: ৳ ${_money(actualTax)}\nকরমুক্ত সীমা: ৳ ${_money(exemption)}';
      });
    }
  }

  String _yearLabel(String key) {
    if (key == 'default') return 'সার্ভার কনফিগারেশন';
    return key.replaceAll('-', '–');
  }

  @override
  Widget build(BuildContext context) {
    final years = _yearKeys;
    final categories = _categories;
    final hasMinimumTax = categories.values.any((value) {
      final m = _asMap(value);
      return m.containsKey('min_tax_metro') ||
          m.containsKey('min_tax_other_city') ||
          m.containsKey('min_tax_other');
    });

    return Scaffold(
      appBar: AppBar(title: Text(widget.rule.title)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _sectionLabel('১. করবর্ষ নির্বাচন করুন'),
          DropdownButtonFormField<String>(
            value: years.contains(selectedYear)
                ? selectedYear
                : (years.isEmpty ? null : years.first),
            isExpanded: true,
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              prefixIcon: Icon(Icons.calendar_month_rounded),
            ),
            items: years
                .map((year) => DropdownMenuItem(
                      value: year,
                      child: Text(_yearLabel(year)),
                    ))
                .toList(),
            onChanged: (value) {
              if (value != null) _selectYear(value);
            },
          ),
          const SizedBox(height: 18),
          _sectionLabel('২. করদাতার শ্রেণি নির্বাচন করুন'),
          DropdownButtonFormField<String>(
            value: categories.containsKey(category)
                ? category
                : (categories.isEmpty ? null : categories.keys.first),
            isExpanded: true,
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              prefixIcon: Icon(Icons.person_outline_rounded),
            ),
            items: categories.entries
                .map((entry) => DropdownMenuItem(
                      value: entry.key,
                      child: Text(
                        '${_asMap(entry.value)['label'] ?? entry.key}',
                      ),
                    ))
                .toList(),
            onChanged: (value) => setState(() {
              category = value ?? category;
              hasCalculated = false;
            }),
          ),
          if (hasMinimumTax) ...[
            const SizedBox(height: 18),
            _sectionLabel('ন্যূনতম করের অবস্থান'),
            DropdownButtonFormField<String>(
              value: location,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.location_city_rounded),
              ),
              items: const [
                DropdownMenuItem(value: 'metro', child: Text('ঢাকা/চট্টগ্রাম সিটি কর্পোরেশন')),
                DropdownMenuItem(value: 'city', child: Text('অন্যান্য সিটি কর্পোরেশন')),
                DropdownMenuItem(value: 'other', child: Text('অন্যান্য এলাকা')),
              ],
              onChanged: (value) => setState(() {
                location = value ?? 'other';
                hasCalculated = false;
              }),
            ),
          ],
          const SizedBox(height: 18),
          _sectionLabel('৩. হিসাবের ধরন'),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(
                value: 'income_to_tax',
                label: Text('আয় → কর'),
                icon: Icon(Icons.trending_up_rounded),
              ),
              ButtonSegment(
                value: 'tax_to_income',
                label: Text('কর → আয়'),
                icon: Icon(Icons.calculate_outlined),
              ),
            ],
            selected: {calculationType},
            onSelectionChanged: (value) => setState(() {
              calculationType = value.first;
              hasCalculated = false;
            }),
          ),
          const SizedBox(height: 18),
          _sectionLabel(
            calculationType == 'income_to_tax'
                ? '৪. বার্ষিক মোট আয় (টাকা)'
                : '৪. কাঙ্ক্ষিত করের পরিমাণ (টাকা)',
          ),
          TextField(
            controller: amountController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              border: const OutlineInputBorder(),
              prefixText: '৳ ',
              hintText: 'টাকার পরিমাণ লিখুন',
            ),
            onChanged: (_) {
              if (hasCalculated) setState(() => hasCalculated = false);
            },
          ),
          const SizedBox(height: 18),
          SizedBox(
            height: 52,
            child: FilledButton.icon(
              onPressed: _calculate,
              icon: const Icon(Icons.calculate_rounded),
              label: const Text('হিসাব করুন'),
            ),
          ),
          if (error.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text(error, style: const TextStyle(color: Colors.red)),
          ],
          if (hasCalculated) ...[
            const SizedBox(height: 20),
            Card(
              color: Theme.of(context).colorScheme.primaryContainer,
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  children: [
                    Text(resultTitle,
                        style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 8),
                    Text(
                      resultValue,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                    const Divider(height: 24),
                    SizedBox(
                      width: double.infinity,
                      child: Text(
                        resultDetails,
                        textAlign: TextAlign.start,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          if ('${payload['note'] ?? ''}'.trim().isNotEmpty ||
              '${yearData['note'] ?? ''}'.trim().isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              '${yearData['note'] ?? payload['note']}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          const SizedBox(height: 16),
          const Text(
            'আইনগত সতর্কতা: এটি সার্ভারে সংরক্ষিত করহার ও নিয়মের ভিত্তিতে একটি আনুমানিক হিসাব। ন্যূনতম কর, বিনিয়োগ রেয়াত, উৎসে কর, সারচার্জ এবং অন্যান্য বিধান প্রযোজ্য ক্ষেত্রে আলাদাভাবে যাচাই করতে হবে।',
            style: TextStyle(color: Colors.black54, fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _sectionLabel(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(text,
            style: const TextStyle(fontWeight: FontWeight.w700)),
      );
}
