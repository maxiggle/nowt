import 'package:kosmos_dart/kosmos_dart.dart';
import 'package:wallet/features/guardian/models/withdrawal_request.dart';

/// What can end a request: its guardian approves it, or its owner takes it
/// back.
enum RequestAnswer { approve, cancel }

/// Names the request a screen answers, and how.
typedef AnsweredRequest = ({
  String ownerAddress,
  int withdrawalId,
  RequestAnswer answer,
});

/// Where answering a request is: checking it, reviewing it, or confirmed.
sealed class RequestAnswerState {
  const RequestAnswerState();
}

class RequestChecking extends RequestAnswerState {
  const RequestChecking();
}

class RequestCheckFailed extends RequestAnswerState {
  const RequestCheckFailed(this.errorMessage);

  final String errorMessage;
}

class RequestReviewing extends RequestAnswerState {
  const RequestReviewing(
    this.pendingAnswer, {
    this.isSubmitting = false,
    this.errorMessage,
    this.unconfirmedMessage,
  });

  final PendingAnswer pendingAnswer;
  final bool isSubmitting;
  final String? errorMessage;

  /// Names the transaction to look up when it may have gone through.
  final String? unconfirmedMessage;
}

class RequestAnswered extends RequestAnswerState {
  const RequestAnswered(this.request, this.confirmedTransaction);

  final WithdrawalRequest request;
  final ConfirmedTransaction confirmedTransaction;
}

/// A checked answer waiting for the user's approval: what the preview shows
/// and the messages the signature commits to.
class PendingAnswer {
  const PendingAnswer({
    required this.request,
    required this.storageDepositInUgnot,
    required this.fee,
    required this.messages,
  });

  final WithdrawalRequest request;

  /// What the chain locks from the wallet for what the vault records.
  final int storageDepositInUgnot;

  final TransactionFee fee;
  final List<TransactionMessage> messages;

  /// The most the answer can take from the wallet. The vault pays the amount
  /// itself.
  int get walletTotalInUgnot => fee.gasFeeInUgnot + storageDepositInUgnot;
}
