import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '/core/feedback.dart';
import '/providers/auth_provider.dart';
import '/widgets/common/centered_card.dart';

class SettingsMenuScreen extends StatelessWidget {
  const SettingsMenuScreen({super.key});

  Future<void> _logout(BuildContext context) async {
    final auth = context.read<AuthProvider>();
    final confirmed = await confirmDialog(
      context,
      title: 'Cerrar sesión',
      message: '¿Quieres salir de tu cuenta?',
      confirmLabel: 'Cerrar sesión',
    );
    // Al salir, el router lleva a la pantalla de acceso.
    if (confirmed) await auth.logout();
  }

  @override
  Widget build(BuildContext context) {
    Widget tile(IconData icon, String text, String route) => ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon),
      title: Text(text),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => context.goNamed(route),
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Ajustes')),
      body: CenteredCard(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            tile(Icons.person_outline, 'Información de la cuenta', 'cuenta'),
            tile(Icons.queue_music, 'Mis listas', 'listas'),
            tile(Icons.palette_outlined, 'Tema y apariencia', 'apariencia'),
            tile(Icons.map_outlined, 'Ajustes de mapa', 'mapSettings'),
            tile(
              Icons.notifications_outlined,
              'Notificaciones',
              'notificaciones',
            ),
            tile(Icons.insert_chart_outlined, 'Informe de uso', 'informe_uso'),
            tile(Icons.help_outline, 'Preguntas frecuentes', 'faq'),
            tile(Icons.info_outline, 'Acerca de', 'acerca'),
            const Divider(height: 24),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.logout),
              title: const Text('Cerrar sesión'),
              onTap: () => _logout(context),
            ),
          ],
        ),
      ),
    );
  }
}
