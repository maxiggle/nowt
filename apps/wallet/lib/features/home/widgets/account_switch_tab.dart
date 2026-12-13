import 'dart:async';

import 'package:flutter/material.dart';
import 'package:wallet/core/theme/home_colors.dart';
import 'package:wallet/features/transfers/models/gnot_account.dart';

/// The edge of the other account's card, with an arrow to it. It slides out
/// and back a few times when it comes into view. Tapping it switches cards.
class AccountSwitchTab extends StatefulWidget {
  const AccountSwitchTab({
    required this.otherAccount,
    required this.onPressed,
    super.key,
  });

  static const height = 64.0;

  /// The account this tab leads to.
  final GnotAccount otherAccount;
  final VoidCallback onPressed;

  @override
  State<AccountSwitchTab> createState() => _AccountSwitchTabState();
}

class _AccountSwitchTabState extends State<AccountSwitchTab>
    with SingleTickerProviderStateMixin {
  static const _nudgeCount = 4;
  static const _restingWidth = 24.0;
  static const _nudgeWidth = 8.0;
  static const _touchWidth = 48.0;

  late final _nudgeController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
  );
  // Each nudge waits first, so the first one starts once the card is still.
  late final Animation<double> _nudge = TweenSequence([
    TweenSequenceItem(tween: ConstantTween<double>(0), weight: 50),
    TweenSequenceItem(
      tween: Tween<double>(
        begin: 0,
        end: 1,
      ).chain(CurveTween(curve: Curves.easeOut)),
      weight: 20,
    ),
    TweenSequenceItem(
      tween: Tween<double>(
        begin: 1,
        end: 0,
      ).chain(CurveTween(curve: Curves.easeInOut)),
      weight: 30,
    ),
  ]).animate(_nudgeController);

  bool get _leadsToVault => widget.otherAccount == GnotAccount.vault;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _nudgeController.reset();
    } else if (_nudgeController.isDismissed) {
      unawaited(_nudgeController.repeat(count: _nudgeCount));
    }
  }

  @override
  void dispose() {
    _nudgeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Tooltip(
    message: _leadsToVault ? 'Go to your vault' : 'Go to your wallet',
    child: Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onPressed,
        child: SizedBox(
          width: _touchWidth,
          height: AccountSwitchTab.height,
          child: Align(
            alignment: _leadsToVault
                ? Alignment.centerRight
                : Alignment.centerLeft,
            child: AnimatedBuilder(
              animation: _nudge,
              builder: (context, arrow) => Container(
                width: _restingWidth + _nudgeWidth * _nudge.value,
                height: 52,
                decoration: BoxDecoration(
                  color: _leadsToVault
                      ? HomeColors.paleGreen
                      : HomeColors.lavender,
                  borderRadius: _leadsToVault
                      ? const BorderRadius.horizontal(left: Radius.circular(14))
                      : const BorderRadius.horizontal(
                          right: Radius.circular(14),
                        ),
                ),
                child: arrow,
              ),
              child: Icon(
                _leadsToVault ? Icons.chevron_right : Icons.chevron_left,
                color: Colors.black,
                size: 22,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
