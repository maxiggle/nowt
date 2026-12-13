import 'package:flutter/material.dart';

/// Asks for a backup password, hidden until the user chooses to see it.
class BackupPasswordField extends StatefulWidget {
  const BackupPasswordField({
    required this.controller,
    required this.label,
    this.helperText,
    this.errorText,
    super.key,
  });

  final TextEditingController controller;
  final String label;
  final String? helperText;
  final String? errorText;

  @override
  State<BackupPasswordField> createState() => _BackupPasswordFieldState();
}

class _BackupPasswordFieldState extends State<BackupPasswordField> {
  bool _isHidden = true;

  @override
  Widget build(BuildContext context) => TextField(
    controller: widget.controller,
    obscureText: _isHidden,
    autocorrect: false,
    enableSuggestions: false,
    // While the password shows, iOS would turn -- and " into other characters,
    // and the same password typed hidden would not open the backup.
    smartDashesType: SmartDashesType.disabled,
    smartQuotesType: SmartQuotesType.disabled,
    // Keeps the keyboard from learning the password.
    enableIMEPersonalizedLearning: false,
    decoration: InputDecoration(
      border: const OutlineInputBorder(),
      labelText: widget.label,
      helperText: widget.helperText,
      helperMaxLines: 3,
      errorText: widget.errorText,
      errorMaxLines: 4,
      suffixIcon: IconButton(
        tooltip: _isHidden ? 'Show password' : 'Hide password',
        onPressed: () => setState(() => _isHidden = !_isHidden),
        icon: Icon(_isHidden ? Icons.visibility : Icons.visibility_off),
      ),
    ),
  );
}
