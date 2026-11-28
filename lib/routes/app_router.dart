import 'package:go_router/go_router.dart';

import '/models/vinyl_record.dart';
import '/providers/auth_provider.dart';
import '/screens/app/collection_screen.dart';
import '/screens/app/home_screen.dart';
import '/screens/app/login_screen.dart';
import '/screens/app/map_screen.dart';
import '/screens/app/not_found_screen.dart';
import '/screens/app/register_screen.dart';
import '/screens/app/settings_menu_screen.dart';
import '/screens/app/verify_email_screen.dart';
import '/screens/app/welcome_screen.dart';
import '/screens/disco/detalle_disco_screen.dart';
import '/screens/disco/record_form_screen.dart';
import '/screens/listas/lists_screen.dart';
import '/screens/settings/about_screen.dart';
import '/screens/settings/appearance_settings_screen.dart';
import '/screens/settings/faq_screen.dart';
import '/screens/settings/information_account_screen.dart';
import '/screens/settings/informe_uso_screen.dart';
import '/screens/settings/map_settings_screen.dart';
import '/screens/settings/notifications_settings_screen.dart';
import '/services/notification_service.dart';

/// Rutas de la app.
///
/// Todo lo que requiere sesión cuelga de `/home`, de modo que abrir un enlace
/// directo (o recargar en web) reconstruye la pila y el botón "atrás" siempre
/// tiene adónde volver. Los discos se identifican por su id en la URL.
class AppRouter {
  static const _publicPaths = {'/', '/login', '/register'};
  static const _verifyPath = '/verificar';

  static GoRouter router(AuthProvider auth) {
    return GoRouter(
      navigatorKey: NotificationService.navigatorKey,
      initialLocation: '/',
      refreshListenable: auth,
      redirect: (context, state) => _redirect(auth.status, state),
      errorBuilder: (context, state) => const NotFoundScreen(),
      routes: [
        GoRoute(
          path: '/',
          name: 'welcome',
          builder: (context, state) => const WelcomeScreen(),
        ),
        GoRoute(
          path: '/login',
          name: 'login',
          builder: (context, state) => const LoginScreen(),
        ),
        GoRoute(
          path: '/register',
          name: 'register',
          builder: (context, state) => const RegisterScreen(),
        ),
        GoRoute(
          path: _verifyPath,
          name: 'verificar',
          builder: (context, state) => const VerifyEmailScreen(),
        ),
        GoRoute(
          path: '/home',
          name: 'home',
          builder: (context, state) => const HomeScreen(),
          routes: [
            GoRoute(
              path: 'nuevo',
              name: 'nuevo_disco',
              builder:
                  (context, state) => RecordFormScreen(
                    status: RecordStatus.parse(
                      state.uri.queryParameters['estado'],
                    ),
                  ),
            ),
            GoRoute(
              path: 'coleccion',
              name: 'coleccion',
              builder: (context, state) => const CollectionScreen(),
              routes: [
                GoRoute(
                  path: ':id',
                  name: 'detalle_disco',
                  builder:
                      (context, state) => DetalleDiscoScreen(
                        recordId: state.pathParameters['id']!,
                      ),
                  routes: [
                    GoRoute(
                      path: 'editar',
                      name: 'editar_disco',
                      builder:
                          (context, state) => RecordFormScreen(
                            recordId: state.pathParameters['id'],
                          ),
                    ),
                  ],
                ),
              ],
            ),
            GoRoute(
              path: 'listas',
              name: 'listas',
              builder: (context, state) => const ListsScreen(),
            ),
            GoRoute(
              path: 'tiendas',
              name: 'mapa_tiendas',
              builder: (context, state) => const MapScreen(),
            ),
            GoRoute(
              path: 'ajustes',
              name: 'ajustes',
              builder: (context, state) => const SettingsMenuScreen(),
              routes: [
                GoRoute(
                  path: 'cuenta',
                  name: 'cuenta',
                  builder:
                      (context, state) => const InformationAccountScreen(),
                ),
                GoRoute(
                  path: 'apariencia',
                  name: 'apariencia',
                  builder:
                      (context, state) => const AppearanceSettingsScreen(),
                ),
                GoRoute(
                  path: 'mapa',
                  name: 'mapSettings',
                  builder: (context, state) => const MapSettingsScreen(),
                ),
                GoRoute(
                  path: 'notificaciones',
                  name: 'notificaciones',
                  builder:
                      (context, state) => const NotificationsSettingsScreen(),
                ),
                GoRoute(
                  path: 'informe',
                  name: 'informe_uso',
                  builder: (context, state) => const InformeUsoScreen(),
                ),
                GoRoute(
                  path: 'faq',
                  name: 'faq',
                  builder: (context, state) => const FaqScreen(),
                ),
                GoRoute(
                  path: 'acerca',
                  name: 'acerca',
                  builder: (context, state) => const AboutScreen(),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }

  /// Decide adónde debe ir el usuario según el estado de su sesión.
  static String? _redirect(AuthStatus status, GoRouterState state) {
    final path = state.matchedLocation;
    final isPublic = _publicPaths.contains(path);

    switch (status) {
      case AuthStatus.unknown:
        // Mientras Firebase restaura la sesión se muestra la bienvenida,
        // recordando el destino para volver a él. Las pantallas públicas
        // (acceso y registro) se pueden pintar ya.
        if (isPublic) return null;
        return Uri(path: '/', queryParameters: {'from': '${state.uri}'})
            .toString();
      case AuthStatus.signedOut:
        return isPublic ? null : '/login';
      case AuthStatus.unverified:
        return path == _verifyPath ? null : _verifyPath;
      case AuthStatus.signedIn:
        if (!isPublic && path != _verifyPath) return null;
        final from = state.uri.queryParameters['from'];
        return (from != null && from.startsWith('/home')) ? from : '/home';
    }
  }
}
