import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:wallet/services/wallet_backup_encryption.dart';

// A backup is under 400 bytes, so a larger file is something else.
const int _largestBackupInBytes = 10 * 1024;

/// Saves and opens backup files with the phone's own file picker, where the
/// user chooses a place such as iCloud Drive or Google Drive. The app never
/// signs in to either.
class BackupFilePicker {
  /// Returns whether the user saved [backupFile], as opposed to cancelling.
  Future<bool> saveBackup(Uint8List backupFile, {required DateTime now}) async {
    final savedFileUri = await FilePicker.saveFile(
      fileName: 'gnowt-backup-${now.toIso8601String().substring(0, 10)}.json',
      bytes: backupFile,
      mimeType: 'application/json',
    );
    return savedFileUri != null;
  }

  /// Returns the file the user picked, or null if they cancelled.
  ///
  /// Throws [InvalidBackupFileException] for a file too large to be a backup.
  Future<Uint8List?> pickBackup() async {
    final pickedFile = await FilePicker.pickFile();
    if (pickedFile == null) return null;
    final lengthInBytes = await pickedFile.length();
    if (lengthInBytes == null || lengthInBytes > _largestBackupInBytes) {
      throw const InvalidBackupFileException();
    }
    return pickedFile.readAsBytes();
  }
}
