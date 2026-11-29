import 'dart:typed_data';

// Bech32 as specified in BIP-173, the encoding of gno.land addresses.
const _bech32Alphabet = 'qpzry9x8gf2tvdw0s3jn54khce6mua7l';
const _checksumGenerators = [
  0x3b6a57b2,
  0x26508e6d,
  0x1ea119fa,
  0x3d4233dd,
  0x2a1462b3,
];
const _checksumLengthInWords = 6;

/// Encodes [payload] as bech32 with the given [humanReadablePart].
///
/// ```dart
/// encodeBech32('g', addressBytes); // g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5
/// ```
String encodeBech32(String humanReadablePart, Uint8List payload) {
  final payloadWords = _convertBytesToFiveBitWords(payload);
  final checksumWords = _computeChecksumWords(humanReadablePart, payloadWords);
  final encodedWords = [
    ...payloadWords,
    ...checksumWords,
  ].map((word) => _bech32Alphabet[word]).join();
  return '${humanReadablePart}1$encodedWords';
}

List<int> _convertBytesToFiveBitWords(Uint8List bytes) {
  final words = <int>[];
  var accumulator = 0;
  var pendingBitCount = 0;
  for (final byte in bytes) {
    accumulator = ((accumulator << 8) | byte) & 0xfff;
    pendingBitCount += 8;
    while (pendingBitCount >= 5) {
      pendingBitCount -= 5;
      words.add((accumulator >> pendingBitCount) & 31);
    }
  }
  if (pendingBitCount > 0) {
    words.add((accumulator << (5 - pendingBitCount)) & 31);
  }
  return words;
}

List<int> _computeChecksumWords(
  String humanReadablePart,
  List<int> payloadWords,
) {
  final polymod =
      _computePolymod([
        ..._expandHumanReadablePart(humanReadablePart),
        ...payloadWords,
        ...List.filled(_checksumLengthInWords, 0),
      ]) ^
      1;
  return List.generate(
    _checksumLengthInWords,
    (index) => (polymod >> (5 * (_checksumLengthInWords - 1 - index))) & 31,
  );
}

List<int> _expandHumanReadablePart(String humanReadablePart) => [
  ...humanReadablePart.codeUnits.map((codeUnit) => codeUnit >> 5),
  0,
  ...humanReadablePart.codeUnits.map((codeUnit) => codeUnit & 31),
];

int _computePolymod(List<int> words) {
  var checksum = 1;
  for (final word in words) {
    final topBits = checksum >> 25;
    checksum = ((checksum & 0x1ffffff) << 5) ^ word;
    for (var index = 0; index < _checksumGenerators.length; index++) {
      if ((topBits >> index) & 1 == 1) {
        checksum ^= _checksumGenerators[index];
      }
    }
  }
  return checksum;
}
