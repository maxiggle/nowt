import 'dart:typed_data';

import 'package:nowt_store/nowt_store_exceptions.dart';
import 'package:nowt_store/nowt_store_platform_interface.dart';

export 'nowt_store_exceptions.dart';

/// Keeps one secret seed encrypted by a key in the phone's secure hardware,
/// and releases it only after a biometric approval.
///
/// ```dart
/// final store = NowtStore();
/// if (!await store.hasStoredSeed()) {
///   await store.storeSeed(seed, promptReason: 'Protect your wallet');
///   seed.fillRange(0, seed.length, 0);
/// }
/// final signature = await store.useSeed(
///   (seed) async => signWithSeed(seed, signBytes),
///   promptReason: 'Approve sending 1 GNOT',
/// );
/// ```
class NowtStore {
  /// Whether a seed is stored on this device. Never prompts.
  ///
  /// ```dart
  /// final isWalletSetUp = await NowtStore().hasStoredSeed();
  /// ```
  Future<bool> hasStoredSeed() => NowtStorePlatform.instance.hasStoredSeed();

  /// Encrypts [seed] with a new hardware key bound to the currently enrolled
  /// biometrics, and stores the ciphertext.
  ///
  /// Android asks for biometrics with [promptReason] to encrypt; iOS does
  /// not. [seed] is left untouched: zero it once this returns.
  ///
  /// Throws [SeedAlreadyStoredException] if a seed is already stored,
  /// [BiometricUnavailableException] if the device cannot protect it, and
  /// [BiometricCancelledException] if the user dismisses the prompt.
  ///
  /// ```dart
  /// await NowtStore().storeSeed(seed, promptReason: 'Protect your wallet');
  /// seed.fillRange(0, seed.length, 0);
  /// ```
  Future<void> storeSeed(Uint8List seed, {required String promptReason}) =>
      NowtStorePlatform.instance.storeSeed(seed, promptReason: promptReason);

  /// Unlocks the seed with a biometric prompt showing [promptReason], passes
  /// it to [useUnlockedSeed], and overwrites it with zeros when
  /// [useUnlockedSeed] completes or throws.
  ///
  /// Every call prompts; the seed is never cached. [useUnlockedSeed] must
  /// not keep or copy the seed, for example into a `String`.
  ///
  /// Throws [SeedNotFoundException] if no seed is stored,
  /// [BiometricCancelledException] if the user dismisses the prompt, and
  /// [SeedInvalidatedException] if the enrolled biometrics changed.
  ///
  /// ```dart
  /// final signature = await NowtStore().useSeed(
  ///   (seed) async => signWithSeed(seed, signBytes),
  ///   promptReason: 'Approve sending 1 GNOT',
  /// );
  /// ```
  Future<T> useSeed<T>(
    Future<T> Function(Uint8List seed) useUnlockedSeed, {
    required String promptReason,
  }) async {
    final seed = await NowtStorePlatform.instance.readSeed(
      promptReason: promptReason,
    );
    try {
      return await useUnlockedSeed(seed);
    } finally {
      seed.fillRange(0, seed.length, 0);
    }
  }

  /// Deletes the stored seed and the hardware key that wraps it. Never
  /// prompts, and succeeds if no seed is stored.
  ///
  /// ```dart
  /// await NowtStore().wipeSeed();
  /// ```
  Future<void> wipeSeed() => NowtStorePlatform.instance.wipeSeed();
}
