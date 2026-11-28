import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '/providers/auth_provider.dart';
import '/providers/collection_provider.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final name = context.select<AuthProvider, String?>(
      (a) => a.currentUser?.displayName,
    );
    final collection = context.watch<CollectionProvider>();
    final count = collection.ownedCount;

    final String summary;
    if (collection.isLoading) {
      summary = 'Cargando tu colección…';
    } else if (count == 0) {
      summary = 'Añade tu primer disco para empezar';
    } else {
      summary = count == 1 ? '1 disco en tu colección' : '$count discos en tu colección';
    }

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    (name == null || name.isEmpty) ? 'Hola' : 'Hola, $name',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleLarge,
                  ),
                  const SizedBox(height: 4),
                  Text(summary, style: theme.textTheme.bodyMedium),
                  const SizedBox(height: 28),
                  Row(
                    children: [
                      Expanded(
                        child: _HomeAction(
                          icon: Icons.add_circle_outline,
                          label: 'Añadir disco',
                          onTap: () => context.goNamed('nuevo_disco'),
                        ),
                      ),
                      Expanded(
                        child: _HomeAction(
                          icon: Icons.album_outlined,
                          label: 'Mi colección',
                          onTap: () => context.goNamed('coleccion'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Image.asset('assets/images/waxhub.png', height: 140),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _HomeAction(
                          icon: Icons.map_outlined,
                          label: 'Tiendas cercanas',
                          onTap: () => context.goNamed('mapa_tiendas'),
                        ),
                      ),
                      Expanded(
                        child: _HomeAction(
                          icon: Icons.settings_outlined,
                          label: 'Ajustes',
                          onTap: () => context.goNamed('ajustes'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HomeAction extends StatelessWidget {
  const _HomeAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      label: label,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 50, color: theme.colorScheme.primary),
              const SizedBox(height: 8),
              ExcludeSemantics(
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyLarge,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
