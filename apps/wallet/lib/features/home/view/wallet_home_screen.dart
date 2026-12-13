import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wallet/core/di/providers.dart';
import 'package:wallet/core/theme/app_text_styles.dart';
import 'package:wallet/features/backup/providers/wallet_backup_provider.dart';
import 'package:wallet/features/backup/widgets/backup_card.dart';
import 'package:wallet/features/gnot_price/providers/gnot_price_provider.dart';
import 'package:wallet/features/gnot_price/widgets/gnot_price_summary.dart';
import 'package:wallet/features/guardian/providers/withdrawal_requests_provider.dart';
import 'package:wallet/features/guardian/widgets/withdrawal_request_cards.dart';
import 'package:wallet/features/home/providers/wallet_balance_provider.dart';
import 'package:wallet/features/home/widgets/home_action_row.dart';
import 'package:wallet/features/home/widgets/home_header.dart';
import 'package:wallet/features/home/widgets/notched_sheet.dart';
import 'package:wallet/features/home/widgets/send_again_grid.dart';
import 'package:wallet/features/more/view/more_screen.dart';
import 'package:wallet/features/notifications/view/notifications_screen.dart';
import 'package:wallet/features/receive/view/receive_screen.dart';
import 'package:wallet/features/send/providers/send_state.dart';
import 'package:wallet/features/send/view/scan_address_screen.dart';
import 'package:wallet/features/send/view/send_screen.dart';
import 'package:wallet/features/transfers/models/gnot_account.dart';
import 'package:wallet/features/transfers/models/recent_recipients.dart';
import 'package:wallet/features/transfers/models/transfer.dart';
import 'package:wallet/features/transfers/providers/transfers_provider.dart';
import 'package:wallet/features/transfers/view/transfers_screen.dart';
import 'package:wallet/features/transfers/widgets/transfer_row.dart';
import 'package:wallet/features/vault_opening/view/vault_opening_screen.dart';
import 'package:wallet/features/wallet_setup/providers/wallet_setup_provider.dart';

const _recentTransferCount = 4;
const _gapAboveSheet = 22.0;
const _balanceCheckInterval = Duration(seconds: 5);
const _priceCheckInterval = Duration(seconds: 30);
const _requestCheckInterval = Duration(seconds: 15);
const _guardedVaultCheckInterval = Duration(minutes: 1);

class WalletHomeScreen extends ConsumerStatefulWidget {
  const WalletHomeScreen({super.key});

  @override
  ConsumerState<WalletHomeScreen> createState() => _WalletHomeScreenState();
}

class _WalletHomeScreenState extends ConsumerState<WalletHomeScreen> {
  GnotAccount _selectedAccount = GnotAccount.wallet;

  late final AppLifecycleListener _lifecycleListener;
  Timer? _balanceCheckTimer;
  Timer? _priceCheckTimer;
  Timer? _requestCheckTimer;
  Timer? _guardedVaultCheckTimer;
  bool _isCheckingBalance = false;
  bool _isCheckingRequests = false;
  bool _shouldReadTransfersAgain = false;

  SendRoute get _sendRoute => switch (_selectedAccount) {
    GnotAccount.wallet => SendRoute.walletToRecipient,
    GnotAccount.vault => SendRoute.vaultToRecipient,
  };

  @override
  void initState() {
    super.initState();
    _startChecks();
    _lifecycleListener = AppLifecycleListener(
      onShow: () {
        _startChecks();
        unawaited(_refresh());
      },
      onHide: _stopChecks,
    );
  }

  @override
  void dispose() {
    _stopChecks();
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
                      onOpenMore: _openMore,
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
                        isBackupMissing:
                            ref.watch(isWalletBackedUpProvider).value == false,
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
        onFill: _openReceiveScreen,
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
    AsyncValue<TransferHistory> history, {
    required bool isBackupMissing,
  }) {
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
          WithdrawalRequestCards(onRefresh: _refresh),
          if (isBackupMissing) ...[
            const BackupCard(isBackedUp: false),
            const SizedBox(height: 10),
          ],
          const Row(
            children: [
              SizedBox(
                width: SendAgainGrid.width + 12,
                child: _SectionTitle('Send Again'),
              ),
              Expanded(child: _SectionTitle('GNOT Price')),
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
                const Expanded(child: GnotPriceSummary()),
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

  void _startChecks() {
    _stopChecks();
    _balanceCheckTimer = Timer.periodic(
      _balanceCheckInterval,
      (_) => _checkForBalanceChange(),
    );
    _priceCheckTimer = Timer.periodic(
      _priceCheckInterval,
      (_) => _checkForNewPrice(),
    );
    _requestCheckTimer = Timer.periodic(
      _requestCheckInterval,
      (_) => _checkForRequests(),
    );
    _guardedVaultCheckTimer = Timer.periodic(
      _guardedVaultCheckInterval,
      (_) => ref.invalidate(guardedVaultOwnersProvider),
    );
  }

  void _stopChecks() {
    _balanceCheckTimer?.cancel();
    _priceCheckTimer?.cancel();
    _requestCheckTimer?.cancel();
    _guardedVaultCheckTimer?.cancel();
  }

  Future<void> _checkForNewPrice() =>
      ref.read(gnotPriceProvider.notifier).checkForNewPrice();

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

  // A payment the guardian approved leaves the vault without changing the
  // wallet's balance, so the end of a wait reloads everything.
  Future<void> _checkForRequests() async {
    if (_isCheckingRequests) return;
    _isCheckingRequests = true;
    try {
      final shownRequests = ref.read(ownWithdrawalRequestsProvider).value;
      final [ownRequests, _] = await Future.wait([
        ref.refresh(ownWithdrawalRequestsProvider.future),
        ref.refresh(guardedWithdrawalRequestsProvider.future),
      ]);
      if (!mounted) return;
      if (ownRequests.length < (shownRequests?.length ?? 0)) await _refresh();
    } on Exception {
      // The requests on screen stay, and the next check tries again.
    } finally {
      _isCheckingRequests = false;
    }
  }

  Future<void> _refresh() async {
    // The indexer can list a transfer a little after the node counts it.
    _shouldReadTransfersAgain = true;
    unawaited(_checkForNewPrice());
    try {
      await Future.wait([
        ref.refresh(walletBalanceProvider.future),
        ref.refresh(transferHistoryProvider.future),
        ref.refresh(guardedVaultOwnersProvider.future),
        ref.refresh(guardedWithdrawalRequestsProvider.future),
        ref.refresh(ownWithdrawalRequestsProvider.future),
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

  Future<void> _openMore() => Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => const MoreScreen()),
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

  Future<void> _openReceiveScreen() => Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => const ReceiveScreen()),
  );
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
