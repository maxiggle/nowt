import 'dart:math';
import 'dart:typed_data';

import 'package:kosmos_dart/src/bip39_english_word_list.dart';
import 'package:pointycastle/digests/sha256.dart';

const _space = 0x20;
const _bitsPerWord = 11;
const _validWordCounts = {12, 15, 18, 21, 24};

/// Generates a new BIP-39 English recovery phrase of [wordCount] words
/// (12, 15, 18, 21 or 24; gnokey's default is 24) from secure random
/// entropy.
///
/// Returns the phrase as UTF-8 bytes, lowercase words separated by single
/// spaces: the form `validateMnemonic` and `deriveSeedFromMnemonic` take.
/// It is never a `String`, so the caller can zero it once the user has
/// written it down and the seed is stored.
///
/// [random] defaults to [Random.secure]; pass another source only in tests.
///
/// ```dart
/// final mnemonicUtf8Bytes = generateMnemonic();
/// final seed = deriveSeedFromMnemonic(mnemonicUtf8Bytes);
/// // Show the words for the user to write down, store the seed, then:
/// mnemonicUtf8Bytes.fillRange(0, mnemonicUtf8Bytes.length, 0);
/// ```
///
/// Throws [ArgumentError] if [wordCount] is not a valid BIP-39 length.
Uint8List generateMnemonic({int wordCount = 24, Random? random}) {
  if (!_validWordCounts.contains(wordCount)) {
    throw ArgumentError.value(
      wordCount,
      'wordCount',
      'must be 12, 15, 18, 21 or 24',
    );
  }
  final entropySource = random ?? Random.secure();
  final checksumLengthInBits = wordCount ~/ 3;
  final entropyLengthInBytes =
      (wordCount * _bitsPerWord - checksumLengthInBits) ~/ 8;
  final packedBits = Uint8List(entropyLengthInBytes + 1);
  for (var index = 0; index < entropyLengthInBytes; index++) {
    packedBits[index] = entropySource.nextInt(256);
  }
  final entropyDigest = SHA256Digest().process(
    Uint8List.sublistView(packedBits, 0, entropyLengthInBytes),
  );
  // The checksum is the digest's first bits, appended after the entropy.
  packedBits[entropyLengthInBytes] = entropyDigest[0];
  try {
    return _encodeWords(packedBits, wordCount);
  } finally {
    packedBits.fillRange(0, packedBits.length, 0);
    entropyDigest.fillRange(0, entropyDigest.length, 0);
  }
}

// Writes straight into one buffer, so no other copy of the words is left
// behind for the caller to miss when zeroing.
Uint8List _encodeWords(Uint8List packedBits, int wordCount) {
  final wordIndices = List<int>.filled(wordCount, 0);
  var mnemonicLength = wordCount - 1;
  for (var wordNumber = 0; wordNumber < wordCount; wordNumber++) {
    for (var bit = 0; bit < _bitsPerWord; bit++) {
      final bitPosition = wordNumber * _bitsPerWord + bit;
      final bitValue =
          (packedBits[bitPosition ~/ 8] >> (7 - bitPosition % 8)) & 1;
      wordIndices[wordNumber] = (wordIndices[wordNumber] << 1) | bitValue;
    }
    mnemonicLength += bip39EnglishWords[wordIndices[wordNumber]].length;
  }
  final mnemonicUtf8Bytes = Uint8List(mnemonicLength);
  var position = 0;
  for (var wordNumber = 0; wordNumber < wordCount; wordNumber++) {
    if (wordNumber > 0) mnemonicUtf8Bytes[position++] = _space;
    final word = bip39EnglishWords[wordIndices[wordNumber]];
    for (var offset = 0; offset < word.length; offset++) {
      mnemonicUtf8Bytes[position++] = word.codeUnitAt(offset);
    }
  }
  wordIndices.fillRange(0, wordCount, 0);
  return mnemonicUtf8Bytes;
}
