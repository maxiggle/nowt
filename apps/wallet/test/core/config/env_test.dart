import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wallet/core/config/env.dart';

void main() {
  // The app reads the generated values, so an edit to .env.example alone
  // would silently leave it on the old vault or guardian.
  test('the generated settings match .env.example', () {
    final settings = File('.env.example').readAsLinesSync().where(
      (line) => line.isNotEmpty && !line.startsWith('#'),
    );

    expect(settings, [
      'RPC_URL=${Env.rpcUrl}',
      'CHAIN_ID=${Env.chainId}',
      'INDEXER_URL=${Env.indexerUrl}',
      'VAULT_PACKAGE_PATH=${Env.vaultPackagePath}',
      'VAULT_REALM_ADDRESS=${Env.vaultRealmAddress}',
      'VAULT_GUARDIAN_ADDRESS=${Env.vaultGuardianAddress}',
    ]);
  });
}
