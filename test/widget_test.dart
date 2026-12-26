// Smoke/unit tests for Income Tax Law BD.
//
// The full app touches platform plugins (SQLite, SharedPreferences) from
// initState, so instead of pumping the whole app we verify that the app
// widget can be constructed and that the pure-Dart helpers behave.

import 'package:flutter_test/flutter_test.dart';
import 'package:income_tax_law/main.dart';
import 'package:income_tax_law/services/formatters.dart';

void main() {
  test('app widget can be constructed', () {
    const app = IncomeTaxLawApp();
    expect(app, isNotNull);
  });

  test('bengaliDigits converts ASCII digits to Bengali', () {
    expect(bengaliDigits('0123456789'), '০১২৩৪৫৬৭৮৯');
    expect(bengaliDigits('Tk 500'), 'Tk ৫০০');
  });

  test('bengaliDateTime formats date and time in Bengali digits', () {
    expect(bengaliDateTime(DateTime(2026, 12, 26, 18, 40)), '২৬-১২-২০২৬ ১৮:৪০');
  });
}
