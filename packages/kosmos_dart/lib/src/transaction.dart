/// A gno.land transaction before it is signed.
///
/// ```dart
/// const transaction = Transaction(
///   messages: [
///     MsgSend(
///       fromAddress: 'g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5',
///       toAddress: 'g1us8428u2a5satrlxzagqqa5m6vmuze025anjlj',
///       amountInUgnot: 1000000,
///     ),
///   ],
///   fee: TransactionFee(gasWanted: 100000, gasFeeInUgnot: 1000000),
/// );
/// ```
class Transaction {
  /// Creates a transaction of [messages] paying [fee], with an optional
  /// [memo].
  const Transaction({
    required this.messages,
    required this.fee,
    this.memo = '',
  });

  /// The messages the transaction executes, in order.
  final List<TransactionMessage> messages;

  /// The gas limit and the fee paid for it.
  final TransactionFee fee;

  /// Free text recorded with the transaction.
  final String memo;
}

/// The gas a transaction may use and the fee paid for it.
///
/// ```dart
/// const fee = TransactionFee(gasWanted: 2000000, gasFeeInUgnot: 1000000);
/// ```
class TransactionFee {
  /// Creates a fee of [gasFeeInUgnot] for up to [gasWanted] gas.
  const TransactionFee({required this.gasWanted, required this.gasFeeInUgnot});

  /// Most gas the transaction may consume.
  final int gasWanted;

  /// Fee paid for the transaction, in ugnot.
  final int gasFeeInUgnot;
}

/// A message a [Transaction] executes: a [MsgSend] or a [MsgCall].
sealed class TransactionMessage {
  const TransactionMessage();
}

/// Sends ugnot from one account to another.
///
/// ```dart
/// const message = MsgSend(
///   fromAddress: 'g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5',
///   toAddress: 'g1us8428u2a5satrlxzagqqa5m6vmuze025anjlj',
///   amountInUgnot: 1000000,
/// );
/// ```
class MsgSend extends TransactionMessage {
  /// Creates a send of [amountInUgnot] from [fromAddress] to [toAddress].
  const MsgSend({
    required this.fromAddress,
    required this.toAddress,
    required this.amountInUgnot,
  });

  /// Address of the sender, which must be the signer.
  final String fromAddress;

  /// Address of the recipient.
  final String toAddress;

  /// Amount sent, in ugnot.
  final int amountInUgnot;
}

/// Calls an exported function of a realm.
///
/// ```dart
/// const message = MsgCall(
///   callerAddress: 'g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5',
///   packagePath: 'gno.land/r/gnowt/vault/v1',
///   functionName: 'Withdraw',
///   arguments: ['g1us8428u2a5satrlxzagqqa5m6vmuze025anjlj', '2500000'],
/// );
/// ```
class MsgCall extends TransactionMessage {
  /// Creates a call of [functionName] in the realm at [packagePath].
  const MsgCall({
    required this.callerAddress,
    required this.packagePath,
    required this.functionName,
    this.arguments = const [],
    this.sendInUgnot = 0,
    this.maxDepositInUgnot = 0,
  });

  /// Address of the caller, which must be the signer.
  final String callerAddress;

  /// Package path of the realm, such as `gno.land/r/gnowt/vault/v1`.
  final String packagePath;

  /// Name of the exported function to call.
  final String functionName;

  /// Arguments of the call, each written as a string, as `gnokey -args`
  /// takes them.
  final List<String> arguments;

  /// Amount sent to the realm with the call, in ugnot. Zero sends nothing.
  final int sendInUgnot;

  /// Most ugnot the chain may lock as storage deposit for the realm state
  /// the call adds. Zero sets no cap.
  final int maxDepositInUgnot;
}
