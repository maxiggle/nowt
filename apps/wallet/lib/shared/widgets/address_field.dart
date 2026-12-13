import 'package:flutter/material.dart';
import 'package:wallet/core/theme/app_text_styles.dart';
import 'package:wallet/core/theme/home_colors.dart';
import 'package:wallet/features/send/view/scan_address_screen.dart';
import 'package:wallet/shared/widgets/field_card.dart';

/// A gno.land address, typed or scanned.
class AddressField extends StatelessWidget {
  const AddressField({
    required this.label,
    required this.controller,
    this.autofocus = false,
    this.buttons = const [],
    this.note,
    super.key,
  });

  final String label;
  final TextEditingController controller;
  final bool autofocus;

  /// Buttons that fill the field in, before the one that scans.
  final List<Widget> buttons;
  final String? note;

  @override
  Widget build(BuildContext context) => FieldCard(
    label: label,
    note: note,
    buttons: [
      ...buttons,
      IconButton(
        tooltip: 'Scan the address',
        onPressed: () => _scanAddress(context),
        color: Colors.black,
        style: IconButton.styleFrom(backgroundColor: HomeColors.lavender),
        icon: const Icon(Icons.qr_code_scanner, size: 21),
      ),
    ],
    child: TextField(
      controller: controller,
      autofocus: autofocus,
      autocorrect: false,
      keyboardType: TextInputType.text,
      textInputAction: TextInputAction.next,
      // The whole address stays in view, so the user can check it.
      minLines: 1,
      maxLines: 3,
      cursorColor: HomeColors.green,
      style: AppTextStyles.baseMedium(context),
      decoration: InputDecoration.collapsed(
        hintText: 'g1…',
        hintStyle: AppTextStyles.baseMedium(
          context,
          color: HomeColors.mutedText,
        ),
      ),
    ),
  );

  Future<void> _scanAddress(BuildContext context) async {
    final address = await Navigator.of(context).push(
      MaterialPageRoute<String>(builder: (_) => const ScanAddressScreen()),
    );
    if (address != null && context.mounted) controller.text = address;
  }
}
