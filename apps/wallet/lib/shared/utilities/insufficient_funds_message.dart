import 'package:kosmos_dart/kosmos_dart.dart';

/// Says how much [exception]'s transaction needs, for [purpose], and how
/// far the wallet falls short.
String describeShortfall(
  InsufficientFundsException exception, {
  required String purpose,
}) {
  final atLeast = exception.isNeededAmountComplete ? '' : 'at least ';
  return '$purpose needs $atLeast'
      '${formatUgnotAsGnot(exception.neededInUgnot)} GNOT with the network fee '
      'and storage deposit, and the wallet holds '
      '${formatUgnotAsGnot(exception.balanceInUgnot)} GNOT: $atLeast'
      '${formatUgnotAsGnot(exception.shortfallInUgnot)} GNOT short.';
}
