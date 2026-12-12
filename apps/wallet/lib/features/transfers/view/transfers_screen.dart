import 'package:flutter/material.dart';
import 'package:wallet/core/theme/home_colors.dart';
import 'package:wallet/features/transfers/models/transfer.dart';
import 'package:wallet/features/transfers/widgets/transfer_row.dart';

/// The wallet's latest transfers, latest first.
class TransfersScreen extends StatelessWidget {
  const TransfersScreen({required this.transfers, super.key});

  final List<Transfer> transfers;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: HomeColors.sheet,
    appBar: AppBar(
      backgroundColor: HomeColors.sheet,
      title: const Text('Recent Activity'),
    ),
    body: ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      itemCount: transfers.length,
      itemBuilder: (_, index) => TransferRow(transfer: transfers[index]),
    ),
  );
}
