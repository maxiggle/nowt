import 'package:flutter/material.dart';
import 'package:wallet/core/theme/app_text_styles.dart';
import 'package:wallet/core/theme/home_colors.dart';

/// Up to three addresses paid lately, then a tile to pay a new one.
class SendAgainGrid extends StatelessWidget {
  const SendAgainGrid({
    required this.recipientAddresses,
    required this.onRecipientSelected,
    required this.onNewRecipient,
    super.key,
  }) : assert(
         recipientAddresses.length <= maximumRecipientCount,
         'The fourth tile is for a new recipient.',
       );

  static const maximumRecipientCount = 3;
  static const double width = _tileSize * 2 + _tileGap;
  static const double height = width;
  static const _tileSize = 75.5;
  static const _tileGap = 6.0;

  final List<String> recipientAddresses;
  final ValueChanged<String> onRecipientSelected;
  final VoidCallback onNewRecipient;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    child: Wrap(
      spacing: _tileGap,
      runSpacing: _tileGap,
      children: [
        for (final address in recipientAddresses)
          _buildTile(
            tooltip: 'Send to $address',
            onTap: () => onRecipientSelected(address),
            child: _AddressAvatar(address: address),
          ),
        _buildTile(
          tooltip: 'Send to a new address',
          onTap: onNewRecipient,
          child: const CircleAvatar(
            radius: 27,
            backgroundColor: HomeColors.iconCircle,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.black,
                borderRadius: BorderRadius.all(Radius.circular(5)),
              ),
              child: Icon(Icons.add, color: Colors.white, size: 19),
            ),
          ),
        ),
        for (
          var index = recipientAddresses.length;
          index < maximumRecipientCount;
          index++
        )
          _buildTile(
            child: const CircleAvatar(
              radius: 27,
              backgroundColor: HomeColors.iconCircle,
            ),
          ),
      ],
    ),
  );

  Widget _buildTile({
    required Widget child,
    String? tooltip,
    VoidCallback? onTap,
  }) {
    final tile = Material(
      color: HomeColors.card,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox.square(
          dimension: _tileSize,
          child: Center(child: child),
        ),
      ),
    );
    return tooltip == null ? tile : Tooltip(message: tooltip, child: tile);
  }
}

/// A circle colored by the address, labelled with its last characters.
class _AddressAvatar extends StatelessWidget {
  const _AddressAvatar({required this.address});

  final String address;

  @override
  Widget build(BuildContext context) {
    final addressHash = address.codeUnits.fold(
      0,
      (hash, codeUnit) => (hash * 31 + codeUnit) % 1000003,
    );
    final hue = (addressHash % 360).toDouble();
    return Container(
      width: 54,
      height: 54,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            HSLColor.fromAHSL(1, hue, 0.35, 0.5).toColor(),
            HSLColor.fromAHSL(1, (hue + 40) % 360, 0.4, 0.26).toColor(),
          ],
        ),
      ),
      child: Text(
        address.substring(address.length - 4),
        style: AppTextStyles.smSemiBold(context, color: Colors.white),
      ),
    );
  }
}
