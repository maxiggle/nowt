import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'package:nowt_store/nowt_store_exceptions.dart';
import 'package:nowt_store/nowt_store_platform_interface.dart';

/// An implementation of [NowtStorePlatform] that uses method channels.
///
/// The native side reports failures as `PlatformException`s whose codes
/// this class turns into typed exceptions.
class MethodChannelNowtStore extends NowtStorePlatform {
  /// The method channel used to interact with the native platform.
  @visibleForTesting
  final methodChannel = const MethodChannel('nowt_store');

  @override
  Future<bool> hasStoredSeed() async =>
      (await _invokeNativeMethod<bool>('hasStoredSeed'))!;

  @override
  Future<void> storeSeed(Uint8List seed, {required String promptReason}) =>
      _invokeNativeMethod<void>('storeSeed', {
        'seed': seed,
        'promptReason': promptReason,
      });

  // The engine delivers the reply in a read-only buffer, so the seed is
  // copied into one the caller can zero. The engine frees its own buffer
  // without zeroing it.
  @override
  Future<Uint8List> readSeed({required String promptReason}) async =>
      Uint8List.fromList(
        (await _invokeNativeMethod<Uint8List>('readSeed', {
          'promptReason': promptReason,
        }))!,
      );

  @override
  Future<void> wipeSeed() => _invokeNativeMethod<void>('wipeSeed');

  Future<T?> _invokeNativeMethod<T>(
    String method, [
    Map<String, Object>? arguments,
  ]) async {
    try {
      return await methodChannel.invokeMethod<T>(method, arguments);
    } on PlatformException catch (exception) {
      throw switch (exception.code) {
        'biometricCancelled' => const BiometricCancelledException(),
        'biometricUnavailable' => const BiometricUnavailableException(),
        'seedInvalidated' => const SeedInvalidatedException(),
        'seedNotFound' => const SeedNotFoundException(),
        'seedAlreadyStored' => const SeedAlreadyStoredException(),
        _ => exception,
      };
    }
  }
}
