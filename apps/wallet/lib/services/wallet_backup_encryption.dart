import 'dart:convert';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:pointycastle/export.dart';

const _format = 'gnowt-wallet-backup';

// The version fixes every setting below, so a file cannot ask for a weaker
// key or for more memory than the phone has. Changing one needs a new version.
const _version = 1;
const int _argon2MemoryInKibibytes = 64 * 1024;
const _argon2Iterations = 3;
const _keyLengthInBytes = 32;
const _saltLengthInBytes = 16;
const _nonceLengthInBytes = 12;
const _authenticationTagLengthInBits = 128;
const _seedLengthInBytes = 64;

/// A key made from a backup password, and the salt that makes it again.
class BackupKey {
  const BackupKey({required this.keyBytes, required this.salt});

  final Uint8List keyBytes;
  final Uint8List salt;

  void wipe() => keyBytes.fillRange(0, keyBytes.length, 0);
}

/// Derives a key for one new backup from [password], and zeroes [password].
///
/// This is slow on purpose, to slow down guessing. It does not need the seed,
/// so call it before unlocking the seed.
Future<BackupKey> deriveNewBackupKey(Uint8List password) async {
  final salt = _generateRandomBytes(_saltLengthInBytes);
  return BackupKey(
    keyBytes: await _deriveKeyBytes(password, salt),
    salt: salt,
  );
}

/// Encrypts [seed] into the bytes of a backup file. It names no address, so
/// whoever stores the file cannot tell whose wallet it holds.
Uint8List encryptSeedForBackup(Uint8List seed, BackupKey backupKey) {
  final nonce = _generateRandomBytes(_nonceLengthInBytes);
  final ciphertext = _buildCipher(
    backupKey.keyBytes,
    nonce,
    isEncrypting: true,
  ).process(seed);
  return utf8.encode(
    jsonEncode({
      'format': _format,
      'version': _version,
      'saltBase64': base64.encode(backupKey.salt),
      'nonceBase64': base64.encode(nonce),
      'ciphertextBase64': base64.encode(ciphertext),
    }),
  );
}

/// Reads the seed out of [backupFile], and zeroes [password]. The caller
/// zeroes the seed.
///
/// Throws [InvalidBackupFileException] if this is not a backup the app can
/// read, and [WrongBackupPasswordException] if [password] does not open it.
Future<Uint8List> decryptSeedFromBackup(
  Uint8List backupFile,
  Uint8List password,
) async {
  final Uint8List keyBytes;
  final ({Uint8List salt, Uint8List nonce, Uint8List ciphertext}) backup;
  try {
    backup = _readBackupFile(backupFile);
    keyBytes = await _deriveKeyBytes(password, backup.salt);
  } finally {
    password.fillRange(0, password.length, 0);
  }
  try {
    return _buildCipher(
      keyBytes,
      backup.nonce,
      isEncrypting: false,
    ).process(backup.ciphertext);
  } on InvalidCipherTextException {
    throw const WrongBackupPasswordException();
  } finally {
    keyBytes.fillRange(0, keyBytes.length, 0);
  }
}

/// Thrown when a file is not a backup this version of the app can read.
class InvalidBackupFileException implements Exception {
  const InvalidBackupFileException();

  @override
  String toString() => 'InvalidBackupFileException';
}

/// Thrown when a password does not open a backup. A damaged backup looks the
/// same.
class WrongBackupPasswordException implements Exception {
  const WrongBackupPasswordException();

  @override
  String toString() => 'WrongBackupPasswordException';
}

({Uint8List salt, Uint8List nonce, Uint8List ciphertext}) _readBackupFile(
  Uint8List backupFile,
) {
  try {
    if (jsonDecode(utf8.decode(backupFile)) case {
      'format': _format,
      'version': _version,
      'saltBase64': final String saltBase64,
      'nonceBase64': final String nonceBase64,
      'ciphertextBase64': final String ciphertextBase64,
    }) {
      final backup = (
        salt: base64.decode(saltBase64),
        nonce: base64.decode(nonceBase64),
        ciphertext: base64.decode(ciphertextBase64),
      );
      if (backup.salt.length == _saltLengthInBytes &&
          backup.nonce.length == _nonceLengthInBytes &&
          backup.ciphertext.length ==
              _seedLengthInBytes + _authenticationTagLengthInBits ~/ 8) {
        return backup;
      }
    }
  } on FormatException {
    // Not JSON or not base64, so not a backup either.
  }
  throw const InvalidBackupFileException();
}

// Runs in another isolate, so the screen keeps moving.
Future<Uint8List> _deriveKeyBytes(Uint8List password, Uint8List salt) async {
  try {
    return await Isolate.run(() {
      final generator = Argon2BytesGenerator()
        ..init(
          Argon2Parameters(
            Argon2Parameters.ARGON2_id,
            salt,
            desiredKeyLength: _keyLengthInBytes,
            // The format must not change if the package's default does.
            // ignore: avoid_redundant_argument_values
            iterations: _argon2Iterations,
            memory: _argon2MemoryInKibibytes,
          ),
        );
      try {
        return generator.process(password);
      } finally {
        password.fillRange(0, password.length, 0);
      }
    });
  } finally {
    // The isolate only zeroed its own copy.
    password.fillRange(0, password.length, 0);
  }
}

GCMBlockCipher _buildCipher(
  Uint8List keyBytes,
  Uint8List nonce, {
  required bool isEncrypting,
}) => GCMBlockCipher(AESEngine())
  ..init(
    isEncrypting,
    AEADParameters(
      KeyParameter(keyBytes),
      _authenticationTagLengthInBits,
      nonce,
      // Ties the ciphertext to the format and version it was written for.
      utf8.encode('$_format-v$_version'),
    ),
  );

Uint8List _generateRandomBytes(int length) {
  final random = Random.secure();
  return Uint8List.fromList(
    List.generate(length, (_) => random.nextInt(256)),
  );
}
