import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kosmos_dart/kosmos_dart.dart';
import 'package:nowt_store/nowt_store.dart';
import 'package:wallet/core/config/env.dart';
import 'package:wallet/core/di/providers.dart';
import 'package:wallet/features/vault_opening/providers/vault_opening_provider.dart';
import 'package:wallet/features/vault_opening/providers/vault_opening_state.dart';
import 'package:wallet/features/wallet_setup/providers/wallet_setup_provider.dart';

import '../../fakes.dart';
import '../../fixtures/test_account.dart';

const _guardianAddress = 'g1us8428u2a5satrlxzagqqa5m6vmuze025anjlj';

void main() {
  late FakeNowtStore seedStore;
  late FakeGnoRpcClient rpcClient;
  late ProviderContainer container;
  late VaultOpeningNotifier vaultOpening;

  setUp(() async {
    seedStore = FakeNowtStore()..storedSeed = deriveTestSeed();
    rpcClient = FakeGnoRpcClient()..vault = null;
    container = ProviderContainer.test(
      overrides: [
        seedStoreProvider.overrideWithValue(seedStore),
        backupRecordStorageProvider.overrideWithValue(
          FakeBackupRecordStorage(),
        ),
        publicKeyStorageProvider.overrideWithValue(
          FakePublicKeyStorage()..savedPublicKey = deriveTestPublicKey(),
        ),
        rpcClientProvider.overrideWithValue(rpcClient),
      ],
    )..read(walletSetupProvider);
    await pumpEventQueue();
    container.listen(vaultOpeningProvider, (_, _) {});
    vaultOpening = container.read(vaultOpeningProvider.notifier);
  });

  VaultOpeningState readOpening() => container.read(vaultOpeningProvider);
  String? readLimitError() =>
      (readOpening() as VaultLimitChoosing).errorMessage;
  VaultReviewing readReview() => readOpening() as VaultReviewing;

  test('opens a vault with the chosen limit after one approval', () async {
    rpcClient.requiredStorageDepositsInUgnot = [345000];

    await vaultOpening.reviewVault('50', guardianAddress: _guardianAddress);

    final vault = readReview().pendingVault;
    expect(vault.dailyLimitInUgnot, 50000000);
    expect(vault.guardianAddress, _guardianAddress);
    expect(vault.storageDepositInUgnot, 345000);
    final openVault = vault.messages.single as MsgCall;
    expect(openVault.functionName, 'OpenVault');
    expect(openVault.callerAddress, testAddress);
    expect(openVault.arguments, [_guardianAddress, '50000000']);
    expect(openVault.maxDepositInUgnot, 345000);
    expect(seedStore.promptReasons, isEmpty);

    await [vaultOpening.approveAndOpen(), vaultOpening.approveAndOpen()].wait;

    expect(readOpening(), isA<VaultOpened>());
    expect(seedStore.promptReasons, [
      'Open your vault, limited to 50 GNOT a day',
    ]);
    expect(rpcClient.submittedTransactions, hasLength(1));
  });

  for (final limit in ['', '0', '0.0', '-5', 'ten', '99999999999999999999']) {
    test('refuses "$limit" as a limit', () async {
      await vaultOpening.reviewVault(limit, guardianAddress: _guardianAddress);

      expect(readLimitError(), contains('above 0'));
      expect(rpcClient.simulatedMessages, isEmpty);
    });
  }

  for (final (guardianAddress, problem) in [
    ('', "guardian's g1 address"),
    ('g1us8428u2a5satrlxzagqqa5m6vmuze025anjlk', 'typos'),
    (testAddress, 'your own guardian'),
    (Env.vaultRealmAddress, 'cannot guard itself'),
  ]) {
    test('refuses "$guardianAddress" as a guardian', () async {
      await vaultOpening.reviewVault('10', guardianAddress: guardianAddress);

      expect(readLimitError(), contains(problem));
      expect(rpcClient.simulatedMessages, isEmpty);
    });
  }

  test('finds a vault that is already open without signing', () async {
    rpcClient.vault = (balanceInUgnot: 0, remainingDailyLimitInUgnot: 0);

    await vaultOpening.reviewVault('10', guardianAddress: _guardianAddress);

    expect(readOpening(), isA<VaultOpened>());
    expect(seedStore.promptReasons, isEmpty);
  });

  test('says how much GNOT is missing', () async {
    rpcClient.balances = [
      Coin(denomination: 'ugnot', amount: BigInt.from(1000)),
    ];

    await vaultOpening.reviewVault('10', guardianAddress: _guardianAddress);

    expect(readLimitError(), contains('need 0.000078 GNOT more'));
  });

  test('points an address with no account to the faucet', () async {
    rpcClient.account = null;

    await vaultOpening.reviewVault('10', guardianAddress: _guardianAddress);

    expect(readLimitError(), contains('faucet'));
  });

  test('says when the node serves another network', () async {
    rpcClient.chainId = 'test-1';

    await vaultOpening.reviewVault('10', guardianAddress: _guardianAddress);

    expect(readLimitError(), contains('test-1'));
  });

  test('a cancelled approval can be given again', () async {
    await vaultOpening.reviewVault('10', guardianAddress: _guardianAddress);
    seedStore.nextPromptFailure = const BiometricCancelledException();
    await vaultOpening.approveAndOpen();
    expect(readReview().errorMessage, contains('cancelled'));
    expect(rpcClient.submittedTransactions, isEmpty);

    await vaultOpening.approveAndOpen();

    expect(readOpening(), isA<VaultOpened>());
  });

  test('finds a vault that was confirmed late', () async {
    rpcClient.isConfirmationSlow = true;
    await vaultOpening.reviewVault('10', guardianAddress: _guardianAddress);
    await vaultOpening.approveAndOpen();
    expect(readLimitError(), contains('not confirmed'));
    rpcClient.vault = (balanceInUgnot: 0, remainingDailyLimitInUgnot: 0);

    await vaultOpening.reviewVault('10', guardianAddress: _guardianAddress);

    expect(readOpening(), isA<VaultOpened>());
    expect(rpcClient.submittedTransactions, hasLength(1));
  });

  test('a lost connection after signing is not called unopened', () async {
    await vaultOpening.reviewVault('10', guardianAddress: _guardianAddress);
    rpcClient.nextConfirmationFailure = const RpcRequestException('offline');

    await vaultOpening.approveAndOpen();

    expect(readLimitError(), contains('not confirmed'));
  });
}
