/// Thrown when the user dismisses or fails the biometric prompt.
///
/// ```dart
/// try {
///   await store.useSeed(signWithSeed, promptReason: 'Approve send');
/// } on BiometricCancelledException {
///   // Leave the transaction unsigned; the user can try again.
/// }
/// ```
class BiometricCancelledException implements Exception {
  /// Creates the exception.
  const BiometricCancelledException();

  @override
  String toString() => 'BiometricCancelledException';
}

/// Thrown when the device has no secure hardware or no enrolled biometrics,
/// so a seed cannot be protected or unlocked.
///
/// ```dart
/// try {
///   await store.storeSeed(seed, promptReason: 'Protect your wallet');
/// } on BiometricUnavailableException {
///   // Ask the user to set up Face ID or a fingerprint first.
/// }
/// ```
class BiometricUnavailableException implements Exception {
  /// Creates the exception.
  const BiometricUnavailableException();

  @override
  String toString() => 'BiometricUnavailableException';
}

/// Thrown when the enrolled biometrics changed since the seed was stored,
/// which destroys the hardware key that wrapped it.
///
/// The seed cannot be recovered from the device. Wipe it and restore from
/// the user's backup.
///
/// ```dart
/// try {
///   await store.useSeed(signWithSeed, promptReason: 'Approve send');
/// } on SeedInvalidatedException {
///   await store.wipeSeed();
///   // Ask the user to restore from their recovery phrase.
/// }
/// ```
class SeedInvalidatedException implements Exception {
  /// Creates the exception.
  const SeedInvalidatedException();

  @override
  String toString() => 'SeedInvalidatedException';
}

/// Thrown when a seed is used but none is stored.
///
/// ```dart
/// try {
///   await store.useSeed(signWithSeed, promptReason: 'Approve send');
/// } on SeedNotFoundException {
///   // Send the user to wallet setup.
/// }
/// ```
class SeedNotFoundException implements Exception {
  /// Creates the exception.
  const SeedNotFoundException();

  @override
  String toString() => 'SeedNotFoundException';
}

/// Thrown when a seed is stored while another is already stored.
///
/// Replacing a seed silently could lose the only copy of a funded key, so
/// the caller must wipe the old one first.
///
/// ```dart
/// try {
///   await store.storeSeed(seed, promptReason: 'Protect your wallet');
/// } on SeedAlreadyStoredException {
///   // Confirm with the user, then wipeSeed() and store again.
/// }
/// ```
class SeedAlreadyStoredException implements Exception {
  /// Creates the exception.
  const SeedAlreadyStoredException();

  @override
  String toString() => 'SeedAlreadyStoredException';
}
