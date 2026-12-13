import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kosmos_dart/kosmos_dart.dart';
import 'package:wallet/core/theme/app_text_styles.dart';
import 'package:wallet/core/theme/home_colors.dart';
import 'package:wallet/features/guardian/providers/withdrawal_requests_provider.dart';
import 'package:wallet/features/home/providers/wallet_balance_provider.dart';
import 'package:wallet/features/home/widgets/account_switch_tab.dart';
import 'package:wallet/features/home/widgets/green_pill.dart';
import 'package:wallet/features/transfers/models/gnot_account.dart';
import 'package:wallet/features/transfers/widgets/transfer_row.dart';
import 'package:wallet/features/wallet_setup/providers/wallet_setup_provider.dart';

/// A card for each of the user's accounts, switched by swiping sideways or by
/// the tab on the card's edge.
class HomeHeader extends StatefulWidget {
  const HomeHeader({
    required this.selectedAccount,
    required this.onAccountSelected,
    required this.onOpenNotifications,
    required this.onOpenMore,
    super.key,
  });

  /// The header's height below the status bar, with the black strip that
  /// holds the lower half of the pill.
  static const double heightBelowStatusBar = _panelHeight + _pillStripHeight;
  static const _panelHeight = 222.0;
  static const _pillStripHeight = 38.0;

  final GnotAccount selectedAccount;
  final ValueChanged<GnotAccount> onAccountSelected;
  final VoidCallback onOpenNotifications;
  final VoidCallback onOpenMore;

  @override
  State<HomeHeader> createState() => _HomeHeaderState();
}

class _HomeHeaderState extends State<HomeHeader> {
  final _pageController = PageController();

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _showCard(GnotAccount account) => _pageController.animateToPage(
    account.index,
    duration: const Duration(milliseconds: 350),
    curve: Curves.easeInOut,
  );

  @override
  Widget build(BuildContext context) {
    final statusBarHeight = MediaQuery.paddingOf(context).top;
    return SizedBox(
      height: statusBarHeight + HomeHeader.heightBelowStatusBar,
      child: Stack(
        children: [
          PageView(
            controller: _pageController,
            onPageChanged: (index) =>
                widget.onAccountSelected(GnotAccount.values[index]),
            children: [
              for (final account in GnotAccount.values)
                _AccountCard(
                  account: account,
                  onOpenNotifications: widget.onOpenNotifications,
                  onOpenMore: widget.onOpenMore,
                  onSwitchAccount: _showCard,
                ),
            ],
          ),
          Positioned(
            top: statusBarHeight + 111,
            left: 0,
            right: 0,
            child: _AccountDots(selectedAccount: widget.selectedAccount),
          ),
        ],
      ),
    );
  }
}

class _AccountCard extends ConsumerWidget {
  const _AccountCard({
    required this.account,
    required this.onOpenNotifications,
    required this.onOpenMore,
    required this.onSwitchAccount,
  });

  final GnotAccount account;
  final VoidCallback onOpenNotifications;
  final VoidCallback onOpenMore;
  final ValueChanged<GnotAccount> onSwitchAccount;

  bool get _isWallet => account == GnotAccount.wallet;
  Color get _accentColor =>
      _isWallet ? HomeColors.paleLavender : HomeColors.palestGreen;
  Color get _mutedColor =>
      _isWallet ? HomeColors.headerMutedText : HomeColors.mutedTextOnGreen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final walletBalance = ref.watch(walletBalanceProvider);
    final hasAlert =
        ref.watch(walletAlertProvider) != null ||
        (ref.watch(guardedWithdrawalRequestsProvider).value ?? const [])
            .isNotEmpty;
    final pillLabel = _isWallet
        ? shortenAddress(ref.watch(readyWalletProvider).address)
        : _describeVaultLimit(walletBalance);
    final otherAccount = _isWallet ? GnotAccount.vault : GnotAccount.wallet;
    return Stack(
      children: [
        Container(
          margin: const EdgeInsets.only(bottom: HomeHeader._pillStripHeight),
          padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top + 6),
          decoration: BoxDecoration(
            color: _isWallet ? HomeColors.lavender : HomeColors.paleGreen,
            borderRadius: const BorderRadius.vertical(
              bottom: Radius.circular(20),
            ),
          ),
          child: Column(
            children: [
              _buildGreeting(context, hasAlert: hasAlert),
              const SizedBox(height: 10),
              _CurrencyChip(color: _accentColor, textColor: _mutedColor),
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
        Positioned(
          top: MediaQuery.paddingOf(context).top + 124,
          left: _isWallet ? null : 0,
          right: _isWallet ? 0 : null,
          child: AccountSwitchTab(
            otherAccount: otherAccount,
            onPressed: () => onSwitchAccount(otherAccount),
          ),
        ),
        if (pillLabel != null)
          Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: const EdgeInsets.only(
                bottom: HomeHeader._pillStripHeight - 19,
              ),
              child: DecoratedBox(
                decoration: const ShapeDecoration(
                  color: Colors.black,
                  shape: StadiumBorder(),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(5),
                  child: GreenPill(height: 28, label: pillLabel),
                ),
              ),
            ),
          ),
      ],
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
                    text: _isWallet ? 'Hi there! ' : 'Kept apart. ',
                    children: [
                      TextSpan(
                        text: _isWallet
                            ? 'Welcome\nto your wallet'
                            : 'This\nis your vault',
                        style: AppTextStyles.mdSemiBold(
                          context,
                          color: _mutedColor,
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
              color: _accentColor,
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
            const SizedBox(width: 6),
            _HeaderButton(
              tooltip: 'More',
              color: _accentColor,
              onPressed: onOpenMore,
              child: const Icon(
                Icons.more_horiz,
                color: Colors.black,
                size: 23,
              ),
            ),
          ],
        ),
      );

  Widget _buildBalance(
    BuildContext context,
    AsyncValue<WalletBalance> walletBalance,
  ) {
    // A balance read before the failure stays in view; the bell flags it.
    final loadedBalance = walletBalance.value;
    if (walletBalance.hasError && loadedBalance == null) {
      return _buildMessage(context, balanceErrorMessage);
    }
    if (!_isWallet && loadedBalance != null && loadedBalance.vault == null) {
      return _buildMessage(context, 'Set GNOT aside with a daily limit.');
    }
    final balanceInUgnot = _isWallet
        ? loadedBalance?.balanceInUgnot
        : loadedBalance?.vault?.balanceInUgnot;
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
                style: AppTextStyles.xlSemiBold(context, color: _mutedColor),
              ),
          ],
        ),
        style: AppTextStyles.xxlSemiBold(context),
      ),
    );
  }

  Widget _buildMessage(BuildContext context, String message) => Center(
    child: Text(
      message,
      textAlign: TextAlign.center,
      style: AppTextStyles.baseRegular(context),
    ),
  );

  String? _describeVaultLimit(AsyncValue<WalletBalance> walletBalance) {
    final loadedBalance = walletBalance.value;
    if (loadedBalance == null) return null;
    final vault = loadedBalance.vault;
    return vault == null
        ? 'Not open yet'
        : '${formatUgnotAsGnot(vault.remainingDailyLimitInUgnot)} GNOT left '
              'to send today';
  }
}

/// Shows which card is in view, and that there is another.
class _AccountDots extends StatelessWidget {
  const _AccountDots({required this.selectedAccount});

  final GnotAccount selectedAccount;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      spacing: 5,
      children: [
        for (final account in GnotAccount.values)
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            width: account == selectedAccount ? 16 : 6,
            height: 6,
            decoration: ShapeDecoration(
              color: account == selectedAccount
                  ? Colors.black
                  : Colors.black.withValues(alpha: 0.25),
              shape: const StadiumBorder(),
            ),
          ),
      ],
    ),
  );
}

class _HeaderButton extends StatelessWidget {
  const _HeaderButton({
    required this.tooltip,
    required this.color,
    required this.onPressed,
    required this.child,
  });

  final String tooltip;
  final Color color;
  final VoidCallback onPressed;
  final Widget child;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    onPressed: onPressed,
    style: IconButton.styleFrom(
      backgroundColor: color,
      fixedSize: const Size.square(62),
    ),
    icon: child,
  );
}

class _CurrencyChip extends StatelessWidget {
  const _CurrencyChip({required this.color, required this.textColor});

  final Color color;
  final Color textColor;

  @override
  Widget build(BuildContext context) => Container(
    height: 26,
    padding: const EdgeInsets.only(left: 3, right: 7),
    decoration: BoxDecoration(
      color: color,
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
          style: AppTextStyles.smMedium(context, color: textColor),
        ),
      ],
    ),
  );
}
