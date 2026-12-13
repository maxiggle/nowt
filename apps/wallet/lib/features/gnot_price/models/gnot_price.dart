// The service lists a new price about every 30 seconds.
const _oldestCurrentPriceAge = Duration(minutes: 2);

/// What one GNOT traded for at [updatedAt].
class GnotPrice {
  const GnotPrice({
    required this.priceInUsd,
    required this.dayChangeInPercent,
    required this.updatedAt,
  });

  final double priceInUsd;
  final double dayChangeInPercent;
  final DateTime updatedAt;
}

/// The latest known price, as of the last time the app looked for a newer one.
class GnotPriceCheck {
  const GnotPriceCheck({required this.latestPrice, required this.checkedAt});

  /// Null when no price was ever read on this phone.
  final GnotPrice? latestPrice;
  final DateTime checkedAt;
}

bool isPriceCurrent(GnotPrice price, {required DateTime now}) =>
    now.difference(price.updatedAt) < _oldestCurrentPriceAge;
