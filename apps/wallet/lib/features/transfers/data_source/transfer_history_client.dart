import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:wallet/core/config/env.dart';
import 'package:wallet/features/transfers/models/transfer.dart';

const _maximumTransactionCount = 100;
const _requestTimeout = Duration(seconds: 20);

// The bank records every coin movement as a transfer event, including the
// ones a realm makes, so this also finds GNOT sent through a vault.
const _transfersQuery =
    '''
query Transfers(\$address: String!) {
  getTransactions(
    where: {
      success: {eq: true}
      _or: [
        {response: {events: {TransferEvent: {from: {eq: \$address}}}}}
        {response: {events: {TransferEvent: {to: {eq: \$address}}}}}
      ]
    }
    order: {heightAndIndex: DESC}
    limit: $_maximumTransactionCount
  ) {
    block_height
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

  /// The transfers in the last [_maximumTransactionCount] transactions that
  /// moved GNOT to or from [address], latest first.
  ///
  /// Throws [TransferHistoryException] if the indexer does not answer.
  Future<List<Transfer>> fetchTransfers(String address) async {
    try {
      final transactions =
          (await _queryIndexer(_transfersQuery, {
                'address': address,
              }))['getTransactions']!
              as List<Object?>;
      final transfersByHeight = [
        for (final transaction in transactions.cast<Map<String, Object?>>())
          (
            blockHeight: transaction['block_height']! as int,
            transferEvents: _readTransferEvents(transaction),
          ),
      ];
      final blockTimes = await _fetchBlockTimes({
        for (final (:blockHeight, transferEvents: _) in transfersByHeight)
          blockHeight,
      });
      return [
        for (final (:blockHeight, :transferEvents) in transfersByHeight)
          for (final event in transferEvents)
            if (event.from == address || event.to == address)
              Transfer(
                counterpartyAddress: event.from == address
                    ? event.to
                    : event.from,
                amountInUgnot: event.amountInUgnot,
                isReceived: event.from != address,
                confirmedAt: blockTimes[blockHeight]!,
              ),
      ];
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

// A send through the vault moves GNOT twice, into the realm and out of it.
// It is joined into one transfer between the two people.
List<_TransferEvent> _readTransferEvents(Map<String, Object?> transaction) {
  final response = transaction['response']! as Map<String, Object?>;
  final events = [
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
  final depositors = [
    for (final event in events)
      if (event.to == Env.vaultRealmAddress) event.from,
  ];
  final hasVaultPayout = events.any(
    (event) => event.from == Env.vaultRealmAddress,
  );
  if (depositors.isEmpty || !hasVaultPayout) return events;
  return [
    for (final event in events)
      if (event.from == Env.vaultRealmAddress)
        (
          from: depositors.first,
          to: event.to,
          amountInUgnot: event.amountInUgnot,
        )
      else if (event.to != Env.vaultRealmAddress)
        event,
  ];
}

/// The ugnot in [coins], such as `5foo,10ugnot`, or null if it has none.
int? _readUgnotAmount(String coins) {
  final match = RegExp(r'(?:^|,)(\d+)ugnot(?:,|$)').firstMatch(coins);
  return match == null ? null : int.parse(match.group(1)!);
}
