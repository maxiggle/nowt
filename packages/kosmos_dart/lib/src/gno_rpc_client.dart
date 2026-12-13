import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:kosmos_dart/src/amino_binary_decoding.dart';
import 'package:kosmos_dart/src/amino_binary_encoding.dart';
import 'package:kosmos_dart/src/rpc_exceptions.dart';
import 'package:kosmos_dart/src/signed_transaction.dart';
import 'package:kosmos_dart/src/transaction.dart';

// The JSON-RPC error data tm2 returns when its mempool cache already holds
// the transaction: it is waiting for a block or already in one.
const _transactionInCacheErrorData = 'Tx already exists in cache';

const _ugnotDenomination = 'ugnot';

// Simulates with this when blocks have no gas limit: far above any
// transaction's gas, yet exact as a JavaScript number.
const _unlimitedGasWanted = 1000000000000000;

// A secp256k1 signature is r || s, 32 bytes each. Simulation charges gas by
// its length, so the zeroed stand-in keeps it.
const _signatureLengthInBytes = 64;

const _gasWantedMarginPercent = 5;
const _gasPriceMarginPercent = 10;

/// The on-chain state of an address that signing needs.
///
/// ```dart
/// final account = await rpcClient.fetchAccount(address);
/// buildSignBytes(
///   transaction,
///   chainId: 'onyx-1',
///   accountNumber: account.accountNumber,
///   sequence: account.sequence,
/// );
/// ```
class Account {
  /// Creates the state of the account at [address].
  const Account({
    required this.address,
    required this.accountNumber,
    required this.sequence,
  });

  /// The account's `g1` address.
  final String address;

  /// Number the chain gave the account when it first received coins.
  final int accountNumber;

  /// Number of transactions the account has had included in blocks, which
  /// the next transaction must sign with.
  final int sequence;
}

/// A transaction the node included in a block without error.
///
/// ```dart
/// final confirmedTransaction = await rpcClient.broadcastTransaction(
///   transactionBytes,
/// );
/// print(confirmedTransaction.blockHeight);
/// ```
class ConfirmedTransaction {
  /// Creates the confirmation of the transaction with [transactionHash].
  const ConfirmedTransaction({
    required this.transactionHash,
    required this.blockHeight,
    required this.gasWanted,
    required this.gasUsed,
  });

  /// SHA-256 hash of the transaction bytes, which identifies it on chain.
  final Uint8List transactionHash;

  /// Height of the block that holds the transaction.
  final int blockHeight;

  /// Most gas the transaction was allowed to use.
  final int gasWanted;

  /// Gas the transaction actually used.
  final int gasUsed;
}

/// An amount of one denomination held by an account.
///
/// Native GNOT is `ugnot`; coins issued by realms have denominations such
/// as `/gno.land/r/demo/foo:token`.
///
/// ```dart
/// final balances = await rpcClient.fetchBalances(address);
/// final ugnotBalance = balances
///     .where((coin) => coin.denomination == 'ugnot')
///     .fold(BigInt.zero, (total, coin) => total + coin.amount);
/// ```
class Coin {
  /// Creates [amount] of [denomination].
  const Coin({required this.denomination, required this.amount});

  /// The coin's denomination, such as `ugnot`.
  final String denomination;

  /// The amount, in the smallest unit of [denomination]. A `BigInt`
  /// because realm-issued coins can exceed 64 bits.
  final BigInt amount;
}

/// An exported function of a realm, as `vm/qfuncs` describes it.
///
/// ```dart
/// final functions = await rpcClient.fetchRealmFunctions(
///   'gno.land/r/sys/users',
/// );
/// final isNameTaken = functions.firstWhere(
///   (function) => function.name == 'IsNameTaken',
/// );
/// print(isNameTaken.parameters.single.name); // name
/// ```
class RealmFunction {
  /// Creates the description of the function called [name].
  const RealmFunction({
    required this.name,
    required this.isCrossing,
    required this.parameters,
    required this.results,
  });

  /// The function's name, as a `MsgCall` names it.
  final String name;

  /// Whether the function takes the calling realm first, as one that can
  /// change realm state does. Only such a function can be called with a
  /// `MsgCall`; read the others with [GnoRpcClient.evaluateRealmExpression].
  final bool isCrossing;

  /// The parameters a `MsgCall` passes arguments for, in order. The calling
  /// realm parameter of a crossing function is left out, because the chain
  /// supplies it.
  final List<RealmValue> parameters;

  /// The function's results, in order. Unnamed ones are named `.res.0`,
  /// `.res.1` and so on.
  final List<RealmValue> results;
}

/// A named, typed parameter or result of a [RealmFunction].
///
/// ```dart
/// for (final parameter in realmFunction.parameters) {
///   print('${parameter.name} ${parameter.type}');
/// }
/// ```
class RealmValue {
  /// Creates a value called [name] of Gno [type].
  const RealmValue({required this.name, required this.type});

  /// The name in the function's signature.
  final String name;

  /// The Gno type, such as `string` or `[].uverse.address`.
  final String type;
}

/// Which chain a node serves and how far it has synced.
///
/// ```dart
/// final nodeStatus = await rpcClient.fetchNodeStatus();
/// if (nodeStatus.chainId != 'onyx-1') {
///   throw StateError('Connected to ${nodeStatus.chainId}, not onyx-1');
/// }
/// ```
class NodeStatus {
  /// Creates the status of a node serving [chainId].
  const NodeStatus({
    required this.chainId,
    required this.latestBlockHeight,
    required this.latestBlockTime,
  });

  /// The chain the node serves, which signatures must commit to, such as
  /// `onyx-1`.
  final String chainId;

  /// Height of the newest block the node has.
  final int latestBlockHeight;

  /// When that block was made, in UTC.
  final DateTime latestBlockTime;
}

/// The price of gas on chain: [priceInUgnot] buys [gasAmount] gas.
///
/// A fee is enough when it pays at least this rate for all of the
/// transaction's gas wanted.
///
/// ```dart
/// final gasPrice = await rpcClient.fetchGasPrice();
/// final fee = TransactionFee(
///   gasWanted: 1000000,
///   gasFeeInUgnot: gasPrice.calculateFeeInUgnot(1000000),
/// );
/// ```
class GasPrice {
  /// Creates a price of [priceInUgnot] for every [gasAmount] gas.
  const GasPrice({required this.priceInUgnot, required this.gasAmount});

  /// What [gasAmount] gas costs, in ugnot.
  final int priceInUgnot;

  /// The amount of gas [priceInUgnot] buys.
  final int gasAmount;

  /// The smallest fee, in ugnot, that pays this price for [gas] gas. Zero
  /// when the chain charges nothing for gas.
  int calculateFeeInUgnot(int gas) {
    if (priceInUgnot == 0 || gasAmount == 0) return 0;
    // Rounded up: the chain refuses a fee even slightly below the price.
    return ((BigInt.from(gas) * BigInt.from(priceInUgnot) +
                BigInt.from(gasAmount - 1)) ~/
            BigInt.from(gasAmount))
        .toInt();
  }
}

/// Reads from and broadcasts to a gno.land node over its JSON-RPC API.
///
/// ```dart
/// final rpcClient = GnoRpcClient(Uri.parse('https://rpc.gno.land:443'));
/// try {
///   final account = await rpcClient.fetchAccount(address);
///   // build and sign with account.accountNumber and account.sequence
///   await rpcClient.broadcastTransaction(transactionBytes);
/// } finally {
///   rpcClient.close();
/// }
/// ```
class GnoRpcClient {
  /// Creates a client for the node at [rpcUrl]. Pass [httpClient] to reuse
  /// a client or to answer requests in tests.
  ///
  /// A request the node leaves unanswered for [requestTimeout] fails with an
  /// [RpcRequestException].
  GnoRpcClient(
    this.rpcUrl, {
    http.Client? httpClient,
    this.requestTimeout = const Duration(seconds: 20),
  }) : _httpClient = httpClient ?? http.Client();

  /// URL of the node's JSON-RPC endpoint.
  final Uri rpcUrl;

  /// How long each request waits for the node's answer.
  ///
  /// Keep it above 10 seconds when using [broadcastTransaction]: nodes hold
  /// its answer that long by default while they wait for a block.
  final Duration requestTimeout;

  final http.Client _httpClient;

  /// Fetches the chain id and latest block of the node.
  ///
  /// Check the chain id before signing, since a signature for one chain is
  /// invalid on another.
  ///
  /// ```dart
  /// final nodeStatus = await rpcClient.fetchNodeStatus();
  /// print('${nodeStatus.chainId} at ${nodeStatus.latestBlockHeight}');
  /// ```
  ///
  /// Throws [RpcRequestException] if the request fails.
  Future<NodeStatus> fetchNodeStatus() async {
    final statusResult = await _callRpcMethod('status', {});
    final syncInfo = _readJsonObject(statusResult, 'sync_info');
    return NodeStatus(
      chainId: _readJsonObject(statusResult, 'node_info')['network']! as String,
      latestBlockHeight: int.parse(syncInfo['latest_block_height']! as String),
      latestBlockTime: DateTime.parse(syncInfo['latest_block_time']! as String),
    );
  }

  /// Fetches the chain's current gas price, which moves with how full recent
  /// blocks were.
  ///
  /// ```dart
  /// final gasPrice = await rpcClient.fetchGasPrice();
  /// print('${gasPrice.priceInUgnot} ugnot per ${gasPrice.gasAmount} gas');
  /// ```
  ///
  /// Throws [QueryRejectedException] if the node rejects the query,
  /// [FormatException] if the price is not in ugnot, and
  /// [RpcRequestException] if the request fails.
  Future<GasPrice> fetchGasPrice() async {
    final gasPriceJsonBytes = await _queryApplication('auth/gasprice');
    final gasPriceJson =
        jsonDecode(utf8.decode(gasPriceJsonBytes!)) as Map<String, Object?>;
    final priceText = gasPriceJson['price']! as String;
    // A chain that has never set a price reports an empty one.
    final price = priceText.isEmpty
        ? Coin(denomination: _ugnotDenomination, amount: BigInt.zero)
        : _parseCoin(priceText);
    if (price.denomination != _ugnotDenomination) {
      throw FormatException('Gas price is not in ugnot', priceText);
    }
    return GasPrice(
      priceInUgnot: price.amount.toInt(),
      gasAmount: int.parse(gasPriceJson['gas']! as String),
    );
  }

  /// Fetches the account number and sequence of [address].
  ///
  /// Throws [AccountNotFoundException] if the address has never received
  /// coins, [QueryRejectedException] if the node rejects the query, and
  /// [RpcRequestException] if the request fails.
  Future<Account> fetchAccount(String address) async {
    final accountJsonBytes = await _queryApplication('auth/accounts/$address');
    final accountJson = accountJsonBytes == null
        ? null
        : jsonDecode(utf8.decode(accountJsonBytes));
    if (accountJson == null) throw AccountNotFoundException(address);

    final baseAccount = _readJsonObject(
      accountJson as Map<String, Object?>,
      'BaseAccount',
    );
    return Account(
      address: baseAccount['address']! as String,
      accountNumber: int.parse(baseAccount['account_number']! as String),
      sequence: int.parse(baseAccount['sequence']! as String),
    );
  }

  /// Fetches every coin [address] holds. An address that has never
  /// received coins holds none, so this returns an empty list rather than
  /// throwing.
  ///
  /// ```dart
  /// for (final coin in await rpcClient.fetchBalances(address)) {
  ///   print('${coin.amount} ${coin.denomination}');
  /// }
  /// ```
  ///
  /// Throws [QueryRejectedException] if the node rejects the query, for
  /// example for a malformed address, and [RpcRequestException] if the
  /// request fails.
  Future<List<Coin>> fetchBalances(String address) async {
    final balancesJsonBytes = await _queryApplication(
      'bank/balances/$address',
    );
    final balancesText = balancesJsonBytes == null
        ? ''
        : jsonDecode(utf8.decode(balancesJsonBytes)) as String;
    if (balancesText.isEmpty) return const [];
    return [
      for (final coinText in balancesText.split(',')) _parseCoin(coinText),
    ];
  }

  /// Renders the realm at [packagePath], as gnoweb shows it: the Markdown
  /// its `Render` function returns for [path].
  ///
  /// ```dart
  /// final markdown = await rpcClient.renderRealm('gno.land/r/sys/users');
  /// ```
  ///
  /// Throws [QueryRejectedException] if the node rejects the query, with
  /// `errorType` `/vm.InvalidPkgPathError` when no package lives at
  /// [packagePath], and [RpcRequestException] if the request fails.
  Future<String> renderRealm(String packagePath, {String path = ''}) async {
    final markdownBytes = await _queryApplication(
      'vm/qrender',
      data: '$packagePath:$path',
    );
    return utf8.decode(markdownBytes ?? const []);
  }

  /// Evaluates [expression] in the realm at [packagePath] without a
  /// transaction, and returns the result in Gno's text form, such as
  /// `(true bool)` or `("alice" string)`.
  ///
  /// It only reads: anything the expression changes is discarded.
  ///
  /// ```dart
  /// await rpcClient.evaluateRealmExpression(
  ///   'gno.land/r/sys/users',
  ///   'IsNameTaken("test1")',
  /// ); // (true bool)
  /// ```
  ///
  /// Throws [QueryRejectedException] if the node rejects the query, for
  /// example because the expression does not compile, and
  /// [RpcRequestException] if the request fails.
  Future<String> evaluateRealmExpression(
    String packagePath,
    String expression,
  ) async {
    final resultBytes = await _queryApplication(
      'vm/qeval',
      data: '$packagePath.$expression',
    );
    return utf8.decode(resultBytes ?? const []);
  }

  /// Fetches the exported functions of the realm at [packagePath], with
  /// their parameter and result names and types. A transaction preview
  /// can use them to label each `MsgCall` argument.
  ///
  /// ```dart
  /// final functions = await rpcClient.fetchRealmFunctions(
  ///   'gno.land/r/sys/users',
  /// );
  /// ```
  ///
  /// Throws [QueryRejectedException] if the node rejects the query, with
  /// `errorType` `/vm.InvalidPkgPathError` when no package lives at
  /// [packagePath], and [RpcRequestException] if the request fails.
  Future<List<RealmFunction>> fetchRealmFunctions(String packagePath) async {
    final functionsJsonBytes = await _queryApplication(
      'vm/qfuncs',
      data: packagePath,
    );
    final functionsJson =
        jsonDecode(utf8.decode(functionsJsonBytes!)) as List<Object?>;
    return [
      for (final functionJson in functionsJson.cast<Map<String, Object?>>())
        _parseRealmFunction(functionJson),
    ];
  }

  /// Runs [transaction] on the node without broadcasting it and returns the
  /// gas it used.
  ///
  /// It needs no signature, only the signer's [publicKey], so it can run
  /// before the user approves anything: the node skips the signature check
  /// when simulating but charges the same gas for it. The gas limit is
  /// raised to the block's, so this measures gas instead of failing on
  /// `transaction.fee.gasWanted`.
  ///
  /// ```dart
  /// final gasUsed = await rpcClient.simulateTransaction(
  ///   transaction,
  ///   publicKey: publicKey,
  /// );
  /// ```
  ///
  /// Throws [TransactionSimulationFailedException] if the transaction would
  /// fail, for example for too few funds or a realm that panics,
  /// [QueryRejectedException] if the node refuses to simulate it, and
  /// [RpcRequestException] if a request fails.
  Future<int> simulateTransaction(
    Transaction transaction, {
    required Uint8List publicKey,
  }) async {
    final blockGasLimit = await _fetchBlockGasLimit();
    final simulatedTransaction = Transaction(
      messages: transaction.messages,
      fee: TransactionFee(
        // A limit of -1 means blocks have none.
        gasWanted: blockGasLimit > 0 ? blockGasLimit : _unlimitedGasWanted,
        gasFeeInUgnot: transaction.fee.gasFeeInUgnot,
      ),
      memo: transaction.memo,
    );
    final simulationResponse = await _runApplicationQuery(
      '.app/simulate',
      encodeSignedTransactionToAminoBinary(
        SignedTransaction(
          transaction: simulatedTransaction,
          publicKey: publicKey,
          signature: Uint8List(_signatureLengthInBytes),
        ),
      ),
    );
    final deliverTransactionResponse = decodeDeliverTransactionResponse(
      base64.decode(simulationResponse['Value']! as String),
    );
    final errorType = deliverTransactionResponse.errorType;
    if (errorType != null) {
      throw TransactionSimulationFailedException(
        errorType: errorType,
        log: deliverTransactionResponse.log,
      );
    }
    return deliverTransactionResponse.gasUsed;
  }

  /// Estimates the fee for a transaction of [messages] signed by the owner
  /// of [publicKey], from a simulation and the current gas price.
  ///
  /// Gas wanted is the simulated gas plus 5%, as gnokey suggests, since gas
  /// can change between the simulation and the block. The fee pays the gas
  /// price for all of it, plus 10% in case the price rises meanwhile.
  ///
  /// ```dart
  /// final fee = await rpcClient.estimateTransactionFee(
  ///   [MsgSend(fromAddress: address, toAddress: recipient, amountInUgnot: 1)],
  ///   publicKey: publicKey,
  /// );
  /// final transaction = Transaction(messages: messages, fee: fee);
  /// ```
  ///
  /// Throws [TransactionSimulationFailedException] if the transaction would
  /// fail, [QueryRejectedException] if the node rejects a query, and
  /// [RpcRequestException] if a request fails.
  Future<TransactionFee> estimateTransactionFee(
    List<TransactionMessage> messages, {
    required Uint8List publicKey,
    String memo = '',
  }) async {
    final gasUsed = await simulateTransaction(
      Transaction(
        messages: messages,
        // The chain refuses a zero fee, so the simulation pays 1 ugnot.
        fee: const TransactionFee(gasWanted: 0, gasFeeInUgnot: 1),
        memo: memo,
      ),
      publicKey: publicKey,
    );
    final gasPrice = await fetchGasPrice();
    final gasWanted = _addPercentRoundedUp(gasUsed, _gasWantedMarginPercent);
    final gasFeeInUgnot = _addPercentRoundedUp(
      gasPrice.calculateFeeInUgnot(gasWanted),
      _gasPriceMarginPercent,
    );
    return TransactionFee(
      gasWanted: gasWanted,
      // The chain refuses a zero fee, even when gas costs nothing.
      gasFeeInUgnot: max(gasFeeInUgnot, 1),
    );
  }

  /// Broadcasts [transactionBytes], a signed transaction in amino binary,
  /// and waits until it is included in a block.
  ///
  /// Throws [TransactionRejectedException] if the node rejects the
  /// transaction, before or inside a block, and [RpcRequestException] if the
  /// request fails. After a failed request the node may still have received
  /// the transaction, so check the account's sequence before signing again.
  Future<ConfirmedTransaction> broadcastTransaction(
    Uint8List transactionBytes,
  ) async {
    final broadcastResult = await _callRpcMethod('broadcast_tx_commit', {
      'tx': base64.encode(transactionBytes),
    });
    final blockHeight = int.parse(broadcastResult['height']! as String);

    _throwIfTransactionPhaseFailed(
      _readJsonObject(broadcastResult, 'check_tx'),
      isIncludedInBlock: false,
    );
    final deliverTransaction = _readJsonObject(broadcastResult, 'deliver_tx');
    _throwIfTransactionPhaseFailed(
      deliverTransaction,
      isIncludedInBlock: true,
      blockHeight: blockHeight,
    );

    return ConfirmedTransaction(
      transactionHash: base64.decode(broadcastResult['hash']! as String),
      blockHeight: blockHeight,
      gasWanted: int.parse(deliverTransaction['GasWanted']! as String),
      gasUsed: int.parse(deliverTransaction['GasUsed']! as String),
    );
  }

  /// Submits [transactionBytes], a signed transaction in amino binary,
  /// and returns its hash as soon as the node accepts it into its mempool,
  /// without waiting for a block.
  ///
  /// Pass the hash to [waitForTransaction] to learn when a block includes
  /// it. Unlike [broadcastTransaction], this cannot time out while the
  /// network is slow to make blocks.
  ///
  /// Submitting the same bytes again, for example after a timeout, also
  /// returns the hash when the node already holds the transaction, so the
  /// caller can go on waiting for it.
  ///
  /// ```dart
  /// final transactionHash = await rpcClient.submitTransaction(
  ///   transactionBytes,
  /// );
  /// final confirmedTransaction = await rpcClient.waitForTransaction(
  ///   transactionHash,
  /// );
  /// ```
  ///
  /// Throws [TransactionRejectedException], not in a block, if the node
  /// refuses the transaction (for example for too little gas or a wrong
  /// sequence), and [RpcRequestException] if the request fails. After a
  /// failed request the node may still have received the transaction, so
  /// submit the same bytes again rather than signing new ones.
  Future<Uint8List> submitTransaction(Uint8List transactionBytes) async {
    final Map<String, Object?> broadcastResult;
    try {
      broadcastResult = await _callRpcMethod('broadcast_tx_sync', {
        'tx': base64.encode(transactionBytes),
      });
    } on RpcRequestException catch (exception) {
      if (!exception.message.endsWith(_transactionInCacheErrorData)) rethrow;
      return computeTransactionHash(transactionBytes);
    }
    final error = broadcastResult['error'] as Map<String, Object?>?;
    if (error != null) {
      throw TransactionRejectedException(
        errorType: error['@type']! as String,
        log: broadcastResult['log']! as String,
        isIncludedInBlock: false,
      );
    }
    return base64.decode(broadcastResult['hash']! as String);
  }

  /// Polls [fetchTransaction] every [pollInterval] until a block includes
  /// the transaction with [transactionHash], and returns it.
  ///
  /// ```dart
  /// final confirmedTransaction = await rpcClient.waitForTransaction(
  ///   transactionHash,
  ///   timeout: const Duration(minutes: 1),
  /// );
  /// ```
  ///
  /// Throws [TransactionConfirmationTimeoutException] if no block includes
  /// it within [timeout], [TransactionRejectedException] if it failed in
  /// its block, and [RpcRequestException] if a request fails.
  Future<ConfirmedTransaction> waitForTransaction(
    Uint8List transactionHash, {
    Duration timeout = const Duration(seconds: 30),
    Duration pollInterval = const Duration(seconds: 1),
  }) async {
    final deadline = DateTime.now().add(timeout);
    while (true) {
      try {
        return await fetchTransaction(transactionHash);
      } on TransactionNotFoundException {
        if (!DateTime.now().add(pollInterval).isBefore(deadline)) {
          throw TransactionConfirmationTimeoutException(
            transactionHash,
            timeout: timeout,
          );
        }
        await Future<void>.delayed(pollInterval);
      }
    }
  }

  /// Looks up the transaction with [transactionHash], the SHA-256 of its
  /// bytes, once a block includes it.
  ///
  /// ```dart
  /// final confirmedTransaction = await rpcClient.fetchTransaction(
  ///   transactionHash,
  /// );
  /// print(confirmedTransaction.blockHeight);
  /// ```
  ///
  /// Throws [TransactionNotFoundException] if no block on this node holds
  /// it, which is normal right after it was submitted,
  /// [TransactionRejectedException] if it is in a block but failed, and
  /// [RpcRequestException] if the request fails.
  Future<ConfirmedTransaction> fetchTransaction(
    Uint8List transactionHash,
  ) async {
    final Map<String, Object?> transactionResult;
    try {
      transactionResult = await _callRpcMethod('tx', {
        'hash': base64.encode(transactionHash),
      });
    } on RpcRequestException catch (exception) {
      // The node reports an unknown hash only as a generic internal error.
      if (exception.message.contains('Could not find tx result')) {
        throw TransactionNotFoundException(transactionHash);
      }
      rethrow;
    }
    final blockHeight = int.parse(transactionResult['height']! as String);
    final deliverTransaction = _readJsonObject(transactionResult, 'tx_result');
    _throwIfTransactionPhaseFailed(
      deliverTransaction,
      isIncludedInBlock: true,
      blockHeight: blockHeight,
    );
    return ConfirmedTransaction(
      transactionHash: transactionHash,
      blockHeight: blockHeight,
      gasWanted: int.parse(deliverTransaction['GasWanted']! as String),
      gasUsed: int.parse(deliverTransaction['GasUsed']! as String),
    );
  }

  /// Closes the underlying HTTP client, including one passed in.
  void close() => _httpClient.close();

  // Runs an abci_query and returns its Data, or null if it has none.
  Future<Uint8List?> _queryApplication(String path, {String data = ''}) async {
    final queryResponse = await _runApplicationQuery(
      path,
      Uint8List.fromList(utf8.encode(data)),
    );
    final dataBase64 =
        _readJsonObject(queryResponse, 'ResponseBase')['Data'] as String?;
    return dataBase64 == null ? null : base64.decode(dataBase64);
  }

  // Runs an abci_query and returns its response, after checking the node
  // did not reject it.
  Future<Map<String, Object?>> _runApplicationQuery(
    String path,
    Uint8List data,
  ) async {
    final queryResult = await _callRpcMethod('abci_query', {
      'path': path,
      'data': base64.encode(data),
    });
    final queryResponse = _readJsonObject(queryResult, 'response');
    final responseBase = _readJsonObject(queryResponse, 'ResponseBase');
    final error = responseBase['Error'] as Map<String, Object?>?;
    if (error != null) {
      throw QueryRejectedException(
        errorType: error['@type']! as String,
        log: responseBase['Log']! as String,
      );
    }
    return queryResponse;
  }

  Future<int> _fetchBlockGasLimit() async {
    final consensusParamsResult = await _callRpcMethod('consensus_params', {});
    final blockParams = _readJsonObject(
      _readJsonObject(consensusParamsResult, 'consensus_params'),
      'Block',
    );
    return int.parse(blockParams['MaxGas']! as String);
  }

  Future<Map<String, Object?>> _callRpcMethod(
    String method,
    Map<String, Object?> parameters,
  ) async {
    final http.Response response;
    try {
      response = await _httpClient
          .post(
            rpcUrl,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'jsonrpc': '2.0',
              'id': 1,
              'method': method,
              'params': parameters,
            }),
          )
          .timeout(requestTimeout);
    } on http.ClientException catch (exception) {
      throw RpcRequestException(exception.message);
    } on TimeoutException {
      throw RpcRequestException(
        '$rpcUrl did not answer within $requestTimeout',
      );
    }
    if (response.statusCode != 200) {
      throw RpcRequestException(
        'HTTP ${response.statusCode} from $rpcUrl: ${response.body}',
      );
    }

    final responseJson = jsonDecode(response.body) as Map<String, Object?>;
    final error = responseJson['error'] as Map<String, Object?>?;
    if (error != null) {
      throw RpcRequestException('${error['message']}: ${error['data']}');
    }
    return _readJsonObject(responseJson, 'result');
  }
}

// check_tx and deliver_tx each carry their own ResponseBase; an error in
// either means the transaction failed.
void _throwIfTransactionPhaseFailed(
  Map<String, Object?> transactionPhase, {
  required bool isIncludedInBlock,
  int? blockHeight,
}) {
  final responseBase = _readJsonObject(transactionPhase, 'ResponseBase');
  final error = responseBase['Error'] as Map<String, Object?>?;
  if (error == null) return;
  throw TransactionRejectedException(
    errorType: error['@type']! as String,
    log: responseBase['Log']! as String,
    isIncludedInBlock: isIncludedInBlock,
    blockHeight: isIncludedInBlock ? blockHeight : null,
  );
}

int _addPercentRoundedUp(int amount, int percent) =>
    amount + (amount * percent + 99) ~/ 100;

// A coin is written as its amount followed directly by its denomination,
// such as 425239300ugnot.
Coin _parseCoin(String coinText) {
  final match = RegExp(r'^(\d+)(.+)$').firstMatch(coinText)!;
  return Coin(
    denomination: match.group(2)!,
    amount: BigInt.parse(match.group(1)!),
  );
}

RealmFunction _parseRealmFunction(Map<String, Object?> functionJson) {
  final parameters = _parseRealmValues(functionJson['Params']);
  final isCrossing =
      parameters.isNotEmpty && _isRealmType(parameters.first.type);
  return RealmFunction(
    name: functionJson['FuncName']! as String,
    isCrossing: isCrossing,
    parameters: isCrossing ? parameters.sublist(1) : parameters,
    results: _parseRealmValues(functionJson['Results']),
  );
}

// vm/qfuncs spells out the built-in realm type as its method set rather
// than naming it. Its `.seal` method starts with a dot, which Gno's parser
// rejects in source, so no interface a realm declares can match.
bool _isRealmType(String type) => type.startsWith('interface {.seal func();');

// vm/qfuncs writes an empty list of parameters or results as null.
List<RealmValue> _parseRealmValues(Object? valuesJson) => [
  for (final valueJson
      in (valuesJson as List<Object?>? ?? const [])
          .cast<Map<String, Object?>>())
    RealmValue(
      name: valueJson['Name']! as String,
      type: valueJson['Type']! as String,
    ),
];

Map<String, Object?> _readJsonObject(Map<String, Object?> json, String key) =>
    json[key]! as Map<String, Object?>;
