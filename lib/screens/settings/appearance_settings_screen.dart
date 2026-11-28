import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '/services/theme_service.dart';
import '/widgets/common/centered_card.dart';

class AppearanceSettingsScreen extends StatelessWidget {
  const AppearanceSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final service = context.watch<ThemeService>();
    final primary = Theme.of(context).colorScheme.primary;

    Widget option(ThemeMode mode, IconData icon, String label) {
      final selected = service.mode == mode;
      return ListTile(
        leading: Icon(icon),
        title: Text(label),
        selected: selected,
        trailing: selected ? Icon(Icons.check, color: primary) : null,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        onTap: () => service.setMode(mode),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Tema y apariencia')),
      body: CenteredCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            option(
              ThemeMode.system,
              Icons.brightness_auto_outlined,
              'Automático (sistema)',
            ),
            option(ThemeMode.light, Icons.wb_sunny_outlined, 'Claro'),
            option(ThemeMode.dark, Icons.nightlight_round, 'Oscuro'),
          ],
        ),
      ),
    );
  }
}
