import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wallet/core/theme/app_text_styles.dart';
import 'package:wallet/core/theme/home_colors.dart';
import 'package:wallet/features/home/providers/wallet_balance_provider.dart';
import 'package:wallet/features/home/widgets/home_action_row.dart';
import 'package:wallet/features/home/widgets/home_header.dart';
import 'package:wallet/features/home/widgets/notched_sheet.dart';
import 'package:wallet/features/home/widgets/send_again_grid.dart';
import 'package:wallet/features/home/widgets/sent_transfer_chart_card.dart';
import 'package:wallet/features/notifications/view/notifications_screen.dart';
import 'package:wallet/features/send/view/scan_address_screen.dart';
import 'package:wallet/features/send/view/send_screen.dart';
import 'package:wallet/features/transfers/models/sent_transfer_summary.dart';
import 'package:wallet/features/transfers/models/transfer.dart';
import 'package:wallet/features/transfers/providers/transfers_provider.dart';
import 'package:wallet/features/transfers/view/transfers_screen.dart';
import 'package:wallet/features/transfers/widgets/transfer_row.dart';
import 'package:wallet/features/wallet_setup/providers/wallet_setup_provider.dart';

const _recentTransferCount = 4;
const _gapAboveSheet = 22.0;

class WalletHomeScreen extends ConsumerStatefulWidget {
  const WalletHomeScreen({super.key});

  @override
  ConsumerState<WalletHomeScreen> createState() => _WalletHomeScreenState();
}

class _WalletHomeScreenState extends ConsumerState<WalletHomeScreen> {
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
                      onOpenNotifications: _openNotifications,
                    ),
                    HomeActionRow(
                      onSend: _openSendScreen,
                      onScanRecipient: _sendToScannedAddress,
                      onRequest: _showRequestSheet,
                    ),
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
                        ref.watch(transfersProvider),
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

  Widget _buildSheetContent(
    ScrollController scrollController,
    AsyncValue<List<Transfer>> loadingTransfers,
  ) {
    final transfers = loadingTransfers.value ?? const <Transfer>[];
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
          if (transfers.isEmpty)
            MessageCard(describeMissingTransfers(loadingTransfers)),
          for (final transfer in transfers.take(
            _recentTransferCount,
          ))
            TransferRow(transfer: transfer),
        ],
      ),
    );
  }

  Future<void> _openSendScreen({String recipientAddress = ''}) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SendScreen(initialRecipientAddress: recipientAddress),
      ),
    );
    if (mounted) await _refresh();
  }

  Future<void> _refresh() async {
    try {
      await Future.wait([
        ref.refresh(walletBalanceProvider.future),
        ref.refresh(transfersProvider.future),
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
