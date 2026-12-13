import 'package:flutter/foundation.dart';

/// The cloud storage that comes with this phone.
String get cloudStorageName => defaultTargetPlatform == TargetPlatform.iOS
    ? 'iCloud Drive'
    : 'Google Drive';
