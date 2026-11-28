import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:provider/provider.dart';

import '/core/feedback.dart';
import '/providers/auth_provider.dart';

/// Botón "Continuar con Google". Al terminar, el router redirige solo.
class GoogleSignInButton extends StatelessWidget {
  const GoogleSignInButton({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();

    return OutlinedButton(
      onPressed:
          auth.isLoading
              ? null
              : () async {
                final error = await auth.signInWithGoogle();
                if (error != null && context.mounted) {
                  showSnack(context, error, error: true);
                }
              },
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(50),
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        side: BorderSide(color: Theme.of(context).dividerColor),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SvgPicture.asset('assets/icons/google_logo.svg', height: 22, width: 22),
          const SizedBox(width: 12),
          const Text(
            'Continuar con Google',
            style: TextStyle(fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}
