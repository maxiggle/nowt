import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kosmos_dart/kosmos_dart.dart';
import 'package:test/test.dart';

import 'gno_rpc_client_test.dart' show rpcUrl;
import 'grc20_token_responses.dart';

const factoryTokenPath = 'gno.land/r/demo/defi/grc20factory.GBLD';
const wugnotTokenPath = 'gno.land/r/gnoland/wugnot.wugnot';
const tokenHolderAddress = 'g18x79f550x9vsdglt4ujmkczunnknl0f8hwgadp';
const recipientAddress = 'g1us8428u2a5satrlxzagqqa5m6vmuze025anjlj';

const Map<String, ({String tokenPaths, String functions})>
responsesByRealmPackagePath = {
  'gno.land/r/gnoland/wugnot': (
    tokenPaths: wugnotTokenPathsResponse,
    functions: wugnotFunctionsResponse,
  ),
  'gno.land/r/demo/defi/grc20factory': (
    tokenPaths: factoryTokenPathsResponse,
    functions: factoryFunctionsResponse,
  ),
  'gno.land/r/nym-continuum418/arena': (
    tokenPaths: arenaTokenPathsResponse,
    functions: arenaFunctionsResponse,
  ),
  'gno.land/r/samcrew/launchpad/tokens/v1': (
    tokenPaths: launchpadTokenPathsResponse,
    functions: launchpadFunctionsResponse,
  ),
  'gno.land/r/g1h4uze80ughjth8g3pv9dqmempg9j29zzktvql4/probea': (
    tokenPaths: probeaTokenPathsResponse,
    functions: probeaFunctionsResponse,
  ),
};

// Answers each abci_query with the onyx-1 response captured for it, and
// records each query as its path and decoded data.
(GnoRpcClient, List<(String, String)>) createClientAnsweringLikeOnyx({
  String nameResponse = factoryTokenNameResponse,
}) {
  final queries = <(String, String)>[];
  final httpClient = MockClient((request) async {
    final requestBody = jsonDecode(request.body) as Map<String, Object?>;
    final parameters = requestBody['params']! as Map<String, Object?>;
    final path = parameters['path']! as String;
    final data = utf8.decode(base64.decode(parameters['data']! as String));
    queries.add((path, data));
    return http.Response(answerQuery(path, data, nameResponse), 200);
  });
  return (GnoRpcClient(rpcUrl, httpClient: httpClient), queries);
}

String answerQuery(String path, String data, String nameResponse) {
  if (path == 'vm/qfuncs') return responsesByRealmPackagePath[data]!.functions;
  if (data.contains('GetRegistry().Iterate(')) {
    return responsesByRealmPackagePath.entries
        .firstWhere((entry) => data.contains('"${entry.key}."'))
        .value
        .tokenPaths;
  }
  if (data.contains('.NOPE")')) return unknownTokenResponse;
  if (data.endsWith('.GetName()')) return nameResponse;
  if (data.endsWith('.GetSymbol()')) return factoryTokenSymbolResponse;
  if (data.endsWith('.GetDecimals()')) return factoryTokenDecimalsResponse;
  return factoryTokenBalanceResponse;
}

void main() {
  group('fetchGrc20Token', () {
    test('reads the name, symbol and decimals through the registry', () async {
      final (client, queries) = createClientAnsweringLikeOnyx();

      final token = await client.fetchGrc20Token(factoryTokenPath);

      expect(token.tokenPath, factoryTokenPath);
      expect(token.name, 'GnoBuilder Coin');
      expect(token.symbol, 'GBLD');
      expect(token.decimals, 6);
      expect(queries, [
        for (final methodCall in ['GetName()', 'GetSymbol()', 'GetDecimals()'])
          (
            'vm/qeval',
            'gno.land/r/nt/grc20reg/v0.MustGet("$factoryTokenPath")'
                '.$methodCall',
          ),
      ]);
    });

    test('unquotes a name the way the node quotes it', () async {
      final (client, _) = createClientAnsweringLikeOnyx(
        nameResponse: escapedStringResponse,
      );

      final token = await client.fetchGrc20Token(factoryTokenPath);

      // The node escapes the unprintable rune and the raw bytes; the invalid
      // byte 0xff decodes to the replacement character.
      expect(token.name, 'q"b\\s é­\x01�\t😀');
    });

    test('throws Grc20TokenNotFoundException for an unknown token', () {
      final (client, _) = createClientAnsweringLikeOnyx();

      expect(
        client.fetchGrc20Token('gno.land/r/demo/defi/grc20factory.NOPE'),
        throwsA(
          isA<Grc20TokenNotFoundException>().having(
            (exception) => exception.tokenPath,
            'tokenPath',
            'gno.land/r/demo/defi/grc20factory.NOPE',
          ),
        ),
      );
    });

    test('rejects a malformed token path before querying', () async {
      final (client, queries) = createClientAnsweringLikeOnyx();

      for (final malformedTokenPath in [
        'gno.land/r/demo/defi/grc20factory',
        'gno.land/r/demo/defi/grc20factory.',
        'gno.land/r/demo/defi/grc20factory.GB"LD',
        r'gno.land/r/demo\x.GBLD',
        'GBLD',
        '',
      ]) {
        await expectLater(
          client.fetchGrc20Token(malformedTokenPath),
          throwsA(isA<InvalidGrc20TokenPathException>()),
          reason: malformedTokenPath,
        );
      }
      expect(queries, isEmpty);
    });
  });

  group('fetchGrc20TokenBalance', () {
    test('returns the balance in base units', () async {
      final (client, queries) = createClientAnsweringLikeOnyx();

      final balanceInBaseUnits = await client.fetchGrc20TokenBalance(
        factoryTokenPath,
        tokenHolderAddress,
      );

      expect(balanceInBaseUnits, BigInt.from(1000000));
      expect(queries.single, (
        'vm/qeval',
        'gno.land/r/nt/grc20reg/v0.MustGet("$factoryTokenPath")'
            '.BalanceOf("$tokenHolderAddress")',
      ));
    });

    test('rejects a malformed owner address before querying', () async {
      final (client, queries) = createClientAnsweringLikeOnyx();

      await expectLater(
        client.fetchGrc20TokenBalance(factoryTokenPath, 'not-an-address'),
        throwsA(isA<InvalidAddressException>()),
      );
      expect(queries, isEmpty);
    });
  });

  group('buildGrc20TokenTransfer', () {
    Future<MsgCall> buildTransfer(
      String tokenPath, {
      String toAddress = recipientAddress,
    }) {
      final (client, _) = createClientAnsweringLikeOnyx();
      return client.buildGrc20TokenTransfer(
        tokenPath,
        fromAddress: tokenHolderAddress,
        toAddress: toAddress,
        amountInBaseUnits: BigInt.from(1250000),
      );
    }

    Matcher throwsUnsupportedTransfer(String reasonPart) => throwsA(
      isA<UnsupportedGrc20TransferException>().having(
        (exception) => exception.reason,
        'reason',
        contains(reasonPart),
      ),
    );

    test('calls Transfer(to, amount) of a realm with one token', () async {
      final transfer = await buildTransfer(wugnotTokenPath);

      expect(transfer.callerAddress, tokenHolderAddress);
      expect(transfer.packagePath, 'gno.land/r/gnoland/wugnot');
      expect(transfer.functionName, 'Transfer');
      expect(transfer.arguments, [recipientAddress, '1250000']);
      expect(transfer.sendInUgnot, 0);
    });

    test('calls Transfer(symbol, to, amount) of a multi-token realm', () async {
      final transfer = await buildTransfer(factoryTokenPath);

      expect(transfer.packagePath, 'gno.land/r/demo/defi/grc20factory');
      expect(transfer.functionName, 'Transfer');
      expect(transfer.arguments, ['GBLD', recipientAddress, '1250000']);
    });

    test('refuses Transfer(to, amount) shared by several tokens', () {
      expect(
        buildTransfer('gno.land/r/nym-continuum418/arena.EMBR'),
        throwsUnsupportedTransfer('registers 2 tokens'),
      );
    });

    test('refuses a Transfer declared another way', () {
      expect(
        buildTransfer('gno.land/r/samcrew/launchpad/tokens/v1.T1'),
        throwsUnsupportedTransfer('Transfer(id string, to string'),
      );
    });

    test('refuses a realm without a Transfer', () {
      expect(
        buildTransfer(
          'gno.land/r/g1h4uze80ughjth8g3pv9dqmempg9j29zzktvql4/probea.PROBEA',
        ),
        throwsUnsupportedTransfer('has no Transfer function'),
      );
    });

    test('throws Grc20TokenNotFoundException for an unregistered symbol', () {
      expect(
        buildTransfer('gno.land/r/demo/defi/grc20factory.NOPE'),
        throwsA(isA<Grc20TokenNotFoundException>()),
      );
    });

    test('rejects a malformed recipient address', () {
      expect(
        buildTransfer(wugnotTokenPath, toAddress: 'not-an-address'),
        throwsA(isA<InvalidAddressException>()),
      );
    });
  });
}
