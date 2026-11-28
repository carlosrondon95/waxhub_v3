import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '/core/feedback.dart';
import '/providers/notifications_provider.dart';
import '/widgets/common/centered_card.dart';

class NotificationsSettingsScreen extends StatelessWidget {
  const NotificationsSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final notif = context.watch<NotificationsProvider>();
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Notificaciones')),
      body: CenteredCard(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              secondary: const Icon(Icons.storefront_outlined),
              title: const Text('Tiendas cercanas'),
              subtitle: const Text(
                'Avisa al abrir el mapa si hay una tienda a menos de 1 km.',
              ),
              value: notif.notifyNearbyShops,
              onChanged:
                  notif.isSupported
                      ? (value) async {
                        final ok = await notif.setNotifyNearbyShops(value);
                        if (!ok && context.mounted) {
                          showSnack(
                            context,
                            'Permiso de notificaciones denegado. Actívalo en '
                            'los ajustes del dispositivo.',
                            error: true,
                          );
                        }
                      }
                      : null,
            ),
            if (!notif.isSupported) ...[
              const SizedBox(height: 8),
              Text(
                'Las notificaciones solo están disponibles en la app móvil.',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
