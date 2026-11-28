import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '/providers/map_provider.dart';
import '/widgets/common/centered_card.dart';

class MapSettingsScreen extends StatefulWidget {
  const MapSettingsScreen({super.key});

  @override
  State<MapSettingsScreen> createState() => _MapSettingsScreenState();
}

class _MapSettingsScreenState extends State<MapSettingsScreen> {
  // Valor local para que el deslizador se mueva con suavidad; solo se guarda
  // (y se repite la búsqueda) al soltarlo.
  late double _km = context.read<MapProvider>().radius / 1000;

  @override
  Widget build(BuildContext context) {
    final map = context.watch<MapProvider>();
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Ajustes de mapa')),
      body: CenteredCard(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.radar),
                const SizedBox(width: 12),
                const Expanded(child: Text('Radio de búsqueda')),
                Text('${_km.round()} km', style: theme.textTheme.titleMedium),
              ],
            ),
            Slider(
              min: 1,
              max: 50,
              divisions: 49,
              label: '${_km.round()} km',
              value: _km.clamp(1, 50),
              onChanged: (v) => setState(() => _km = v),
              onChangeEnd: (v) => map.setRadius((v * 1000).round()),
            ),
            const Divider(height: 24),
            Row(
              children: [
                const Icon(Icons.palette_outlined),
                const SizedBox(width: 12),
                const Expanded(child: Text('Estilo del mapa')),
                DropdownButton<MapStyle>(
                  value: map.style,
                  underline: const SizedBox.shrink(),
                  items: [
                    for (final s in MapStyle.values)
                      DropdownMenuItem(value: s, child: Text(s.label)),
                  ],
                  onChanged: (s) {
                    if (s != null) map.setStyle(s);
                  },
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              '"Automático" sigue el tema claro u oscuro de la app. Los '
              'datos del mapa y de las tiendas son de OpenStreetMap.',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
