import 'dart:convert';
import 'dart:typed_data';

import 'package:kosmos_dart/kosmos_dart.dart';
import 'package:test/test.dart';

import 'key_derivation_test.dart' show testOnlyMnemonic;

Uint8List encodeMnemonic(String mnemonic) =>
    Uint8List.fromList(utf8.encode(mnemonic));

String repeatWord(String word, int count) => List.filled(count, word).join(' ');

Matcher throwsMnemonicProblem(MnemonicProblem problem, {int? wordPosition}) =>
    throwsA(
      isA<InvalidMnemonicException>()
          .having((exception) => exception.problem, 'problem', problem)
          .having(
            (exception) => exception.wordPosition,
            'wordPosition',
            wordPosition,
          ),
    );

void main() {
  group('validateMnemonic', () {
    // TEST ONLY. English vectors from the BIP-39 reference implementation
    // (trezor/python-mnemonic vectors.json).
    final referenceMnemonics = [
      '${repeatWord('abandon', 11)} about',
      [
        'legal winner thank year wave sausage worth useful legal winner',
        'thank yellow',
      ].join(' '),
      [
        'letter advice cage absurd amount doctor acoustic avoid letter',
        'advice cage above',
      ].join(' '),
      '${repeatWord('zoo', 11)} wrong',
      '${repeatWord('abandon', 17)} agent',
      '${repeatWord('abandon', 23)} art',
      '${repeatWord('zoo', 23)} vote',
    ];

    for (final mnemonic in referenceMnemonics) {
      test('accepts the reference vector "$mnemonic"', () {
        expect(
          () => validateMnemonic(encodeMnemonic(mnemonic)),
          returnsNormally,
        );
      });
    }

    test('accepts the gnodev test1 mnemonic', () {
      expect(
        () => validateMnemonic(encodeMnemonic(testOnlyMnemonic)),
        returnsNormally,
      );
    });

    test('rejects known words whose checksum does not match', () {
      expect(
        () => validateMnemonic(encodeMnemonic(repeatWord('abandon', 12))),
        throwsMnemonicProblem(MnemonicProblem.checksumMismatch),
      );
    });

    test('rejects a phrase with two words swapped', () {
      final words = testOnlyMnemonic.split(' ');
      final swappedWords = [words[1], words[0], ...words.skip(2)];
      expect(
        () => validateMnemonic(encodeMnemonic(swappedWords.join(' '))),
        throwsMnemonicProblem(MnemonicProblem.checksumMismatch),
      );
    });

    test('names the position of an unknown word', () {
      final words = testOnlyMnemonic.split(' ')..[2] = 'chronik';
      expect(
        () => validateMnemonic(encodeMnemonic(words.join(' '))),
        throwsMnemonicProblem(MnemonicProblem.unknownWord, wordPosition: 3),
      );
    });

    test('rejects uppercase words, which gnokey does not accept', () {
      expect(
        () => validateMnemonic(encodeMnemonic(testOnlyMnemonic.toUpperCase())),
        throwsMnemonicProblem(MnemonicProblem.unknownWord, wordPosition: 1),
      );
    });

    test('rejects word counts other than 12, 15, 18, 21 and 24', () {
      for (final wordCount in [1, 11, 13, 23, 25]) {
        expect(
          () => validateMnemonic(
            encodeMnemonic(repeatWord('abandon', wordCount)),
          ),
          throwsMnemonicProblem(MnemonicProblem.wrongWordCount),
        );
      }
    });

    test('rejects a phrase with an empty word between two spaces', () {
      expect(
        () => validateMnemonic(
          encodeMnemonic('${repeatWord('abandon', 10)}  about'),
        ),
        throwsA(isA<InvalidMnemonicException>()),
      );
    });
  });
}
