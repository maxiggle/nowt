import 'dart:typed_data';

import 'package:nowt_store/nowt_store_method_channel.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

/// The interface that platform implementations of nowt_store extend.
///
/// Implementations throw the exceptions in `nowt_store_exceptions.dart`.
abstract class NowtStorePlatform extends PlatformInterface {
  /// Constructs a NowtStorePlatform.
  NowtStorePlatform() : super(token: _token);

  static final Object _token = Object();

  static NowtStorePlatform _instance = MethodChannelNowtStore();

  /// The default instance of [NowtStorePlatform] to use.
  ///
  /// Defaults to [MethodChannelNowtStore].
  static NowtStorePlatform get instance => _instance;

  /// Platform-specific implementations should set this with their own
  /// platform-specific class that extends [NowtStorePlatform] when
  /// they register themselves.
  static set instance(NowtStorePlatform instance) {
    PlatformInterface.verifyToken(instance, _token);
    _instance = instance;
  }

  /// Whether a seed is stored on this device.
  Future<bool> hasStoredSeed() {
    throw UnimplementedError('hasStoredSeed() has not been implemented.');
  }

  /// Encrypts [seed] with a new hardware key and stores the ciphertext.
  Future<void> storeSeed(Uint8List seed, {required String promptReason}) {
    throw UnimplementedError('storeSeed() has not been implemented.');
  }

  /// Decrypts the stored seed after a biometric prompt showing
  /// [promptReason].
  Future<Uint8List> readSeed({required String promptReason}) {
    throw UnimplementedError('readSeed() has not been implemented.');
  }

  /// Deletes the stored ciphertext and the hardware key that wraps it.
  Future<void> wipeSeed() {
    throw UnimplementedError('wipeSeed() has not been implemented.');
  }
}
