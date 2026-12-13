import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:wallet/features/gnot_price/models/gnot_price.dart';

const _latestPricePreference = 'latestGnotPrice';

/// Keeps the latest price, to show while no newer one can be read.
class GnotPriceStorage {
  GnotPriceStorage(this._preferences);

  final SharedPreferencesAsync _preferences;

  Future<GnotPrice?> loadPrice() async {
    final priceJson = await _preferences.getString(_latestPricePreference);
    if (priceJson == null) return null;
    final price = jsonDecode(priceJson) as Map<String, Object?>;
    return GnotPrice(
      priceInUsd: (price['priceInUsd']! as num).toDouble(),
      dayChangeInPercent: (price['dayChangeInPercent']! as num).toDouble(),
      updatedAt: DateTime.parse(price['updatedAt']! as String),
    );
  }

  Future<void> savePrice(GnotPrice price) => _preferences.setString(
    _latestPricePreference,
    jsonEncode({
      'priceInUsd': price.priceInUsd,
      'dayChangeInPercent': price.dayChangeInPercent,
      'updatedAt': price.updatedAt.toIso8601String(),
    }),
  );
}
