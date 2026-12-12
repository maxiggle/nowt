import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gno_dart/gno_dart.dart';
import 'package:gnowt_store/gnowt_store.dart';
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

void main() {
  late FakeGnowtStore seedStore;
  late FakeGnoRpcClient rpcClient;
  late ProviderContainer container;
  late ProviderSubscription<SendState> sendScreen;
  late SendNotifier sendNotifier;

  setUp(() {
    seedStore = FakeGnowtStore()..storedSeed = deriveTestSeed();
    rpcClient = FakeGnoRpcClient();
    container = ProviderContainer.test(
      overrides: [
        seedStoreProvider.overrideWithValue(seedStore),
        rpcClientProvider.overrideWithValue(rpcClient),
        readyWalletProvider.overrideWithValue(
          WalletReady(deriveTestPublicKey()),
        ),
      ],
    );
    // Stands in for the send screen, which keeps the send alive.
    sendScreen = container.listen(sendProvider, (_, _) {});
    sendNotifier = container.read(sendProvider.notifier);
  });

  SendState readSend() => container.read(sendProvider);
  SendEditing readEditing() => readSend() as SendEditing;
  SendReviewing readReviewing() => readSend() as SendReviewing;

  test(
    'reviewSend previews a Deposit and Withdraw through the vault',
    () async {
      await sendNotifier.reviewSend(
        recipientAddress: ' $_recipientAddress ',
        gnotAmountText: '1.5',
      );

      final send = readReviewing().pendingSend;
      expect(send.senderAddress, testAddress);
      expect(send.recipientAddress, _recipientAddress);
      expect(send.amountInUgnot, 1500000);
      expect(send.remainingDailyLimitAfterSendInUgnot, 8500000);
      final [deposit, withdraw] = send.messages.cast<MsgCall>();
      expect(deposit.callerAddress, testAddress);
      expect(deposit.packagePath, Env.vaultPackagePath);
      expect(deposit.functionName, 'Deposit');
      expect(deposit.sendInUgnot, 1500000);
      expect(withdraw.functionName, 'Withdraw');
      expect(withdraw.arguments, [_recipientAddress, '1500000']);
      expect(send.fee.gasFeeInUgnot, 1078);
    },
  );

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

    expect(readEditing().errorMessage, contains('could not reach onyx-1'));
    expect(rpcClient.simulatedMessages, isEmpty);
  });

  test('reviewSend stops without a vault', () async {
    rpcClient.vault = null;

    await sendNotifier.reviewSend(
      recipientAddress: _recipientAddress,
      gnotAmountText: '1',
    );

    expect(readEditing().errorMessage, contains('no vault'));
    expect(rpcClient.simulatedMessages, isEmpty);
  });

  test('reviewSend stops above the daily limit without simulating', () async {
    rpcClient.vault = (balanceInUgnot: 0, remainingDailyLimitInUgnot: 2000000);

    await sendNotifier.reviewSend(
      recipientAddress: _recipientAddress,
      gnotAmountText: '2.000001',
    );

    expect(readEditing().errorMessage, contains('send 2 GNOT more right now'));
    expect(readEditing().errorMessage, contains('24 hours'));
    expect(rpcClient.simulatedMessages, isEmpty);
  });

  test('reviewSend stops once the daily limit is used up', () async {
    rpcClient.vault = (balanceInUgnot: 0, remainingDailyLimitInUgnot: 0);

    await sendNotifier.reviewSend(
      recipientAddress: _recipientAddress,
      gnotAmountText: '0.1',
    );

    expect(readEditing().errorMessage, contains('used all'));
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

    expect(readEditing().errorMessage, contains('0.6 GNOT short'));
    expect(rpcClient.simulatedMessages, isEmpty);
  });

  test('reviewSend counts the storage deposit in the shortfall', () async {
    rpcClient
      ..requiredStorageDepositsInUgnot = [1000, 105000]
      ..balances = [Coin(denomination: 'ugnot', amount: BigInt.from(1100000))];

    await sendNotifier.reviewSend(
      recipientAddress: _recipientAddress,
      gnotAmountText: '1',
    );

    expect(readEditing().errorMessage, contains('needs 1.107078 GNOT'));
    expect(readEditing().errorMessage, contains('holds 1.1 GNOT'));
    expect(readEditing().errorMessage, contains('0.007078 GNOT short'));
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

    expect(readEditing().errorMessage, contains('onyx-1 would refuse'));
    expect(readEditing().errorMessage, isNot(contains('ugnot')));
  });

  test('a vault refusal reads without the realm message', () async {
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

    expect(readEditing().errorMessage, contains('daily limit has left'));
    expect(readEditing().errorMessage, isNot(contains('vault:')));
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
    expect(container.exists(sendProvider), isFalse);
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
      expect(readReviewing().errorMessage, contains('AB01'));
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

      expect(readReviewing().errorMessage, isNot(contains('Not sent')));
      expect(readReviewing().errorMessage, contains('may have gone through'));
      expect(
        readReviewing().errorMessage,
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

      expect(readReviewing().errorMessage, contains('may have gone through'));
      expect(readReviewing().errorMessage, contains('AB01'));
    });
  });
}
