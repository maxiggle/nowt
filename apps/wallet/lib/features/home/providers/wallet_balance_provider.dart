import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gno_dart/gno_dart.dart';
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

// A failed read waits for the user to pull down, so nothing retries it.
final FutureProvider<WalletBalance> walletBalanceProvider =
    FutureProvider.autoDispose<WalletBalance>((
      ref,
    ) async {
      final rpcClient = ref.watch(rpcClientProvider);
      final address = ref.watch(readyWalletProvider).address;
      final balances = await rpcClient.fetchBalances(address);
      return WalletBalance(
        balanceInUgnot: balances
            .where((coin) => coin.denomination == 'ugnot')
            .fold(BigInt.zero, (total, coin) => total + coin.amount)
            .toInt(),
        vault: await rpcClient.fetchVault(Env.vaultPackagePath, address),
      );
    }, retry: (_, _) => null);
