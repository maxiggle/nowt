import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kosmos_dart/kosmos_dart.dart';
import 'package:nowt_store/nowt_store.dart';
import 'package:wallet/core/di/providers.dart';
import 'package:wallet/features/guardian/providers/request_answer_provider.dart';
import 'package:wallet/features/guardian/providers/request_answer_state.dart';
import 'package:wallet/features/guardian/providers/withdrawal_requests_provider.dart';
import 'package:wallet/features/wallet_setup/providers/wallet_setup_provider.dart';
import 'package:wallet/features/wallet_setup/providers/wallet_setup_state.dart';

import '../../fakes.dart';
import '../../fixtures/test_account.dart';

const _friendAddress = 'g16pt0x30c0h04r42hnu37uwrprr7qmu67edsezg';
const _recipientAddress = 'g1us8428u2a5satrlxzagqqa5m6vmuze025anjlj';

void main() {
  late FakeNowtStore seedStore;
  late FakeGnoRpcClient rpcClient;
  late FakeGuardedVaultClient guardedVaultClient;
  late ProviderContainer container;

  final pendingWithdrawal = PendingVaultWithdrawal(
    id: 3,
    recipientAddress: _recipientAddress,
    amountInUgnot: 50000000,
    requestedAt: DateTime.utc(2026, 12, 13),
  );
  VaultGuardianship guardedBy(
    String guardianAddress, {
    bool isRequestWaiting = true,
  }) => VaultGuardianship(
    guardianAddress: guardianAddress,
    dailyLimitInUgnot: 10000000,
    pendingWithdrawals: [if (isRequestWaiting) pendingWithdrawal],
  );

  setUp(() {
    seedStore = FakeNowtStore()..storedSeed = deriveTestSeed();
    rpcClient = FakeGnoRpcClient()
      ..guardianshipsByOwner = {
        testAddress: guardedBy(_friendAddress),
        _friendAddress: guardedBy(testAddress),
      };
    guardedVaultClient = FakeGuardedVaultClient()
      ..ownerAddresses = {_friendAddress};
    container = ProviderContainer.test(
      overrides: [
        seedStoreProvider.overrideWithValue(seedStore),
        rpcClientProvider.overrideWithValue(rpcClient),
        guardedVaultClientProvider.overrideWithValue(guardedVaultClient),
        readyWalletProvider.overrideWithBuild(
          (_, _) => WalletReady(deriveTestPublicKey()),
        ),
      ],
    );
  });

  const approval = (
    ownerAddress: _friendAddress,
    withdrawalId: 3,
    answer: RequestAnswer.approve,
  );
  const cancellation = (
    ownerAddress: testAddress,
    withdrawalId: 3,
    answer: RequestAnswer.cancel,
  );

  Future<RequestAnswerNotifier> openRequest(AnsweredRequest request) async {
    // Stands in for the screen, which keeps the answer alive.
    container.listen(requestAnswerProvider(request), (_, _) {});
    await pumpEventQueue();
    return container.read(requestAnswerProvider(request).notifier);
  }

  RequestReviewing readReview(AnsweredRequest request) =>
      container.read(requestAnswerProvider(request)) as RequestReviewing;
  String readCheckError(AnsweredRequest request) =>
      (container.read(requestAnswerProvider(request)) as RequestCheckFailed)
          .errorMessage;

  test('lists what waits for the user and what they wait for', () async {
    final guarded = await container.read(
      guardedWithdrawalRequestsProvider.future,
    );
    final own = await container.read(ownWithdrawalRequestsProvider.future);

    expect(guarded.single.ownerAddress, _friendAddress);
    expect(guarded.single.withdrawal.amountInUgnot, 50000000);
    expect(own.single.ownerAddress, testAddress);
    expect(own.single.guardianAddress, _friendAddress);
  });

  test('leaves out a vault that has another guardian by now', () async {
    rpcClient.guardianshipsByOwner = {
      _friendAddress: guardedBy(_recipientAddress),
    };

    expect(
      await container.read(guardedWithdrawalRequestsProvider.future),
      isEmpty,
    );
  });

  test('the guardian approves after one biometric prompt', () async {
    final answer = await openRequest(approval);

    final pendingAnswer = readReview(approval).pendingAnswer;
    expect(
      pendingAnswer.request.withdrawal.recipientAddress,
      _recipientAddress,
    );
    expect(pendingAnswer.walletTotalInUgnot, 1078);
    final message = pendingAnswer.messages.single as MsgCall;
    expect(message.functionName, 'ApproveWithdrawal');
    expect(message.callerAddress, testAddress);
    expect(message.arguments, [_friendAddress, '3']);
    expect(seedStore.promptReasons, isEmpty);

    await [answer.approveAndSubmit(), answer.approveAndSubmit()].wait;

    expect(
      container.read(requestAnswerProvider(approval)),
      isA<RequestAnswered>(),
    );
    expect(seedStore.promptReasons, [
      "Approve 50 GNOT from someone else's vault",
    ]);
    expect(rpcClient.submittedTransactions, hasLength(1));
  });

  test('the owner takes a request back', () async {
    final answer = await openRequest(cancellation);
    final message =
        readReview(cancellation).pendingAnswer.messages.single as MsgCall;
    expect(message.functionName, 'CancelWithdrawal');
    expect(message.callerAddress, testAddress);
    expect(message.arguments, ['3']);

    await answer.approveAndSubmit();

    expect(seedStore.promptReasons, ['Cancel your request to send 50 GNOT']);
    expect(rpcClient.submittedTransactions, hasLength(1));
  });

  test('refuses a request that was answered already', () async {
    rpcClient.guardianshipsByOwner = {
      _friendAddress: guardedBy(testAddress, isRequestWaiting: false),
    };

    await openRequest(approval);

    expect(readCheckError(approval), contains('already approved or cancelled'));
    expect(rpcClient.simulatedMessages, isEmpty);
  });

  test('refuses to approve for a vault the user does not guard', () async {
    rpcClient.guardianshipsByOwner = {
      _friendAddress: guardedBy(_recipientAddress),
    };

    await openRequest(approval);

    expect(readCheckError(approval), contains('no longer the guardian'));
    expect(rpcClient.simulatedMessages, isEmpty);
  });

  test('says when the vault holds too little, without realm text', () async {
    rpcClient.simulationFailure = const TransactionSimulationFailedException(
      errorType: '/vm.VMError',
      log:
          'Msg Traces:\n    0  /gnoroot/tm2/pkg/errors/errors.go:103 - '
          'VM panic: vault: balance is too low',
    );

    await openRequest(approval);

    expect(readCheckError(approval), contains('does not hold enough'));
    expect(readCheckError(approval), isNot(contains('vault:')));
  });

  test('a failed check can be tried again', () async {
    rpcClient.chainId = 'test-1';
    final answer = await openRequest(approval);
    expect(readCheckError(approval), contains('test-1'));

    rpcClient.chainId = 'onyx-1';
    await answer.checkRequest();

    expect(readReview(approval).errorMessage, isNull);
  });

  test('a cancelled approval can be given again', () async {
    final answer = await openRequest(approval);
    seedStore.nextPromptFailure = const BiometricCancelledException();
    await answer.approveAndSubmit();
    expect(readReview(approval).errorMessage, contains('cancelled'));
    expect(rpcClient.submittedTransactions, isEmpty);

    await answer.approveAndSubmit();

    expect(
      container.read(requestAnswerProvider(approval)),
      isA<RequestAnswered>(),
    );
  });

  test('a lost connection after signing is not called unsent', () async {
    final answer = await openRequest(approval);
    rpcClient.nextConfirmationFailure = const RpcRequestException('offline');

    await answer.approveAndSubmit();

    expect(
      readReview(approval).unconfirmedMessage,
      allOf(contains('may have gone through'), contains('AB01')),
    );
  });
}
