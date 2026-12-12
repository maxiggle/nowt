import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:wallet/core/theme/app_text_styles.dart';

/// A wallet address the user can select or copy with one tap.
class CopyableAddress extends StatelessWidget {
  const CopyableAddress({required this.address, super.key});

  final String address;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    title: Text('Your address', style: AppTextStyles.labelLarge(context)),
    subtitle: SelectableText(address),
    trailing: IconButton(
      icon: const Icon(Icons.copy),
      tooltip: 'Copy address',
      onPressed: () => _copyAddress(context),
    ),
  );

  Future<void> _copyAddress(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    await Clipboard.setData(ClipboardData(text: address));
    messenger.showSnackBar(const SnackBar(content: Text('Address copied')));
  }
}
