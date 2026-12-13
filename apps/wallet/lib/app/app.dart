import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wallet/core/theme/home_colors.dart';
import 'package:wallet/features/home/view/wallet_home_screen.dart';
import 'package:wallet/features/wallet_setup/providers/wallet_setup_provider.dart';
import 'package:wallet/features/wallet_setup/providers/wallet_setup_state.dart';
import 'package:wallet/features/wallet_setup/view/wallet_welcome_screen.dart';
import 'package:wallet/features/wallet_setup/widgets/launch_intro.dart';
import 'package:wallet/shared/widgets/gnowt_mark.dart';

class GnowtWalletApp extends ConsumerWidget {
  const GnowtWalletApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => MaterialApp(
    title: 'gnowt',
    theme: ThemeData(colorScheme: .fromSeed(seedColor: Colors.teal)),
    home: switch (ref.watch(walletSetupProvider)) {
      WalletLoading() => const Scaffold(
        backgroundColor: HomeColors.lavender,
        body: Center(child: GnowtMark(size: launchMarkSize)),
      ),
      WalletReady() => const WalletHomeScreen(),
      WalletMissing() ||
      WalletLocked() ||
      WalletPreparing() => const WalletWelcomeScreen(),
    },
  );
}
