import 'package:wallet/features/transfers/models/gnot_account.dart';

/// GNOT that moved to or from one of the user's accounts in a confirmed
/// transaction.
class Transfer {
  const Transfer({
    required this.counterpartyAddress,
    required this.amountInUgnot,
    required this.isReceived,
    required this.confirmedAt,
    this.counterpartyAccount,
  });

  /// Who was paid, or who paid when [isReceived].
  final String counterpartyAddress;
  final int amountInUgnot;
  final bool isReceived;
  final DateTime confirmedAt;

  /// The user's other account when the GNOT moved between the two, or null
  /// when someone else was paid or paid.
  final GnotAccount? counterpartyAccount;
}

/// The transfers of each of the user's accounts, latest first.
class TransferHistory {
  const TransferHistory({
    required this.walletTransfers,
    required this.vaultTransfers,
  });

  final List<Transfer> walletTransfers;
  final List<Transfer> vaultTransfers;

  List<Transfer> of(GnotAccount account) => switch (account) {
    GnotAccount.wallet => walletTransfers,
    GnotAccount.vault => vaultTransfers,
  };
}
