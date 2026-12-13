import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:wallet/features/gnot_price/models/gnot_price.dart';

// The market price of GNOT, whichever network the wallet runs on.
final Uri _priceUrl = Uri.parse('https://api.onbloc.xyz/v1/prices/gno-land');
const _requestTimeout = Duration(seconds: 20);

/// Reads the GNOT price that Onbloc serves to its explorer, Gnoscan.
class GnotPriceClient {
  GnotPriceClient({http.Client? httpClient})
    : _httpClient = httpClient ?? http.Client();

  final http.Client _httpClient;

  /// Throws [GnotPriceException] if the answer holds no price, and the
  /// connection's own exception if there is no answer.
  Future<GnotPrice> fetchPrice() async {
    final response = await _httpClient.get(_priceUrl).timeout(_requestTimeout);
    if (response.statusCode != 200) {
      throw GnotPriceException('HTTP status ${response.statusCode}');
    }
    // Onbloc does not document this answer, so its shape may change.
    if (jsonDecode(utf8.decode(response.bodyBytes)) case {
      'data': {
        'data': {
          'price': final String priceInUsd,
          'changeRateOneDay': final num dayChangeInPercent,
          'priceAt': final String updatedAt,
        },
      },
    }) {
      return GnotPrice(
        priceInUsd: double.parse(priceInUsd),
        dayChangeInPercent: dayChangeInPercent.toDouble(),
        updatedAt: DateTime.parse(updatedAt),
      );
    }
    throw const GnotPriceException('The answer holds no price.');
  }
}

class GnotPriceException implements Exception {
  const GnotPriceException(this.message);

  final String message;

  @override
  String toString() => 'GnotPriceException: $message';
}
