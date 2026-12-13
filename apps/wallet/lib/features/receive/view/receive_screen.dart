import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wallet/core/config/env.dart';
import 'package:wallet/core/theme/app_text_styles.dart';
import 'package:wallet/core/theme/home_colors.dart';
import 'package:wallet/features/receive/widgets/address_qr_code.dart';
import 'package:wallet/features/wallet_setup/providers/wallet_setup_provider.dart';
import 'package:wallet/shared/widgets/primary_button.dart';

/// The wallet's address as a QR code to scan and as text to copy.
class ReceiveScreen extends ConsumerWidget {
  const ReceiveScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final address = ref.watch(readyWalletProvider).address;
    return Scaffold(
      backgroundColor: HomeColors.lavender,
      appBar: AppBar(
        backgroundColor: HomeColors.lavender,
        title: const Text('Receive GNOT'),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildAddressCard(context, address),
                  const SizedBox(height: 12),
                  PrimaryButton(
                    label: 'Copy address',
                    onPressed: () => _copyAddress(context, address),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Only for GNOT on ${Env.chainId}',
                    textAlign: TextAlign.center,
                    style: AppTextStyles.smRegular(
                      context,
                      color: HomeColors.charcoal,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAddressCard(BuildContext context, String address) => Container(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(24),
    ),
    child: Column(
      spacing: 8,
      children: [
        AddressQrCode(address: address),
        SelectableText(
          address,
          textAlign: TextAlign.center,
          style: AppTextStyles.smMedium(context),
        ),
      ],
    ),
  );

  Future<void> _copyAddress(BuildContext context, String address) async {
    final messenger = ScaffoldMessenger.of(context);
    await Clipboard.setData(ClipboardData(text: address));
    messenger.showSnackBar(const SnackBar(content: Text('Address copied')));
  }
}
