import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wallet/core/di/providers.dart';
import 'package:wallet/features/gnot_price/models/gnot_price.dart';

/// The price of GNOT, or null until the first check finds or misses one.
final gnotPriceProvider = NotifierProvider<GnotPriceNotifier, GnotPriceCheck?>(
  GnotPriceNotifier.new,
);

/// Reads the price and keeps the latest one on the phone, so it still shows
/// when no newer one can be read.
class GnotPriceNotifier extends Notifier<GnotPriceCheck?> {
  GnotPrice? _latestPrice;
  bool _isChecking = false;

  @override
  GnotPriceCheck? build() {
    unawaited(checkForNewPrice());
    return null;
  }

  Future<void> checkForNewPrice() async {
    if (_isChecking) return;
    _isChecking = true;
    try {
      _latestPrice ??= await ref.read(gnotPriceStorageProvider).loadPrice();
      // A slow answer must not leave an old price looking current.
      if (_latestPrice != null) _showLatestPrice();
      final newPrice = await _fetchPrice();
      _latestPrice = newPrice ?? _latestPrice;
      _showLatestPrice();
      if (newPrice != null && ref.mounted) {
        await ref.read(gnotPriceStorageProvider).savePrice(newPrice);
      }
    } finally {
      _isChecking = false;
    }
  }

  Future<GnotPrice?> _fetchPrice() async {
    if (!ref.mounted) return null;
    try {
      return await ref.read(gnotPriceClientProvider).fetchPrice();
    } on Exception catch (exception) {
      debugPrint('Could not read the GNOT price: $exception');
      return null;
    }
  }

  void _showLatestPrice() {
    if (!ref.mounted) return;
    state = GnotPriceCheck(
      latestPrice: _latestPrice,
      checkedAt: DateTime.now(),
    );
  }
}
