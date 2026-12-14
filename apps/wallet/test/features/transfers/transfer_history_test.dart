import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:wallet/core/config/env.dart';
import 'package:wallet/core/network/indexer_query.dart';
import 'package:wallet/features/transfers/data_source/transfer_history_client.dart';
import 'package:wallet/features/transfers/models/gnot_account.dart';
import 'package:wallet/features/transfers/models/recent_recipients.dart';
import 'package:wallet/features/transfers/models/transfer.dart';
import 'package:wallet/features/transfers/widgets/transfer_row.dart';

final _now = DateTime.utc(2026, 12, 12, 12);

void main() {
  test('recent recipients are distinct and latest first', () {
    final sentTransfers = [
      for (final address in ['g1first', 'g1second', 'g1first', 'g1third'])
        Transfer(
          counterpartyAddress: address,
          amountInUgnot: 1000000,
          isReceived: false,
          confirmedAt: _now,
        ),
    ];

    expect(listRecentRecipients(sentTransfers, maximumCount: 2), [
      'g1first',
      'g1second',
    ]);
  });

  test('moving GNOT into the vault makes no recipient', () {
    final transfers = [
      Transfer(
        counterpartyAddress: 'g1wallet',
        counterpartyAccount: GnotAccount.vault,
        amountInUgnot: 5,
        isReceived: false,
        confirmedAt: _now,
      ),
    ];

    expect(listRecentRecipients(transfers, maximumCount: 3), isEmpty);
  });

  group('fetchTransferHistory', () {
    const wallet = 'g1wallet';
    const friend = 'g1friend';

    // Answers like onyx-1's indexer, where every block is an hour long.
    Future<TransferHistory> fetchHistoryFrom(
      List<
        ({int height, List<Map<String, String>> events, String? vaultCaller})
      >
      transactions, {
      String? approvedVaultOwner,
    }) => TransferHistoryClient(
      Uri.parse('http://fake-indexer'),
      httpClient: MockClient((request) async {
        final query = (jsonDecode(request.body) as Map)['query'] as String;
        return http.Response(
          jsonEncode({
            'data': query.contains('getTransactions')
                ? {
                    'getTransactions': [
                      for (final (:height, :events, :vaultCaller)
                          in transactions)
                        {
                          'block_height': height,
                          'messages': [
                            {
                              'value': {
                                if (vaultCaller != null) ...{
                                  'caller': vaultCaller,
                                  'pkg_path': Env.vaultPackagePath,
                                  'func': approvedVaultOwner == null
                                      ? 'Withdraw'
                                      : 'ApproveWithdrawal',
                                  'args': [?approvedVaultOwner, '1'],
                                },
                              },
                            },
                          ],
                          'response': {'events': events},
                        },
                    ],
                  }
                : {
                    for (final (:height, events: _, vaultCaller: _)
                        in transactions)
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
    ).fetchTransferHistory(wallet);

    Map<String, String> transferEvent(String from, String to, String coins) => {
      'from': from,
      'to': to,
      'coins': coins,
    };

    test('is empty when the indexer has no match', () async {
      final history = await TransferHistoryClient(
        Uri.parse('http://fake-indexer'),
        httpClient: MockClient(
          (_) async => http.Response('{"data":{"getTransactions":null}}', 200),
        ),
      ).fetchTransferHistory(wallet);

      expect(history.walletTransfers, isEmpty);
      expect(history.vaultTransfers, isEmpty);
    });

    test('reads direct transfers both ways with their block time', () async {
      final history = await fetchHistoryFrom([
        (
          height: 2,
          events: [transferEvent(friend, wallet, '5foo,20ugnot')],
          vaultCaller: null,
        ),
        (
          height: 1,
          events: [transferEvent(wallet, friend, '10ugnot'), {}],
          vaultCaller: null,
        ),
      ]);
      final [received, sent] = history.walletTransfers;
      expect(history.vaultTransfers, isEmpty);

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
      final history = await fetchHistoryFrom([
        (
          height: 2,
          events: sendThroughVault(friend, wallet),
          vaultCaller: friend,
        ),
        (
          height: 1,
          events: sendThroughVault(wallet, friend),
          vaultCaller: wallet,
        ),
      ]);
      final [received, sent] = history.walletTransfers;
      expect(history.vaultTransfers, isEmpty);

      expect(received.isReceived, isTrue);
      expect(received.counterpartyAddress, friend);
      expect(sent.isReceived, isFalse);
      expect(sent.counterpartyAddress, friend);
    });

    test('shows a deposit in both the wallet and the vault', () async {
      final history = await fetchHistoryFrom([
        (
          height: 1,
          events: [transferEvent(wallet, Env.vaultRealmAddress, '10ugnot')],
          vaultCaller: wallet,
        ),
      ]);

      final walletTransfer = history.walletTransfers.single;
      expect(walletTransfer.isReceived, isFalse);
      expect(walletTransfer.counterpartyAccount, GnotAccount.vault);
      final vaultTransfer = history.vaultTransfers.single;
      expect(vaultTransfer.isReceived, isTrue);
      expect(vaultTransfer.counterpartyAccount, GnotAccount.wallet);
    });

    test('shows what the vault paid someone in the vault only', () async {
      final history = await fetchHistoryFrom([
        (
          height: 1,
          events: [transferEvent(Env.vaultRealmAddress, friend, '10ugnot')],
          vaultCaller: wallet,
        ),
      ]);

      expect(history.walletTransfers, isEmpty);
      final payment = history.vaultTransfers.single;
      expect(payment.isReceived, isFalse);
      expect(payment.counterpartyAddress, friend);
      expect(payment.counterpartyAccount, isNull);
    });

    test("a payment a guardian approved is the owner's", () async {
      final approvalByGuardian = [
        (
          height: 1,
          events: [transferEvent(Env.vaultRealmAddress, 'g1shop', '10ugnot')],
          vaultCaller: friend,
        ),
      ];
      final ownersHistory = await fetchHistoryFrom(
        approvalByGuardian,
        approvedVaultOwner: wallet,
      );

      expect(ownersHistory.walletTransfers, isEmpty);
      final payment = ownersHistory.vaultTransfers.single;
      expect(payment.isReceived, isFalse);
      expect(payment.counterpartyAddress, 'g1shop');
    });

    test("approving does not list the payment as the guardian's", () async {
      final guardiansHistory = await fetchHistoryFrom([
        (
          height: 1,
          events: [transferEvent(Env.vaultRealmAddress, 'g1shop', '10ugnot')],
          vaultCaller: wallet,
        ),
      ], approvedVaultOwner: friend);

      expect(guardiansHistory.walletTransfers, isEmpty);
      expect(guardiansHistory.vaultTransfers, isEmpty);
    });

    test("names the owner of another person's vault that paid", () async {
      final history = await fetchHistoryFrom([
        (
          height: 1,
          events: [transferEvent(Env.vaultRealmAddress, wallet, '10ugnot')],
          vaultCaller: friend,
        ),
      ]);

      expect(history.vaultTransfers, isEmpty);
      final payment = history.walletTransfers.single;
      expect(payment.isReceived, isTrue);
      expect(payment.counterpartyAddress, friend);
      expect(payment.counterpartyAccount, isNull);
    });

    test("leaves out other people's transfers and other coins", () async {
      final history = await fetchHistoryFrom([
        (
          height: 1,
          events: [
            transferEvent(friend, 'g1other', '10ugnot'),
            transferEvent(friend, wallet, '10notugnot'),
          ],
          vaultCaller: null,
        ),
      ]);

      expect(history.walletTransfers, isEmpty);
      expect(history.vaultTransfers, isEmpty);
    });

    test('reports an indexer that fails', () {
      final client = TransferHistoryClient(
        Uri.parse('http://fake-indexer'),
        httpClient: MockClient((_) async => http.Response('busy', 503)),
      );
      expect(
        client.fetchTransferHistory(wallet),
        throwsA(isA<IndexerException>()),
      );
    });
  });

  test('describeTimeSince counts minutes, hours, then days', () {
    String describeAge(Duration age) =>
        describeTimeSince(_now.subtract(age), now: _now);

    expect(describeAge(const Duration(seconds: 59)), 'Just now');
    expect(describeAge(const Duration(minutes: 59)), '59m ago');
    expect(describeAge(const Duration(hours: 23)), '23h ago');
    expect(describeAge(const Duration(hours: 47)), '1 day ago');
    expect(describeAge(const Duration(days: 2)), '2 days ago');
  });
}
