import 'package:flutter/material.dart';

import 'input_form_field.dart';

/// Campo de contraseña: un [InputFormField] ya configurado.
class PasswordField extends StatelessWidget {
  const PasswordField({
    super.key,
    required this.controller,
    this.label = 'Contraseña',
    this.validator,
    this.isNew = false,
    this.textInputAction,
    this.onFieldSubmitted,
  });

  final TextEditingController controller;
  final String label;
  final String? Function(String?)? validator;

  /// Contraseña que se está creando (ayuda a los gestores de contraseñas).
  final bool isNew;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onFieldSubmitted;

  @override
  Widget build(BuildContext context) {
    return InputFormField(
      label: label,
      icon: Icons.lock_outline,
      controller: controller,
      obscure: true,
      validator: validator,
      textInputAction: textInputAction,
      onFieldSubmitted: onFieldSubmitted,
      autofillHints: [
        isNew ? AutofillHints.newPassword : AutofillHints.password,
      ],
    );
  }
}
