import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wallet/core/theme/app_text_styles.dart';
import 'package:wallet/core/theme/home_colors.dart';
import 'package:wallet/features/gnot_price/models/gnot_price.dart';
import 'package:wallet/features/gnot_price/providers/gnot_price_provider.dart';
import 'package:wallet/features/transfers/widgets/transfer_row.dart';

/// A card with the price of GNOT over its change in a day, or over its age
/// once no newer price came in.
class GnotPriceSummary extends ConsumerWidget {
  const GnotPriceSummary({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final priceCheck = ref.watch(gnotPriceProvider);
    final price = priceCheck?.latestPrice;
    if (priceCheck == null || price == null) {
      return _buildCard(
        context,
        priceLabel: r'$–',
        detail: priceCheck == null ? 'Loading…' : 'Not available',
      );
    }
    final priceLabel = _formatPriceInUsd(price.priceInUsd);
    final now = priceCheck.checkedAt;
    if (!isPriceCurrent(price, now: now)) {
      return _buildCard(
        context,
        priceLabel: priceLabel,
        detail: 'Updated ${describeTimeSince(price.updatedAt, now: now)}',
      );
    }
    final isRising = price.dayChangeInPercent >= 0;
    return _buildCard(
      context,
      priceLabel: priceLabel,
      detail:
          '${isRising ? '+' : ''}'
          '${price.dayChangeInPercent.toStringAsFixed(1)}% in 24h',
      detailColor: isRising ? HomeColors.green : HomeColors.fallingPrice,
    );
  }

  Widget _buildCard(
    BuildContext context, {
    required String priceLabel,
    required String detail,
    Color detailColor = HomeColors.mutedText,
  }) => Container(
    decoration: BoxDecoration(
      color: HomeColors.card,
      borderRadius: BorderRadius.circular(12),
    ),
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        _buildLine(priceLabel, AppTextStyles.headline(context)),
        _buildLine(
          detail,
          AppTextStyles.xsRegular(context, color: detailColor),
        ),
      ],
    ),
  );

  Widget _buildLine(String text, TextStyle style) => FittedBox(
    alignment: Alignment.centerLeft,
    fit: BoxFit.scaleDown,
    child: Text(text, style: style),
  );
}

String _formatPriceInUsd(double priceInUsd) =>
    '\$${priceInUsd.toStringAsFixed(priceInUsd < 1 ? 4 : 2)}';
