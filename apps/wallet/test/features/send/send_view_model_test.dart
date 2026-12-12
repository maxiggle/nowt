import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gno_dart/gno_dart.dart';
import 'package:gnowt_store/gnowt_store.dart';
import 'package:wallet/core/network/onyx_network.dart';
import 'package:wallet/features/send/view_model/send_view_model.dart';
import 'package:wallet/shared/utilities/hex_encoding.dart';

import '../../fakes.dart';
import '../../fixtures/test_account.dart';

const _recipientAddress = 'g1us8428u2a5satrlxzagqqa5m6vmuze025anjlj';

void main() {
  late FakeGnowtStore seedStore;
  late FakeGnoRpcClient rpcClient;
  late SendViewModel sendViewModel;

  setUp(() {
    seedStore = FakeGnowtStore()
      ..storedSeed = deriveSeedFromMnemonic(
        Uint8List.fromList(testMnemonic.codeUnits),
      );
    rpcClient = FakeGnoRpcClient();
    final privateKey = derivePrivateKeyFromSeed(seedStore.storedSeed!);
    sendViewModel = SendViewModel(
      publicKey: derivePublicKeyFromPrivateKey(privateKey),
      seedStore: seedStore,
      rpcClient: rpcClient,
    );
  });

  test(
    'reviewSend previews a Deposit and Withdraw through the vault',
    () async {
      await sendViewModel.reviewSend(
        recipientAddress: ' $_recipientAddress ',
        gnotAmountText: '1.5',
      );

      expect(sendViewModel.stage, SendStage.reviewing);
      final send = sendViewModel.pendingSend!;
      expect(send.recipientAddress, _recipientAddress);
      expect(send.amountInUgnot, 1500000);
      expect(send.remainingDailyLimitAfterSendInUgnot, 8500000);
      final [deposit, withdraw] = send.messages.cast<MsgCall>();
      expect(deposit.callerAddress, testAddress);
      expect(deposit.packagePath, vaultPackagePath);
      expect(deposit.functionName, 'Deposit');
      expect(deposit.sendInUgnot, 1500000);
      expect(withdraw.functionName, 'Withdraw');
      expect(withdraw.arguments, [_recipientAddress, '1500000']);
      expect(sendViewModel.fee!.gasFeeInUgnot, 1078);
    },
  );

  test('reviewSend rejects an address that is not g1 bech32', () async {
    await sendViewModel.reviewSend(
      recipientAddress: 'g1notanaddress',
      gnotAmountText: '1',
    );

    expect(sendViewModel.stage, SendStage.editing);
    expect(sendViewModel.errorMessage, isNotNull);
  });

  test('reviewSend rejects an address with one mistyped character', () async {
    await sendViewModel.reviewSend(
      recipientAddress: 'g1us8428u2a5satrlxzagqqa5m6vmuze025anjlk',
      gnotAmountText: '1',
    );

    expect(sendViewModel.stage, SendStage.editing);
    expect(sendViewModel.errorMessage, contains('typos'));
  });

  test('reviewSend rejects an amount it cannot parse', () async {
    await sendViewModel.reviewSend(
      recipientAddress: _recipientAddress,
      gnotAmountText: '1,5',
    );

    expect(sendViewModel.stage, SendStage.editing);
    expect(sendViewModel.errorMessage, isNotNull);
  });

  test('reviewSend rejects a zero amount', () async {
    await sendViewModel.reviewSend(
      recipientAddress: _recipientAddress,
      gnotAmountText: '0',
    );

    expect(sendViewModel.stage, SendStage.editing);
    expect(sendViewModel.errorMessage, isNotNull);
  });

  test('reviewSend stops at an unfunded account', () async {
    rpcClient.account = null;

    await sendViewModel.reviewSend(
      recipientAddress: _recipientAddress,
      gnotAmountText: '1',
    );

    expect(sendViewModel.stage, SendStage.editing);
    expect(sendViewModel.errorMessage, contains('faucet'));
  });

  test('reviewSend stops when the node serves another chain', () async {
    rpcClient.chainId = 'test11';

    await sendViewModel.reviewSend(
      recipientAddress: _recipientAddress,
      gnotAmountText: '1',
    );

    expect(sendViewModel.stage, SendStage.editing);
    expect(sendViewModel.errorMessage, contains('test11'));
  });

  test('reviewSend stops when onyx-1 cannot be reached', () async {
    rpcClient.nextRequestFailure = const RpcRequestException('offline');

    await sendViewModel.reviewSend(
      recipientAddress: _recipientAddress,
      gnotAmountText: '1',
    );

    expect(sendViewModel.stage, SendStage.editing);
    expect(sendViewModel.errorMessage, contains('could not reach onyx-1'));
    expect(rpcClient.simulatedMessages, isEmpty);
  });

  test('reviewSend stops without a vault', () async {
    rpcClient.vault = null;

    await sendViewModel.reviewSend(
      recipientAddress: _recipientAddress,
      gnotAmountText: '1',
    );

    expect(sendViewModel.stage, SendStage.editing);
    expect(sendViewModel.errorMessage, contains('no vault'));
    expect(rpcClient.simulatedMessages, isEmpty);
  });

  test('reviewSend stops above the daily limit without simulating', () async {
    rpcClient.vault = (balanceInUgnot: 0, remainingDailyLimitInUgnot: 2000000);

    await sendViewModel.reviewSend(
      recipientAddress: _recipientAddress,
      gnotAmountText: '2.000001',
    );

    expect(sendViewModel.stage, SendStage.editing);
    expect(sendViewModel.errorMessage, contains('send 2 GNOT more right now'));
    expect(sendViewModel.errorMessage, contains('24 hours'));
    expect(rpcClient.simulatedMessages, isEmpty);
  });

  test('reviewSend stops once the daily limit is used up', () async {
    rpcClient.vault = (balanceInUgnot: 0, remainingDailyLimitInUgnot: 0);

    await sendViewModel.reviewSend(
      recipientAddress: _recipientAddress,
      gnotAmountText: '0.1',
    );

    expect(sendViewModel.stage, SendStage.editing);
    expect(sendViewModel.errorMessage, contains('used all'));
    expect(rpcClient.simulatedMessages, isEmpty);
  });

  test('reviewSend stops without funds for the amount', () async {
    rpcClient.balances = [
      Coin(denomination: 'ugnot', amount: BigInt.from(400000)),
    ];

    await sendViewModel.reviewSend(
      recipientAddress: _recipientAddress,
      gnotAmountText: '1',
    );

    expect(sendViewModel.stage, SendStage.editing);
    expect(sendViewModel.errorMessage, contains('0.6 GNOT short'));
    expect(rpcClient.simulatedMessages, isEmpty);
  });

  test('reviewSend counts the storage deposit in the shortfall', () async {
    rpcClient
      ..requiredStorageDepositsInUgnot = [1000, 105000]
      ..balances = [Coin(denomination: 'ugnot', amount: BigInt.from(1100000))];

    await sendViewModel.reviewSend(
      recipientAddress: _recipientAddress,
      gnotAmountText: '1',
    );

    expect(sendViewModel.stage, SendStage.editing);
    expect(sendViewModel.errorMessage, contains('needs 1.107078 GNOT'));
    expect(sendViewModel.errorMessage, contains('holds 1.1 GNOT'));
    expect(sendViewModel.errorMessage, contains('0.007078 GNOT short'));
    expect(rpcClient.submittedTransactions, isEmpty);
  });

  test('reviewSend hides the node error when the simulation fails', () async {
    rpcClient.simulationFailure = const TransactionSimulationFailedException(
      errorType: '/std.InsufficientCoinsError',
      log:
          'Msg Traces:\n    0  /gnoroot/tm2/pkg/std/errors.go:110 - '
          'insufficient account funds; 88999999ugnot < 999000000000ugnot',
    );

    await sendViewModel.reviewSend(
      recipientAddress: _recipientAddress,
      gnotAmountText: '1',
    );

    expect(sendViewModel.stage, SendStage.editing);
    expect(sendViewModel.errorMessage, contains('onyx-1 would refuse'));
    expect(sendViewModel.errorMessage, isNot(contains('ugnot')));
  });

  test('a vault refusal reads without the realm message', () async {
    rpcClient.simulationFailure = const TransactionSimulationFailedException(
      errorType: '/vm.VMError',
      log:
          'Msg Traces:\n    0  /gnoroot/tm2/pkg/errors/errors.go:103 - '
          'VM panic: vault: amount is above what the daily limit allows; '
          'request a guardian-approved withdrawal',
    );

    await sendViewModel.reviewSend(
      recipientAddress: _recipientAddress,
      gnotAmountText: '1',
    );

    expect(sendViewModel.stage, SendStage.editing);
    expect(sendViewModel.errorMessage, contains('daily limit has left'));
    expect(sendViewModel.errorMessage, isNot(contains('vault:')));
  });

  test('approveAndSend prompts once, then broadcasts with the fee', () async {
    await sendViewModel.reviewSend(
      recipientAddress: _recipientAddress,
      gnotAmountText: '1.5',
    );

    await sendViewModel.approveAndSend();

    expect(seedStore.promptReasons, ['Send 1.5 GNOT']);
    expect(rpcClient.submittedTransactions, hasLength(1));
    expect(
      String.fromCharCodes(rpcClient.submittedTransactions.single),
      contains('1078ugnot'),
    );
    expect(sendViewModel.stage, SendStage.confirmed);
    expect(sendViewModel.confirmedTransaction!.blockHeight, 1234);
  });

  test(
    'approveAndSend broadcasts nothing when the prompt is cancelled',
    () async {
      await sendViewModel.reviewSend(
        recipientAddress: _recipientAddress,
        gnotAmountText: '1',
      );
      seedStore.nextPromptFailure = const BiometricCancelledException();

      await sendViewModel.approveAndSend();

      expect(rpcClient.submittedTransactions, isEmpty);
      expect(sendViewModel.stage, SendStage.reviewing);
      expect(sendViewModel.errorMessage, isNotNull);
    },
  );

  test(
    'approveAndSend shows the hash when no block confirms it in time',
    () async {
      rpcClient.isConfirmationSlow = true;
      await sendViewModel.reviewSend(
        recipientAddress: _recipientAddress,
        gnotAmountText: '1',
      );

      await sendViewModel.approveAndSend();

      expect(rpcClient.submittedTransactions, hasLength(1));
      expect(sendViewModel.stage, SendStage.reviewing);
      expect(sendViewModel.errorMessage, contains('AB01'));
    },
  );

  group('approveAndSend when onyx-1 stops answering', () {
    setUp(
      () => sendViewModel.reviewSend(
        recipientAddress: _recipientAddress,
        gnotAmountText: '1',
      ),
    );

    test('confirms a send whose submission was not answered', () async {
      rpcClient.nextSubmissionFailure = const RpcRequestException('timeout');

      await sendViewModel.approveAndSend();

      expect(rpcClient.submittedTransactions, hasLength(1));
      expect(sendViewModel.stage, SendStage.confirmed);
      expect(
        sendViewModel.confirmedTransaction!.transactionHash,
        computeTransactionHash(rpcClient.submittedTransactions.single),
      );
    });

    test('never says an unconfirmed send was not sent', () async {
      rpcClient
        ..nextSubmissionFailure = const RpcRequestException('timeout')
        ..nextConfirmationFailure = const RpcRequestException('timeout');

      await sendViewModel.approveAndSend();

      expect(sendViewModel.stage, SendStage.reviewing);
      expect(sendViewModel.errorMessage, isNot(contains('Not sent')));
      expect(sendViewModel.errorMessage, contains('may have gone through'));
      expect(
        sendViewModel.errorMessage,
        contains(
          encodeHexUppercase(
            computeTransactionHash(rpcClient.submittedTransactions.single),
          ),
        ),
      );
    });

    test('shows the hash when only the confirmation fails', () async {
      rpcClient.nextConfirmationFailure = const RpcRequestException('timeout');

      await sendViewModel.approveAndSend();

      expect(sendViewModel.errorMessage, contains('may have gone through'));
      expect(sendViewModel.errorMessage, contains('AB01'));
    });
  });
}
