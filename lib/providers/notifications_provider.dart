import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants.dart';
import '../services/notification_service.dart';

/// Preferencias de notificaciones. El aviso de tiendas cercanas es opcional
/// y está desactivado hasta que el usuario lo enciende y concede el permiso.
class NotificationsProvider extends ChangeNotifier {
  NotificationsProvider() {
    _load();
  }

  bool _notifyNearbyShops = false;

  bool get notifyNearbyShops => _notifyNearbyShops;

  /// En web y escritorio no hay notificaciones locales.
  bool get isSupported => NotificationService.isSupported;

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    _notifyNearbyShops =
        isSupported && (prefs.getBool(PrefsKeys.notifyNearbyShops) ?? false);
    notifyListeners();
  }

  /// Devuelve `false` si se intentó activar y el sistema denegó el permiso.
  Future<bool> setNotifyNearbyShops(bool value) async {
    var enabled = value;
    if (value) enabled = await NotificationService.requestPermission();

    _notifyNearbyShops = enabled;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(PrefsKeys.notifyNearbyShops, enabled);
    return enabled == value;
  }
}
