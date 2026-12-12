import 'package:envied/envied.dart';

part 'env.g.dart';

/// The network settings in `.env`; `.env.example` describes each one.
@Envied(path: '.env', useConstantCase: true)
abstract final class Env {
  @EnviedField()
  static const String rpcUrl = _Env.rpcUrl;

  @EnviedField()
  static const String chainId = _Env.chainId;

  @EnviedField()
  static const String indexerUrl = _Env.indexerUrl;

  @EnviedField()
  static const String vaultPackagePath = _Env.vaultPackagePath;

  @EnviedField()
  static const String vaultRealmAddress = _Env.vaultRealmAddress;

  @EnviedField()
  static const String vaultGuardianAddress = _Env.vaultGuardianAddress;
}
