import 'package:flutter/material.dart';
import 'package:wallet/core/theme/app_text_styles.dart';
import 'package:wallet/core/theme/home_colors.dart';

// Keeps the toast above the buttons at the bottom of a step, so the user can
// tap one while it shows.
const _margin = EdgeInsets.fromLTRB(11, 0, 11, 130);

/// Shows [message] over the screen for a few seconds, in place of any toast
/// that still shows.
void showErrorToast(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        margin: _margin,
        duration: const Duration(seconds: 6),
        backgroundColor: Colors.white,
        elevation: 8,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        showCloseIcon: true,
        closeIconColor: HomeColors.mutedText,
        content: Row(
          spacing: 12,
          children: [
            const Icon(Icons.error_outline, color: HomeColors.danger),
            Expanded(
              child: Text(message, style: AppTextStyles.baseMedium(context)),
            ),
          ],
        ),
      ),
    );
}

/// Runs [attempt], then shows what [readErrorMessage] returns as a toast,
/// unless it is null or the user left the screen.
///
/// A toast for each attempt, not for each new error, so that failing twice
/// for the same reason says so twice.
Future<void> attemptWithErrorToast(
  BuildContext context,
  Future<void> Function() attempt, {
  required String? Function() readErrorMessage,
}) async {
  // The keyboard would leave little room for the toast.
  FocusManager.instance.primaryFocus?.unfocus();
  ScaffoldMessenger.of(context).hideCurrentSnackBar();
  await attempt();
  if (!context.mounted) return;
  if (readErrorMessage() case final message?) showErrorToast(context, message);
}
