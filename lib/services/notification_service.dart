import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:go_router/go_router.dart';

/// Notificaciones locales (aviso de tiendas cercanas).
///
/// Solo existen en Android e iOS; en el resto de plataformas las llamadas no
/// hacen nada.
class NotificationService {
  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  /// Clave del navegador raíz: permite abrir una pantalla al tocar un aviso.
  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();

  static const _shopChannelId = 'nearby_shop_channel';
  static const _shopNotificationId = 1001;
  static const _shopPayload = 'nearby_shop';

  static bool _ready = false;

  static bool get isSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  static Future<void> init() async {
    if (!isSupported || _ready) return;
    const settings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      // El permiso se pide cuando el usuario activa los avisos, no al arrancar.
      iOS: DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      ),
    );
    try {
      await _plugin.initialize(
        settings: settings,
        onDidReceiveNotificationResponse: _onTap,
      );
      _ready = true;
    } on Exception catch (e) {
      debugPrint('Notificaciones no disponibles: $e');
    }
  }

  /// Pide permiso al sistema (Android 13+ e iOS). Devuelve si está concedido.
  static Future<bool> requestPermission() async {
    if (!isSupported) return false;
    await init();
    if (defaultTargetPlatform == TargetPlatform.android) {
      final android =
          _plugin
              .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin
              >();
      return await android?.requestNotificationsPermission() ?? false;
    }
    final ios =
        _plugin
            .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin
            >();
    return await ios?.requestPermissions(alert: true, badge: true, sound: true) ??
        false;
  }

  /// Un único aviso que resume las tiendas cercanas (sustituye al anterior).
  static Future<void> showNearbyShops(List<String> shopNames) async {
    if (!_ready || shopNames.isEmpty) return;

    final title =
        shopNames.length == 1
            ? 'Tienda de discos cerca'
            : '${shopNames.length} tiendas de discos cerca';
    final body =
        shopNames.length <= 3
            ? shopNames.join(', ')
            : '${shopNames.take(3).join(', ')} y ${shopNames.length - 3} más';

    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        _shopChannelId,
        'Tiendas cercanas',
        channelDescription: 'Aviso cuando hay tiendas de discos cerca de ti',
        importance: Importance.defaultImportance,
        priority: Priority.defaultPriority,
      ),
      iOS: DarwinNotificationDetails(),
    );

    await _plugin.show(
      id: _shopNotificationId,
      title: title,
      body: body,
      notificationDetails: details,
      payload: _shopPayload,
    );
  }

  static void _onTap(NotificationResponse response) {
    if (response.payload != _shopPayload) return;
    final context = navigatorKey.currentContext;
    if (context != null) GoRouter.of(context).go('/home/tiendas');
  }
}
