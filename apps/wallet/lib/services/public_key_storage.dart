import 'dart:convert';
import 'dart:typed_data';

import 'package:shared_preferences/shared_preferences.dart';

const _publicKeyPreference = 'publicKeyBase64';

/// Keeps the wallet's public key in plain app storage. It is not secret,
/// and keeping it lets the app show its address without a biometric prompt.
class PublicKeyStorage {
  PublicKeyStorage(this._preferences);

  final SharedPreferencesAsync _preferences;

  Future<Uint8List?> loadPublicKey() async {
    final publicKeyBase64 = await _preferences.getString(_publicKeyPreference);
    return publicKeyBase64 == null ? null : base64.decode(publicKeyBase64);
  }

  Future<void> savePublicKey(Uint8List publicKey) =>
      _preferences.setString(_publicKeyPreference, base64.encode(publicKey));

  Future<void> deletePublicKey() => _preferences.remove(_publicKeyPreference);
}
