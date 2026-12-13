import Flutter
import UIKit

public class NowtStorePlugin: NSObject, FlutterPlugin {
  private let seedStore = SecureEnclaveSeedStore()

  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "nowt_store", binaryMessenger: registrar.messenger())
    let instance = NowtStorePlugin()
    registrar.addMethodCallDelegate(instance, channel: channel)
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let arguments = call.arguments as? [String: Any]
    switch call.method {
    case "hasStoredSeed":
      respondInBackground(result) { try self.seedStore.hasStoredSeed() }
    case "storeSeed":
      guard let seed = arguments?["seed"] as? FlutterStandardTypedData else {
        return result(missingArgumentError(named: "seed"))
      }
      respondInBackground(result) {
        try self.seedStore.storeSeed(seed.data)
        return nil
      }
    case "readSeed":
      guard let promptReason = arguments?["promptReason"] as? String else {
        return result(missingArgumentError(named: "promptReason"))
      }
      respondInBackground(result) {
        FlutterStandardTypedData(
          bytes: try self.seedStore.readSeed(promptReason: promptReason))
      }
    case "wipeSeed":
      respondInBackground(result) {
        try self.seedStore.wipeSeed()
        return nil
      }
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // Keychain calls block, and readSeed blocks for the whole biometric
  // prompt, so none of them may run on the main thread.
  private func respondInBackground(
    _ result: @escaping FlutterResult, performing operation: @escaping () throws -> Any?
  ) {
    DispatchQueue.global(qos: .userInitiated).async {
      let reply: Any?
      do {
        reply = try operation()
      } catch let error as SeedStoreError {
        reply = FlutterError(code: error.rawValue, message: nil, details: nil)
      } catch {
        reply = FlutterError(
          code: SeedStoreError.keychainFailure.rawValue, message: "\(error)", details: nil)
      }
      DispatchQueue.main.async { result(reply) }
    }
  }

  private func missingArgumentError(named argumentName: String) -> FlutterError {
    FlutterError(code: "invalidArgument", message: "missing \(argumentName)", details: nil)
  }
}
