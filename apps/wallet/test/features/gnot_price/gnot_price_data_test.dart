import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wallet/features/gnot_price/data_source/gnot_price_client.dart';
import 'package:wallet/features/gnot_price/data_source/gnot_price_storage.dart';
import 'package:wallet/features/gnot_price/models/gnot_price.dart';

// Onbloc's answer on Dec 13, 2026.
const _priceAnswer =
    '{"data":{"data":{"priceAt":"2026-12-13T11:40:35.889Z",'
    '"oneDayAgoPrice":"0.04231963870143153",'
    '"oneDayAgoPriceAt":"2026-12-12T11:39:50.872Z",'
    '"changeRateOneDay":-13.273300945574114,'
    '"circulatingSupply":"340035941.189843","assetId":"gno-land",'
    '"name":"Gno.land","symbol":"GNOT","quoteCurrency":"USD",'
    '"provider":"CMC","price":"0.03670242569751087","status":"fresh",'
    '"providerAssetId":40890}},"message":"Success"}';

class _FakePreferences extends Fake implements SharedPreferencesAsync {
  final _values = <String, String>{};

  @override
  Future<String?> getString(String key) async => _values[key];

  @override
  Future<void> setString(String key, String value) async =>
      _values[key] = value;
}

void main() {
  GnotPriceClient buildClient(String answer, {int statusCode = 200}) =>
      GnotPriceClient(
        httpClient: MockClient((_) async => http.Response(answer, statusCode)),
      );

  test('reads the price Onbloc answers', () async {
    final price = await buildClient(_priceAnswer).fetchPrice();

    expect(price.priceInUsd, 0.03670242569751087);
    expect(price.dayChangeInPercent, -13.273300945574114);
    expect(price.updatedAt, DateTime.utc(2026, 12, 13, 11, 40, 35, 889));
  });

  test('refuses an answer without a price', () async {
    await expectLater(
      buildClient('{"data":{"data":null}}').fetchPrice(),
      throwsA(isA<GnotPriceException>()),
    );
    await expectLater(
      buildClient('Bad gateway', statusCode: 502).fetchPrice(),
      throwsA(isA<GnotPriceException>()),
    );
  });

  test('stores the latest price', () async {
    final storage = GnotPriceStorage(_FakePreferences());
    expect(await storage.loadPrice(), isNull);

    final updatedAt = DateTime.utc(2026, 12, 13, 11, 40, 35, 889);
    await storage.savePrice(
      GnotPrice(
        priceInUsd: 0.0367,
        dayChangeInPercent: -13.27,
        updatedAt: updatedAt,
      ),
    );

    final storedPrice = await storage.loadPrice();
    expect(storedPrice!.priceInUsd, 0.0367);
    expect(storedPrice.dayChangeInPercent, -13.27);
    expect(storedPrice.updatedAt, updatedAt);
  });
}
