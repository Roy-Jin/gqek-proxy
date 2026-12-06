import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Thin JSON wrapper around SharedPreferences; keys mirror the Vue3 localStorage keys.
class AppStorage {
  AppStorage(this._prefs);

  final SharedPreferences _prefs;

  static const String globalKey = 'app-global';
  static const String accountsKey = 'app-accounts';
  static const String settingsKey = 'app-settings';
  static const String updateSettingsKey = 'app-update-settings';
  static const String themeKey = 'gqek:theme-preference';

  /// The whole appearance record (mode, seed, glass, text size).
  static const String appearanceKey = 'gqek:appearance';

  /// Whether the user accepted the disclaimer on first launch.
  static const String disclaimerAcceptedKey = 'gqek:disclaimer-accepted';

  Map<String, dynamic>? readJson(String key) {
    final Object? value = _read(key);
    return value is Map ? value.cast<String, dynamic>() : null;
  }

  List<dynamic>? readJsonList(String key) {
    final Object? value = _read(key);
    return value is List ? value : null;
  }

  String? readString(String key) => _prefs.getString(key);

  Future<void> writeJson(String key, Object? value) =>
      _prefs.setString(key, jsonEncode(value));

  Future<void> writeString(String key, String value) =>
      _prefs.setString(key, value);

  Future<void> remove(String key) => _prefs.remove(key);

  Object? _read(String key) {
    final String? raw = _prefs.getString(key);
    if (raw == null || raw.isEmpty) return null;
    try {
      return jsonDecode(raw);
    } catch (_) {
      return null;
    }
  }
}
