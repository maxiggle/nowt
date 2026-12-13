import 'dart:math';
import 'dart:typed_data';

import 'package:kosmos_dart/src/address_derivation.dart';
import 'package:kosmos_dart/src/gno_rpc_client.dart';
import 'package:kosmos_dart/src/rpc_exceptions.dart';
import 'package:kosmos_dart/src/transaction.dart';

// The node's log for a message whose storage deposit is over its
// max_deposit, such as "msg:1,success:false,log:&fmt.wrapError{msg:\"...
// not enough deposit to cover the storage usage: requires 105000ugnot for
// 1050 bytes\"".
final _depositRequiredPattern = RegExp(
  r'msg:(\d+),success:false,log:[^\n]*requires (\d+)ugnot for \d+ bytes',
);
const _depositUnaffordableText = 'unable to transfer deposit';

/// Thrown when the signer holds less ugnot than a transaction sends, locks
/// as storage deposit and pays in fees, so the chain would refuse it.
/// Nothing was signed or sent.
///
/// ```dart
/// try {
///   await messages.estimateFundedTransaction(rpcClient, publicKey: publicKey);
/// } on InsufficientFundsException catch (exception) {
///   print('${exception.shortfallInUgnot} ugnot short');
/// }
/// ```
class InsufficientFundsException implements Exception {
  /// Creates the exception for a signer holding [balanceInUgnot] when the
  /// transaction needs [neededInUgnot].
  const InsufficientFundsException({
    required this.balanceInUgnot,
    required this.neededInUgnot,
    required this.isNeededAmountComplete,
  });

  /// What the signer holds.
  final int balanceInUgnot;

  /// What the transaction sends, locks as storage deposit and pays in fees,
  /// as far as the chain could measure it.
  final int neededInUgnot;

  /// Whether [neededInUgnot] counts everything. False when the balance ran
  /// out before the chain could measure the fee or every deposit, so the
  /// transaction needs at least [neededInUgnot].
  final bool isNeededAmountComplete;

  /// How much more the signer needs, at least.
  int get shortfallInUgnot => neededInUgnot - balanceInUgnot;

  @override
  String toString() =>
      'InsufficientFundsException: holds $balanceInUgnot ugnot, '
      'needs ${isNeededAmountComplete ? '' : 'at least '}'
      '$neededInUgnot ugnot';
}

/// A transaction's messages, ready to sign, with what it will cost the
/// signer.
///
/// ```dart
/// final funded = await messages.estimateFundedTransaction(
///   rpcClient,
///   publicKey: publicKey,
/// );
/// final transaction = Transaction(
///   messages: funded.messages,
///   fee: funded.fee,
/// );
/// ```
class FundedTransaction {
  /// Creates the estimate.
  const FundedTransaction({
    required this.messages,
    required this.fee,
    required this.storageDepositInUgnot,
  });

  /// The messages, each `MsgCall` capped at the storage deposit it needs,
  /// so the chain cannot lock more than [storageDepositInUgnot].
  final List<TransactionMessage> messages;

  /// The estimated gas and fee.
  final TransactionFee fee;

  /// What the chain locks from the signer for the realm state the calls
  /// add.
  final int storageDepositInUgnot;
}

/// Estimates what a transaction's messages cost and checks that the signer
/// can pay it, so an app stops before asking the user to approve.
extension FundedTransactionEstimation on List<TransactionMessage> {
  /// Measures the storage deposit of each `MsgCall` and estimates the fee,
  /// as [GnoRpcClient.estimateTransactionFee] does, for a transaction of
  /// these messages and [memo] signed by the owner of [publicKey]. Then
  /// checks that the signer holds what they send plus the deposits and the
  /// fee.
  ///
  /// The chain names a call's deposit only when it is over the call's
  /// `max_deposit`, so each call is simulated with a cap of 1 ugnot, raised
  /// to what the chain asks, until the simulation succeeds.
  ///
  /// ```dart
  /// final funded = await [
  ///   MsgCall(
  ///     callerAddress: address,
  ///     packagePath: 'gno.land/r/demo/counter',
  ///     functionName: 'Increment',
  ///   ),
  /// ].estimateFundedTransaction(rpcClient, publicKey: publicKey);
  /// print(funded.storageDepositInUgnot);
  /// ```
  ///
  /// Throws [InsufficientFundsException] if the signer holds too little,
  /// [TransactionSimulationFailedException] if the transaction would fail
  /// for another reason, [QueryRejectedException] if the node rejects a
  /// query, and [RpcRequestException] if a request fails.
  Future<FundedTransaction> estimateFundedTransaction(
    GnoRpcClient rpcClient, {
    required Uint8List publicKey,
    String memo = '',
  }) async {
    final balances = await rpcClient.fetchBalances(
      deriveAddressFromPublicKey(publicKey),
    );
    final balanceInUgnot = balances
        .where((coin) => coin.denomination == 'ugnot')
        .fold(BigInt.zero, (total, coin) => total + coin.amount)
        .toInt();
    final sentInUgnot = fold(
      0,
      (total, message) =>
          total +
          switch (message) {
            MsgSend(:final amountInUgnot) => amountInUgnot,
            MsgCall(:final sendInUgnot) => sendInUgnot,
          },
    );
    // Checked before simulating, since a simulation short of funds fails
    // with the node's error instead of a shortfall.
    _ensureBalanceCovers(
      sentInUgnot,
      balanceInUgnot,
      isNeededAmountComplete: false,
    );
    final storageDepositsInUgnot = List.filled(length, 0);
    int totalStorageDepositInUgnot() => storageDepositsInUgnot.fold(
      0,
      (total, depositInUgnot) => total + depositInUgnot,
    );
    while (true) {
      final cappedMessages = _capStorageDeposits(storageDepositsInUgnot);
      try {
        final fee = await rpcClient.estimateTransactionFee(
          cappedMessages,
          publicKey: publicKey,
          memo: memo,
        );
        _ensureBalanceCovers(
          sentInUgnot + totalStorageDepositInUgnot() + fee.gasFeeInUgnot,
          balanceInUgnot,
          isNeededAmountComplete: true,
        );
        return FundedTransaction(
          messages: cappedMessages,
          fee: fee,
          storageDepositInUgnot: totalStorageDepositInUgnot(),
        );
      } on TransactionSimulationFailedException catch (exception) {
        final depositRequired = _depositRequiredPattern.firstMatch(
          exception.log,
        );
        if (depositRequired != null) {
          final messageIndex = int.parse(depositRequired.group(1)!);
          final requiredInUgnot = int.parse(depositRequired.group(2)!);
          // Only a higher cap can get further; anything else would loop.
          if (requiredInUgnot <= storageDepositsInUgnot[messageIndex]) rethrow;
          storageDepositsInUgnot[messageIndex] = requiredInUgnot;
          continue;
        }
        if (exception.log.contains(_depositUnaffordableText)) {
          throw InsufficientFundsException(
            balanceInUgnot: balanceInUgnot,
            neededInUgnot: sentInUgnot + totalStorageDepositInUgnot(),
            isNeededAmountComplete: false,
          );
        }
        rethrow;
      }
    }
  }

  // A cap of 0 would mean none, so a call measured at 0 is capped at 1.
  List<TransactionMessage> _capStorageDeposits(
    List<int> storageDepositsInUgnot,
  ) => [
    for (final (index, message) in indexed)
      switch (message) {
        MsgSend() => message,
        MsgCall() => MsgCall(
          callerAddress: message.callerAddress,
          packagePath: message.packagePath,
          functionName: message.functionName,
          arguments: message.arguments,
          sendInUgnot: message.sendInUgnot,
          maxDepositInUgnot: max(storageDepositsInUgnot[index], 1),
        ),
      },
  ];
}

void _ensureBalanceCovers(
  int neededInUgnot,
  int balanceInUgnot, {
  required bool isNeededAmountComplete,
}) {
  if (balanceInUgnot < neededInUgnot) {
    throw InsufficientFundsException(
      balanceInUgnot: balanceInUgnot,
      neededInUgnot: neededInUgnot,
      isNeededAmountComplete: isNeededAmountComplete,
    );
  }
}
