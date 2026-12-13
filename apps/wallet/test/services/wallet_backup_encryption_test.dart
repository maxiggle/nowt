import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:wallet/services/wallet_backup_encryption.dart';

import '../fixtures/test_account.dart';

// TEST ONLY.
const _password = 'TEST ONLY pässword';

void main() {
  Uint8List encodePassword([String password = _password]) =>
      utf8.encode(password);

  Future<Uint8List> createBackup() async => encryptSeedForBackup(
    deriveTestSeed(),
    await deriveNewBackupKey(encodePassword()),
  );

  // Made with Node 26's crypto module, which runs OpenSSL, from the public
  // gnodev test1 mnemonic. The app must open it for as long as it reads
  // version 1 of the format.
  test('opens a backup made by OpenSSL', () async {
    final backupFile = File(
      'test/fixtures/backup_made_with_openssl.json',
    ).readAsBytesSync();

    expect(
      await decryptSeedFromBackup(backupFile, encodePassword()),
      deriveTestSeed(),
    );
  });

  test('opens its own backup, and zeroes the password', () async {
    final backupFile = await createBackup();
    final password = encodePassword();

    expect(await decryptSeedFromBackup(backupFile, password), deriveTestSeed());
    expect(password, everyElement(0));
  });

  test('two backups of one wallet have nothing in common', () async {
    final [first, second] = [
      for (final backupFile in [await createBackup(), await createBackup()])
        jsonDecode(utf8.decode(backupFile)) as Map<String, Object?>,
    ];

    for (final field in ['saltBase64', 'nonceBase64', 'ciphertextBase64']) {
      expect(first[field], isNot(second[field]));
    }
  });

  test('the file holds neither the seed nor the address', () async {
    final backupFile = utf8.decode(await createBackup());

    expect(backupFile, isNot(contains(testAddress)));
    expect(backupFile, isNot(contains(base64.encode(deriveTestSeed()))));
    expect((jsonDecode(backupFile) as Map).keys, [
      'format',
      'version',
      'saltBase64',
      'nonceBase64',
      'ciphertextBase64',
    ]);
  });

  test('refuses another password', () async {
    await expectLater(
      decryptSeedFromBackup(
        await createBackup(),
        encodePassword('TEST ONLY password'),
      ),
      throwsA(isA<WrongBackupPasswordException>()),
    );
  });

  test('refuses a backup changed by one bit', () async {
    final backup =
        jsonDecode(utf8.decode(await createBackup())) as Map<String, Object?>;
    final ciphertext = base64.decode(backup['ciphertextBase64']! as String);
    ciphertext[0] ^= 1;
    backup['ciphertextBase64'] = base64.encode(ciphertext);

    await expectLater(
      decryptSeedFromBackup(utf8.encode(jsonEncode(backup)), encodePassword()),
      throwsA(isA<WrongBackupPasswordException>()),
    );
  });

  test('refuses a file that is not a backup it can read', () async {
    final backup =
        jsonDecode(utf8.decode(await createBackup())) as Map<String, Object?>;
    for (final file in [
      Uint8List.fromList([0xff, 0xd8, 0xff]),
      utf8.encode('{}'),
      utf8.encode(jsonEncode({...backup, 'version': 2})),
      utf8.encode(jsonEncode({...backup, 'saltBase64': 'AAAA'})),
      utf8.encode(jsonEncode({...backup, 'ciphertextBase64': '%'})),
    ]) {
      await expectLater(
        decryptSeedFromBackup(file, encodePassword()),
        throwsA(isA<InvalidBackupFileException>()),
      );
    }
  });
}
