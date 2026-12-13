import 'package:shared_preferences/shared_preferences.dart';

const _backedUpAddressPreference = 'backedUpAddress';

/// Remembers which wallet the user can get back without this phone, so a new
/// wallet asks for its own backup.
class BackupRecordStorage {
  BackupRecordStorage(this._preferences);

  final SharedPreferencesAsync _preferences;

  Future<String?> loadBackedUpAddress() =>
      _preferences.getString(_backedUpAddressPreference);

  Future<void> saveBackedUpAddress(String address) =>
      _preferences.setString(_backedUpAddressPreference, address);

  Future<void> deleteBackedUpAddress() =>
      _preferences.remove(_backedUpAddressPreference);
}
