import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wallet/core/di/providers.dart';
import 'package:wallet/features/transfers/models/transfer.dart';
import 'package:wallet/features/wallet_setup/providers/wallet_setup_provider.dart';

/// The wallet's past transfers on onyx-1, latest first.
// A failed read waits for the user to pull down, so nothing retries it.
final FutureProvider<List<Transfer>> transfersProvider =
    FutureProvider.autoDispose<List<Transfer>>(
      (ref) => ref
          .watch(transferHistoryClientProvider)
          .fetchTransfers(ref.watch(readyWalletProvider).address),
      retry: (_, _) => null,
    );
