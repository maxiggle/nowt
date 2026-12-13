import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wallet/core/di/providers.dart';
import 'package:wallet/core/theme/app_text_styles.dart';
import 'package:wallet/core/theme/home_colors.dart';
import 'package:wallet/features/home/providers/wallet_balance_provider.dart';
import 'package:wallet/features/home/widgets/home_action_row.dart';
import 'package:wallet/features/home/widgets/home_header.dart';
import 'package:wallet/features/home/widgets/notched_sheet.dart';
import 'package:wallet/features/home/widgets/send_again_grid.dart';
import 'package:wallet/features/home/widgets/sent_transfer_chart_card.dart';
import 'package:wallet/features/notifications/view/notifications_screen.dart';
import 'package:wallet/features/send/providers/send_state.dart';
import 'package:wallet/features/send/view/scan_address_screen.dart';
import 'package:wallet/features/send/view/send_screen.dart';
import 'package:wallet/features/transfers/models/gnot_account.dart';
import 'package:wallet/features/transfers/models/sent_transfer_summary.dart';
import 'package:wallet/features/transfers/models/transfer.dart';
import 'package:wallet/features/transfers/providers/transfers_provider.dart';
import 'package:wallet/features/transfers/view/transfers_screen.dart';
import 'package:wallet/features/transfers/widgets/transfer_row.dart';
import 'package:wallet/features/vault_opening/view/vault_opening_screen.dart';
import 'package:wallet/features/wallet_setup/providers/wallet_setup_provider.dart';

const _recentTransferCount = 4;
const _gapAboveSheet = 22.0;
const _balanceCheckInterval = Duration(seconds: 5);

class WalletHomeScreen extends ConsumerStatefulWidget {
  const WalletHomeScreen({super.key});

  @override
  ConsumerState<WalletHomeScreen> createState() => _WalletHomeScreenState();
}

class _WalletHomeScreenState extends ConsumerState<WalletHomeScreen> {
  GnotAccount _selectedAccount = GnotAccount.wallet;

  late final AppLifecycleListener _lifecycleListener;
  Timer? _balanceCheckTimer;
  bool _isCheckingBalance = false;
  bool _shouldReadTransfersAgain = false;

  SendRoute get _sendRoute => switch (_selectedAccount) {
    GnotAccount.wallet => SendRoute.walletToRecipient,
    GnotAccount.vault => SendRoute.vaultToRecipient,
  };

  @override
  void initState() {
    super.initState();
    _startBalanceChecks();
    _lifecycleListener = AppLifecycleListener(
      onShow: () {
        _startBalanceChecks();
        unawaited(_refresh());
      },
      onHide: () => _balanceCheckTimer?.cancel(),
    );
  }

  @override
  void dispose() {
    _balanceCheckTimer?.cancel();
    _lifecycleListener.dispose();
    super.dispose();
  }

  // The header and tiles have fixed heights, so very large text is capped
  // where it would stop fitting them.
  @override
  Widget build(BuildContext context) => MediaQuery.withClampedTextScaling(
    maxScaleFactor: 1.2,
    child: AnnotatedRegion(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: LayoutBuilder(
          builder: (context, constraints) {
            final statusBarHeight = MediaQuery.paddingOf(context).top;
            final heightAboveSheet =
                statusBarHeight +
                HomeHeader.heightBelowStatusBar +
                HomeActionRow.height +
                _gapAboveSheet;
            final collapsedSheetSize =
                1 - heightAboveSheet / constraints.maxHeight;
            return Stack(
              children: [
                Column(
                  children: [
                    HomeHeader(
                      selectedAccount: _selectedAccount,
                      onAccountSelected: (account) =>
                          setState(() => _selectedAccount = account),
                      onOpenNotifications: _openNotifications,
                    ),
                    _buildActionRow(),
                  ],
                ),
                DraggableScrollableSheet(
                  initialChildSize: collapsedSheetSize,
                  minChildSize: collapsedSheetSize,
                  maxChildSize: 1 - statusBarHeight / constraints.maxHeight,
                  snap: true,
                  builder: (_, scrollController) => NotchedSheet(
                    child: Consumer(
                      builder: (_, ref, _) => _buildSheetContent(
                        scrollController,
                        ref.watch(transferHistoryProvider),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    ),
  );

  Widget _buildActionRow() {
    if (_selectedAccount == GnotAccount.wallet) {
      return HomeActionRow(
        onSend: _openSendScreen,
        onScanRecipient: _sendToScannedAddress,
        fillLabel: 'Request',
        onFill: _showRequestSheet,
      );
    }
    final walletBalance = ref.watch(walletBalanceProvider).value;
    if (walletBalance != null && walletBalance.vault == null) {
      return OpenVaultButton(onPressed: _openVault);
    }
    return HomeActionRow(
      onSend: _openSendScreen,
      onScanRecipient: _sendToScannedAddress,
      fillLabel: 'Add',
      onFill: () => _openSendRoute(SendRoute.walletToVault),
    );
  }

  Widget _buildSheetContent(
    ScrollController scrollController,
    AsyncValue<TransferHistory> history,
  ) {
    final transfers = history.value?.of(_selectedAccount) ?? const <Transfer>[];
    return RefreshIndicator(
      color: Colors.black,
      onRefresh: _refresh,
      child: ListView(
        controller: scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
          11,
          40,
          11,
          MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          const Row(
            children: [
              SizedBox(
                width: SendAgainGrid.width + 12,
                child: _SectionTitle('Send Again'),
              ),
              Expanded(child: _SectionTitle('Your Sends')),
            ],
          ),
          const SizedBox(height: 9),
          SizedBox(
            height: SendAgainGrid.height,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SendAgainGrid(
                  recipientAddresses: listRecentRecipients(
                    transfers,
                    maximumCount: SendAgainGrid.maximumRecipientCount,
                  ),
                  onRecipientSelected: (address) =>
                      _openSendScreen(recipientAddress: address),
                  onNewRecipient: _openSendScreen,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: SentTransferChartCard(
                    summary: SentTransferSummary(
                      transfers,
                      now: DateTime.now(),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 13),
          Row(
            children: [
              const Expanded(child: _SectionTitle('Recent Activity')),
              IconButton(
                tooltip: 'All activity',
                onPressed: transfers.isEmpty
                    ? null
                    : () => _openTransfers(transfers),
                color: Colors.black,
                icon: const Icon(Icons.arrow_forward, size: 19),
              ),
            ],
          ),
          if (transfers.isEmpty) MessageCard(describeMissingTransfers(history)),
          for (final transfer in transfers.take(
            _recentTransferCount,
          ))
            TransferRow(transfer: transfer),
        ],
      ),
    );
  }

  Future<void> _openSendScreen({String recipientAddress = ''}) =>
      _openSendRoute(_sendRoute, recipientAddress: recipientAddress);

  Future<void> _openSendRoute(
    SendRoute route, {
    String recipientAddress = '',
  }) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SendScreen(
          route: route,
          initialRecipientAddress: recipientAddress,
        ),
      ),
    );
    if (mounted) await _refresh();
  }

  Future<void> _openVault() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const VaultOpeningScreen()),
    );
    if (mounted) await _refresh();
  }

  void _startBalanceChecks() {
    _balanceCheckTimer?.cancel();
    _balanceCheckTimer = Timer.periodic(
      _balanceCheckInterval,
      (_) => _checkForBalanceChange(),
    );
  }

  // Reads only the balance, so it can run often: everything that moves GNOT
  // in or out of the wallet changes it, vault calls included, as the wallet
  // pays their fees.
  Future<void> _checkForBalanceChange() async {
    if (_shouldReadTransfersAgain) {
      _shouldReadTransfersAgain = false;
      ref.invalidate(transferHistoryProvider);
    }
    if (_isCheckingBalance || ref.read(walletBalanceProvider).isLoading) return;
    _isCheckingBalance = true;
    try {
      final balanceInUgnot = await fetchBalanceInUgnot(
        ref.read(rpcClientProvider),
        ref.read(readyWalletProvider).address,
      );
      if (!mounted) return;
      final shownBalance = ref.read(walletBalanceProvider);
      if (shownBalance.hasError ||
          shownBalance.value?.balanceInUgnot != balanceInUgnot) {
        await _refresh();
      }
    } on Exception {
      // The balance on screen stays, and the next check tries again.
    } finally {
      _isCheckingBalance = false;
    }
  }

  Future<void> _refresh() async {
    // The indexer can list a transfer a little after the node counts it.
    _shouldReadTransfersAgain = true;
    try {
      await Future.wait([
        ref.refresh(walletBalanceProvider.future),
        ref.refresh(transferHistoryProvider.future),
      ]);
    } on Exception catch (exception) {
      // The screens show what failed; this only ends the refresh.
      debugPrint('Could not refresh the wallet: $exception');
    }
  }

  Future<void> _openNotifications() => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => NotificationsScreen(onRefresh: _refresh),
    ),
  );

  Future<void> _openTransfers(List<Transfer> transfers) =>
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => TransfersScreen(transfers: transfers),
        ),
      );

  Future<void> _sendToScannedAddress() async {
    final address = await Navigator.of(context).push(
      MaterialPageRoute<String>(builder: (_) => const ScanAddressScreen()),
    );
    if (address != null && mounted) {
      await _openSendScreen(recipientAddress: address);
    }
  }

  Future<void> _showRequestSheet() async {
    final address = ref.read(readyWalletProvider).address;
    final isCopyRequested = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      backgroundColor: HomeColors.card,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 16,
            children: [
              Text(
                'Your address',
                style: AppTextStyles.baseSemiBold(context),
              ),
              SelectableText(
                address,
                style: AppTextStyles.baseRegular(context),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.black,
                  foregroundColor: Colors.white,
                  minimumSize: const Size.fromHeight(54),
                ),
                onPressed: () => Navigator.of(sheetContext).pop(true),
                child: const Text('Copy address'),
              ),
            ],
          ),
        ),
      ),
    );
    if (isCopyRequested ?? false) {
      await Clipboard.setData(ClipboardData(text: address));
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Address copied')));
    }
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title);

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 8),
    child: Text(
      title,
      style: AppTextStyles.baseSemiBold(context),
    ),
  );
}
