import 'dart:async';

import 'package:flutter/material.dart';
import 'package:gno_dart/gno_dart.dart';
import 'package:gnowt_store/gnowt_store.dart';
import 'package:wallet/features/home/view_model/wallet_balance_view_model.dart';
import 'package:wallet/features/send/view/send_screen.dart';
import 'package:wallet/features/send/view_model/send_view_model.dart';
import 'package:wallet/features/wallet_setup/view_model/wallet_setup_view_model.dart';
import 'package:wallet/features/wallet_setup/widgets/copyable_address.dart';

class WalletHomeScreen extends StatefulWidget {
  const WalletHomeScreen({
    required this.walletSetup,
    required this.seedStore,
    required this.rpcClient,
    super.key,
  });

  final WalletSetupViewModel walletSetup;
  final GnowtStore seedStore;
  final GnoRpcClient rpcClient;

  @override
  State<WalletHomeScreen> createState() => _WalletHomeScreenState();
}

class _WalletHomeScreenState extends State<WalletHomeScreen> {
  late final _walletBalance = WalletBalanceViewModel(
    rpcClient: widget.rpcClient,
    address: widget.walletSetup.address!,
  );

  @override
  void initState() {
    super.initState();
    unawaited(_walletBalance.refreshBalance());
  }

  @override
  void dispose() {
    _walletBalance.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('gnowt')),
    body: RefreshIndicator(
      onRefresh: _walletBalance.refreshBalance,
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text('Balance', style: Theme.of(context).textTheme.labelLarge),
          ListenableBuilder(
            listenable: _walletBalance,
            builder: (context, _) => _buildBalance(context),
          ),
          const SizedBox(height: 16),
          CopyableAddress(address: widget.walletSetup.address!),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: () => _openSendScreen(context),
            child: const Text('Send GNOT'),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: () => _confirmWalletRemoval(context),
            child: const Text('Remove wallet from this phone'),
          ),
        ],
      ),
    ),
  );

  Widget _buildBalance(BuildContext context) {
    final balanceInUgnot = _walletBalance.balanceInUgnot;
    final errorMessage = _walletBalance.errorMessage;
    if (errorMessage != null) {
      return Text(
        errorMessage,
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      );
    }
    if (balanceInUgnot == null) {
      return Text('…', style: Theme.of(context).textTheme.headlineMedium);
    }
    final vault = _walletBalance.vault;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${formatUgnotAsGnot(balanceInUgnot)} GNOT',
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

  Future<void> _openSendScreen(BuildContext context) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SendScreen(
          sendViewModel: SendViewModel(
            publicKey: widget.walletSetup.publicKey!,
            seedStore: widget.seedStore,
            rpcClient: widget.rpcClient,
          ),
        ),
      ),
    );
    await _walletBalance.refreshBalance();
  }

  Future<void> _confirmWalletRemoval(BuildContext context) async {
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
    if (isRemovalConfirmed ?? false) await widget.walletSetup.removeWallet();
  }
}
