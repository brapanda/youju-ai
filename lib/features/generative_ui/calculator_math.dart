// Decimal ratios keep fixture ties exact, without rounding intermediate values.
(BigInt, BigInt) _calculatorRatio(num value) {
  final parts = value.toString().toLowerCase().split('e');
  final mantissa = parts.first.split('.');
  final digits = mantissa.join();
  final scale =
      (mantissa.length == 2 ? mantissa[1].length : 0) -
      (parts.length == 2 ? int.parse(parts[1]) : 0);
  final numerator = BigInt.parse(digits);
  return scale >= 0
      ? (numerator, BigInt.from(10).pow(scale))
      : (numerator * BigInt.from(10).pow(-scale), BigInt.one);
}

String? calculatorResult(String type, Map<String, dynamic> props) {
  final mortgage = type == 'mortgage_calculator';
  final names = mortgage
      ? ['principal', 'annualRate', 'years']
      : ['price', 'monthlyRent'];
  if (names.any((name) => props[name] is! num)) return null;
  final values = <String, num>{
    for (final name in names) name: props[name] as num,
  };
  if (values.values.any((v) => !v.isFinite || v < 0 || v > 1e9)) {
    return null;
  }
  BigInt numerator, denominator;
  if (mortgage) {
    final years = values['years']!;
    if (years < 1 ||
        years > 50 ||
        years != years.round() ||
        values['annualRate']! > 100) {
      return null;
    }
    final (p, pd) = _calculatorRatio(values['principal']!);
    final (a, ad) = _calculatorRatio(values['annualRate']!);
    final n = years.toInt() * 12;
    if (a == BigInt.zero) {
      numerator = p;
      denominator = pd * BigInt.from(n);
    } else {
      final b = ad * BigInt.from(1200);
      final power = (b + a).pow(n);
      numerator = p * a * power;
      denominator = pd * b * (power - b.pow(n));
    }
  } else {
    if (values['price']! <= 0 || values['monthlyRent']! > 10000000) {
      return null;
    }
    final (rent, rd) = _calculatorRatio(values['monthlyRent']!);
    final (price, pd) = _calculatorRatio(values['price']!);
    numerator = rent * pd * BigInt.from(1200);
    denominator = rd * price;
  }
  // All accepted values are nonnegative: exact HALF_UP at the final cent.
  final scaled = numerator * BigInt.from(100);
  var cents = scaled ~/ denominator;
  if ((scaled % denominator) * BigInt.two >= denominator) cents += BigInt.one;
  final digits = cents.toString().padLeft(3, '0');
  var whole = digits.substring(0, digits.length - 2);
  final fraction = digits.substring(digits.length - 2);
  if (mortgage) {
    whole = whole.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
  }
  return mortgage ? 'CAD \$$whole.$fraction' : '$whole.$fraction%';
}
