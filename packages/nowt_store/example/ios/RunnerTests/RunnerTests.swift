import Flutter
import LocalAuthentication
import XCTest

@testable import nowt_store

class RunnerTests: XCTestCase {
  private let plugin = NowtStorePlugin()

  private func callPlugin(_ method: String, arguments: Any? = nil) -> Any? {
    let replyExpectation = expectation(description: "\(method) replies")
    var reply: Any?
    plugin.handle(FlutterMethodCall(methodName: method, arguments: arguments)) {
      reply = $0
      replyExpectation.fulfill()
    }
    waitForExpectations(timeout: 5)
    return reply
  }

  private func seedStoreError(domain: String, code: Int) -> SeedStoreError {
    SecureEnclaveSeedStore.seedStoreError(
      forDecryptionError: CFErrorCreate(nil, domain as CFString, code, nil))
  }

  override func setUp() {
    super.setUp()
    XCTAssertNil(callPlugin("wipeSeed"))
  }

  func testHasNoStoredSeedAfterWipe() {
    XCTAssertEqual(callPlugin("hasStoredSeed") as? Bool, false)
  }

  func testReadSeedReportsSeedNotFoundWhenNoneIsStored() {
    let reply = callPlugin("readSeed", arguments: ["promptReason": "Approve send"])

    XCTAssertEqual((reply as? FlutterError)?.code, "seedNotFound")
  }

  func testReadSeedRejectsMissingPromptReason() {
    let reply = callPlugin("readSeed", arguments: [:])

    XCTAssertEqual((reply as? FlutterError)?.code, "invalidArgument")
  }

  func testReportsDismissedAndFailedPromptsAsCancelled() {
    let promptErrors: [LAError.Code] = [
      .userCancel, .userFallback, .systemCancel, .appCancel, .authenticationFailed,
      .biometryLockout,
    ]
    for code in promptErrors {
      XCTAssertEqual(
        seedStoreError(domain: LAErrorDomain, code: code.rawValue),
        .biometricCancelled, "LAError \(code.rawValue)")
    }
  }

  func testReportsMissingBiometricsAsUnavailable() {
    let biometryErrors: [LAError.Code] = [
      .biometryNotAvailable, .biometryNotEnrolled, .passcodeNotSet, .notInteractive,
    ]
    for code in biometryErrors {
      XCTAssertEqual(
        seedStoreError(domain: LAErrorDomain, code: code.rawValue),
        .biometricUnavailable, "LAError \(code.rawValue)")
    }
  }

  func testReportsKeychainPromptErrors() {
    let expectedErrors: [(OSStatus, SeedStoreError)] = [
      (errSecUserCanceled, .biometricCancelled),
      (errSecAuthFailed, .biometricCancelled),
      (errSecInteractionNotAllowed, .biometricUnavailable),
      (errSecDecode, .keychainFailure),
    ]
    for (status, expectedError) in expectedErrors {
      XCTAssertEqual(
        seedStoreError(domain: NSOSStatusErrorDomain, code: Int(status)), expectedError,
        "OSStatus \(status)")
    }
  }
}
