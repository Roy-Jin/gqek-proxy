import 'dart:async' show unawaited;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers/app_providers.dart';
import '../network/api_client.dart';
import '../network/api_result.dart';
import '../storage/app_storage.dart';
import '../utils/json_read.dart';

/// Resolves OSS file ids to their public URLs.
///
/// Results are persisted, so avatars and covers keep rendering after a restart
/// and while the reader is signed out (for example on the add-account page).
class OssService {
  OssService(this._client, this._storage);

  final ApiClient _client;
  final AppStorage _storage;

  /// Keeps the file store from growing without bound over time.
  static const int _maxEntries = 500;

  Map<String, String>? _urls;
  Map<String, String>? _ids;

  Map<String, String> get _cache {
    final Map<String, String>? loaded = _urls;
    if (loaded != null) return loaded;
    final Map<String, String> urls = <String, String>{};
    final Map<String, dynamic>? json = _storage.readJson(
      AppStorage.ossUrlCacheKey,
    );
    json?.forEach((String id, dynamic value) {
      final String url = jsonText(value);
      if (id.isNotEmpty && url.isNotEmpty) urls[id] = url;
    });
    return _urls = urls;
  }

  Map<String, String> get _idCache {
    final Map<String, String>? loaded = _ids;
    if (loaded != null) return loaded;
    final Map<String, String> ids = <String, String>{};
    final Map<String, dynamic>? json = _storage.readJson(
      AppStorage.ossIdCacheKey,
    );
    json?.forEach((String url, dynamic value) {
      final String id = jsonText(value);
      if (url.isNotEmpty && id.isNotEmpty) ids[url] = id;
    });
    return _ids = ids;
  }

  /// Reuses the id of a file previously uploaded from [url], if any.
  String cachedId(String url) {
    if (url.isEmpty) return '';
    return _idCache[url] ?? '';
  }

  /// Remembers a logo that was uploaded from [url] so it is only uploaded once.
  void rememberId(String url, String ossId) {
    if (url.isEmpty || ossId.isEmpty) return;
    _idCache[url] = ossId;
    _cache[ossId] = url;
    _trim(_idCache);
    _trim(_cache);
    unawaited(_storage.writeJson(AppStorage.ossIdCacheKey, _idCache));
    unawaited(_storage.writeJson(AppStorage.ossUrlCacheKey, _cache));
  }

  /// Synchronous cache hit, for painting the first frame without a request.
  String cachedUrl(String ossId) {
    if (ossId.isEmpty) return '';
    return _cache[ossId] ?? '';
  }

  /// Synchronous batch cache hits; misses are simply omitted.
  Map<String, String> cachedUrls(Iterable<String> ossIds) {
    final Map<String, String> urls = <String, String>{};
    for (final String id in ossIds) {
      final String url = _cache[id] ?? '';
      if (id.isNotEmpty && url.isNotEmpty) urls[id] = url;
    }
    return urls;
  }

  /// Cached single lookup; falls back to the API on a miss.
  Future<String> resolveUrl(String ossId, {String? baseUrl}) async {
    if (ossId.isEmpty) return '';
    final String cached = _cache[ossId] ?? '';
    if (cached.isNotEmpty) return cached;
    final Map<String, String> urls = await resolveUrls(
      <String>[ossId],
      baseUrl: baseUrl,
    );
    return urls[ossId] ?? '';
  }

  /// Batch lookup; cached ids are skipped and missing ones are persisted.
  ///
  /// [token] authenticates the lookup for a saved account whose session is not
  /// active, so its avatar still renders on the add-account page.
  Future<Map<String, String>> resolveUrls(
    List<String> ossIds, {
    String? token,
    String? baseUrl,
  }) async {
    final List<String> ids = ossIds
        .where((String id) => id.isNotEmpty)
        .toSet()
        .toList(growable: false);
    if (ids.isEmpty) return const <String, String>{};

    final Map<String, String> result = <String, String>{};
    final List<String> missing = <String>[];
    for (final String id in ids) {
      final String cached = _cache[id] ?? '';
      if (cached.isNotEmpty) {
        result[id] = cached;
      } else {
        missing.add(id);
      }
    }
    if (missing.isEmpty) return result;

    final ApiResult response = await _client.get(
      '/system/oss/listByIds/${missing.join(',')}',
      token: token,
      baseUrl: baseUrl,
    );
    response.ensureSuccess();

    final Map<String, String> fetched = <String, String>{};
    final Object? payload = response.payload;
    if (payload is List) {
      for (final Object? item in payload) {
        if (item is! Map) continue;
        final String ossId = jsonText(item['ossId']);
        final String url = jsonText(item['url']);
        if (ossId.isNotEmpty && url.isNotEmpty) fetched[ossId] = url;
      }
    }
    if (fetched.isNotEmpty) {
      _cache.addAll(fetched);
      _trim(_cache);
      unawaited(_storage.writeJson(AppStorage.ossUrlCacheKey, _cache));
    }
    result.addAll(fetched);
    return result;
  }

  void _trim(Map<String, String> cache) {
    if (cache.length <= _maxEntries) return;
    final List<String> stale = cache.keys
        .take(cache.length - _maxEntries)
        .toList(growable: false);
    for (final String key in stale) {
      cache.remove(key);
    }
  }
}

final Provider<OssService> ossServiceProvider = Provider<OssService>(
  (Ref ref) =>
      OssService(ref.watch(apiClientProvider), ref.watch(appStorageProvider)),
);
