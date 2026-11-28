import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';
import 'package:location/location.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants.dart';
import '../models/shop.dart';
import '../services/bff_client.dart';
import '../services/notification_service.dart';

enum MapStatus { idle, locating, loading, ready, error }

/// Por qué no se pudo obtener la ubicación del usuario.
enum LocationIssue { none, denied, serviceOff, unavailable }

enum MapStyle {
  auto('Automático'),
  light('Claro'),
  dark('Oscuro');

  const MapStyle(this.label);
  final String label;

  static MapStyle parse(String? name) =>
      values.firstWhere((v) => v.name == name, orElse: () => MapStyle.auto);
}

/// Una tienda junto a su distancia al punto de referencia.
class ShopEntry {
  final Shop shop;

  /// Metros hasta el usuario (o hasta el centro de búsqueda si no hay
  /// ubicación).
  final double distance;

  const ShopEntry(this.shop, this.distance);

  LatLng get position => LatLng(shop.lat, shop.lng);
}

/// Función que obtiene la posición del dispositivo. Se inyecta en los tests.
typedef Locator = Future<LatLng> Function();

class LocationException implements Exception {
  final LocationIssue issue;
  const LocationException(this.issue);
}

/// Estado del mapa de tiendas: ubicación, búsqueda y ajustes.
class MapProvider extends ChangeNotifier {
  MapProvider({BffClient? bff, Locator? locator})
    : _bff = bff ?? BffClient(),
      _locate = locator ?? _deviceLocation {
    _loadSettings();
  }

  /// Centro por defecto cuando no hay ubicación (Madrid, Puerta del Sol).
  static const fallbackCenter = LatLng(40.4168, -3.7038);
  static const _distance = Distance();

  final BffClient _bff;
  final Locator _locate;

  // ───────────────────────────── Ajustes ─────────────────────────────

  int radius = 10000;
  MapStyle style = MapStyle.auto;

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    radius = prefs.getInt(PrefsKeys.mapRadius) ?? radius;
    style = MapStyle.parse(prefs.getString(PrefsKeys.mapStyle));
    notifyListeners();
  }

  /// Cambia el radio y repite la búsqueda en el mismo punto.
  Future<void> setRadius(int meters) async {
    radius = meters;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(PrefsKeys.mapRadius, meters);
    final c = center;
    if (c != null) await _search(c, notify: false);
  }

  Future<void> setStyle(MapStyle value) async {
    style = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(PrefsKeys.mapStyle, value.name);
  }

  // ───────────────────────────── Estado ─────────────────────────────

  MapStatus status = MapStatus.idle;
  LocationIssue locationIssue = LocationIssue.none;
  String? errorMessage;

  /// Posición real del usuario, si se pudo obtener.
  LatLng? userLocation;

  /// Punto alrededor del cual se buscaron las tiendas.
  LatLng? center;
  List<ShopEntry> shops = const [];

  bool get isBusy =>
      status == MapStatus.locating || status == MapStatus.loading;

  /// Primera carga al abrir la pantalla; no repite si ya hay resultados.
  Future<void> init() async {
    if (status != MapStatus.idle) return;
    await locateAndSearch();
  }

  /// Obtiene la ubicación y busca tiendas alrededor.
  Future<void> locateAndSearch() async {
    status = MapStatus.locating;
    locationIssue = LocationIssue.none;
    errorMessage = null;
    notifyListeners();

    try {
      userLocation = await _locate();
    } on LocationException catch (e) {
      userLocation = null;
      locationIssue = e.issue;
    } on Exception catch (e) {
      debugPrint('Ubicación no disponible: $e');
      userLocation = null;
      locationIssue = LocationIssue.unavailable;
    }

    if (userLocation == null) {
      // Sin ubicación se puede seguir usando "Buscar en esta zona".
      center ??= fallbackCenter;
      shops = const [];
      status = MapStatus.ready;
      notifyListeners();
      return;
    }
    await _search(userLocation!, notify: true);
  }

  /// Busca alrededor de un punto elegido moviendo el mapa.
  Future<void> searchAt(LatLng point) => _search(point, notify: false);

  /// Repite la última búsqueda.
  Future<void> refresh() async {
    final c = center;
    if (c == null) return locateAndSearch();
    await _search(c, notify: false);
  }

  Future<void> _search(LatLng point, {required bool notify}) async {
    status = MapStatus.loading;
    errorMessage = null;
    center = point;
    notifyListeners();

    try {
      final found = await _bff.nearbyShops(
        lat: point.latitude,
        lng: point.longitude,
        radius: radius,
      );
      final origin = userLocation ?? point;
      shops = [
          for (final s in found)
            ShopEntry(s, _distance(origin, LatLng(s.lat, s.lng))),
        ]
        ..sort((a, b) => a.distance.compareTo(b.distance));
      status = MapStatus.ready;
      if (notify) await _notifyNearby();
    } on Exception catch (e) {
      debugPrint('Error al buscar tiendas: $e');
      shops = const [];
      errorMessage = describeError(e);
      status = MapStatus.error;
    }
    notifyListeners();
  }

  // ───────────────────────────── Avisos ─────────────────────────────

  /// Avisa una sola vez al día de cada tienda a menos de 1 km.
  Future<void> _notifyNearby() async {
    final prefs = await SharedPreferences.getInstance();
    if (!(prefs.getBool(PrefsKeys.notifyNearbyShops) ?? false)) return;

    final near = [
      for (final e in shops)
        if (e.distance <= Limits.nearbyShopMeters) e.shop,
    ];
    if (near.isEmpty) return;

    final today = DateTime.now().toIso8601String().substring(0, 10);
    final saved = prefs.getStringList(PrefsKeys.notifiedShops) ?? const [];
    final already =
        saved.isNotEmpty && saved.first == today
            ? saved.skip(1).toSet()
            : <String>{};
    final fresh = [for (final s in near) if (!already.contains(s.id)) s];
    if (fresh.isEmpty) return;

    await NotificationService.showNearbyShops([for (final s in fresh) s.name]);
    await prefs.setStringList(PrefsKeys.notifiedShops, [
      today,
      ...already,
      for (final s in fresh) s.id,
    ]);
  }

  // ───────────────────────────── Ubicación ─────────────────────────────

  static Future<LatLng> _deviceLocation() async {
    final location = Location();

    if (!await location.serviceEnabled() && !await location.requestService()) {
      throw const LocationException(LocationIssue.serviceOff);
    }

    var permission = await location.hasPermission();
    if (permission == PermissionStatus.denied) {
      permission = await location.requestPermission();
    }
    if (permission != PermissionStatus.granted &&
        permission != PermissionStatus.grantedLimited) {
      throw const LocationException(LocationIssue.denied);
    }

    final data = await location.getLocation().timeout(
      const Duration(seconds: 20),
    );
    return LatLng(data.latitude, data.longitude);
  }
}
