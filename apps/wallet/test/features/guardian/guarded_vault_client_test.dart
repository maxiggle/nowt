import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:wallet/core/network/indexer_query.dart';
import 'package:wallet/features/guardian/data_source/guarded_vault_client.dart';

const _guardianAddress = 'g16pt0x30c0h04r42hnu37uwrprr7qmu67edsezg';

// The indexer's answer for onyx-1 on Dec 13, 2026, cut to two vaults, with
// one transaction it cannot read.
const _guardedVaultsAnswer = '''
{"data":{"getTransactions":[
  {"messages":[{"value":{"caller":"g1vu9vdux97xc4ppe68yaah4m6k2q02ttdsnj5nu","func":"OpenVault"}}]},
  {"messages":[{"value":{}}]},
  {"messages":[{"value":{"caller":"g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5","func":"OpenVault"}}]}
]}}''';

void main() {
  test('finds the owners who opened a vault with this guardian', () async {
    Map<String, Object?>? sentVariables;
    final client = GuardedVaultClient(
      Uri.parse('http://fake-indexer'),
      httpClient: MockClient((request) async {
        final body = jsonDecode(request.body) as Map<String, Object?>;
        sentVariables = body['variables']! as Map<String, Object?>;
        return http.Response(_guardedVaultsAnswer, 200);
      }),
    );

    expect(await client.fetchGuardedVaultOwners(_guardianAddress), {
      'g1vu9vdux97xc4ppe68yaah4m6k2q02ttdsnj5nu',
      'g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5',
    });
    expect(sentVariables, {'guardianAddress': _guardianAddress});
  });

  test('finds no owners when the indexer has no match', () async {
    final client = GuardedVaultClient(
      Uri.parse('http://fake-indexer'),
      httpClient: MockClient(
        (_) async => http.Response('{"data":{"getTransactions":null}}', 200),
      ),
    );

    expect(await client.fetchGuardedVaultOwners(_guardianAddress), isEmpty);
  });

  test('reports an indexer that fails', () {
    final client = GuardedVaultClient(
      Uri.parse('http://fake-indexer'),
      httpClient: MockClient((_) async => http.Response('busy', 503)),
    );

    expect(
      client.fetchGuardedVaultOwners(_guardianAddress),
      throwsA(isA<IndexerException>()),
    );
  });
}
