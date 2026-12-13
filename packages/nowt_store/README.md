# nowt_store

Flutter plugin that keeps a secret seed encrypted by a key held in the
phone's secure hardware, and releases it only after a biometric approval.

- **iOS:** the seed is wrapped with a Secure Enclave P-256 key created with
  `.biometryCurrentSet`.
- **Android:** the seed is wrapped with an AndroidKeyStore AES-GCM key with
  `setUserAuthenticationRequired(true)`, in StrongBox when available and the
  TEE otherwise.

It encrypts, decrypts and wipes secrets, nothing chain-specific: it does not
know about gno.land, addresses or signing.

## Usage

```dart
final store = NowtStore();

if (!await store.hasStoredSeed()) {
  await store.storeSeed(seed, promptReason: 'Protect your wallet');
  seed.fillRange(0, seed.length, 0);
}

// Prompts for biometrics every time, and zeroes the seed after the callback.
final signature = await store.useSeed(
  (seed) async => signWithSeed(seed, signBytes),
  promptReason: 'Approve sending 1 GNOT',
);
```

There is one seed per app. `storeSeed` refuses to replace it
(`SeedAlreadyStoredException`); call `wipeSeed` first. If the enrolled
biometrics change, the hardware key is destroyed and `useSeed` throws
`SeedInvalidatedException`: restore from the recovery phrase.

On iOS, the host app must set `NSFaceIDUsageDescription` in its
`Info.plist`, and the device must have a passcode and enrolled biometrics.

On Android, the host app's `MainActivity` must extend
`FlutterFragmentActivity`, and the device must have a strong biometric
enrolled. Storing a seed also asks for biometrics there.

## Threat model

Hardware-protected, not hardware-signed. The secure hardware wraps the seed;
the caller unwraps it after biometrics, signs in app memory and overwrites the
seed bytes with zeros right after.

## Testing

```bash
flutter test                 # Dart API with a fake platform
cd example && flutter test integration_test   # on a device or simulator
```

The iOS simulator cannot create a Secure Enclave key guarded by biometrics,
so storing and unlocking a seed is only testable on a physical iPhone. The
XCTests in `example/ios/RunnerTests` cover the rest on a simulator.
