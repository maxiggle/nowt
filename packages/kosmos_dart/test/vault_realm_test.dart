import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kosmos_dart/kosmos_dart.dart';
import 'package:test/test.dart';

import 'gno_rpc_client_test.dart' show rpcUrl;
import 'vault_realm_responses.dart';

const vaultPackagePath =
    'gno.land/r/g16pt0x30c0h04r42hnu37uwrprr7qmu67edsezg/vault/v1';
const ownerAddress = 'g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5';
const guardianAddress = 'g16pt0x30c0h04r42hnu37uwrprr7qmu67edsezg';
const recipientAddress = 'g1us8428u2a5satrlxzagqqa5m6vmuze025anjlj';

// Answers each vm/qeval as onyx-1 did for test1, or for an owner with no
// vault when [hasVault] is false, and records each expression.
(GnoRpcClient, List<String>) createClientAnsweringLikeOnyx({
  bool hasVault = true,
}) {
  final expressions = <String>[];
  final httpClient = MockClient((request) async {
    final requestBody = jsonDecode(request.body) as Map<String, Object?>;
    final parameters = requestBody['params']! as Map<String, Object?>;
    final expression = utf8
        .decode(base64.decode(parameters['data']! as String))
        .substring('$vaultPackagePath.'.length);
    expressions.add(expression);
    return http.Response(switch (expression) {
      _ when !hasVault => vaultNotFoundResponse,
      'BalanceInUgnot("$ownerAddress")' => vaultBalanceResponse,
      _ => vaultRemainingDailyLimitResponse,
    }, 200);
  });
  return (GnoRpcClient(rpcUrl, httpClient: httpClient), expressions);
}

void main() {
  group('fetchVault', () {
    test('reads the balance and what the daily limit has left', () async {
      final (client, expressions) = createClientAnsweringLikeOnyx();

      final vault = await client.fetchVault(vaultPackagePath, ownerAddress);

      expect(vault!.balanceInUgnot, 0);
      expect(vault.remainingDailyLimitInUgnot, 9289990);
      expect(expressions, [
        'BalanceInUgnot("$ownerAddress")',
        'RemainingDailyLimitInUgnot("$ownerAddress")',
      ]);
    });

    test('returns null for an owner with no vault', () async {
      final (client, _) = createClientAnsweringLikeOnyx(hasVault: false);

      expect(await client.fetchVault(vaultPackagePath, ownerAddress), isNull);
    });

    test('rejects a malformed address before querying', () async {
      final (client, expressions) = createClientAnsweringLikeOnyx();

      await expectLater(
        client.fetchVault(vaultPackagePath, 'g1") + Evil("'),
        throwsA(isA<InvalidAddressException>()),
      );
      expect(expressions, isEmpty);
    });
  });

  group('fetchVaultGuardianship', () {
    (GnoRpcClient, List<String>) createClientRendering(String response) {
      final queries = <String>[];
      final httpClient = MockClient((request) async {
        final requestBody = jsonDecode(request.body) as Map<String, Object?>;
        final parameters = requestBody['params']! as Map<String, Object?>;
        queries.add(
          utf8.decode(base64.decode(parameters['data']! as String)),
        );
        return http.Response(response, 200);
      });
      return (GnoRpcClient(rpcUrl, httpClient: httpClient), queries);
    }

    test('reads the guardian when nothing waits for them', () async {
      final (client, queries) = createClientRendering(renderedVaultResponse);

      final guardianship = await client.fetchVaultGuardianship(
        vaultPackagePath,
        ownerAddress,
      );

      expect(guardianship!.guardianAddress, guardianAddress);
      expect(guardianship.dailyLimitInUgnot, 10000000);
      expect(guardianship.pendingWithdrawals, isEmpty);
      expect(queries, ['$vaultPackagePath:$ownerAddress']);
    });

    test('reads each withdrawal that waits', () async {
      final (client, _) = createClientRendering(
        encodeRenderResponse(renderedVaultWithPendingWithdrawals),
      );

      final guardianship = await client.fetchVaultGuardianship(
        vaultPackagePath,
        ownerAddress,
      );

      final [first, second] = guardianship!.pendingWithdrawals;
      expect(first.id, 1);
      expect(first.recipientAddress, recipientAddress);
      expect(first.amountInUgnot, 50000000);
      expect(second.id, 3);
      expect(second.recipientAddress, guardianAddress);
      expect(second.amountInUgnot, 12500000);
      expect(first.requestedAt.isUtc, isTrue);
    });

    test('returns null for an owner with no vault', () async {
      final (client, _) = createClientRendering(
        renderedVaultNotFoundResponse,
      );

      expect(
        await client.fetchVaultGuardianship(vaultPackagePath, ownerAddress),
        isNull,
      );
    });

    test('refuses a page that is not a vault', () async {
      final (client, _) = createClientRendering(
        encodeRenderResponse('# Counter\n\n3\n'),
      );

      await expectLater(
        client.fetchVaultGuardianship(vaultPackagePath, ownerAddress),
        throwsFormatException,
      );
    });

    test('rejects a malformed address before querying', () async {
      final (client, queries) = createClientRendering(renderedVaultResponse);

      await expectLater(
        client.fetchVaultGuardianship(vaultPackagePath, 'g1nope'),
        throwsA(isA<InvalidAddressException>()),
      );
      expect(queries, isEmpty);
    });
  });

  test('readVaultRefusal names why the realm refused', () {
    expect(
      readVaultRefusal(
        'vault: amount is above what the daily limit allows; '
        'request a guardian-approved withdrawal',
      ),
      VaultRefusal.dailyLimitExceeded,
    );
    expect(
      readVaultRefusal('vault: this address has no vault'),
      VaultRefusal.vaultNotFound,
    );
    expect(
      readVaultRefusal('vault: balance is too low'),
      VaultRefusal.insufficientBalance,
    );
    expect(
      readVaultRefusal('vault: no pending withdrawal with this id'),
      VaultRefusal.withdrawalNotFound,
    );
    expect(
      readVaultRefusal("vault: only the vault's guardian can approve"),
      VaultRefusal.notGuardian,
    );
    expect(readVaultRefusal('vault: amount must be positive'), isNull);
  });

  test('buildOpenVaultCall calls OpenVault with the guardian and limit', () {
    final openVault = buildOpenVaultCall(
      packagePath: vaultPackagePath,
      ownerAddress: ownerAddress,
      guardianAddress: guardianAddress,
      dailyLimitInUgnot: 10000000,
    );

    expect(openVault.callerAddress, ownerAddress);
    expect(openVault.packagePath, vaultPackagePath);
    expect(openVault.functionName, 'OpenVault');
    expect(openVault.arguments, [guardianAddress, '10000000']);
    expect(openVault.sendInUgnot, 0);
  });

  test('buildVaultDepositCall sends the amount to the realm', () {
    final deposit = buildVaultDepositCall(
      packagePath: vaultPackagePath,
      ownerAddress: ownerAddress,
      amountInUgnot: 1500000,
    );

    expect(deposit.callerAddress, ownerAddress);
    expect(deposit.packagePath, vaultPackagePath);
    expect(deposit.functionName, 'Deposit');
    expect(deposit.arguments, isEmpty);
    expect(deposit.sendInUgnot, 1500000);
  });

  test('buildVaultWithdrawCall names the recipient and sends nothing', () {
    final withdraw = buildVaultWithdrawCall(
      packagePath: vaultPackagePath,
      ownerAddress: ownerAddress,
      recipientAddress: recipientAddress,
      amountInUgnot: 1500000,
    );

    expect(withdraw.callerAddress, ownerAddress);
    expect(withdraw.packagePath, vaultPackagePath);
    expect(withdraw.functionName, 'Withdraw');
    expect(withdraw.arguments, [recipientAddress, '1500000']);
    expect(withdraw.sendInUgnot, 0);
  });

  test('buildVaultWithdrawalRequestCall asks for the payment', () {
    final request = buildVaultWithdrawalRequestCall(
      packagePath: vaultPackagePath,
      ownerAddress: ownerAddress,
      recipientAddress: recipientAddress,
      amountInUgnot: 50000000,
    );

    expect(request.callerAddress, ownerAddress);
    expect(request.packagePath, vaultPackagePath);
    expect(request.functionName, 'RequestWithdrawal');
    expect(request.arguments, [recipientAddress, '50000000']);
    expect(request.sendInUgnot, 0);
  });

  test('buildVaultWithdrawalCancellationCall names the withdrawal', () {
    final cancellation = buildVaultWithdrawalCancellationCall(
      packagePath: vaultPackagePath,
      ownerAddress: ownerAddress,
      withdrawalId: 3,
    );

    expect(cancellation.callerAddress, ownerAddress);
    expect(cancellation.packagePath, vaultPackagePath);
    expect(cancellation.functionName, 'CancelWithdrawal');
    expect(cancellation.arguments, ['3']);
    expect(cancellation.sendInUgnot, 0);
  });

  test('buildVaultWithdrawalApprovalCall is signed by the guardian', () {
    final approval = buildVaultWithdrawalApprovalCall(
      packagePath: vaultPackagePath,
      guardianAddress: guardianAddress,
      ownerAddress: ownerAddress,
      withdrawalId: 3,
    );

    expect(approval.callerAddress, guardianAddress);
    expect(approval.packagePath, vaultPackagePath);
    expect(approval.functionName, 'ApproveWithdrawal');
    expect(approval.arguments, [ownerAddress, '3']);
    expect(approval.sendInUgnot, 0);
  });

  test('buildVaultSendCalls deposits the amount, then withdraws it', () {
    final [deposit, withdraw] = buildVaultSendCalls(
      packagePath: vaultPackagePath,
      ownerAddress: ownerAddress,
      recipientAddress: recipientAddress,
      amountInUgnot: 1500000,
    );

    expect(deposit.functionName, 'Deposit');
    expect(deposit.sendInUgnot, 1500000);
    expect(deposit.arguments, isEmpty);
    expect(withdraw.functionName, 'Withdraw');
    expect(withdraw.sendInUgnot, 0);
    expect(withdraw.arguments, [recipientAddress, '1500000']);
  });
}
