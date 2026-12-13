import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kosmos_dart/kosmos_dart.dart';
import 'package:wallet/core/config/env.dart';
import 'package:wallet/core/di/providers.dart';
import 'package:wallet/features/wallet_setup/providers/wallet_setup_provider.dart';

const balanceErrorMessage = 'Could not reach onyx-1 to read the balance.';

/// The GNOT the wallet holds and the state of its vault.
class WalletBalance {
  const WalletBalance({required this.balanceInUgnot, required this.vault});

  final int balanceInUgnot;

  /// Null when the wallet has no vault.
  final Vault? vault;
}

// The home screen checks again every few seconds, so nothing else retries a
// failed read.
final FutureProvider<WalletBalance> walletBalanceProvider =
    FutureProvider.autoDispose<WalletBalance>((
      ref,
    ) async {
      final rpcClient = ref.watch(rpcClientProvider);
      final address = ref.watch(readyWalletProvider).address;
      return WalletBalance(
        balanceInUgnot: await fetchBalanceInUgnot(rpcClient, address),
        vault: await rpcClient.fetchVault(Env.vaultPackagePath, address),
      );
    }, retry: (_, _) => null);

/// Reads the GNOT at [address], without its vault.
Future<int> fetchBalanceInUgnot(GnoRpcClient rpcClient, String address) async {
  final balances = await rpcClient.fetchBalances(address);
  return balances
      .where((coin) => coin.denomination == 'ugnot')
      .fold(BigInt.zero, (total, coin) => total + coin.amount)
      .toInt();
}

/// What the user has to deal with, or null when all is well.
final Provider<String?> walletAlertProvider = Provider.autoDispose<String?>((
  ref,
) {
  final walletBalance = ref.watch(walletBalanceProvider);
  return walletBalance.hasError ? balanceErrorMessage : null;
});
