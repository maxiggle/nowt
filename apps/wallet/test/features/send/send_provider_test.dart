import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kosmos_dart/kosmos_dart.dart';
import 'package:nowt_store/nowt_store.dart';
import 'package:wallet/core/config/env.dart';
import 'package:wallet/core/di/providers.dart';
import 'package:wallet/features/send/providers/send_provider.dart';
import 'package:wallet/features/send/providers/send_state.dart';
import 'package:wallet/features/wallet_setup/providers/wallet_setup_provider.dart';
import 'package:wallet/features/wallet_setup/providers/wallet_setup_state.dart';
import 'package:wallet/shared/utilities/hex_encoding.dart';

import '../../fakes.dart';
import '../../fixtures/test_account.dart';

const _recipientAddress = 'g1us8428u2a5satrlxzagqqa5m6vmuze025anjlj';
const _guardianAddress = 'g16pt0x30c0h04r42hnu37uwrprr7qmu67edsezg';

void main() {
  late FakeNowtStore seedStore;
  late FakeGnoRpcClient rpcClient;
  late ProviderContainer container;
  late ProviderSubscription<SendState> sendScreen;
  late SendNotifier sendNotifier;
  late SendRoute route;

  void openSendScreen(SendRoute openedRoute) {
    route = openedRoute;
    // Stands in for the send screen, which keeps the send alive.
    sendScreen = container.listen(sendProvider(route), (_, _) {});
    sendNotifier = container.read(sendProvider(route).notifier);
  }

  setUp(() {
    seedStore = FakeNowtStore()..storedSeed = deriveTestSeed();
    rpcClient = FakeGnoRpcClient();
    container = ProviderContainer.test(
      overrides: [
        seedStoreProvider.overrideWithValue(seedStore),
        rpcClientProvider.overrideWithValue(rpcClient),
        readyWalletProvider.overrideWithBuild(
          (_, _) => WalletReady(deriveTestPublicKey()),
        ),
      ],
    );
    openSendScreen(SendRoute.walletToRecipient);
  });

  SendState readSend() => container.read(sendProvider(route));
  SendEditing readEditing() => readSend() as SendEditing;
  SendReviewing readReviewing() => readSend() as SendReviewing;

  test('the wallet pays directly, without a vault', () async {
    rpcClient.vault = null;

    await sendNotifier.reviewSend(
      recipientAddress: ' $_recipientAddress ',
      gnotAmountText: '1.5',
    );

    final send = readReviewing().pendingSend;
    expect(send.recipientAddress, _recipientAddress);
    expect(send.remainingDailyLimitAfterSendInUgnot, isNull);
    expect(send.walletTotalInUgnot, 1501078);
    final message = send.messages.single as MsgSend;
    expect(message.fromAddress, testAddress);
    expect(message.toAddress, _recipientAddress);
    expect(message.amountInUgnot, 1500000);
  });

  group('from the vault', () {
    setUp(() {
      openSendScreen(SendRoute.vaultToRecipient);
      rpcClient
        ..vault = (
          balanceInUgnot: 5000000,
          remainingDailyLimitInUgnot: 2000000,
        )
        ..guardianshipsByOwner = {
          testAddress: const VaultGuardianship(
            guardianAddress: _guardianAddress,
            dailyLimitInUgnot: 2000000,
            pendingWithdrawals: [],
          ),
        };
    });

    test('withdraws to the recipient, and the wallet pays the costs', () async {
      rpcClient.requiredStorageDepositsInUgnot = [100000];

      await sendNotifier.reviewSend(
        recipientAddress: _recipientAddress,
        gnotAmountText: '1.5',
      );

      final send = readReviewing().pendingSend;
      expect(send.remainingDailyLimitAfterSendInUgnot, 500000);
      expect(send.walletTotalInUgnot, 101078);
      final withdraw = send.messages.single as MsgCall;
      expect(withdraw.packagePath, Env.vaultPackagePath);
      expect(withdraw.functionName, 'Withdraw');
      expect(withdraw.arguments, [_recipientAddress, '1500000']);
      expect(withdraw.sendInUgnot, 0);

      await sendNotifier.approveAndSend();
      expect(seedStore.promptReasons, ['Send 1.5 GNOT from your vault']);
    });

    test('stops without a vault', () async {
      rpcClient.vault = null;

      await sendNotifier.reviewSend(
        recipientAddress: _recipientAddress,
        gnotAmountText: '1',
      );

      expect(readEditing().errorMessage, contains('no vault'));
      expect(rpcClient.simulatedMessages, isEmpty);
    });

    test('stops above the daily limit without simulating', () async {
      await sendNotifier.reviewSend(
        recipientAddress: _recipientAddress,
        gnotAmountText: '2.000001',
      );

      expect(
        readEditing().errorMessage,
        'You cannot send past your daily limit of 2 GNOT. Ask your guardian '
        'for a larger transfer?',
      );
      expect(rpcClient.simulatedMessages, isEmpty);
    });

    test('says what is left once some of the limit is used', () async {
      rpcClient.vault = (
        balanceInUgnot: 5000000,
        remainingDailyLimitInUgnot: 500000,
      );

      await sendNotifier.reviewSend(
        recipientAddress: _recipientAddress,
        gnotAmountText: '1',
      );

      expect(
        readEditing().errorMessage,
        'You have 0.5 GNOT left of your daily limit of 2 GNOT. Ask your '
        'guardian for a larger transfer?',
      );
    });

    test('asks the guardian for a payment above the limit', () async {
      await sendNotifier.reviewSend(
        recipientAddress: _recipientAddress,
        gnotAmountText: '3',
      );
      expect(readEditing().canAskGuardian, isTrue);

      await sendNotifier.reviewSend(
        recipientAddress: _recipientAddress,
        gnotAmountText: '3',
        mayAskGuardian: true,
      );

      final send = readReviewing().pendingSend;
      expect(send.guardianAddress, _guardianAddress);
      expect(send.remainingDailyLimitAfterSendInUgnot, isNull);
      expect(send.walletTotalInUgnot, 1078);
      final request = send.messages.single as MsgCall;
      expect(request.functionName, 'RequestWithdrawal');
      expect(request.callerAddress, testAddress);
      expect(request.arguments, [_recipientAddress, '3000000']);
      expect(seedStore.promptReasons, isEmpty);

      await sendNotifier.approveAndSend();

      expect(readSend(), isA<SendConfirmed>());
      expect(seedStore.promptReasons, [
        'Ask your guardian to approve sending 3 GNOT',
      ]);
    });

    test('pays at once when the limit allows it after all', () async {
      await sendNotifier.reviewSend(
        recipientAddress: _recipientAddress,
        gnotAmountText: '1',
        mayAskGuardian: true,
      );

      final send = readReviewing().pendingSend;
      expect(send.guardianAddress, isNull);
      expect((send.messages.single as MsgCall).functionName, 'Withdraw');
    });

    test('offers no guardian for more than the vault holds', () async {
      await sendNotifier.reviewSend(
        recipientAddress: _recipientAddress,
        gnotAmountText: '6',
      );

      expect(readEditing().errorMessage, contains('only holds 5 GNOT'));
      expect(readEditing().canAskGuardian, isFalse);
    });

    test('stops once the daily limit is used up', () async {
      rpcClient.vault = (
        balanceInUgnot: 5000000,
        remainingDailyLimitInUgnot: 0,
      );

      await sendNotifier.reviewSend(
        recipientAddress: _recipientAddress,
        gnotAmountText: '0.1',
      );

      expect(
        readEditing().errorMessage,
        'You have used your daily limit of 2 GNOT. Ask your guardian to '
        'approve this transfer?',
      );
      expect(rpcClient.simulatedMessages, isEmpty);
    });

    test('stops above what the vault holds', () async {
      rpcClient.vault = (
        balanceInUgnot: 1000000,
        remainingDailyLimitInUgnot: 2000000,
      );

      await sendNotifier.reviewSend(
        recipientAddress: _recipientAddress,
        gnotAmountText: '1.5',
      );

      expect(readEditing().errorMessage, contains('only holds 1 GNOT'));
      expect(rpcClient.simulatedMessages, isEmpty);
    });

    test('a refusal reads without the realm message', () async {
      rpcClient.simulationFailure = const TransactionSimulationFailedException(
        errorType: '/vm.VMError',
        log:
            'Msg Traces:\n    0  /gnoroot/tm2/pkg/errors/errors.go:103 - '
            'VM panic: vault: amount is above what the daily limit allows; '
            'request a guardian-approved withdrawal',
      );

      await sendNotifier.reviewSend(
        recipientAddress: _recipientAddress,
        gnotAmountText: '1',
      );

      expect(readEditing().errorMessage, contains('past your daily limit'));
      expect(readEditing().errorMessage, isNot(contains('vault:')));
    });
  });

  test('adding to the vault deposits from the wallet', () async {
    openSendScreen(SendRoute.walletToVault);
    rpcClient.requiredStorageDepositsInUgnot = [1000];

    await sendNotifier.reviewSend(gnotAmountText: '1.5');

    final send = readReviewing().pendingSend;
    expect(send.recipientAddress, isNull);
    expect(send.walletTotalInUgnot, 1502078);
    final deposit = send.messages.single as MsgCall;
    expect(deposit.functionName, 'Deposit');
    expect(deposit.sendInUgnot, 1500000);

    await sendNotifier.approveAndSend();
    expect(seedStore.promptReasons, ['Add 1.5 GNOT to your vault']);
  });

  for (final sendingRoute in [
    SendRoute.walletToRecipient,
    SendRoute.vaultToRecipient,
  ]) {
    test("${sendingRoute.name} refuses the vault realm's address", () async {
      openSendScreen(sendingRoute);

      await sendNotifier.reviewSend(
        recipientAddress: Env.vaultRealmAddress,
        gnotAmountText: '1',
      );

      expect(readEditing().errorMessage, contains('is lost'));
      expect(rpcClient.simulatedMessages, isEmpty);
    });
  }

  test('reviewSend rejects an address that is not g1 bech32', () async {
    await sendNotifier.reviewSend(
      recipientAddress: 'g1notanaddress',
      gnotAmountText: '1',
    );

    expect(readEditing().errorMessage, isNotNull);
  });

  test('reviewSend rejects an address with one mistyped character', () async {
    await sendNotifier.reviewSend(
      recipientAddress: 'g1us8428u2a5satrlxzagqqa5m6vmuze025anjlk',
      gnotAmountText: '1',
    );

    expect(readEditing().errorMessage, contains('typos'));
  });

  test('reviewSend rejects an amount it cannot parse', () async {
    await sendNotifier.reviewSend(
      recipientAddress: _recipientAddress,
      gnotAmountText: '1,5',
    );

    expect(readEditing().errorMessage, isNotNull);
  });

  test('reviewSend rejects a zero amount', () async {
    await sendNotifier.reviewSend(
      recipientAddress: _recipientAddress,
      gnotAmountText: '0',
    );

    expect(readEditing().errorMessage, isNotNull);
  });

  test('reviewSend stops at an unfunded account', () async {
    rpcClient.account = null;

    await sendNotifier.reviewSend(
      recipientAddress: _recipientAddress,
      gnotAmountText: '1',
    );

    expect(readEditing().errorMessage, contains('faucet'));
  });

  test('reviewSend stops when the node serves another chain', () async {
    rpcClient.chainId = 'test11';

    await sendNotifier.reviewSend(
      recipientAddress: _recipientAddress,
      gnotAmountText: '1',
    );

    expect(readEditing().errorMessage, contains('test11'));
  });

  test('reviewSend stops when onyx-1 cannot be reached', () async {
    rpcClient.nextRequestFailure = const RpcRequestException('offline');

    await sendNotifier.reviewSend(
      recipientAddress: _recipientAddress,
      gnotAmountText: '1',
    );

    expect(readEditing().errorMessage, contains('Could not reach onyx-1'));
    expect(rpcClient.simulatedMessages, isEmpty);
  });

  test('reviewSend stops without funds for the amount', () async {
    rpcClient.balances = [
      Coin(denomination: 'ugnot', amount: BigInt.from(400000)),
    ];

    await sendNotifier.reviewSend(
      recipientAddress: _recipientAddress,
      gnotAmountText: '1',
    );

    expect(readEditing().errorMessage, contains('at least 0.6 GNOT more'));
    expect(rpcClient.simulatedMessages, isEmpty);
  });

  test('adding counts the storage deposit in the shortfall', () async {
    openSendScreen(SendRoute.walletToVault);
    rpcClient
      ..requiredStorageDepositsInUgnot = [106000]
      ..balances = [Coin(denomination: 'ugnot', amount: BigInt.from(1100000))];

    await sendNotifier.reviewSend(gnotAmountText: '1');

    expect(readEditing().errorMessage, contains('need 0.007078 GNOT more'));
    expect(rpcClient.submittedTransactions, isEmpty);
  });

  test('reviewSend hides the node error when the simulation fails', () async {
    rpcClient.simulationFailure = const TransactionSimulationFailedException(
      errorType: '/std.InsufficientCoinsError',
      log:
          'Msg Traces:\n    0  /gnoroot/tm2/pkg/std/errors.go:110 - '
          'insufficient account funds; 88999999ugnot < 999000000000ugnot',
    );

    await sendNotifier.reviewSend(
      recipientAddress: _recipientAddress,
      gnotAmountText: '1',
    );

    expect(readEditing().errorMessage, contains('would fail'));
    expect(readEditing().errorMessage, isNot(contains('ugnot')));
  });

  test('approveAndSend prompts once, then broadcasts with the fee', () async {
    await sendNotifier.reviewSend(
      recipientAddress: _recipientAddress,
      gnotAmountText: '1.5',
    );

    await sendNotifier.approveAndSend();

    expect(seedStore.promptReasons, ['Send 1.5 GNOT']);
    expect(rpcClient.submittedTransactions, hasLength(1));
    expect(
      String.fromCharCodes(rpcClient.submittedTransactions.single),
      contains('1078ugnot'),
    );
    expect(
      (readSend() as SendConfirmed).confirmedTransaction.blockHeight,
      1234,
    );
  });

  test('a second tap on approve does not send twice', () async {
    await sendNotifier.reviewSend(
      recipientAddress: _recipientAddress,
      gnotAmountText: '1.5',
    );

    await Future.wait([
      sendNotifier.approveAndSend(),
      sendNotifier.approveAndSend(),
    ]);

    expect(seedStore.promptReasons, hasLength(1));
    expect(rpcClient.submittedTransactions, hasLength(1));
  });

  test('an approved send goes on after its screen closes', () async {
    await sendNotifier.reviewSend(
      recipientAddress: _recipientAddress,
      gnotAmountText: '1.5',
    );

    final submissionAnswer = Completer<void>();
    rpcClient.submissionAnswer = submissionAnswer.future;

    final sending = sendNotifier.approveAndSend();
    sendScreen.close();
    await container.pump();
    expect(container.exists(sendProvider(route)), isFalse);
    submissionAnswer.complete();
    await sending;

    expect(rpcClient.submittedTransactions, hasLength(1));
  });

  test(
    'approveAndSend broadcasts nothing when the prompt is cancelled',
    () async {
      await sendNotifier.reviewSend(
        recipientAddress: _recipientAddress,
        gnotAmountText: '1',
      );
      seedStore.nextPromptFailure = const BiometricCancelledException();

      await sendNotifier.approveAndSend();

      expect(rpcClient.submittedTransactions, isEmpty);
      expect(readReviewing().errorMessage, isNotNull);
    },
  );

  test(
    'approveAndSend shows the hash when no block confirms it in time',
    () async {
      rpcClient.isConfirmationSlow = true;
      await sendNotifier.reviewSend(
        recipientAddress: _recipientAddress,
        gnotAmountText: '1',
      );

      await sendNotifier.approveAndSend();

      expect(rpcClient.submittedTransactions, hasLength(1));
      expect(readReviewing().unconfirmedMessage, contains('AB01'));
    },
  );

  group('approveAndSend when onyx-1 stops answering', () {
    setUp(
      () => sendNotifier.reviewSend(
        recipientAddress: _recipientAddress,
        gnotAmountText: '1',
      ),
    );

    test('confirms a send whose submission was not answered', () async {
      rpcClient.nextSubmissionFailure = const RpcRequestException('timeout');

      await sendNotifier.approveAndSend();

      expect(rpcClient.submittedTransactions, hasLength(1));
      expect(
        (readSend() as SendConfirmed).confirmedTransaction.transactionHash,
        computeTransactionHash(rpcClient.submittedTransactions.single),
      );
    });

    test('never says an unconfirmed send was not sent', () async {
      rpcClient
        ..nextSubmissionFailure = const RpcRequestException('timeout')
        ..nextConfirmationFailure = const RpcRequestException('timeout');

      await sendNotifier.approveAndSend();

      expect(readReviewing().errorMessage, isNull);
      expect(
        readReviewing().unconfirmedMessage,
        contains('may have gone through'),
      );
      expect(
        readReviewing().unconfirmedMessage,
        contains(
          encodeHexUppercase(
            computeTransactionHash(rpcClient.submittedTransactions.single),
          ),
        ),
      );
    });

    test('shows the hash when only the confirmation fails', () async {
      rpcClient.nextConfirmationFailure = const RpcRequestException('timeout');

      await sendNotifier.approveAndSend();

      expect(
        readReviewing().unconfirmedMessage,
        contains('may have gone through'),
      );
      expect(readReviewing().unconfirmedMessage, contains('AB01'));
    });
  });
}
