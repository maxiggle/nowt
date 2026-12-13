import 'dart:typed_data';

import 'package:kosmos_dart/src/bip39_english_word_list.dart';
import 'package:pointycastle/digests/sha256.dart';

const _space = 0x20;
const _bitsPerWord = 11;
const _validWordCounts = {12, 15, 18, 21, 24};

/// Checks that a mnemonic is a valid BIP-39 English recovery phrase: 12,
/// 15, 18, 21 or 24 words from the word list, whose last bits are the
/// checksum of the rest, as gnokey requires.
///
/// [mnemonicUtf8Bytes] must be in the form `deriveSeedFromMnemonic` takes:
/// lowercase words separated by single spaces. It is read as bytes and
/// never turned into a `String`. Validating before deriving the seed
/// catches a mistyped phrase, which would otherwise derive a different,
/// empty wallet.
///
/// ```dart
/// try {
///   validateMnemonic(mnemonicUtf8Bytes);
/// } on InvalidMnemonicException catch (exception) {
///   print(exception.problem); // MnemonicProblem.checksumMismatch
/// }
/// ```
///
/// Throws [InvalidMnemonicException] describing the first problem found.
void validateMnemonic(Uint8List mnemonicUtf8Bytes) {
  final wordCount =
      mnemonicUtf8Bytes.where((byte) => byte == _space).length + 1;
  if (!_validWordCounts.contains(wordCount)) {
    throw const InvalidMnemonicException(MnemonicProblem.wrongWordCount);
  }
  final wordIndices = _findWordIndices(mnemonicUtf8Bytes);
  try {
    if (!_hasValidChecksum(wordIndices)) {
      throw const InvalidMnemonicException(MnemonicProblem.checksumMismatch);
    }
  } finally {
    wordIndices.fillRange(0, wordIndices.length, 0);
  }
}

List<int> _findWordIndices(Uint8List mnemonicUtf8Bytes) {
  final wordIndices = <int>[];
  var wordStart = 0;
  for (var position = 0; position <= mnemonicUtf8Bytes.length; position++) {
    if (position < mnemonicUtf8Bytes.length &&
        mnemonicUtf8Bytes[position] != _space) {
      continue;
    }
    final wordIndex = _searchWordList(mnemonicUtf8Bytes, wordStart, position);
    if (wordIndex == null) {
      wordIndices.fillRange(0, wordIndices.length, 0);
      throw InvalidMnemonicException(
        MnemonicProblem.unknownWord,
        wordPosition: wordIndices.length + 1,
      );
    }
    wordIndices.add(wordIndex);
    wordStart = position + 1;
  }
  return wordIndices;
}

int? _searchWordList(Uint8List bytes, int start, int end) {
  var low = 0;
  var high = bip39EnglishWords.length - 1;
  while (low <= high) {
    final middle = (low + high) ~/ 2;
    final comparison = _compareBytesToWord(
      bytes,
      start,
      end,
      bip39EnglishWords[middle],
    );
    if (comparison == 0) return middle;
    if (comparison < 0) {
      high = middle - 1;
    } else {
      low = middle + 1;
    }
  }
  return null;
}

// The word list is lowercase ASCII, so code units compare like bytes.
int _compareBytesToWord(Uint8List bytes, int start, int end, String word) {
  final length = end - start;
  for (var offset = 0; offset < length && offset < word.length; offset++) {
    final difference = bytes[start + offset] - word.codeUnitAt(offset);
    if (difference != 0) return difference;
  }
  return length - word.length;
}

// The words concatenate to the entropy followed by the first
// (word count / 3) bits of its SHA-256.
bool _hasValidChecksum(List<int> wordIndices) {
  final checksumLengthInBits = wordIndices.length ~/ 3;
  final entropyLengthInBytes =
      (wordIndices.length * _bitsPerWord - checksumLengthInBits) ~/ 8;
  final packedBits = Uint8List(entropyLengthInBytes + 1);
  for (var wordNumber = 0; wordNumber < wordIndices.length; wordNumber++) {
    for (var bit = 0; bit < _bitsPerWord; bit++) {
      if ((wordIndices[wordNumber] >> (_bitsPerWord - 1 - bit)) & 1 == 1) {
        final bitPosition = wordNumber * _bitsPerWord + bit;
        packedBits[bitPosition ~/ 8] |= 0x80 >> (bitPosition % 8);
      }
    }
  }
  final entropy = Uint8List.sublistView(packedBits, 0, entropyLengthInBytes);
  final entropyDigest = SHA256Digest().process(entropy);
  final isChecksumValid =
      packedBits[entropyLengthInBytes] >> (8 - checksumLengthInBits) ==
      entropyDigest[0] >> (8 - checksumLengthInBits);
  packedBits.fillRange(0, packedBits.length, 0);
  entropyDigest.fillRange(0, entropyDigest.length, 0);
  return isChecksumValid;
}

/// What is wrong with a mnemonic that [validateMnemonic] rejects.
enum MnemonicProblem {
  /// Not 12, 15, 18, 21 or 24 words, or not separated by single spaces.
  wrongWordCount,

  /// A word is not in the BIP-39 English word list.
  unknownWord,

  /// Every word is known, but the last bits do not match the checksum:
  /// usually a mistyped or swapped word.
  checksumMismatch,
}

/// Thrown when a recovery phrase is not a valid BIP-39 mnemonic.
///
/// It never holds the phrase or its words, only where the problem is.
///
/// ```dart
/// try {
///   validateMnemonic(mnemonicUtf8Bytes);
/// } on InvalidMnemonicException catch (exception) {
///   if (exception.problem == MnemonicProblem.unknownWord) {
///     print('Check word ${exception.wordPosition}');
///   }
/// }
/// ```
class InvalidMnemonicException implements Exception {
  /// Creates the exception for [problem], at [wordPosition] when it is
  /// [MnemonicProblem.unknownWord].
  const InvalidMnemonicException(this.problem, {this.wordPosition});

  /// What is wrong with the mnemonic.
  final MnemonicProblem problem;

  /// Position of the unknown word, counted from 1, for
  /// [MnemonicProblem.unknownWord]; otherwise null.
  final int? wordPosition;

  @override
  String toString() =>
      'InvalidMnemonicException: ${problem.name}'
      '${wordPosition == null ? '' : ' at word $wordPosition'}';
}
