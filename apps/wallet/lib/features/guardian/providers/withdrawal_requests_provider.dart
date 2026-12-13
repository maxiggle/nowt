import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kosmos_dart/kosmos_dart.dart';
import 'package:wallet/core/config/env.dart';
import 'package:wallet/core/di/providers.dart';
import 'package:wallet/features/guardian/models/withdrawal_request.dart';
import 'package:wallet/features/wallet_setup/providers/wallet_setup_provider.dart';

// The home screen checks these again every few seconds, so nothing else
// retries a failed read.

/// The payments from the user's own vault that wait for its guardian.
final FutureProvider<List<WithdrawalRequest>> ownWithdrawalRequestsProvider =
    FutureProvider.autoDispose<List<WithdrawalRequest>>((ref) async {
      final rpcClient = ref.watch(rpcClientProvider);
      final ownerAddress = ref.watch(readyWalletProvider).address;
      return listWithdrawalRequests(
        await rpcClient.fetchVaultGuardianship(
          Env.vaultPackagePath,
          ownerAddress,
        ),
        ownerAddress: ownerAddress,
      );
    }, retry: (_, _) => null);

/// The owners who chose the user as their guardian.
///
/// The indexer takes seconds to find them, so they are kept apart from their
/// requests, which the node answers at once.
final FutureProvider<Set<String>> guardedVaultOwnersProvider =
    FutureProvider.autoDispose<Set<String>>(
      (ref) => ref
          .watch(guardedVaultClientProvider)
          .fetchGuardedVaultOwners(ref.watch(readyWalletProvider).address),
      retry: (_, _) => null,
    );

/// The payments from other people's vaults that wait for the user.
final FutureProvider<List<WithdrawalRequest>>
guardedWithdrawalRequestsProvider =
    FutureProvider.autoDispose<List<WithdrawalRequest>>((ref) async {
      final rpcClient = ref.watch(rpcClientProvider);
      final guardianAddress = ref.watch(readyWalletProvider).address;
      final ownerAddresses = await ref.watch(
        guardedVaultOwnersProvider.future,
      );
      final requestsByOwner = await Future.wait([
        for (final ownerAddress in ownerAddresses)
          rpcClient
              .fetchVaultGuardianship(Env.vaultPackagePath, ownerAddress)
              .then(
                (guardianship) => listWithdrawalRequests(
                  guardianship,
                  ownerAddress: ownerAddress,
                ),
              ),
      ]);
      return [
        for (final requests in requestsByOwner)
          for (final request in requests)
            // The indexer tells who guarded the vault when it opened; only
            // the realm tells who guards it now.
            if (request.guardianAddress == guardianAddress) request,
      ];
    }, retry: (_, _) => null);
