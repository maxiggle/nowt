import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gno_dart/gno_dart.dart';
import 'package:wallet/features/home/providers/wallet_balance_provider.dart';
import 'package:wallet/features/send/view/send_screen.dart';
import 'package:wallet/features/wallet_setup/providers/wallet_setup_provider.dart';
import 'package:wallet/features/wallet_setup/widgets/copyable_address.dart';

class WalletHomeScreen extends ConsumerStatefulWidget {
  const WalletHomeScreen({super.key});

  @override
  ConsumerState<WalletHomeScreen> createState() => _WalletHomeScreenState();
}

class _WalletHomeScreenState extends ConsumerState<WalletHomeScreen> {
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('gnowt')),
    body: RefreshIndicator(
      onRefresh: _refreshBalance,
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text('Balance', style: Theme.of(context).textTheme.labelLarge),
          _buildBalance(context, ref.watch(walletBalanceProvider)),
          const SizedBox(height: 16),
          CopyableAddress(address: ref.watch(readyWalletProvider).address),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _openSendScreen,
            child: const Text('Send GNOT'),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: _confirmWalletRemoval,
            child: const Text('Remove wallet from this phone'),
          ),
        ],
      ),
    ),
  );

  Widget _buildBalance(
    BuildContext context,
    AsyncValue<WalletBalance> walletBalance,
  ) {
    if (walletBalance.hasError) {
      return Text(
        balanceErrorMessage,
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      );
    }
    final balance = walletBalance.value;
    if (balance == null) {
      return Text('…', style: Theme.of(context).textTheme.headlineMedium);
    }
    final vault = balance.vault;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${formatUgnotAsGnot(balance.balanceInUgnot)} GNOT',
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        Text(
          vault == null
              ? 'This wallet has no vault, so it cannot send. Remove it and '
                    'import it again to open one.'
              : 'Vault: you can send '
                    '${formatUgnotAsGnot(vault.remainingDailyLimitInUgnot)} '
                    'GNOT more today. The limit counts the last 24 hours.',
        ),
      ],
    );
  }

  Future<void> _refreshBalance() async {
    try {
      ref.invalidate(walletBalanceProvider);
      await ref.read(walletBalanceProvider.future);
    } on Exception catch (exception) {
      // The screen shows what failed; this only ends the refresh.
      debugPrint('Could not refresh the balance: $exception');
    }
  }

  Future<void> _openSendScreen() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const SendScreen()),
    );
    if (mounted) await _refreshBalance();
  }

  Future<void> _confirmWalletRemoval() async {
    final isRemovalConfirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Remove wallet?'),
        content: const Text(
          'Its funds can only be recovered with your recovery phrase.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Keep'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if ((isRemovalConfirmed ?? false) && mounted) {
      await ref.read(walletSetupProvider.notifier).removeWallet();
    }
  }
}
