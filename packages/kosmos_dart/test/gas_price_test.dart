import 'package:kosmos_dart/kosmos_dart.dart';
import 'package:test/test.dart';

import 'gno_rpc_client_test.dart' show createClientAnsweringWith;

// The raw JSON-RPC response of onyx-1 (rpc.onyx.testnets.gno.land) to
// auth/gasprice, captured with curl on Dec 5, 2026. Data decodes to
// {"gas": "1000", "price": "1ugnot"}.
const gasPriceResponse = '''
{
  "jsonrpc": "2.0",
  "id": 1,
  "result": {
    "response": {
      "ResponseBase": {
        "Error": null,
        "Data": "ewogICJnYXMiOiAiMTAwMCIsCiAgInByaWNlIjogIjF1Z25vdCIKfQ==",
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

// What tm2 answers before any gas price is set, as its GasPriceKeeper
// returns an empty std.GasPrice: {"gas": "0", "price": ""}.
const unsetGasPriceResponse = '''
{
  "jsonrpc": "2.0",
  "id": 1,
  "result": {
    "response": {
      "ResponseBase": {
        "Error": null,
        "Data": "eyJnYXMiOiIwIiwicHJpY2UiOiIifQ==",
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
  group('fetchGasPrice', () {
    test('queries auth/gasprice', () async {
      final (client, requestBodies) = createClientAnsweringWith(
        gasPriceResponse,
      );

      await client.fetchGasPrice();

      expect(requestBodies.single['params'], {
        'path': 'auth/gasprice',
        'data': '',
      });
    });

    test('returns the price and the gas it buys', () async {
      final (client, _) = createClientAnsweringWith(gasPriceResponse);

      final gasPrice = await client.fetchGasPrice();

      expect(gasPrice.priceInUgnot, 1);
      expect(gasPrice.gasAmount, 1000);
    });

    test('returns a zero price when the chain has set none', () async {
      final (client, _) = createClientAnsweringWith(unsetGasPriceResponse);

      final gasPrice = await client.fetchGasPrice();

      expect(gasPrice.priceInUgnot, 0);
      expect(gasPrice.calculateFeeInUgnot(1000000), 0);
    });
  });

  group('GasPrice.calculateFeeInUgnot', () {
    const gasPrice = GasPrice(priceInUgnot: 1, gasAmount: 1000);

    test('pays the price for every gas unit', () {
      expect(gasPrice.calculateFeeInUgnot(2000000), 2000);
    });

    test('rounds a part of the gas amount up', () {
      expect(gasPrice.calculateFeeInUgnot(932648), 933);
    });

    test('does not overflow for large prices', () {
      const expensiveGasPrice = GasPrice(
        priceInUgnot: 1000000000,
        gasAmount: 3,
      );

      expect(expensiveGasPrice.calculateFeeInUgnot(3000000000), 1e18.toInt());
    });
  });
}
