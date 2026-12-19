import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../network/api_backend.dart';

/// Thin JSON wrapper around SharedPreferences; keys mirror the Vue3 localStorage keys.
class AppStorage {
  AppStorage(this._prefs);

  final SharedPreferences _prefs;

  static const String globalKey = 'app-global';
  static const String accountsKey = 'app-accounts';
  static const String settingsKey = 'app-settings';
  static const String updateSettingsKey = 'app-update-settings';
  static const String selectedSchoolKey = 'app-selected-school';
  static const String themeKey = 'gqek:theme-preference';

  /// The whole appearance record (mode, seed, glass, text size).
  static const String appearanceKey = 'gqek:appearance';

  /// Whether the user accepted the disclaimer on first launch.
  static const String disclaimerAcceptedKey = 'gqek:disclaimer-accepted';

  /// Prefix of account-scoped page caches.
  static const String cachePrefix = 'app-cache';

  /// Persistent OSS file id -> public URL map, shared by avatars and covers.
  static const String ossUrlCacheKey = 'app-oss-urls';

  /// Persistent public URL -> OSS file id map, used to reuse uploaded logos.
  static const String ossIdCacheKey = 'app-oss-ids';

  /// Cache namespace for one account; admin accounts use a separate scope.
  static String cacheScope(ApiBackend backend, String userId) =>
      backend == ApiBackend.admin ? '${backend.id}:$userId' : userId;

  String _cacheKey(String userId, String feature) =>
      '$cachePrefix:$userId:$feature';

  /// Reads a page cache for one account; null when nothing was cached.
  Map<String, dynamic>? readCache(String userId, String feature) {
    if (userId.isEmpty) return null;
    return readJson(_cacheKey(userId, feature));
  }

  Future<void> writeCache(String userId, String feature, Object? value) {
    if (userId.isEmpty) return Future<void>.value();
    return writeJson(_cacheKey(userId, feature), value);
  }

  /// Drops every cached page of one account; called when the account is
  /// signed out or removed so a stale list never leaks to another user.
  Future<void> clearCache(String userId) async {
    if (userId.isEmpty) return;
    final String prefix = '$cachePrefix:$userId:';
    final List<String> keys = _prefs
        .getKeys()
        .where((String key) => key.startsWith(prefix))
        .toList(growable: false);
    for (final String key in keys) {
      await _prefs.remove(key);
    }
  }

  /// Total persisted page cache size across all accounts, in bytes.
  int cacheSize() {
    int total = 0;
    for (final String key in _prefs.getKeys()) {
      if (!key.startsWith('$cachePrefix:')) continue;
      final String? raw = _prefs.getString(key);
      if (raw != null) total += utf8.encode(raw).length;
    }
    return total;
  }

  /// Drops every cached page of every account when the user clears app cache.
  Future<void> clearAllCaches() async {
    final List<String> keys = _prefs
        .getKeys()
        .where((String key) => key.startsWith('$cachePrefix:'))
        .toList(growable: false);
    for (final String key in keys) {
      await _prefs.remove(key);
    }
  }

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
