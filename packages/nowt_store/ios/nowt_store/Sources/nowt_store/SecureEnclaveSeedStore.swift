import Foundation
import LocalAuthentication
import Security

/// Failures reported to Dart; each raw value is the `PlatformException` code
/// that `MethodChannelNowtStore` turns into a typed exception.
enum SeedStoreError: String, Error {
  case biometricCancelled
  case biometricUnavailable
  case seedInvalidated
  case seedNotFound
  case seedAlreadyStored
  case keychainFailure
}

/// Keeps one seed encrypted to a Secure Enclave P-256 key that only the
/// currently enrolled biometrics can use.
///
/// The ciphertext lives in the keychain with no access control of its own:
/// it is useless without the Secure Enclave key, which never leaves the
/// hardware and is destroyed when the enrolled biometrics change.
struct SecureEnclaveSeedStore {
  private static let wrappingKeyTag = Data("land.nowt.store.seed-wrapping-key".utf8)
  private static let ciphertextService = "land.nowt.store"
  private static let ciphertextAccount = "wrapped-seed"
  private static let encryptionAlgorithm =
    SecKeyAlgorithm.eciesEncryptionCofactorVariableIVX963SHA256AESGCM

  func hasStoredSeed() throws -> Bool {
    try readCiphertext() != nil
  }

  func storeSeed(_ seed: Data) throws {
    guard try readCiphertext() == nil else { throw SeedStoreError.seedAlreadyStored }
    guard LAContext().canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
    else { throw SeedStoreError.biometricUnavailable }

    // A key without ciphertext is left over from an interrupted store.
    try deleteWrappingKey()
    let wrappingKey = try createWrappingKey()
    guard let publicKey = SecKeyCopyPublicKey(wrappingKey),
      let ciphertext = SecKeyCreateEncryptedData(
        publicKey, Self.encryptionAlgorithm, seed as CFData, nil) as Data?
    else { throw SeedStoreError.keychainFailure }
    try saveCiphertext(ciphertext)
  }

  /// Blocks while the biometric prompt is shown, so call it off the main
  /// thread.
  func readSeed(promptReason: String) throws -> Data {
    guard let ciphertext = try readCiphertext() else { throw SeedStoreError.seedNotFound }
    let authenticationContext = LAContext()
    authenticationContext.localizedReason = promptReason
    // .biometryCurrentSet makes the key unfindable once enrollment changes,
    // while its ciphertext remains.
    guard let wrappingKey = try findWrappingKey(authenticationContext: authenticationContext)
    else { throw SeedStoreError.seedInvalidated }

    var decryptionError: Unmanaged<CFError>?
    guard
      let seed = SecKeyCreateDecryptedData(
        wrappingKey, Self.encryptionAlgorithm, ciphertext as CFData, &decryptionError) as Data?
    else {
      throw Self.seedStoreError(forDecryptionError: decryptionError?.takeRetainedValue())
    }
    return seed
  }

  func wipeSeed() throws {
    let status = SecItemDelete(ciphertextQuery() as CFDictionary)
    guard status == errSecSuccess || status == errSecItemNotFound else {
      throw SeedStoreError.keychainFailure
    }
    try deleteWrappingKey()
  }

  private func createWrappingKey() throws -> SecKey {
    guard
      let accessControl = SecAccessControlCreateWithFlags(
        nil, kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly,
        [.privateKeyUsage, .biometryCurrentSet], nil)
    else { throw SeedStoreError.keychainFailure }
    let attributes: [String: Any] = [
      kSecAttrKeyType as String: kSecAttrKeyTypeECSECPrimeRandom,
      kSecAttrKeySizeInBits as String: 256,
      kSecAttrTokenID as String: kSecAttrTokenIDSecureEnclave,
      kSecPrivateKeyAttrs as String: [
        kSecAttrIsPermanent as String: true,
        kSecAttrApplicationTag as String: Self.wrappingKeyTag,
        kSecAttrAccessControl as String: accessControl,
      ],
    ]
    guard let wrappingKey = SecKeyCreateRandomKey(attributes as CFDictionary, nil) else {
      // No Secure Enclave, or no passcode set.
      throw SeedStoreError.biometricUnavailable
    }
    return wrappingKey
  }

  private func findWrappingKey(authenticationContext: LAContext) throws -> SecKey? {
    let query: [String: Any] = [
      kSecClass as String: kSecClassKey,
      kSecAttrApplicationTag as String: Self.wrappingKeyTag,
      kSecAttrKeyType as String: kSecAttrKeyTypeECSECPrimeRandom,
      kSecReturnRef as String: true,
      kSecUseAuthenticationContext as String: authenticationContext,
    ]
    var wrappingKey: CFTypeRef?
    let status = SecItemCopyMatching(query as CFDictionary, &wrappingKey)
    if status == errSecItemNotFound { return nil }
    guard status == errSecSuccess else { throw SeedStoreError.keychainFailure }
    return (wrappingKey as! SecKey)
  }

  private func deleteWrappingKey() throws {
    let query: [String: Any] = [
      kSecClass as String: kSecClassKey,
      kSecAttrApplicationTag as String: Self.wrappingKeyTag,
    ]
    let status = SecItemDelete(query as CFDictionary)
    guard status == errSecSuccess || status == errSecItemNotFound else {
      throw SeedStoreError.keychainFailure
    }
  }

  private func readCiphertext() throws -> Data? {
    var query = ciphertextQuery()
    query[kSecReturnData as String] = true
    var ciphertext: CFTypeRef?
    let status = SecItemCopyMatching(query as CFDictionary, &ciphertext)
    if status == errSecItemNotFound { return nil }
    guard status == errSecSuccess else { throw SeedStoreError.keychainFailure }
    return ciphertext as? Data
  }

  private func saveCiphertext(_ ciphertext: Data) throws {
    var attributes = ciphertextQuery()
    attributes[kSecValueData as String] = ciphertext
    attributes[kSecAttrAccessible as String] = kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly
    guard SecItemAdd(attributes as CFDictionary, nil) == errSecSuccess else {
      throw SeedStoreError.keychainFailure
    }
  }

  private func ciphertextQuery() -> [String: Any] {
    [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: Self.ciphertextService,
      kSecAttrAccount as String: Self.ciphertextAccount,
    ]
  }

  // The biometric prompt reports its failures in LAErrorDomain, the keychain
  // as an OSStatus. Security returns a CFError, which does not cast to
  // LAError, so the domain is compared instead.
  static func seedStoreError(forDecryptionError error: CFError?) -> SeedStoreError {
    guard let error else { return .keychainFailure }
    let code = CFErrorGetCode(error)
    if CFErrorGetDomain(error) as String == LAErrorDomain {
      switch LAError.Code(rawValue: code) {
      case .userCancel, .userFallback, .systemCancel, .appCancel, .authenticationFailed,
        .biometryLockout:
        return .biometricCancelled
      case .biometryNotAvailable, .biometryNotEnrolled, .passcodeNotSet, .notInteractive:
        return .biometricUnavailable
      default:
        return .keychainFailure
      }
    }
    switch OSStatus(code) {
    case errSecUserCanceled, errSecAuthFailed:
      return .biometricCancelled
    case errSecInteractionNotAllowed:
      return .biometricUnavailable
    default:
      return .keychainFailure
    }
  }
}
