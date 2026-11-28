import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

class AboutScreen extends StatefulWidget {
  const AboutScreen({super.key});

  @override
  State<AboutScreen> createState() => _AboutScreenState();
}

class _AboutScreenState extends State<AboutScreen> {
  late final Future<PackageInfo> _info = PackageInfo.fromPlatform();

  Future<void> _open(String url) async {
    try {
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } on Exception {
      // Un enlace que no abre no merece interrumpir al usuario.
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;

    Widget bullet(String text) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.check_circle, size: 20, color: accent),
          const SizedBox(width: 12),
          Expanded(child: Text(text)),
        ],
      ),
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Acerca de')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              children: [
                Icon(Icons.album, size: 72, color: accent),
                const SizedBox(height: 8),
                Text(
                  'WaxHub',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleLarge?.copyWith(color: accent),
                ),
                const SizedBox(height: 4),
                FutureBuilder<PackageInfo>(
                  future: _info,
                  builder:
                      (context, snapshot) => Text(
                        snapshot.hasData
                            ? 'Versión ${snapshot.data!.version}'
                            : ' ',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.titleMedium,
                      ),
                ),
                const SizedBox(height: 24),
                const Text(
                  'WaxHub es una aplicación para coleccionistas de vinilos. '
                  'Con ella puedes:',
                ),
                const SizedBox(height: 8),
                bullet('Catalogar tus discos con los datos de Discogs.'),
                bullet('Organizarlos en listas, favoritos y deseados.'),
                bullet('Encontrar tiendas de discos cerca de ti.'),
                bullet('Consultar tu colección en cualquier dispositivo.'),
                const Divider(height: 40),
                Text('Créditos', style: theme.textTheme.titleMedium),
                const SizedBox(height: 8),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.library_music_outlined),
                  title: const Text('Datos de discos: Discogs'),
                  subtitle: const Text(
                    'Esta aplicación usa la API de Discogs, pero no está '
                    'afiliada, patrocinada ni avalada por Discogs.',
                  ),
                  onTap: () => _open('https://www.discogs.com'),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.map_outlined),
                  title: const Text('Mapa y tiendas: OpenStreetMap'),
                  subtitle: const Text(
                    '© Colaboradores de OpenStreetMap, bajo licencia ODbL.',
                  ),
                  onTap: () => _open('https://www.openstreetmap.org/copyright'),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.description_outlined),
                  title: const Text('Licencias de software libre'),
                  onTap:
                      () => showLicensePage(
                        context: context,
                        applicationName: 'WaxHub',
                      ),
                ),
                const Divider(height: 40),
                Text(
                  'Desarrollado por Carlos Rondón Pérez\n'
                  'Proyecto de Fin de Ciclo · CFGS Desarrollo de '
                  'Aplicaciones Multiplataforma\n'
                  'Código publicado bajo licencia MIT.',
                  style: theme.textTheme.bodySmall?.copyWith(height: 1.5),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
