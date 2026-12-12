import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:wallet/core/config/env.dart';
import 'package:wallet/features/transfers/data_source/transfer_history_client.dart';
import 'package:wallet/features/transfers/models/transfer.dart';

final _now = DateTime.utc(2026, 12, 12, 12);

void main() {
  group('fetchTransfers', () {
    const wallet = 'g1wallet';
    const friend = 'g1friend';

    // Answers like onyx-1's indexer, where every block is an hour long.
    Future<List<Transfer>> fetchTransfersFrom(
      List<({int height, List<Map<String, String>> events})> transactions,
    ) => TransferHistoryClient(
      Uri.parse('http://fake-indexer'),
      httpClient: MockClient((request) async {
        final query = (jsonDecode(request.body) as Map)['query'] as String;
        return http.Response(
          jsonEncode({
            'data': query.contains('getTransactions')
                ? {
                    'getTransactions': [
                      for (final (:height, :events) in transactions)
                        {
                          'block_height': height,
                          'response': {'events': events},
                        },
                    ],
                  }
                : {
                    for (final (:height, events: _) in transactions)
                      'block$height': [
                        {
                          'time': _now
                              .add(Duration(hours: height))
                              .toIso8601String(),
                        },
                      ],
                  },
          }),
          200,
        );
      }),
    ).fetchTransfers(wallet);

    Map<String, String> transferEvent(String from, String to, String coins) => {
      'from': from,
      'to': to,
      'coins': coins,
    };

    test('reads direct transfers both ways with their block time', () async {
      final [received, sent] = await fetchTransfersFrom([
        (height: 2, events: [transferEvent(friend, wallet, '5foo,20ugnot')]),
        (height: 1, events: [transferEvent(wallet, friend, '10ugnot'), {}]),
      ]);

      expect(received.isReceived, isTrue);
      expect(received.counterpartyAddress, friend);
      expect(received.amountInUgnot, 20);
      expect(received.confirmedAt, _now.add(const Duration(hours: 2)));
      expect(sent.isReceived, isFalse);
      expect(sent.counterpartyAddress, friend);
      expect(sent.amountInUgnot, 10);
    });

    test('joins a send through the vault into one transfer', () async {
      List<Map<String, String>> sendThroughVault(String from, String to) => [
        transferEvent(from, Env.vaultRealmAddress, '10ugnot'),
        transferEvent(Env.vaultRealmAddress, to, '10ugnot'),
      ];
      final [received, sent] = await fetchTransfersFrom([
        (height: 2, events: sendThroughVault(friend, wallet)),
        (height: 1, events: sendThroughVault(wallet, friend)),
      ]);

      expect(received.isReceived, isTrue);
      expect(received.counterpartyAddress, friend);
      expect(sent.isReceived, isFalse);
      expect(sent.counterpartyAddress, friend);
    });

    test("leaves out other people's transfers and other coins", () async {
      expect(
        await fetchTransfersFrom([
          (
            height: 1,
            events: [
              transferEvent(friend, 'g1other', '10ugnot'),
              transferEvent(friend, wallet, '10notugnot'),
            ],
          ),
        ]),
        isEmpty,
      );
    });

    test('reports an indexer that fails', () {
      final client = TransferHistoryClient(
        Uri.parse('http://fake-indexer'),
        httpClient: MockClient((_) async => http.Response('busy', 503)),
      );
      expect(
        client.fetchTransfers(wallet),
        throwsA(isA<TransferHistoryException>()),
      );
    });
  });
}
