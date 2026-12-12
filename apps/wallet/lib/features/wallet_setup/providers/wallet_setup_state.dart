import 'dart:typed_data';

import 'package:gno_dart/gno_dart.dart';

/// Whether this phone holds a wallet, and how far importing one has come.
sealed class WalletSetupState {
  const WalletSetupState();
}

/// Looking for a wallet on this phone.
class WalletLoading extends WalletSetupState {
  const WalletLoading();
}

/// No usable wallet on this phone, so it can import one.
class WalletMissing extends WalletSetupState {
  const WalletMissing({this.importErrorMessage});

  final String? importErrorMessage;
}

class WalletImporting extends WalletSetupState {
  const WalletImporting(this.progress);

  /// What the import is doing.
  final String progress;
}

/// The imported wallet's vault could not be opened and waits for a retry.
class WalletAwaitingVault extends WalletSetupState {
  const WalletAwaitingVault({
    required this.address,
    required this.errorMessage,
  });

  /// The address to fund before a retry.
  final String address;
  final String errorMessage;
}

/// The wallet is on this phone and its vault is open.
class WalletReady extends WalletSetupState {
  WalletReady(this.publicKey);

  final Uint8List publicKey;

  late final String address = deriveAddressFromPublicKey(publicKey);
}
