import 'package:flutter/material.dart';

/// Mensajes y diálogos comunes de la app.
///
/// Los avisos breves usan SnackBar (no bloquean); los diálogos se reservan
/// para confirmar acciones o pedir un dato.

void showSnack(
  BuildContext context,
  String message, {
  bool error = false,
  String? actionLabel,
  VoidCallback? onAction,
  Duration duration = const Duration(seconds: 4),
}) {
  final scheme = Theme.of(context).colorScheme;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: TextStyle(color: error ? scheme.onError : null),
        ),
        backgroundColor: error ? scheme.error : null,
        behavior: SnackBarBehavior.floating,
        duration: duration,
        action:
            actionLabel == null || onAction == null
                ? null
                : SnackBarAction(label: actionLabel, onPressed: onAction),
      ),
    );
}

/// Diálogo informativo con un único botón.
Future<void> showMessageDialog(
  BuildContext context,
  String message, {
  String? title,
  bool success = false,
}) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) {
      final scheme = Theme.of(dialogContext).colorScheme;
      return AlertDialog(
        icon: Icon(
          success ? Icons.check_circle_outline : Icons.error_outline,
          size: 40,
          color: success ? scheme.primary : scheme.error,
        ),
        title: title == null ? null : Text(title),
        content: Text(message, textAlign: TextAlign.center),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Aceptar'),
          ),
        ],
      );
    },
  );
}

/// Pide confirmación. Devuelve `true` solo si el usuario acepta.
Future<bool> confirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Aceptar',
  bool destructive = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      final scheme = Theme.of(dialogContext).colorScheme;
      return AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style:
                destructive
                    ? TextButton.styleFrom(foregroundColor: scheme.error)
                    : null,
            child: Text(confirmLabel),
          ),
        ],
      );
    },
  );
  return result ?? false;
}

/// Pide un texto. Devuelve `null` si se cancela.
Future<String?> promptDialog(
  BuildContext context, {
  required String title,
  required String label,
  String initialValue = '',
  String confirmLabel = 'Guardar',
  String? message,
  bool obscure = false,
  int? maxLength,
  TextInputType? keyboardType,
  String? Function(String?)? validator,
}) {
  return showDialog<String>(
    context: context,
    builder:
        (_) => _PromptDialog(
          title: title,
          label: label,
          initialValue: initialValue,
          confirmLabel: confirmLabel,
          message: message,
          obscure: obscure,
          maxLength: maxLength,
          keyboardType: keyboardType,
          validator: validator,
        ),
  );
}

class _PromptDialog extends StatefulWidget {
  const _PromptDialog({
    required this.title,
    required this.label,
    required this.initialValue,
    required this.confirmLabel,
    this.message,
    this.obscure = false,
    this.maxLength,
    this.keyboardType,
    this.validator,
  });

  final String title;
  final String label;
  final String initialValue;
  final String confirmLabel;
  final String? message;
  final bool obscure;
  final int? maxLength;
  final TextInputType? keyboardType;
  final String? Function(String?)? validator;

  @override
  State<_PromptDialog> createState() => _PromptDialogState();
}

class _PromptDialogState extends State<_PromptDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _controller = TextEditingController(text: widget.initialValue);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.of(context).pop(_controller.text);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.message != null) ...[
              Text(widget.message!),
              const SizedBox(height: 16),
            ],
            TextFormField(
              controller: _controller,
              autofocus: true,
              obscureText: widget.obscure,
              maxLength: widget.maxLength,
              keyboardType: widget.keyboardType,
              decoration: InputDecoration(labelText: widget.label),
              validator: widget.validator,
              onFieldSubmitted: (_) => _submit(),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(onPressed: _submit, child: Text(widget.confirmLabel)),
      ],
    );
  }
}
