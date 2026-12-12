import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gno_dart/gno_dart.dart';
import 'package:wallet/core/theme/app_text_styles.dart';
import 'package:wallet/core/theme/home_colors.dart';
import 'package:wallet/features/home/providers/wallet_balance_provider.dart';
import 'package:wallet/features/home/widgets/green_pill.dart';

/// The lavender panel with the balance, and the vault's daily limit in the
/// pill on its lower edge.
class HomeHeader extends ConsumerWidget {
  const HomeHeader({required this.onOpenNotifications, super.key});

  /// The header's height below the status bar, with the black strip that
  /// holds the lower half of the pill.
  static const double heightBelowStatusBar = _panelHeight + _pillStripHeight;
  static const _panelHeight = 222.0;
  static const _pillStripHeight = 38.0;

  final VoidCallback onOpenNotifications;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final walletBalance = ref.watch(walletBalanceProvider);
    final hasAlert = ref.watch(walletAlertProvider) != null;
    final statusBarHeight = MediaQuery.paddingOf(context).top;
    return SizedBox(
      height: statusBarHeight + heightBelowStatusBar,
      child: Stack(
        children: [
          Container(
            height: statusBarHeight + _panelHeight,
            padding: EdgeInsets.only(top: statusBarHeight + 6),
            decoration: const BoxDecoration(
              color: HomeColors.lavender,
              borderRadius: BorderRadius.vertical(
                bottom: Radius.circular(20),
              ),
            ),
            child: Column(
              children: [
                _buildGreeting(context, hasAlert: hasAlert),
                const SizedBox(height: 10),
                const _CurrencyChip(),
                const SizedBox(height: 20),
                SizedBox(
                  height: 64,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 32),
                    child: _buildBalance(context, walletBalance),
                  ),
                ),
              ],
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: const EdgeInsets.only(bottom: _pillStripHeight - 19),
              child: _buildVaultPill(walletBalance),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGreeting(BuildContext context, {required bool hasAlert}) =>
      Padding(
        padding: const EdgeInsets.only(left: 32, right: 22),
        child: Row(
          children: [
            Expanded(
              child: FittedBox(
                alignment: Alignment.centerLeft,
                fit: BoxFit.scaleDown,
                child: Text.rich(
                  TextSpan(
                    text: 'Hi there! ',
                    children: [
                      TextSpan(
                        text: 'Welcome\nto your wallet',
                        style: AppTextStyles.mdSemiBold(
                          context,
                          color: HomeColors.headerMutedText,
                        ),
                      ),
                    ],
                  ),
                  style: AppTextStyles.mdSemiBold(context),
                ),
              ),
            ),
            _HeaderButton(
              tooltip: 'Notifications',
              onPressed: onOpenNotifications,
              child: Badge(
                isLabelVisible: hasAlert,
                backgroundColor: Colors.white,
                smallSize: 8,
                child: const Icon(
                  Icons.notifications,
                  color: Colors.black,
                  size: 23,
                ),
              ),
            ),
          ],
        ),
      );

  Widget _buildBalance(
    BuildContext context,
    AsyncValue<WalletBalance> walletBalance,
  ) {
    if (walletBalance.hasError) {
      return Center(
        child: Text(
          balanceErrorMessage,
          textAlign: TextAlign.center,
          style: AppTextStyles.baseRegular(context),
        ),
      );
    }
    final balanceInUgnot = walletBalance.value?.balanceInUgnot;
    final [wholeGnot, ...fractionDigits] = balanceInUgnot == null
        ? ['…']
        : formatUgnotAsGnot(balanceInUgnot).split('.');
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Text.rich(
        TextSpan(
          text: wholeGnot,
          children: [
            if (fractionDigits.isNotEmpty)
              TextSpan(
                text: '.${fractionDigits.single}',
                style: AppTextStyles.xlSemiBold(
                  context,
                  color: HomeColors.headerMutedText,
                ),
              ),
          ],
        ),
        style: AppTextStyles.xxlSemiBold(context),
      ),
    );
  }

  Widget _buildVaultPill(AsyncValue<WalletBalance> walletBalance) {
    final loadedBalance = walletBalance.value;
    if (loadedBalance == null || walletBalance.hasError) {
      return const SizedBox.shrink();
    }
    final vault = loadedBalance.vault;
    return DecoratedBox(
      decoration: const ShapeDecoration(
        color: Colors.black,
        shape: StadiumBorder(),
      ),
      child: Padding(
        padding: const EdgeInsets.all(5),
        child: GreenPill(
          height: 28,
          label: vault == null
              ? 'No vault'
              : '${formatUgnotAsGnot(vault.remainingDailyLimitInUgnot)} '
                    'GNOT left today',
        ),
      ),
    );
  }
}

class _HeaderButton extends StatelessWidget {
  const _HeaderButton({
    required this.tooltip,
    required this.onPressed,
    required this.child,
  });

  final String tooltip;
  final VoidCallback onPressed;
  final Widget child;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    onPressed: onPressed,
    style: IconButton.styleFrom(
      backgroundColor: HomeColors.paleLavender,
      fixedSize: const Size.square(62),
    ),
    icon: child,
  );
}

class _CurrencyChip extends StatelessWidget {
  const _CurrencyChip();

  @override
  Widget build(BuildContext context) => Container(
    height: 26,
    padding: const EdgeInsets.only(left: 3, right: 7),
    decoration: BoxDecoration(
      color: HomeColors.paleLavender,
      borderRadius: BorderRadius.circular(7),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 20,
          height: 20,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: Colors.black,
            borderRadius: BorderRadius.circular(5),
          ),
          child: Text(
            'G',
            style: AppTextStyles.smSemiBold(context, color: Colors.white),
          ),
        ),
        const SizedBox(width: 5),
        Text(
          'GNOT',
          style: AppTextStyles.smMedium(
            context,
            color: HomeColors.headerMutedText,
          ),
        ),
      ],
    ),
  );
}
