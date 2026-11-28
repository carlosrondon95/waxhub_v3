import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '/core/feedback.dart';
import '/providers/auth_provider.dart';
import '/widgets/common/centered_card.dart';

/// Se muestra con la sesión iniciada pero el correo sin verificar. Comprueba
/// sola cada pocos segundos si el usuario ya ha pulsado el enlace.
class VerifyEmailScreen extends StatefulWidget {
  const VerifyEmailScreen({super.key});

  @override
  State<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends State<VerifyEmailScreen> {
  Timer? _poll;
  bool _checking = false;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _poll = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!_checking) context.read<AuthProvider>().refreshEmailVerified();
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _check() async {
    setState(() => _checking = true);
    final verified = await context.read<AuthProvider>().refreshEmailVerified();
    if (!mounted) return;
    setState(() => _checking = false);
    if (!verified) {
      showSnack(context, 'Aún no consta la verificación. Revisa tu correo.');
    }
  }

  Future<void> _resend() async {
    setState(() => _sending = true);
    final error = await context.read<AuthProvider>().resendEmailVerification();
    if (!mounted) return;
    setState(() => _sending = false);
    showSnack(
      context,
      error ?? 'Correo de verificación enviado.',
      error: error != null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final theme = Theme.of(context);
    final email = auth.currentUser?.email ?? 'tu correo';

    return Scaffold(
      appBar: AppBar(
        title: const Text('Verifica tu correo'),
        automaticallyImplyLeading: false,
      ),
      body: CenteredCard(
        padding: const EdgeInsets.all(30),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Icon(
              Icons.mark_email_unread_outlined,
              size: 64,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(height: 16),
            Text(
              'Te hemos enviado un enlace a',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge,
            ),
            Text(
              email,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            Text(
              'Ábrelo para activar tu cuenta. Si no lo ves, mira en la '
              'carpeta de spam.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: _checking ? null : _check,
              child:
                  _checking
                      ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                      : const Text('Ya lo he verificado'),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: _sending ? null : _resend,
              child: const Text('Reenviar correo'),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: auth.logout,
              child: const Text('Usar otra cuenta'),
            ),
          ],
        ),
      ),
    );
  }
}
