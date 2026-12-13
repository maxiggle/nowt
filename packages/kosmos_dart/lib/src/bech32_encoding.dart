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

/// Decodes [encoded] if it is valid bech32 with the given
/// [humanReadablePart], returning its payload; otherwise returns null.
///
/// Accepts all-lowercase or all-uppercase input, as BIP-173 allows.
///
/// ```dart
/// decodeBech32('g', 'g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5'); // 20 bytes
/// ```
Uint8List? decodeBech32(String humanReadablePart, String encoded) {
  final lowercaseEncoded = encoded.toLowerCase();
  if (encoded != lowercaseEncoded && encoded != encoded.toUpperCase()) {
    return null;
  }
  final prefix = '${humanReadablePart}1';
  if (!lowercaseEncoded.startsWith(prefix) ||
      lowercaseEncoded.length < prefix.length + _checksumLengthInWords) {
    return null;
  }
  final words = <int>[];
  for (final character in lowercaseEncoded.substring(prefix.length).split('')) {
    final word = _bech32Alphabet.indexOf(character);
    if (word < 0) return null;
    words.add(word);
  }
  final hasValidChecksum =
      _computePolymod([
        ..._expandHumanReadablePart(humanReadablePart),
        ...words,
      ]) ==
      1;
  if (!hasValidChecksum) return null;
  return _convertFiveBitWordsToBytes(
    words.sublist(0, words.length - _checksumLengthInWords),
  );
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

// Returns null if the words leave more than 4 bits, or non-zero bits, of
// padding, which BIP-173 forbids.
Uint8List? _convertFiveBitWordsToBytes(List<int> words) {
  final bytes = <int>[];
  var accumulator = 0;
  var pendingBitCount = 0;
  for (final word in words) {
    accumulator = ((accumulator << 5) | word) & 0xfff;
    pendingBitCount += 5;
    if (pendingBitCount >= 8) {
      pendingBitCount -= 8;
      bytes.add((accumulator >> pendingBitCount) & 0xff);
    }
  }
  final hasValidPadding =
      pendingBitCount < 5 && (accumulator & ((1 << pendingBitCount) - 1)) == 0;
  return hasValidPadding ? Uint8List.fromList(bytes) : null;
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
