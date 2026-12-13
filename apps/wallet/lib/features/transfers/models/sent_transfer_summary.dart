import 'dart:math';

import 'package:wallet/features/transfers/models/transfer.dart';

const summarizedDayCount = 30;
const _daysPerChartPoint = 3;

/// The last [summarizedDayCount] days of sends, for the home screen's chart.
class SentTransferSummary {
  SentTransferSummary(
    List<Transfer> transfers, {
    required DateTime now,
  }) {
    for (final transfer in transfers) {
      if (!_isPayment(transfer)) continue;
      // A clock set back can date a send after now; count it as just sent.
      final ageInDays = max(0, now.difference(transfer.confirmedAt).inDays);
      if (ageInDays >= summarizedDayCount) continue;
      final pointsFromLatest = ageInDays ~/ _daysPerChartPoint;
      amountsInUgnot[amountsInUgnot.length - 1 - pointsFromLatest] +=
          transfer.amountInUgnot;
      totalInUgnot += transfer.amountInUgnot;
      transferCount++;
    }
  }

  /// What was sent in each stretch of three days, oldest first.
  final List<int> amountsInUgnot = List.filled(
    summarizedDayCount ~/ _daysPerChartPoint,
    0,
  );
  int totalInUgnot = 0;
  int transferCount = 0;
}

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
