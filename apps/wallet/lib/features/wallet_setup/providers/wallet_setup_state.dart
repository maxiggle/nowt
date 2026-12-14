import 'dart:typed_data';

import 'package:kosmos_dart/kosmos_dart.dart';

/// Whether this phone holds a wallet, and how far setting one up has come.
sealed class WalletSetupState {
  const WalletSetupState();
}

/// Looking for a wallet on this phone.
class WalletLoading extends WalletSetupState {
  const WalletLoading();
}

/// No wallet on this phone, so it can create, import or restore one.
class WalletMissing extends WalletSetupState {
  const WalletMissing({
    this.creationErrorMessage,
    this.importErrorMessage,
    this.restoreErrorMessage,
    this.lostWalletMessage,
  });

  final String? creationErrorMessage;
  final String? importErrorMessage;
  final String? restoreErrorMessage;

  /// How to get back the wallet this phone can no longer unlock.
  final String? lostWalletMessage;
}

/// The phone holds a wallet's seed but not its public key, as on an iPhone
/// where the app was deleted and installed again.
class WalletLocked extends WalletSetupState {
  const WalletLocked({this.errorMessage});

  final String? errorMessage;
}

class WalletPreparing extends WalletSetupState {
  const WalletPreparing(this.progress);

  /// What the setup is doing.
  final String progress;
}

/// The wallet is on this phone.
class WalletReady extends WalletSetupState {
  WalletReady(this.publicKey);

  final Uint8List publicKey;

  late final String address = deriveAddressFromPublicKey(publicKey);
}
