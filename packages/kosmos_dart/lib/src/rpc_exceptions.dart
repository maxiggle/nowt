import 'dart:typed_data';

/// Thrown when the node cannot be reached or answers with an HTTP error or a
/// JSON-RPC error instead of a result.
///
/// ```dart
/// try {
///   await rpcClient.fetchAccount(address);
/// } on RpcRequestException catch (exception) {
///   print(exception.message);
/// }
/// ```
class RpcRequestException implements Exception {
  /// Creates the exception, describing what went wrong in [message].
  const RpcRequestException(this.message);

  /// What went wrong, as reported by the HTTP client or the node.
  final String message;

  @override
  String toString() => 'RpcRequestException: $message';
}

/// Thrown when an address has never received coins, so the chain has no
/// account for it yet.
///
/// ```dart
/// try {
///   await rpcClient.fetchAccount(address);
/// } on AccountNotFoundException catch (exception) {
///   print('${exception.address} has no account yet');
/// }
/// ```
class AccountNotFoundException implements Exception {
  /// Creates the exception for [address].
  const AccountNotFoundException(this.address);

  /// The address that has no account.
  final String address;

  @override
  String toString() => 'AccountNotFoundException: no account for $address';
}

/// Thrown when the node answers a query with an error, such as
/// `/std.InvalidAddressError`.
///
/// ```dart
/// try {
///   await rpcClient.fetchAccount('not-an-address');
/// } on QueryRejectedException catch (exception) {
///   print(exception.errorType); // /std.InvalidAddressError
///   print(exception.reason); // the node's one-line explanation
/// }
/// ```
class QueryRejectedException implements Exception {
  /// Creates the exception for an [errorType] the node reported, with its
  /// [log].
  const QueryRejectedException({required this.errorType, required this.log});

  /// The amino type of the error, such as `/std.InvalidAddressError`.
  final String errorType;

  /// The node's explanation, including its stack trace.
  final String log;

  /// The node's one-line reason for the failure, fit to show a user. For a
  /// realm that panicked it is the realm's own message, such as
  /// `vault: balance is too low`; otherwise the node's, such as
  /// `gas used (311747) exceeds tx's gas wanted (100000) ...`. Falls back to
  /// [errorType] when the log carries no reason.
  String get reason => _readReason(log) ?? errorType;

  /// Whether a realm panicked, so [reason] is the realm's own message.
  bool get isRealmPanic =>
      _readTrace(log)?.startsWith(_realmPanicPrefix) ?? false;

  @override
  String toString() => 'QueryRejectedException: $errorType';
}

/// Thrown when the node rejects a broadcast transaction.
///
/// A transaction rejected before a block ([isIncludedInBlock] false) left
/// the account untouched. One that failed inside a block still paid its fee
/// and used its sequence, so the next transaction needs a fresh sequence.
///
/// ```dart
/// try {
///   await rpcClient.broadcastTransaction(transactionBytes);
/// } on TransactionRejectedException catch (exception) {
///   if (exception.isRealmPanic) print(exception.reason); // the realm's message
/// }
/// ```
class TransactionRejectedException implements Exception {
  /// Creates the exception for an [errorType] the node reported, with its
  /// [log].
  const TransactionRejectedException({
    required this.errorType,
    required this.log,
    required this.isIncludedInBlock,
    this.blockHeight,
  });

  /// The amino type of the error, such as `/std.OutOfGasError` or
  /// `/std.UnauthorizedError`.
  final String errorType;

  /// The node's explanation, including its stack trace.
  final String log;

  /// The node's one-line reason for the failure, fit to show a user. For a
  /// realm that panicked it is the realm's own message, such as
  /// `vault: balance is too low`; otherwise the node's, such as
  /// `gas used (311747) exceeds tx's gas wanted (100000) ...`. Falls back to
  /// [errorType] when the log carries no reason.
  String get reason => _readReason(log) ?? errorType;

  /// Whether a realm panicked, so [reason] is the realm's own message.
  bool get isRealmPanic =>
      _readTrace(log)?.startsWith(_realmPanicPrefix) ?? false;

  /// Whether the transaction made it into a block, paying its fee and using
  /// its sequence, before it failed.
  final bool isIncludedInBlock;

  /// Height of the block that holds the failed transaction, when
  /// [isIncludedInBlock] is true.
  final int? blockHeight;

  @override
  String toString() =>
      'TransactionRejectedException: $errorType'
      '${isIncludedInBlock ? ' in block $blockHeight' : ''}';
}

/// Thrown when a simulated transaction fails, so broadcasting it would fail
/// the same way. Nothing was signed or sent.
///
/// ```dart
/// try {
///   await rpcClient.simulateTransaction(transaction, publicKey: publicKey);
/// } on TransactionSimulationFailedException catch (exception) {
///   print(exception.reason); // such as insufficient account funds; ...
/// }
/// ```
class TransactionSimulationFailedException implements Exception {
  /// Creates the exception for an [errorType] the node reported, with its
  /// [log].
  const TransactionSimulationFailedException({
    required this.errorType,
    required this.log,
  });

  /// The amino type of the error, such as `/std.InsufficientCoinsError`.
  final String errorType;

  /// The node's explanation, including its stack trace.
  final String log;

  /// The node's one-line reason for the failure, fit to show a user. For a
  /// realm that panicked it is the realm's own message, such as
  /// `vault: balance is too low`. Falls back to [errorType] when the log
  /// carries no reason.
  String get reason => _readReason(log) ?? errorType;

  /// Whether a realm panicked, so [reason] is the realm's own message.
  bool get isRealmPanic =>
      _readTrace(log)?.startsWith(_realmPanicPrefix) ?? false;

  @override
  String toString() => 'TransactionSimulationFailedException: $errorType';
}

/// Thrown when no block on the node holds a transaction with the given
/// hash: it is still pending, was dropped, or never existed.
///
/// ```dart
/// try {
///   await rpcClient.fetchTransaction(transactionHash);
/// } on TransactionNotFoundException {
///   // Not in a block yet; try again after the next block.
/// }
/// ```
class TransactionNotFoundException implements Exception {
  /// Creates the exception for the transaction with [transactionHash].
  const TransactionNotFoundException(this.transactionHash);

  /// SHA-256 hash of the transaction that was looked up.
  final Uint8List transactionHash;

  @override
  String toString() {
    final transactionHashHex = transactionHash
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();
    return 'TransactionNotFoundException: no block holds transaction '
        '$transactionHashHex';
  }
}

/// Thrown when no block included a submitted transaction within the time
/// a caller waited.
///
/// The transaction may still be included later, or dropped. Look it up
/// again before signing a replacement, which would use the same sequence.
///
/// ```dart
/// try {
///   await rpcClient.waitForTransaction(transactionHash);
/// } on TransactionConfirmationTimeoutException {
///   // Show the transaction as pending and check again later.
/// }
/// ```
class TransactionConfirmationTimeoutException implements Exception {
  /// Creates the exception for [transactionHash], waited on for [timeout].
  const TransactionConfirmationTimeoutException(
    this.transactionHash, {
    required this.timeout,
  });

  /// SHA-256 hash of the transaction that was waited on.
  final Uint8List transactionHash;

  /// How long the caller waited.
  final Duration timeout;

  @override
  String toString() =>
      'TransactionConfirmationTimeoutException: not in a block after '
      '$timeout';
}

const _realmPanicPrefix = 'VM panic: ';

// tm2 logs the reason as the first line after "Msg Traces:", in the form
// "    0  <file>:<line> - <reason>". A realm panic's reason can run onto
// further lines, such as a preprocess stack; only the first is kept.
final _firstTracePattern = RegExp(r'Msg Traces:\n\s*0\s+\S+ - (.*)');

String? _readTrace(String log) => _firstTracePattern.firstMatch(log)?.group(1);

String? _readReason(String log) {
  final trace = _readTrace(log);
  if (trace == null || trace.isEmpty) return null;
  return trace.startsWith(_realmPanicPrefix)
      ? trace.substring(_realmPanicPrefix.length)
      : trace;
}
