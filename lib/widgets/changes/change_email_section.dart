import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '/core/auth_errors.dart';
import '/core/feedback.dart';
import '/core/validators.dart';
import '/services/user_service.dart';
import '/widgets/fields/input_form_field.dart';
import '/widgets/fields/password_field.dart';

/// Cambio de correo. El cambio se aplica cuando el usuario abre el enlace de
/// confirmación que llega a la dirección nueva.
class ChangeEmailSection extends StatefulWidget {
  const ChangeEmailSection({super.key, required this.currentEmail});

  final String currentEmail;

  @override
  State<ChangeEmailSection> createState() => _ChangeEmailSectionState();
}

class _ChangeEmailSectionState extends State<ChangeEmailSection> {
  final _formKey = GlobalKey<FormState>();
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final users = context.read<UserService>();
    final newEmail = _emailCtrl.text.trim();

    setState(() => _saving = true);
    try {
      await users.updateEmail(_passCtrl.text, newEmail);
      if (!mounted) return;
      _emailCtrl.clear();
      _passCtrl.clear();
      await showMessageDialog(
        context,
        'Te hemos enviado un enlace a $newEmail. Ábrelo para confirmar el '
        'cambio; hasta entonces seguirás entrando con tu correo actual.',
        title: 'Revisa tu correo',
        success: true,
      );
    } on FirebaseAuthException catch (e) {
      if (mounted) showSnack(context, authErrorMessage(e.code), error: true);
    } on Exception {
      if (mounted) {
        showSnack(context, 'No se pudo cambiar el correo.', error: true);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final headerStyle = Theme.of(
      context,
    ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600);

    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Cambiar correo', style: headerStyle),
          const SizedBox(height: 8),
          InputFormField(
            label: 'Nuevo correo',
            icon: Icons.email_outlined,
            controller: _emailCtrl,
            keyboardType: TextInputType.emailAddress,
            validator: (v) {
              final error = Validators.email(v);
              if (error != null) return error;
              return v!.trim().toLowerCase() ==
                      widget.currentEmail.toLowerCase()
                  ? 'Ese ya es tu correo'
                  : null;
            },
          ),
          const SizedBox(height: 12),
          PasswordField(
            controller: _passCtrl,
            label: 'Contraseña actual',
            validator: Validators.required,
          ),
          const SizedBox(height: 8),
          ElevatedButton(
            onPressed: _saving ? null : _save,
            child:
                _saving
                    ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                    : const Text('Cambiar correo'),
          ),
        ],
      ),
    );
  }
}
