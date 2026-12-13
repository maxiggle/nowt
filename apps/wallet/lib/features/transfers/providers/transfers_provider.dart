import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wallet/core/di/providers.dart';
import 'package:wallet/features/transfers/models/transfer.dart';
import 'package:wallet/features/wallet_setup/providers/wallet_setup_provider.dart';

/// The past transfers of the wallet and its vault on onyx-1.
// A failed read waits for the user to pull down, so nothing retries it.
final FutureProvider<TransferHistory> transferHistoryProvider =
    FutureProvider.autoDispose<TransferHistory>(
      (ref) => ref
          .watch(transferHistoryClientProvider)
          .fetchTransferHistory(ref.watch(readyWalletProvider).address),
      retry: (_, _) => null,
    );

/// What a list shows in place of transfers while it has none.
String describeMissingTransfers(AsyncValue<TransferHistory> history) =>
    switch (history) {
      AsyncError() => 'Could not load your activity. Pull down to try again.',
      AsyncData() => 'No activity yet.',
      _ => 'Loading your activity…',
    };
