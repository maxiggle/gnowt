/// Number of ugnot in one GNOT.
const ugnotPerGnot = 1000000;

const _gnotDecimalPlaces = 6;
final _gnotAmountPattern = RegExp(r'^(\d+)(?:\.(\d{1,6}))?$');

/// Parses a GNOT amount typed by a user, such as `1.5`, into ugnot,
/// without going through floating point.
///
/// Surrounding whitespace is ignored. Returns null unless [gnotAmountText]
/// is a non-negative decimal with at most six decimal places, so callers
/// decide what to tell the user. Zero parses to 0.
///
/// ```dart
/// parseGnotAmountToUgnot('1.5'); // 1500000
/// parseGnotAmountToUgnot('0.0000001'); // null: below 1 ugnot
/// ```
int? parseGnotAmountToUgnot(String gnotAmountText) {
  final match = _gnotAmountPattern.firstMatch(gnotAmountText.trim());
  if (match == null) return null;
  final wholeGnot = int.parse(match.group(1)!);
  final fractionDigits = (match.group(2) ?? '').padRight(
    _gnotDecimalPlaces,
    '0',
  );
  return wholeGnot * ugnotPerGnot + int.parse(fractionDigits);
}

/// Formats [amountInUgnot] as GNOT, without trailing zeros.
///
/// ```dart
/// formatUgnotAsGnot(1500000); // '1.5'
/// formatUgnotAsGnot(1); // '0.000001'
/// ```
///
/// Throws [RangeError] if [amountInUgnot] is negative.
String formatUgnotAsGnot(int amountInUgnot) {
  RangeError.checkNotNegative(amountInUgnot, 'amountInUgnot');
  final wholeGnot = amountInUgnot ~/ ugnotPerGnot;
  final fractionDigits = (amountInUgnot % ugnotPerGnot)
      .toString()
      .padLeft(_gnotDecimalPlaces, '0')
      .replaceFirst(RegExp(r'0+$'), '');
  return fractionDigits.isEmpty ? '$wholeGnot' : '$wholeGnot.$fractionDigits';
}
