const _ugnotPerGnot = 1000000;
const _gnotDecimalPlaces = 6;
final _gnotAmountPattern = RegExp(r'^(\d+)(?:\.(\d{1,6}))?$');

/// Parses a GNOT amount such as `1.5` into ugnot, without going through
/// floating point. Returns null unless [gnotAmountText] is a positive
/// amount with at most six decimal places.
int? parseGnotAmountToUgnot(String gnotAmountText) {
  final match = _gnotAmountPattern.firstMatch(gnotAmountText.trim());
  if (match == null) return null;
  final wholeGnot = int.parse(match.group(1)!);
  final fractionDigits = (match.group(2) ?? '').padRight(
    _gnotDecimalPlaces,
    '0',
  );
  final amountInUgnot = wholeGnot * _ugnotPerGnot + int.parse(fractionDigits);
  return amountInUgnot > 0 ? amountInUgnot : null;
}

/// Formats ugnot as GNOT with trailing zeros dropped: `1500000` → `1.5`.
String formatUgnotAsGnot(int amountInUgnot) {
  final wholeGnot = amountInUgnot ~/ _ugnotPerGnot;
  final fractionDigits = (amountInUgnot % _ugnotPerGnot)
      .toString()
      .padLeft(_gnotDecimalPlaces, '0')
      .replaceFirst(RegExp(r'0+$'), '');
  return fractionDigits.isEmpty ? '$wholeGnot' : '$wholeGnot.$fractionDigits';
}
