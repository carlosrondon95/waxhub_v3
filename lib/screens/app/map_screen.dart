import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '/core/config.dart';
import '/core/feedback.dart';
import '/providers/map_provider.dart';
import '/widgets/common/empty_state.dart';

/// Mapa de tiendas de discos cercanas (OpenStreetMap).
class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  static const _distance = Distance();

  /// Metros que hay que desplazar el mapa para ofrecer "Buscar en esta zona".
  static const _movedThreshold = 400.0;

  final _mapController = MapController();
  late final MapProvider _provider = context.read<MapProvider>();

  bool _mapReady = false;
  bool _moved = false;
  LatLng? _lastCenter;
  LatLng? _viewCenter;
  String? _selectedId;

  @override
  void initState() {
    super.initState();
    _provider.addListener(_followProvider);
    WidgetsBinding.instance.addPostFrameCallback((_) => _provider.init());
  }

  @override
  void dispose() {
    _provider.removeListener(_followProvider);
    _mapController.dispose();
    super.dispose();
  }

  /// Centra el mapa cuando el provider cambia el punto de búsqueda.
  void _followProvider() {
    final center = _provider.center;
    if (center == null || center == _lastCenter) return;
    _lastCenter = center;
    if (_mapReady) _mapController.move(center, 13);
    if (_moved && mounted) setState(() => _moved = false);
  }

  void _onPositionChanged(MapCamera camera, bool hasGesture) {
    _viewCenter = camera.center;
    final reference = _provider.center;
    if (!hasGesture || reference == null) return;
    final moved = _distance(reference, camera.center) > _movedThreshold;
    if (moved != _moved) setState(() => _moved = moved);
  }

  void _focus(ShopEntry entry) {
    setState(() => _selectedId = entry.shop.id);
    if (_mapReady) _mapController.move(entry.position, 16);
  }

  Future<void> _launch(Uri uri, {Uri? fallback}) async {
    var ok = false;
    try {
      ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } on Exception {
      ok = false;
    }
    if (!ok && fallback != null) {
      try {
        ok = await launchUrl(fallback, mode: LaunchMode.externalApplication);
      } on Exception {
        ok = false;
      }
    }
    if (!ok && mounted) {
      showSnack(context, 'No se pudo abrir el enlace.', error: true);
    }
  }

  /// Abre la app de mapas del dispositivo (o OpenStreetMap en web).
  void _directions(ShopEntry entry) {
    final s = entry.shop;
    final user = _provider.userLocation;
    final web =
        user == null
            ? Uri.parse(
              'https://www.openstreetmap.org/?mlat=${s.lat}&mlon=${s.lng}'
              '#map=17/${s.lat}/${s.lng}',
            )
            : Uri.parse(
              'https://www.openstreetmap.org/directions?route='
              '${user.latitude},${user.longitude};${s.lat},${s.lng}',
            );

    final isAndroid =
        !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
    if (isAndroid) {
      final label = Uri.encodeComponent(s.name);
      _launch(
        Uri.parse('geo:${s.lat},${s.lng}?q=${s.lat},${s.lng}($label)'),
        fallback: web,
      );
    } else {
      _launch(web);
    }
  }

  void _showShop(ShopEntry entry) {
    _focus(entry);
    final s = entry.shop;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        final theme = Theme.of(sheetContext);
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(s.name, style: theme.textTheme.titleLarge),
                const SizedBox(height: 4),
                Text(
                  [
                    formatDistance(entry.distance),
                    if (s.vinyl) 'Vende vinilo',
                  ].join(' · '),
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 8),
                if (s.address != null)
                  _ShopLine(icon: Icons.place_outlined, text: s.address!),
                if (s.openingHours != null)
                  _ShopLine(icon: Icons.schedule, text: s.openingHours!),
                if (s.phone != null)
                  _ShopLine(
                    icon: Icons.phone_outlined,
                    text: s.phone!,
                    onTap:
                        () => _launch(
                          Uri(
                            scheme: 'tel',
                            path: s.phone!.replaceAll(RegExp(r'[^\d+]'), ''),
                          ),
                        ),
                  ),
                if (s.website != null)
                  _ShopLine(
                    icon: Icons.language,
                    text: s.website!,
                    onTap: () {
                      final uri = Uri.tryParse(
                        s.website!.startsWith('http')
                            ? s.website!
                            : 'https://${s.website}',
                      );
                      if (uri != null) _launch(uri);
                    },
                  ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: () {
                    Navigator.of(sheetContext).pop();
                    _directions(entry);
                  },
                  icon: const Icon(Icons.directions),
                  label: const Text('Cómo llegar'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final map = context.watch<MapProvider>();
    final theme = Theme.of(context);
    final dark = switch (map.style) {
      MapStyle.auto => theme.brightness == Brightness.dark,
      MapStyle.light => false,
      MapStyle.dark => true,
    };
    final initialCenter = map.center ?? MapProvider.fallbackCenter;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Tiendas cercanas'),
        actions: [
          IconButton(
            tooltip: 'Actualizar',
            icon: const Icon(Icons.refresh),
            onPressed: map.isBusy ? null : map.refresh,
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (map.locationIssue != LocationIssue.none)
              _LocationBanner(
                issue: map.locationIssue,
                onRetry: map.isBusy ? null : map.locateAndSearch,
              ),
            SizedBox(
              height: MediaQuery.sizeOf(context).height * 0.42,
              child: Stack(
                children: [
                  FlutterMap(
                    mapController: _mapController,
                    options: MapOptions(
                      initialCenter: initialCenter,
                      initialZoom: 13,
                      minZoom: 3,
                      maxZoom: 19,
                      onMapReady: () {
                        _mapReady = true;
                        // La ubicación pudo llegar antes de que el mapa
                        // estuviera listo para moverse.
                        final center = _provider.center;
                        _lastCenter = center;
                        if (center != null) _mapController.move(center, 13);
                      },
                      onPositionChanged: _onPositionChanged,
                    ),
                    children: [
                      TileLayer(
                        urlTemplate:
                            'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                        userAgentPackageName: AppConfig.osmUserAgentPackage,
                        maxNativeZoom: 19,
                        tileBuilder: dark ? darkModeTileBuilder : null,
                      ),
                      MarkerLayer(
                        markers: [
                          if (map.userLocation case final user?)
                            Marker(
                              point: user,
                              width: 22,
                              height: 22,
                              child: const _UserDot(),
                            ),
                          for (final entry in map.shops)
                            Marker(
                              point: entry.position,
                              width: 44,
                              height: 44,
                              alignment: Alignment.topCenter,
                              child: GestureDetector(
                                onTap: () => _showShop(entry),
                                child: Tooltip(
                                  message: entry.shop.name,
                                  child: Icon(
                                    Icons.location_on,
                                    size: entry.shop.id == _selectedId ? 44 : 36,
                                    color:
                                        entry.shop.id == _selectedId
                                            ? theme.colorScheme.error
                                            : theme.colorScheme.primary,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      SimpleAttributionWidget(
                        source: const Text('OpenStreetMap contributors'),
                        backgroundColor: theme.colorScheme.surface.withValues(
                          alpha: 0.8,
                        ),
                        onTap:
                            () => _launch(
                              Uri.parse(
                                'https://www.openstreetmap.org/copyright',
                              ),
                            ),
                      ),
                    ],
                  ),
                  if (map.isBusy)
                    const Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      child: LinearProgressIndicator(),
                    ),
                  if (_moved && !map.isBusy)
                    Positioned(
                      top: 12,
                      left: 0,
                      right: 0,
                      child: Center(
                        child: FilledButton.icon(
                          onPressed: () {
                            final target = _viewCenter;
                            if (target != null) map.searchAt(target);
                          },
                          icon: const Icon(Icons.search, size: 18),
                          label: const Text('Buscar en esta zona'),
                        ),
                      ),
                    ),
                  Positioned(
                    right: 12,
                    bottom: 36,
                    child: FloatingActionButton.small(
                      heroTag: 'my_location',
                      tooltip: 'Mi ubicación',
                      onPressed: map.isBusy ? null : map.locateAndSearch,
                      child: const Icon(Icons.my_location),
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: RefreshIndicator(
                onRefresh: map.refresh,
                child: _ShopList(
                  map: map,
                  selectedId: _selectedId,
                  onTap: _showShop,
                  onDirections: _directions,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Distancia legible: "350 m" o "2,4 km".
String formatDistance(double meters) {
  if (meters < 1000) return '${meters.round()} m';
  final km = meters / 1000;
  final text = km >= 10 ? km.round().toString() : km.toStringAsFixed(1);
  return '${text.replaceAll('.', ',')} km';
}

class _ShopList extends StatelessWidget {
  const _ShopList({
    required this.map,
    required this.selectedId,
    required this.onTap,
    required this.onDirections,
  });

  final MapProvider map;
  final String? selectedId;
  final ValueChanged<ShopEntry> onTap;
  final ValueChanged<ShopEntry> onDirections;

  /// Envuelve un estado vacío para que "deslizar para actualizar" funcione.
  Widget _scrollable(Widget child) => LayoutBuilder(
    builder:
        (context, constraints) => SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: SizedBox(height: constraints.maxHeight, child: child),
        ),
  );

  @override
  Widget build(BuildContext context) {
    if (map.status == MapStatus.idle || map.status == MapStatus.locating) {
      return const Center(child: CircularProgressIndicator());
    }
    if (map.status == MapStatus.error) {
      return _scrollable(
        EmptyState(
          icon: Icons.cloud_off_outlined,
          title: 'No se pudieron cargar las tiendas',
          message: map.errorMessage,
          actionLabel: 'Reintentar',
          onAction: map.refresh,
        ),
      );
    }
    if (map.shops.isEmpty) {
      if (map.status == MapStatus.loading) {
        return const Center(child: CircularProgressIndicator());
      }
      final km = (map.radius / 1000).round();
      return _scrollable(
        EmptyState(
          icon: Icons.storefront_outlined,
          title:
              map.userLocation == null
                  ? 'Mueve el mapa y busca en una zona'
                  : 'Sin tiendas en $km km',
          message:
              map.userLocation == null
                  ? 'Sin tu ubicación no sabemos dónde buscar.'
                  : 'Amplía el radio en Ajustes o busca en otra zona del mapa.',
        ),
      );
    }

    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      itemCount: map.shops.length,
      separatorBuilder: (_, _) => const Divider(height: 0),
      itemBuilder: (context, i) {
        final entry = map.shops[i];
        final shop = entry.shop;
        return ListTile(
          selected: shop.id == selectedId,
          leading: const Icon(Icons.storefront),
          title: Text(shop.name),
          subtitle: Text(
            [
              formatDistance(entry.distance),
              if (shop.address != null) shop.address!,
            ].join(' · '),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: IconButton(
            tooltip: 'Cómo llegar',
            icon: const Icon(Icons.directions),
            onPressed: () => onDirections(entry),
          ),
          onTap: () => onTap(entry),
        );
      },
    );
  }
}

class _LocationBanner extends StatelessWidget {
  const _LocationBanner({required this.issue, required this.onRetry});

  final LocationIssue issue;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = switch (issue) {
      LocationIssue.denied =>
        'Permiso de ubicación denegado. Actívalo en los ajustes del '
            'dispositivo o busca moviendo el mapa.',
      LocationIssue.serviceOff =>
        'La ubicación está desactivada. Actívala o busca moviendo el mapa.',
      _ => 'No se pudo obtener tu ubicación. Puedes buscar moviendo el mapa.',
    };
    return Material(
      color: scheme.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
        child: Row(
          children: [
            Icon(Icons.location_off_outlined, color: scheme.onSecondaryContainer),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                text,
                style: TextStyle(color: scheme.onSecondaryContainer),
              ),
            ),
            TextButton(onPressed: onRetry, child: const Text('Reintentar')),
          ],
        ),
      ),
    );
  }
}

class _ShopLine extends StatelessWidget {
  const _ShopLine({required this.icon, required this.text, this.onTap});

  final IconData icon;
  final String text;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                text,
                style:
                    onTap == null
                        ? null
                        : TextStyle(color: theme.colorScheme.primary),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _UserDot extends StatelessWidget {
  const _UserDot();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Tu ubicación',
      child: Container(
        decoration: BoxDecoration(
          color: Colors.blueAccent,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 3),
          boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 4)],
        ),
      ),
    );
  }
}
