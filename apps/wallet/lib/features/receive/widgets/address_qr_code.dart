import 'package:flutter/material.dart';
import 'package:pretty_qr_code/pretty_qr_code.dart';

/// The wallet's address for another phone to scan, on a light background.
class AddressQrCode extends StatelessWidget {
  const AddressQrCode({required this.address, super.key});

  final String address;

  // The code holds the bare address, the form the send scanner reads.
  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: 'QR code of your address',
    child: AspectRatio(
      aspectRatio: 1,
      child: PrettyQrView.data(
        data: address,
        errorCorrectLevel: QrErrorCorrectLevel.M,
        decoration: const PrettyQrDecoration(
          quietZone: PrettyQrQuietZone.modules(2),
        ),
      ),
    ),
  );
}
