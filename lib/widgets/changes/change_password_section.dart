import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '/core/auth_errors.dart';
import '/core/feedback.dart';
import '/core/validators.dart';
import '/services/user_service.dart';
import '/widgets/fields/password_field.dart';

class ChangePasswordSection extends StatefulWidget {
  const ChangePasswordSection({super.key});

  @override
  State<ChangePasswordSection> createState() => _ChangePasswordSectionState();
}

class _ChangePasswordSectionState extends State<ChangePasswordSection> {
  final _formKey = GlobalKey<FormState>();
  final _currentCtrl = TextEditingController();
  final _newCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _currentCtrl.dispose();
    _newCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final users = context.read<UserService>();

    setState(() => _saving = true);
    try {
      await users.updatePassword(_currentCtrl.text, _newCtrl.text);
      if (!mounted) return;
      _currentCtrl.clear();
      _newCtrl.clear();
      _confirmCtrl.clear();
      showSnack(context, 'Contraseña actualizada.');
    } on FirebaseAuthException catch (e) {
      if (mounted) showSnack(context, authErrorMessage(e.code), error: true);
    } on Exception {
      if (mounted) {
        showSnack(context, 'No se pudo cambiar la contraseña.', error: true);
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
          Text('Cambiar contraseña', style: headerStyle),
          const SizedBox(height: 8),
          PasswordField(
            controller: _currentCtrl,
            label: 'Contraseña actual',
            validator: Validators.required,
          ),
          const SizedBox(height: 12),
          PasswordField(
            controller: _newCtrl,
            label: 'Nueva contraseña',
            isNew: true,
            validator: Validators.password,
          ),
          const SizedBox(height: 12),
          PasswordField(
            controller: _confirmCtrl,
            label: 'Confirmar contraseña',
            isNew: true,
            validator:
                (v) =>
                    v != _newCtrl.text ? 'Las contraseñas no coinciden' : null,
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
                    : const Text('Cambiar contraseña'),
          ),
        ],
      ),
    );
  }
}
