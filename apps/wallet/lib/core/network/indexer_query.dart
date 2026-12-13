import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

const _requestTimeout = Duration(seconds: 20);

/// Runs a GraphQL [query] on the transaction indexer at [indexerUrl] and
/// returns its `data`.
///
/// Throws [IndexerException] if the indexer does not answer it.
Future<Map<String, Object?>> queryIndexer(
  Uri indexerUrl,
  String query, {
  required http.Client httpClient,
  Map<String, Object?> variables = const {},
}) async {
  try {
    final response = await httpClient
        .post(
          indexerUrl,
          headers: {'content-type': 'application/json'},
          body: jsonEncode({'query': query, 'variables': variables}),
        )
        .timeout(_requestTimeout);
    if (response.statusCode != 200) {
      throw IndexerException('HTTP status ${response.statusCode}');
    }
    final answer =
        jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, Object?>;
    if (answer['errors'] case final errors?) {
      throw IndexerException('$errors');
    }
    return answer['data']! as Map<String, Object?>;
  } on http.ClientException catch (exception) {
    throw IndexerException(exception.message);
  } on TimeoutException {
    throw const IndexerException('The indexer did not answer.');
  } on FormatException catch (exception) {
    throw IndexerException(exception.message);
  }
}

class IndexerException implements Exception {
  const IndexerException(this.message);

  final String message;

  @override
  String toString() => 'IndexerException: $message';
}
