import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../game/engine.dart';

/// Player colors (index stored in the game state).
const List<Color> playerColors = [
  Color(0xFFE63B5C), // red
  Color(0xFF4A90D9), // blue
  Color(0xFFF2D13D), // yellow
  Color(0xFF58B368), // green
  Color(0xFF9B6BC7), // purple
  Color(0xFFF08A24), // orange
  Color(0xFFB08968), // brown
  Color(0xFFF5F5F0), // white
  Color(0xFFF2A7C3), // pink
  Color(0xFF3EC6C6), // turquoise
];

const List<String> playerColorNamesAr = [
  'أحمر',
  'أزرق',
  'أصفر',
  'أخضر',
  'بنفسجي',
  'برتقالي',
  'بني',
  'أبيض',
  'وردي',
  'فيروزي',
];

const Color kNavy = Color(0xFF0E1B2E);
const Color kNavyLight = Color(0xFF16283F);
const Color kGold = Color(0xFFC9A227);
const Color kSand = Color(0xFFF3E9D2);

ThemeData lordLandTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: kGold,
    brightness: Brightness.dark,
  ).copyWith(surface: kNavyLight, primary: kGold);
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: kNavy,
    appBarTheme: const AppBarTheme(
      backgroundColor: kNavy,
      foregroundColor: kSand,
      centerTitle: true,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: kGold,
        foregroundColor: const Color(0xFF1A1405),
        minimumSize: const Size.fromHeight(52),
        textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: kSand,
        side: const BorderSide(color: kGold),
        minimumSize: const Size.fromHeight(52),
        textStyle: const TextStyle(fontSize: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    cardTheme: CardThemeData(
      color: kNavyLight,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
  );
}

/// Local persistence: saved game, lifetime stats, and settings.
class GameStorage {
  static const _saveKey = 'lord_land_saved_game_v1';
  static const _statsKey = 'lord_land_stats_v1';
  static const _settingsKey = 'lord_land_settings_v1';

  static Future<void> saveGame(
    GameEngine engine, {
    bool statsRecorded = false,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _saveKey,
      jsonEncode({'engine': engine.toJson(), 'statsRecorded': statsRecorded}),
    );
  }

  static Future<({GameEngine engine, bool statsRecorded})?> loadGame() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_saveKey);
    if (raw == null) return null;
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return (
        engine: GameEngine.fromJson(decoded['engine'] as Map<String, dynamic>),
        statsRecorded: decoded['statsRecorded'] as bool? ?? false,
      );
    } catch (_) {
      return null;
    }
  }

  static Future<bool> hasSavedGame() async {
    // Validate the save actually parses, so a corrupt save does not
    // leave an enabled "continue" button that does nothing.
    return await loadGame() != null;
  }

  static Future<void> clearSavedGame() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_saveKey);
  }

  static Future<Map<String, int>> loadStats() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_statsKey);
    if (raw == null) {
      return {'games': 0, 'wins': 0, 'losses': 0, 'captures': 0};
    }
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return {
        for (final key in ['games', 'wins', 'losses', 'captures'])
          key: decoded[key] as int? ?? 0,
      };
    } catch (_) {
      return {'games': 0, 'wins': 0, 'losses': 0, 'captures': 0};
    }
  }

  static Future<void> recordFinishedGame({
    required bool won,
    required int captures,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final stats = await loadStats();
    stats['games'] = stats['games']! + 1;
    stats[won ? 'wins' : 'losses'] = stats[won ? 'wins' : 'losses']! + 1;
    stats['captures'] = stats['captures']! + captures;
    await prefs.setString(_statsKey, jsonEncode(stats));
  }

  static Future<void> resetStats() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_statsKey);
  }

  /// aiSpeed: 0 slow, 1 normal, 2 fast.
  static Future<({bool vibration, int aiSpeed})> loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_settingsKey);
    if (raw == null) return (vibration: true, aiSpeed: 1);
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return (
        vibration: decoded['vibration'] as bool? ?? true,
        aiSpeed: decoded['aiSpeed'] as int? ?? 1,
      );
    } catch (_) {
      return (vibration: true, aiSpeed: 1);
    }
  }

  static Future<void> saveSettings({
    required bool vibration,
    required int aiSpeed,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _settingsKey,
      jsonEncode({'vibration': vibration, 'aiSpeed': aiSpeed}),
    );
  }
}
