String bengaliDigits(String input) {
  const en = '0123456789';
  const bn = '০১২৩৪৫৬৭৮৯';
  for (var i = 0; i < 10; i++) {
    input = input.replaceAll(en[i], bn[i]);
  }
  return input;
}

String bengaliDateTime(DateTime date) {
  final local = date.toLocal();
  final text = '${local.day.toString().padLeft(2, '0')}-'
      '${local.month.toString().padLeft(2, '0')}-${local.year} '
      '${local.hour.toString().padLeft(2, '0')}:'
      '${local.minute.toString().padLeft(2, '0')}';
  return bengaliDigits(text);
}
