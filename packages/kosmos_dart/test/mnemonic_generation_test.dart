import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:kosmos_dart/kosmos_dart.dart';
import 'package:test/test.dart';

// Hands out fixed entropy, so a test can match a known phrase.
class _FixedEntropy implements Random {
  _FixedEntropy(this.entropyByte);

  final int entropyByte;

  @override
  int nextInt(int max) => entropyByte;

  @override
  bool nextBool() => throw UnimplementedError();

  @override
  double nextDouble() => throw UnimplementedError();
}

String decodeMnemonic(Uint8List mnemonicUtf8Bytes) =>
    ascii.decode(mnemonicUtf8Bytes);

// Expected phrases are the BIP-39 reference vectors (trezor/python-mnemonic
// vectors.json) for entropy of one repeated byte.
void main() {
  group('generateMnemonic', () {
    test('encodes all-zero entropy as the reference 12-word phrase', () {
      final mnemonic = generateMnemonic(
        wordCount: 12,
        random: _FixedEntropy(0x00),
      );
      expect(
        decodeMnemonic(mnemonic),
        'abandon abandon abandon abandon abandon abandon abandon abandon '
        'abandon abandon abandon about',
      );
    });

    test('encodes 0x7f entropy as the reference 12-word phrase', () {
      final mnemonic = generateMnemonic(
        wordCount: 12,
        random: _FixedEntropy(0x7f),
      );
      expect(
        decodeMnemonic(mnemonic),
        'legal winner thank year wave sausage worth useful legal winner '
        'thank yellow',
      );
    });

    test('encodes 0x80 entropy as the reference 12-word phrase', () {
      final mnemonic = generateMnemonic(
        wordCount: 12,
        random: _FixedEntropy(0x80),
      );
      expect(
        decodeMnemonic(mnemonic),
        'letter advice cage absurd amount doctor acoustic avoid letter '
        'advice cage above',
      );
    });

    test('encodes all-one entropy as the reference 12-word phrase', () {
      final mnemonic = generateMnemonic(
        wordCount: 12,
        random: _FixedEntropy(0xff),
      );
      expect(
        decodeMnemonic(mnemonic),
        'zoo zoo zoo zoo zoo zoo zoo zoo zoo zoo zoo wrong',
      );
    });

    test('encodes all-zero entropy as the reference 24-word phrase', () {
      final mnemonic = generateMnemonic(random: _FixedEntropy(0x00));
      expect(
        decodeMnemonic(mnemonic),
        '${'abandon ' * 23}art',
      );
    });

    test('generates 24 words by default that pass validation', () {
      final mnemonic = generateMnemonic();
      expect(mnemonic.where((byte) => byte == 0x20), hasLength(23));
      expect(() => validateMnemonic(mnemonic), returnsNormally);
    });

    for (final wordCount in [12, 15, 18, 21, 24]) {
      test('generates a valid $wordCount-word phrase', () {
        final mnemonic = generateMnemonic(wordCount: wordCount);
        expect(
          mnemonic.where((byte) => byte == 0x20),
          hasLength(wordCount - 1),
        );
        expect(() => validateMnemonic(mnemonic), returnsNormally);
      });
    }

    test('generates a different phrase each time', () {
      expect(
        decodeMnemonic(generateMnemonic()),
        isNot(decodeMnemonic(generateMnemonic())),
      );
    });

    test('rejects a word count BIP-39 does not define', () {
      expect(() => generateMnemonic(wordCount: 13), throwsArgumentError);
    });
  });
}
