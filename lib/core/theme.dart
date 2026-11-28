import 'package:flutter/material.dart';

const _turquoise = Color(0xFF00BCD4);
const _darkBackground = Color(0xFF0D0D0D);
const _darkSurface = Color(0xFF1E1E1E);

final lightTheme = _buildTheme(Brightness.light);
final darkTheme = _buildTheme(Brightness.dark);

/// Tema de la app. Claro y oscuro salen de la misma función para que no
/// puedan desincronizarse.
ThemeData _buildTheme(Brightness brightness) {
  final isDark = brightness == Brightness.dark;
  final surface = isDark ? _darkSurface : Colors.white;
  final background = isDark ? _darkBackground : Colors.white;
  final onSurface = isDark ? Colors.white : Colors.black87;
  final muted = isDark ? Colors.white70 : Colors.black54;
  final outline = isDark ? Colors.white30 : Colors.black26;

  final scheme = ColorScheme.fromSeed(
    seedColor: _turquoise,
    brightness: brightness,
    surface: surface,
  );
  final rounded12 = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(12),
  );

  return ThemeData(
    useMaterial3: true,
    fontFamily: 'Poppins',
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: background,
    appBarTheme: AppBarTheme(
      backgroundColor: surface,
      foregroundColor: onSurface,
      surfaceTintColor: Colors.transparent,
      elevation: 1,
    ),
    cardTheme: CardThemeData(
      color: surface,
      surfaceTintColor: Colors.transparent,
      elevation: 2,
      margin: const EdgeInsets.all(8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    listTileTheme: ListTileThemeData(iconColor: muted, textColor: onSurface),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: _turquoise,
        foregroundColor: isDark ? Colors.black : Colors.white,
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 20),
        shape: rounded12,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: _turquoise,
        foregroundColor: isDark ? Colors.black : Colors.white,
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 20),
        shape: rounded12,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: _turquoise,
        side: const BorderSide(color: _turquoise),
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 20),
        shape: rounded12,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: _turquoise),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: _turquoise,
      foregroundColor: isDark ? Colors.black : Colors.white,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: isDark ? _darkSurface : Colors.grey.shade100,
      hintStyle: TextStyle(color: isDark ? Colors.white54 : Colors.black45),
      labelStyle: TextStyle(color: muted),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: outline),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: outline),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: _turquoise, width: 2),
      ),
    ),
    textTheme: TextTheme(
      titleLarge: TextStyle(
        fontSize: 24,
        fontWeight: FontWeight.bold,
        color: onSurface,
      ),
      bodyLarge: TextStyle(color: isDark ? Colors.white70 : Colors.black87),
      bodyMedium: TextStyle(color: isDark ? Colors.white70 : Colors.black87),
    ),
  );
}
