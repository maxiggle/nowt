import 'package:test/test.dart';

import 'gno_rpc_client_test.dart'
    show createClientAnsweringWith, signerAddress, unusedAddress;

// Raw JSON-RPC responses from onyx-1 (rpc.onyx.testnets.gno.land), captured
// with curl on Dec 3, 2026. The signer is the public gnodev test1 address
// (TEST ONLY), which holds ugnot and a realm-issued coin there.
const balancesWithTwoCoinsResponse = '''
{
  "jsonrpc": "2.0",
  "id": 1,
  "result": {
    "response": {
      "ResponseBase": {
        "Error": null,
        "Data": "IjMwMC9nbm8ubGFuZC9yL2cxamc4bXR1dHU5a2hoZndjNG54bXVoY3BmdGYwcGFqZGhmdnNxZjUvbngwOnRlc3Rjb2luLDQyNTIzOTMwMHVnbm90Ig==",
        "Events": null,
        "Log": "",
        "Info": ""
      },
      "Key": null,
      "Value": null,
      "Proof": null,
      "Height": "0"
    }
  }
}
''';

const balancesEmptyResponse = '''
{
  "jsonrpc": "2.0",
  "id": 1,
  "result": {
    "response": {
      "ResponseBase": {
        "Error": null,
        "Data": "IiI=",
        "Events": null,
        "Log": "",
        "Info": ""
      },
      "Key": null,
      "Value": null,
      "Proof": null,
      "Height": "0"
    }
  }
}
''';

void main() {
  group('fetchBalances', () {
    test('queries bank/balances for the address', () async {
      final (client, requestBodies) = createClientAnsweringWith(
        balancesWithTwoCoinsResponse,
      );

      await client.fetchBalances(signerAddress);

      expect(requestBodies.single['method'], 'abci_query');
      expect(requestBodies.single['params'], {
        'path': 'bank/balances/$signerAddress',
        'data': '',
      });
    });

    test('returns every coin with its denomination and amount', () async {
      final (client, _) = createClientAnsweringWith(
        balancesWithTwoCoinsResponse,
      );

      final balances = await client.fetchBalances(signerAddress);

      expect(
        balances.map((coin) => (coin.denomination, coin.amount)),
        [
          (
            '/gno.land/r/g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5/nx0:testcoin',
            BigInt.from(300),
          ),
          ('ugnot', BigInt.from(425239300)),
        ],
      );
    });

    test('returns no coins for an address never seen', () async {
      final (client, _) = createClientAnsweringWith(balancesEmptyResponse);

      expect(await client.fetchBalances(unusedAddress), isEmpty);
    });
  });
}
