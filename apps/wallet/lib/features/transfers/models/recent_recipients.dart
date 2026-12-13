import 'package:wallet/features/transfers/models/transfer.dart';

/// The last [maximumCount] addresses paid, latest first, without repeats.
List<String> listRecentRecipients(
  List<Transfer> transfers, {
  required int maximumCount,
}) => {
  for (final transfer in transfers)
    if (_isPayment(transfer)) transfer.counterpartyAddress,
}.take(maximumCount).toList();

// Moving GNOT between the user's own accounts pays nobody.
bool _isPayment(Transfer transfer) =>
    !transfer.isReceived && transfer.counterpartyAccount == null;
