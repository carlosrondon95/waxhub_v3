import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '/core/feedback.dart';
import '/core/validators.dart';
import '/providers/auth_provider.dart';
import '/services/google_auth.dart';
import '/widgets/common/centered_card.dart';
import '/widgets/fields/google_signin_button.dart';
import '/widgets/fields/input_form_field.dart';
import '/widgets/fields/password_field.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  bool _rememberMe = true;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final error = await context.read<AuthProvider>().signIn(
      _emailCtrl.text,
      _passCtrl.text,
      remember: _rememberMe,
    );
    // Si todo va bien, el router lleva al usuario a su destino.
    if (error != null && mounted) showSnack(context, error, error: true);
  }

  Future<void> _resetPassword() async {
    final auth = context.read<AuthProvider>();
    final email = await promptDialog(
      context,
      title: 'Restablecer contraseña',
      message: 'Te enviaremos un enlace para crear una contraseña nueva.',
      label: 'Correo electrónico',
      initialValue: _emailCtrl.text.trim(),
      confirmLabel: 'Enviar',
      keyboardType: TextInputType.emailAddress,
      validator: Validators.email,
    );
    if (email == null) return;

    final error = await auth.sendPasswordReset(email);
    if (!mounted) return;
    showSnack(
      context,
      error ?? 'Enlace enviado. Revisa tu correo.',
      error: error != null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final theme = Theme.of(context);

    return Scaffold(
      body: CenteredCard(
        padding: const EdgeInsets.all(30),
        child: Form(
          key: _formKey,
          child: AutofillGroup(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Image.asset('assets/images/waxhub.png', height: 72),
                const SizedBox(height: 8),
                Text(
                  'Inicia sesión',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleLarge,
                ),
                const SizedBox(height: 24),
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
                const SizedBox(height: 12),
                PasswordField(
                  controller: _passCtrl,
                  validator: Validators.required,
                  textInputAction: TextInputAction.done,
                  onFieldSubmitted: (_) => _submit(),
                ),
                const SizedBox(height: 4),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    // En móvil la sesión se conserva siempre.
                    if (kIsWeb)
                      InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => setState(() => _rememberMe = !_rememberMe),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Checkbox(
                              value: _rememberMe,
                              onChanged:
                                  (v) =>
                                      setState(() => _rememberMe = v ?? false),
                            ),
                            const Text('Recuérdame'),
                            const SizedBox(width: 8),
                          ],
                        ),
                      ),
                    TextButton(
                      onPressed: _resetPassword,
                      child: const Text('¿Olvidaste tu contraseña?'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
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
                          : const Text('Entrar'),
                ),
                if (GoogleAuth.isSupported) ...[
                  const SizedBox(height: 12),
                  const GoogleSignInButton(),
                ],
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Text('¿No tienes cuenta?'),
                    TextButton(
                      onPressed: () => context.pushNamed('register'),
                      child: const Text('Regístrate'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
