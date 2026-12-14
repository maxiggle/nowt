import 'package:flutter/material.dart';
import 'package:wallet/core/theme/app_text_styles.dart';
import 'package:wallet/core/theme/home_colors.dart';

/// One step towards a transaction, its actions at the bottom of the screen
/// or, when the step is longer than the screen, after everything else.
class TransactionStep extends StatelessWidget {
  const TransactionStep({
    required this.title,
    required this.actions,
    required this.children,
    super.key,
  });

  final String title;
  final List<Widget> actions;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: HomeColors.sheet,
    appBar: AppBar(
      backgroundColor: HomeColors.sheet,
      title: Text(title),
    ),
    body: CustomScrollView(
      slivers: [
        SliverFillRemaining(
          hasScrollBody: false,
          child: SafeArea(
            top: false,
            minimum: const EdgeInsets.only(bottom: 11),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(11, 4, 11, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ...children,
                  const Spacer(),
                  const SizedBox(height: 14),
                  ...actions,
                ],
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

/// What the user has to read before going on, or nothing without a
/// [message]. An error they can simply retry is a toast instead.
class TransactionErrorMessage extends StatelessWidget {
  const TransactionErrorMessage(this.message, {super.key});

  final String? message;

  // Selectable, as it can hold the hash of a transaction to look up.
  @override
  Widget build(BuildContext context) => switch (message) {
    null => const SizedBox.shrink(),
    final message => Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
      child: SelectableText(message, style: AppTextStyles.error(context)),
    ),
  };
}
