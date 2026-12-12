import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:gno_dart/gno_dart.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:wallet/core/theme/app_text_styles.dart';

/// Scans a QR code and pops with the gno.land address it holds.
class ScanAddressScreen extends StatefulWidget {
  const ScanAddressScreen({super.key});

  @override
  State<ScanAddressScreen> createState() => _ScanAddressScreenState();
}

class _ScanAddressScreenState extends State<ScanAddressScreen> {
  var _hasFoundAddress = false;
  var _hasSeenOtherCode = false;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.black,
    extendBodyBehindAppBar: true,
    appBar: AppBar(
      backgroundColor: Colors.transparent,
      foregroundColor: Colors.white,
      systemOverlayStyle: SystemUiOverlayStyle.light,
      title: const Text('Scan address'),
    ),
    body: MobileScanner(
      onDetect: _readCapture,
      errorBuilder: (_, exception) => _CameraErrorMessage(
        isPermissionDenied:
            exception.errorCode == MobileScannerErrorCode.permissionDenied,
      ),
      overlayBuilder: (_, _) => Column(
        mainAxisAlignment: MainAxisAlignment.center,
        spacing: 24,
        children: [
          Container(
            width: 250,
            height: 250,
            decoration: BoxDecoration(
              border: Border.all(color: Colors.white, width: 3),
              borderRadius: BorderRadius.circular(24),
            ),
          ),
          _ScannerText(
            _hasSeenOtherCode
                ? 'That code does not hold a gno.land address.'
                : "Point the camera at an address's QR code.",
          ),
        ],
      ),
    ),
  );

  // The camera reports a code many times a second, even while this screen
  // closes, so only the first address may pop it.
  void _readCapture(BarcodeCapture capture) {
    if (_hasFoundAddress) return;
    for (final barcode in capture.barcodes) {
      final address = barcode.rawValue?.trim() ?? '';
      if (isValidAddress(address)) {
        _hasFoundAddress = true;
        Navigator.of(context).pop(address);
        return;
      }
    }
    if (!_hasSeenOtherCode) setState(() => _hasSeenOtherCode = true);
  }
}

class _CameraErrorMessage extends StatelessWidget {
  const _CameraErrorMessage({required this.isPermissionDenied});

  final bool isPermissionDenied;

  @override
  Widget build(BuildContext context) => Center(
    child: _ScannerText(
      isPermissionDenied
          ? 'gnowt may not use the camera. Allow it in Settings, or go back '
                'and tap Send to paste an address.'
          : 'The camera is not available. Go back and tap Send to paste an '
                'address.',
    ),
  );
}

class _ScannerText extends StatelessWidget {
  const _ScannerText(this.message);

  final String message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 32),
    child: Text(
      message,
      textAlign: TextAlign.center,
      style: AppTextStyles.baseRegular(context, color: Colors.white),
    ),
  );
}
