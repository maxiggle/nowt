import 'dart:async';

import 'package:flutter/material.dart';
import 'package:gno_dart/gno_dart.dart';
import 'package:gnowt_store/gnowt_store.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wallet/app/app.dart';
import 'package:wallet/core/config/env.dart';
import 'package:wallet/features/wallet_setup/view_model/wallet_setup_view_model.dart';
import 'package:wallet/services/public_key_storage.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final seedStore = GnowtStore();
  final rpcClient = GnoRpcClient(Uri.parse(Env.rpcUrl));
  final walletSetup = WalletSetupViewModel(
    seedStore: seedStore,
    publicKeyStorage: PublicKeyStorage(SharedPreferencesAsync()),
    rpcClient: rpcClient,
  );
  runApp(
    GnowtWalletApp(
      walletSetup: walletSetup,
      seedStore: seedStore,
      rpcClient: rpcClient,
    ),
  );
  unawaited(walletSetup.loadWallet());
}
