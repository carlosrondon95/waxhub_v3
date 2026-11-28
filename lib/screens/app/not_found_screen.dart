import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '/widgets/common/empty_state.dart';

/// Ruta inexistente o enlace roto.
class NotFoundScreen extends StatelessWidget {
  const NotFoundScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('WaxHub')),
      body: EmptyState(
        icon: Icons.explore_off_outlined,
        title: 'Página no encontrada',
        message: 'El enlace no existe o ya no está disponible.',
        actionLabel: 'Ir al inicio',
        onAction: () => context.go('/'),
      ),
    );
  }
}
