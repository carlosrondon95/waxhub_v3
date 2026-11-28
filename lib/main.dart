import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' hide AuthProvider;
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:responsive_framework/responsive_framework.dart';

import 'core/app_scroll_behavior.dart';
import 'core/config.dart';
import 'core/theme.dart';
import 'firebase_options.dart';
import 'providers/auth_provider.dart';
import 'providers/collection_provider.dart';
import 'providers/lists_provider.dart';
import 'providers/map_provider.dart';
import 'providers/notifications_provider.dart';
import 'routes/app_router.dart';
import 'services/bff_client.dart';
import 'services/notification_service.dart';
import 'services/theme_service.dart';
import 'services/user_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // La interfaz de móvil está pensada en vertical.
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);

  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  // Caché local: la colección sigue disponible sin conexión, también en web.
  FirebaseFirestore.instance.settings = const Settings(
    persistenceEnabled: true,
    webPersistentTabManager: WebPersistentMultipleTabManager(),
  );

  if (AppConfig.useEmulators) {
    await FirebaseAuth.instance.useAuthEmulator(AppConfig.localHost, 9099);
    FirebaseFirestore.instance.useFirestoreEmulator(AppConfig.localHost, 8080);
    debugPrint('Usando emuladores de Firebase en ${AppConfig.localHost}');
  }

  await NotificationService.init();

  runApp(const Bootstrap());
}

/// Crea los servicios y providers compartidos por toda la app.
class Bootstrap extends StatelessWidget {
  const Bootstrap({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider<BffClient>(create: (_) => BffClient()),
        Provider<UserService>(
          create: (ctx) => UserService(bff: ctx.read<BffClient>()),
        ),
        ChangeNotifierProvider(
          create: (ctx) => AuthProvider(users: ctx.read<UserService>()),
        ),
        ChangeNotifierProvider(
          create: (ctx) => CollectionProvider(bff: ctx.read<BffClient>()),
        ),
        ChangeNotifierProvider(create: (_) => ListsProvider()),
        ChangeNotifierProvider(create: (_) => ThemeService()),
        ChangeNotifierProvider(
          create: (ctx) => MapProvider(bff: ctx.read<BffClient>()),
        ),
        ChangeNotifierProvider(create: (_) => NotificationsProvider()),
      ],
      child: const WaxHubApp(),
    );
  }
}

class WaxHubApp extends StatefulWidget {
  const WaxHubApp({super.key});

  @override
  State<WaxHubApp> createState() => _WaxHubAppState();
}

class _WaxHubAppState extends State<WaxHubApp> {
  late final GoRouter _router = AppRouter.router(context.read<AuthProvider>());

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final themeService = context.watch<ThemeService>();

    return MaterialApp.router(
      debugShowCheckedModeBanner: false,
      title: 'WaxHub',
      theme: lightTheme,
      darkTheme: darkTheme,
      themeMode: themeService.mode,
      routerConfig: _router,
      scrollBehavior: AppScrollBehavior(),
      builder:
          (context, child) => ResponsiveBreakpoints.builder(
            breakpoints: const [
              Breakpoint(start: 0, end: 450, name: MOBILE),
              Breakpoint(start: 451, end: 800, name: TABLET),
              Breakpoint(start: 801, end: 1200, name: DESKTOP),
              Breakpoint(start: 1201, end: double.infinity, name: '4K'),
            ],
            child: child!,
          ),
    );
  }
}
