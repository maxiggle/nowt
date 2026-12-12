import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wallet/features/home/view/wallet_home_screen.dart';
import 'package:wallet/features/wallet_setup/providers/wallet_setup_provider.dart';
import 'package:wallet/features/wallet_setup/providers/wallet_setup_state.dart';
import 'package:wallet/features/wallet_setup/view/wallet_import_screen.dart';

class GnowtWalletApp extends ConsumerWidget {
  const GnowtWalletApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => MaterialApp(
    title: 'gnowt',
    theme: ThemeData(colorScheme: .fromSeed(seedColor: Colors.teal)),
    home: switch (ref.watch(walletSetupProvider)) {
      WalletLoading() => const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      ),
      WalletReady() => const WalletHomeScreen(),
      WalletMissing() ||
      WalletImporting() ||
      WalletAwaitingVault() => const WalletImportScreen(),
    },
  );
}
