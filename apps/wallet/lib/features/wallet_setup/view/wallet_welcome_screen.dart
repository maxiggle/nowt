import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wallet/core/theme/app_text_styles.dart';
import 'package:wallet/core/theme/home_colors.dart';
import 'package:wallet/features/wallet_setup/providers/wallet_setup_provider.dart';
import 'package:wallet/features/wallet_setup/providers/wallet_setup_state.dart';
import 'package:wallet/features/wallet_setup/view/wallet_import_screen.dart';
import 'package:wallet/features/wallet_setup/widgets/launch_intro.dart';
import 'package:wallet/features/wallet_setup/widgets/onboarding_pages.dart';
import 'package:wallet/shared/widgets/error_toast.dart';
import 'package:wallet/shared/widgets/gnowt_mark.dart';

/// Introduces nowt and creates a wallet in one tap, or unlocks the wallet
/// already on this phone.
class WalletWelcomeScreen extends ConsumerStatefulWidget {
  const WalletWelcomeScreen({super.key});

  @override
  ConsumerState<WalletWelcomeScreen> createState() =>
      _WalletWelcomeScreenState();
}

class _WalletWelcomeScreenState extends ConsumerState<WalletWelcomeScreen>
    with SingleTickerProviderStateMixin {
  late final _introController = AnimationController(
    vsync: this,
    duration: launchIntroDuration,
  );
  bool _hasIntroStarted = false;

  WalletSetupNotifier get _walletSetup =>
      ref.read(walletSetupProvider.notifier);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_hasIntroStarted) return;
    _hasIntroStarted = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _introController.value = 1;
    } else {
      unawaited(_introController.forward());
    }
  }

  @override
  void dispose() {
    _introController.dispose();
    super.dispose();
  }

  // The drawing, the backup warning and the buttons share one screen, so very
  // large text is capped where it would push the drawing out.
  @override
  Widget build(BuildContext context) => MediaQuery.withClampedTextScaling(
    maxScaleFactor: 1.3,
    child: _buildScreen(),
  );

  Widget _buildScreen() => Scaffold(
    backgroundColor: Colors.black,
    body: AnimatedBuilder(
      animation: _introController,
      builder: (_, content) => AnnotatedRegion(
        // The intro is light and the screen under it is dark.
        value: _introController.value < 0.8
            ? SystemUiOverlayStyle.dark
            : SystemUiOverlayStyle.light,
        child: Stack(
          fit: StackFit.expand,
          children: [
            content!,
            if (!_introController.isCompleted)
              AbsorbPointer(child: LaunchIntro(animation: _introController)),
          ],
        ),
      ),
      child: SafeArea(
        child: switch (ref.watch(walletSetupProvider)) {
          WalletMissing(:final lostWalletMessage) => _buildOnboarding(
            lostWalletMessage,
          ),
          WalletLocked() => _buildUnlocking(),
          WalletPreparing(:final progress) => _buildProgress(progress),
          // The app shows another screen in these.
          WalletLoading() || WalletReady() => const SizedBox.shrink(),
        },
      ),
    ),
  );

  Widget _buildOnboarding(String? lostWalletMessage) => Column(
    children: [
      const Expanded(child: OnboardingPages()),
      _ActionArea(
        children: [
          Text(
            'Back up your wallet once it is open. Without a backup, losing '
            'this phone or changing your biometrics loses it.',
            textAlign: TextAlign.center,
            style: AppTextStyles.smRegular(
              context,
              color: HomeColors.softViolet,
            ),
          ),
          _LostWalletMessage(lostWalletMessage),
          _PrimaryButton(
            label: 'Create wallet',
            onPressed: () => _attempt(_walletSetup.createWallet),
          ),
          _SecondaryButton(
            label: 'I already have a wallet',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const WalletImportScreen(),
              ),
            ),
          ),
        ],
      ),
    ],
  );

  Widget _buildUnlocking() => Column(
    children: [
      Expanded(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              spacing: 12,
              children: [
                const _MarkBadge(),
                const SizedBox(height: 12),
                Text(
                  'Welcome back',
                  textAlign: TextAlign.center,
                  style: AppTextStyles.headline(context, color: Colors.white),
                ),
                Text(
                  'This phone already holds a wallet.',
                  textAlign: TextAlign.center,
                  style: AppTextStyles.baseRegular(
                    context,
                    color: HomeColors.lavender,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      _ActionArea(
        children: [
          _PrimaryButton(
            label: 'Unlock wallet',
            onPressed: () => _attempt(_walletSetup.unlockWallet),
          ),
          _SecondaryButton(
            label: 'Delete it and start over',
            onPressed: _confirmDeletion,
          ),
        ],
      ),
    ],
  );

  Future<void> _attempt(Future<void> Function() attempt) =>
      attemptWithErrorToast(
        context,
        attempt,
        readErrorMessage: () => switch (ref.read(walletSetupProvider)) {
          WalletMissing(:final creationErrorMessage) => creationErrorMessage,
          WalletLocked(:final errorMessage) => errorMessage,
          _ => null,
        },
      );

  Widget _buildProgress(String progress) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      spacing: 20,
      children: [
        const CircularProgressIndicator(color: HomeColors.lavender),
        Text(
          progress,
          textAlign: TextAlign.center,
          style: AppTextStyles.baseRegular(context, color: Colors.white),
        ),
      ],
    ),
  );

  Future<void> _confirmDeletion() async {
    final isDeletionConfirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete this wallet?'),
        content: const Text(
          'Without its recovery phrase, the wallet and its GNOT are lost for '
          'good.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Keep it'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (isDeletionConfirmed ?? false) await _walletSetup.removeWallet();
  }
}

/// The buttons at the bottom, kept to a comfortable width on tablets.
class _ActionArea extends StatelessWidget {
  const _ActionArea({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 480),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: children,
      ),
    ),
  );
}

class _MarkBadge extends StatelessWidget {
  const _MarkBadge();

  @override
  Widget build(BuildContext context) => const DecoratedBox(
    decoration: BoxDecoration(
      color: HomeColors.lavender,
      borderRadius: BorderRadius.all(Radius.circular(28)),
    ),
    child: Padding(
      padding: EdgeInsets.all(22),
      child: GnowtMark(size: 76),
    ),
  );
}

class _LostWalletMessage extends StatelessWidget {
  const _LostWalletMessage(this.message);

  final String? message;

  @override
  Widget build(BuildContext context) => switch (message) {
    null => const SizedBox.shrink(),
    final message => Text(
      message,
      textAlign: TextAlign.center,
      style: AppTextStyles.baseMedium(context, color: HomeColors.errorOnBlack),
    ),
  };
}

class _PrimaryButton extends StatelessWidget {
  const _PrimaryButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => FilledButton(
    style: FilledButton.styleFrom(
      backgroundColor: HomeColors.lavender,
      foregroundColor: Colors.black,
      minimumSize: const Size.fromHeight(56),
      textStyle: AppTextStyles.mdSemiBold(context),
    ),
    onPressed: onPressed,
    child: Text(label),
  );
}

class _SecondaryButton extends StatelessWidget {
  const _SecondaryButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => TextButton(
    style: TextButton.styleFrom(
      foregroundColor: HomeColors.lavender,
      minimumSize: const Size.fromHeight(44),
    ),
    onPressed: onPressed,
    child: Text(label, textAlign: TextAlign.center),
  );
}
