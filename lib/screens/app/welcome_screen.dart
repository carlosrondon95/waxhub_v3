import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '/providers/auth_provider.dart';

/// Pantalla de bienvenida. Se muestra mientras Firebase restaura la sesión;
/// si no hay ninguna, pasa a la de acceso tras una breve animación.
class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen>
    with SingleTickerProviderStateMixin {
  static const _minDuration = Duration(milliseconds: 1600);

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  )..forward();
  late final Animation<double> _fade = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeInOut,
  );
  late final Animation<double> _scale = Tween<double>(
    begin: 0.8,
    end: 1,
  ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutBack));

  late final Timer _timer;
  bool _elapsed = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer(_minDuration, () {
      if (mounted) setState(() => _elapsed = true);
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _goToLogin() {
    if (mounted) context.goNamed('login');
  }

  @override
  Widget build(BuildContext context) {
    // Con sesión iniciada el router redirige solo; aquí solo se trata el
    // caso de no tener sesión.
    final status = context.watch<AuthProvider>().status;
    if (_elapsed && status == AuthStatus.signedOut) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _goToLogin());
    }

    return Scaffold(
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        // Tocar la pantalla salta la animación.
        onTap: status == AuthStatus.signedOut ? _goToLogin : null,
        child: Center(
          child: ScaleTransition(
            scale: _scale,
            child: FadeTransition(
              opacity: _fade,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'WAXHUB',
                    style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                      fontSize: 42,
                      letterSpacing: 6,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 24),
                  Image.asset('assets/images/waxhub.png', height: 160),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
