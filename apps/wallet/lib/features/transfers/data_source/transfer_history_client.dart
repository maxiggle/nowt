import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:wallet/core/config/env.dart';
import 'package:wallet/features/transfers/models/gnot_account.dart';
import 'package:wallet/features/transfers/models/transfer.dart';

const _maximumTransactionCount = 100;
const _requestTimeout = Duration(seconds: 20);

// The bank records every coin movement as a transfer event. One out of a
// vault names only the realm and who was paid, so vault payments are found
// by who called the realm.
const _transfersQuery =
    '''
query Transfers(\$address: String!) {
  getTransactions(
    where: {
      success: {eq: true}
      _or: [
        {response: {events: {TransferEvent: {from: {eq: \$address}}}}}
        {response: {events: {TransferEvent: {to: {eq: \$address}}}}}
        {messages: {value: {MsgCall: {
          caller: {eq: \$address}
          pkg_path: {eq: "${Env.vaultPackagePath}"}
        }}}}
      ]
    }
    order: {heightAndIndex: DESC}
    limit: $_maximumTransactionCount
  ) {
    block_height
    messages { value { ... on MsgCall { caller pkg_path } } }
    response { events { ... on TransferEvent { from to coins } } }
  }
}''';

/// Reads an address's past transfers from a gno.land transaction indexer,
/// since a node can only look a transaction up by its hash.
class TransferHistoryClient {
  TransferHistoryClient(this._indexerUrl, {http.Client? httpClient})
    : _httpClient = httpClient ?? http.Client();

  final Uri _indexerUrl;
  final http.Client _httpClient;

  /// The transfers of [address] and of its vault in the last
  /// [_maximumTransactionCount] transactions that moved GNOT to or from
  /// [address] or that it made in the vault realm.
  ///
  /// Throws [TransferHistoryException] if the indexer does not answer.
  Future<TransferHistory> fetchTransferHistory(String address) async {
    try {
      final transactions =
          (await _queryIndexer(_transfersQuery, {
                'address': address,
              }))['getTransactions']!
              as List<Object?>;
      final movementsByHeight = [
        for (final transaction in transactions.cast<Map<String, Object?>>())
          (
            blockHeight: transaction['block_height']! as int,
            movements: _readMovements(transaction, address),
          ),
      ];
      final blockTimes = await _fetchBlockTimes({
        for (final (:blockHeight, :movements) in movementsByHeight)
          if (movements.isNotEmpty) blockHeight,
      });
      List<Transfer> listTransfersOf(GnotAccount account) => [
        for (final (:blockHeight, :movements) in movementsByHeight)
          for (final movement in movements)
            if (movement.account == account)
              Transfer(
                counterpartyAddress: movement.counterpartyAddress,
                counterpartyAccount: movement.counterpartyAccount,
                amountInUgnot: movement.amountInUgnot,
                isReceived: movement.isReceived,
                confirmedAt: blockTimes[blockHeight]!,
              ),
      ];
      return TransferHistory(
        walletTransfers: listTransfersOf(GnotAccount.wallet),
        vaultTransfers: listTransfersOf(GnotAccount.vault),
      );
    } on http.ClientException catch (exception) {
      throw TransferHistoryException(exception.message);
    } on TimeoutException {
      throw const TransferHistoryException('The indexer did not answer.');
    } on FormatException catch (exception) {
      throw TransferHistoryException(exception.message);
    }
  }

  // A transaction names only its block, and only blocks have a time. One
  // lookup per height is fast; a single filter over many heights is not.
  Future<Map<int, DateTime>> _fetchBlockTimes(Set<int> blockHeights) async {
    if (blockHeights.isEmpty) return const {};
    final blockLookups = [
      for (final height in blockHeights)
        'block$height: getBlocks(where: {height: {eq: $height}}) { time }',
    ];
    final blocksByAlias = await _queryIndexer('{${blockLookups.join(' ')}}');
    return {
      for (final height in blockHeights)
        height: DateTime.parse(
          ((blocksByAlias['block$height']! as List<Object?>).single!
                  as Map<String, Object?>)['time']!
              as String,
        ),
    };
  }

  Future<Map<String, Object?>> _queryIndexer(
    String query, [
    Map<String, Object?> variables = const {},
  ]) async {
    final response = await _httpClient
        .post(
          _indexerUrl,
          headers: {'content-type': 'application/json'},
          body: jsonEncode({'query': query, 'variables': variables}),
        )
        .timeout(_requestTimeout);
    if (response.statusCode != 200) {
      throw TransferHistoryException('HTTP status ${response.statusCode}');
    }
    final answer =
        jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, Object?>;
    if (answer['errors'] case final errors?) {
      throw TransferHistoryException('$errors');
    }
    return answer['data']! as Map<String, Object?>;
  }
}

class TransferHistoryException implements Exception {
  const TransferHistoryException(this.message);

  final String message;

  @override
  String toString() => 'TransferHistoryException: $message';
}

typedef _TransferEvent = ({String from, String to, int amountInUgnot});

/// GNOT entering or leaving one of the user's accounts.
typedef _Movement = ({
  GnotAccount account,
  String counterpartyAddress,
  GnotAccount? counterpartyAccount,
  int amountInUgnot,
  bool isReceived,
});

// A transfer event shows every vault as the realm's one address, so the
// vault's owner is read from who called the realm.
List<_Movement> _readMovements(
  Map<String, Object?> transaction,
  String address,
) {
  final vaultOwner = _readVaultCaller(transaction);
  return [
    for (final event in _joinVaultSends(
      _readTransferEvents(transaction),
      vaultOwner,
    )) ...[
      if (event.from == address || event.to == address)
        _describeWalletMovement(event, address, vaultOwner),
      if (vaultOwner == address &&
          (event.from == Env.vaultRealmAddress ||
              event.to == Env.vaultRealmAddress))
        _describeVaultMovement(event, address),
    ],
  ];
}

_Movement _describeWalletMovement(
  _TransferEvent event,
  String address,
  String? vaultOwner,
) {
  final isReceived = event.from != address;
  final otherAddress = isReceived ? event.from : event.to;
  final isWithVault =
      otherAddress == Env.vaultRealmAddress && vaultOwner != null;
  return (
    account: GnotAccount.wallet,
    counterpartyAddress: isWithVault ? vaultOwner : otherAddress,
    counterpartyAccount: isWithVault && vaultOwner == address
        ? GnotAccount.vault
        : null,
    amountInUgnot: event.amountInUgnot,
    isReceived: isReceived,
  );
}

_Movement _describeVaultMovement(_TransferEvent event, String address) {
  final isReceived = event.to == Env.vaultRealmAddress;
  final otherAddress = isReceived ? event.from : event.to;
  return (
    account: GnotAccount.vault,
    counterpartyAddress: otherAddress,
    counterpartyAccount: otherAddress == address ? GnotAccount.wallet : null,
    amountInUgnot: event.amountInUgnot,
    isReceived: isReceived,
  );
}

/// Who called the vault realm in [transaction], or null if nobody did.
String? _readVaultCaller(Map<String, Object?> transaction) {
  for (final message
      in (transaction['messages']! as List<Object?>)
          .cast<Map<String, Object?>>()) {
    // Other kinds of messages come back empty.
    final call = message['value']! as Map<String, Object?>;
    if (call['pkg_path'] == Env.vaultPackagePath) {
      return call['caller']! as String;
    }
  }
  return null;
}

List<_TransferEvent> _readTransferEvents(Map<String, Object?> transaction) {
  final response = transaction['response']! as Map<String, Object?>;
  return [
    for (final event
        in (response['events']! as List<Object?>).cast<Map<String, Object?>>())
      // Other kinds of events come back empty.
      if (event['coins'] case final String coins)
        if (_readUgnotAmount(coins) case final amountInUgnot?)
          (
            from: event['from']! as String,
            to: event['to']! as String,
            amountInUgnot: amountInUgnot,
          ),
  ];
}

// A deposit paid out in the same transaction, as the app once sent every
// payment, only passes through the vault. It is joined into one transfer
// between the two people.
List<_TransferEvent> _joinVaultSends(
  List<_TransferEvent> events,
  String? vaultOwner,
) {
  final hasDeposit = events.any((event) => event.to == Env.vaultRealmAddress);
  final hasPayout = events.any((event) => event.from == Env.vaultRealmAddress);
  if (vaultOwner == null || !hasDeposit || !hasPayout) return events;
  return [
    for (final event in events)
      if (event.from == Env.vaultRealmAddress)
        (from: vaultOwner, to: event.to, amountInUgnot: event.amountInUgnot)
      else if (event.to != Env.vaultRealmAddress)
        event,
  ];
}

/// The ugnot in [coins], such as `5foo,10ugnot`, or null if it has none.
int? _readUgnotAmount(String coins) {
  final match = RegExp(r'(?:^|,)(\d+)ugnot(?:,|$)').firstMatch(coins);
  return match == null ? null : int.parse(match.group(1)!);
}
