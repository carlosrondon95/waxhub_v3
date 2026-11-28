import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '/core/feedback.dart';
import '/core/validators.dart';
import '/providers/auth_provider.dart';
import '/widgets/common/centered_card.dart';
import '/widgets/fields/input_form_field.dart';
import '/widgets/fields/password_field.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _passCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final error = await context.read<AuthProvider>().register(
      _nameCtrl.text,
      _emailCtrl.text,
      _passCtrl.text,
    );
    // Con el alta hecha, el router pasa a la pantalla de verificación.
    if (error != null && mounted) showSnack(context, error, error: true);
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();

    return Scaffold(
      appBar: AppBar(title: const Text('Crear cuenta')),
      body: CenteredCard(
        padding: const EdgeInsets.all(30),
        child: Form(
          key: _formKey,
          child: AutofillGroup(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                InputFormField(
                  label: 'Nombre de usuario',
                  icon: Icons.person_outline,
                  controller: _nameCtrl,
                  hint: 'Cómo quieres que te llamemos',
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.newUsername],
                  validator: Validators.username,
                ),
                const SizedBox(height: 16),
                InputFormField(
                  label: 'Correo electrónico',
                  icon: Icons.email_outlined,
                  controller: _emailCtrl,
                  hint: 'Introduce tu correo',
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.email],
                  validator: Validators.email,
                ),
                const SizedBox(height: 16),
                PasswordField(
                  controller: _passCtrl,
                  isNew: true,
                  textInputAction: TextInputAction.next,
                  validator: Validators.password,
                ),
                const SizedBox(height: 16),
                PasswordField(
                  controller: _confirmCtrl,
                  label: 'Confirmar contraseña',
                  isNew: true,
                  textInputAction: TextInputAction.done,
                  onFieldSubmitted: (_) => _submit(),
                  validator:
                      (v) =>
                          v != _passCtrl.text
                              ? 'Las contraseñas no coinciden'
                              : null,
                ),
                const SizedBox(height: 8),
                Text(
                  'Mínimo 7 caracteres, con una mayúscula y un número.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 20),
                ElevatedButton(
                  onPressed: auth.isLoading ? null : _submit,
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size.fromHeight(50),
                  ),
                  child:
                      auth.isLoading
                          ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                          : const Text('Registrarse'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
