/// GNOT that moved to or from the wallet in a confirmed transaction.
class Transfer {
  const Transfer({
    required this.counterpartyAddress,
    required this.amountInUgnot,
    required this.isReceived,
    required this.confirmedAt,
  });

  /// Who was paid, or who paid when [isReceived].
  final String counterpartyAddress;
  final int amountInUgnot;
  final bool isReceived;
  final DateTime confirmedAt;
}
