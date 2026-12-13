import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../screens/home_screen.dart';

class ImageToExcelApp extends StatefulWidget {
  const ImageToExcelApp({super.key});

  @override
  State<ImageToExcelApp> createState() => _ImageToExcelAppState();
}

class _ImageToExcelAppState extends State<ImageToExcelApp> {
  static const Color brandGreen = Color(0xFF16834A);
  static const String _themePreferenceKey = 'image_to_excel_theme_mode';
  ThemeMode _themeMode = ThemeMode.system;

  @override
  void initState() {
    super.initState();
    _loadThemeMode();
  }

  Future<void> _loadThemeMode() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      final saved = preferences.getString(_themePreferenceKey);
      ThemeMode? mode;
      for (final candidate in ThemeMode.values) {
        if (candidate.name == saved) {
          mode = candidate;
          break;
        }
      }
      if (mounted && mode != null) setState(() => _themeMode = mode!);
    } catch (_) {
      // Keep the system theme if local preferences are unavailable.
    }
  }

  Future<void> _setThemeMode(ThemeMode mode) async {
    setState(() => _themeMode = mode);
    try {
      final preferences = await SharedPreferences.getInstance();
      await preferences.setString(_themePreferenceKey, mode.name);
    } catch (_) {
      // The current selection remains active for this app session.
    }
  }

  ThemeData _buildTheme(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final scheme = ColorScheme.fromSeed(
      seedColor: brandGreen,
      brightness: brightness,
      surface: isDark ? const Color(0xFF151A17) : const Color(0xFFFFFFFF),
    );
    final background = isDark ? const Color(0xFF101411) : const Color(0xFFF6F8F6);
    final border = isDark ? const Color(0xFF354139) : const Color(0xFFE5ECE7);

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      appBarTheme: AppBarTheme(
        backgroundColor: background,
        foregroundColor: isDark ? const Color(0xFFE7F0E9) : const Color(0xFF173B29),
        centerTitle: false,
        elevation: 0,
      ),
      cardTheme: CardThemeData(
        color: isDark ? const Color(0xFF1B231E) : Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: border),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark ? const Color(0xFF202923) : Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: border),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Image to Excel',
      debugShowCheckedModeBanner: false,
      theme: _buildTheme(Brightness.light),
      darkTheme: _buildTheme(Brightness.dark),
      themeMode: _themeMode,
      home: HomeScreen(
        themeMode: _themeMode,
        onThemeModeChanged: _setThemeMode,
      ),
    );
  }
}
