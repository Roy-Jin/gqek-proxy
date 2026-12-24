import 'dart:convert';
import 'dart:io' as io;

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/app_config.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/utils/network_status.dart';
import '../domain/update_models.dart';

/// Release lookup over a plain Dio client; the app ApiClient adds signing and
/// encryption that the GitHub/Gitee APIs must not receive.
class UpdateApi {
  UpdateApi({Dio? dio})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 20),
              sendTimeout: const Duration(seconds: 20),
              receiveTimeout: const Duration(seconds: 20),
              responseType: ResponseType.json,
              validateStatus: (int? _) => true,
            ),
          );

  final Dio _dio;

  static const String _apiVersion = '2022-11-28';

  /// Public repository, so no credentials are sent with release lookups.
  static const Map<String, String> _githubHeaders = <String, String>{
    'Accept': 'application/vnd.github+json',
    'X-GitHub-Api-Version': _apiVersion,
  };

  /// Newest release honoring the user's prerelease preference, preferring
  /// GitHub and falling back to the Gitee mirror. The Gitee lookup reads the
  /// full releases list (so prerelease tags work too) and only accepts
  /// releases that include a package for the running platform (APK on
  /// Android, setup exe on Windows).
  ///
  /// Without prereleases the GitHub lookup reads `/releases/latest`, which
  /// never returns one. With prereleases enabled it lists all releases (the
  /// same for automatic and manual checks) and keeps the highest version.
  Future<ReleaseInfo> fetchLatest({bool includePrerelease = false}) async {
    try {
      return await _fetchLatestFromGithub(
        includePrerelease: includePrerelease,
      );
    } catch (githubError) {
      try {
        return await _fetchLatestFromGitee(
          includePrerelease: includePrerelease,
        );
      } catch (giteeError) {
        throw _bothFailed(githubError, giteeError);
      }
    }
  }

  /// Every published release for the in-app changelog, newest first.
  Future<List<ReleaseInfo>> fetchReleases() async {
    try {
      return await _fetchReleasesFromGithub();
    } catch (githubError) {
      try {
        return await _fetchReleasesFromGitee();
      } catch (giteeError) {
        throw _bothFailed(githubError, giteeError);
      }
    }
  }

  /// Asset named [name] from the Gitee release tagged [tag].
  Future<ReleaseAsset?> fetchGiteeAsset({
    required String tag,
    required String name,
  }) async {
    final Object? body = await _getGitee(AppConfig.giteeReleaseTagApiUrl(tag));
    final ReleaseInfo release = ReleaseInfo.fromGiteeJson(_asMap(body));
    for (final ReleaseAsset asset in release.assets) {
      if (asset.name == name && asset.url.isNotEmpty) return asset;
    }
    return null;
  }

  /// Public GitHub profile for [login].
  Future<GitHubProfile> fetchUserProfile(String login) async {
    final Object? body = await _getGithub(AppConfig.userProfileApiUrl(login));
    if (body is! Map) throw ApiException('用户信息返回数据格式异常');
    return GitHubProfile.fromJson(body.cast<String, dynamic>());
  }

  Future<ReleaseInfo> _fetchLatestFromGithub({
    required bool includePrerelease,
  }) async {
    if (!includePrerelease) {
      final Object? body = await _getGithub(AppConfig.latestReleaseApiUrl);
      return _parseRelease(_asMap(body));
    }

    final Object? body = await _getGithub(
      AppConfig.releasesApiUrl,
      query: const <String, dynamic>{'per_page': 30},
    );
    if (body is! List) throw ApiException('版本检查返回数据格式异常');
    return _pickBest(body, ReleaseInfo.fromJson, excludePrerelease: false);
  }

  Future<ReleaseInfo> _fetchLatestFromGitee({
    required bool includePrerelease,
  }) async {
    final Object? body = await _getGitee(
      AppConfig.giteeReleasesApiUrl,
      query: const <String, dynamic>{'per_page': 30},
    );
    if (body is! List) throw ApiException('版本检查返回数据格式异常');
    final ReleaseInfo best = _pickBest(
      body,
      ReleaseInfo.fromGiteeJson,
      excludePrerelease: !includePrerelease,
      requirePackage: true,
    );
    if (best.assets.isEmpty) throw ApiException('Release 中未找到安装包');
    return best;
  }

  Future<List<ReleaseInfo>> _fetchReleasesFromGithub() async {
    const int perPage = 100;
    final List<ReleaseInfo> releases = <ReleaseInfo>[];
    for (int page = 1; ; page++) {
      final Object? body = await _getGithub(
        AppConfig.releasesApiUrl,
        query: <String, dynamic>{'per_page': perPage, 'page': page},
      );
      if (body is! List) throw ApiException('更新日志返回数据格式异常');

      releases.addAll(<ReleaseInfo>[
        for (final Object? item in body)
          if (item is Map && item['draft'] != true)
            ReleaseInfo.fromJson(item.cast<String, dynamic>()),
      ]);
      if (body.length < perPage) break;
    }
    return _sortedReleases(releases);
  }

  Future<List<ReleaseInfo>> _fetchReleasesFromGitee() async {
    const int perPage = 100;
    final List<ReleaseInfo> releases = <ReleaseInfo>[];
    for (int page = 1; ; page++) {
      final Object? body = await _getGitee(
        AppConfig.giteeReleasesApiUrl,
        query: <String, dynamic>{'per_page': perPage, 'page': page},
      );
      if (body is! List) throw ApiException('更新日志返回数据格式异常');

      releases.addAll(<ReleaseInfo>[
        for (final Object? item in body)
          if (item is Map)
            ReleaseInfo.fromGiteeJson(item.cast<String, dynamic>()),
      ]);
      if (body.length < perPage) break;
    }
    return _sortedReleases(releases);
  }

  List<ReleaseInfo> _sortedReleases(List<ReleaseInfo> releases) {
    releases.removeWhere((ReleaseInfo release) => release.version.isEmpty);
    releases.sort(
      (ReleaseInfo a, ReleaseInfo b) =>
          compareVersions(b.version, a.version),
    );
    return releases;
  }

  ReleaseInfo _pickBest(
    List<dynamic> body,
    ReleaseInfo Function(Map<String, dynamic>) parse, {
    required bool excludePrerelease,
    bool requirePackage = false,
  }) {
    ReleaseInfo? best;
    for (final Object? item in body) {
      if (item is! Map) continue;
      final Map<String, dynamic> json = item.cast<String, dynamic>();
      if (json['draft'] == true) continue;
      final ReleaseInfo release = parse(json);
      if (release.version.isEmpty) continue;
      if (excludePrerelease && release.prerelease) continue;
      if (requirePackage &&
          !release.assets.any(
            (ReleaseAsset asset) => _isPlatformPackage(asset.name),
          )) {
        continue;
      }
      if (best == null ||
          compareVersions(release.version, best.version) > 0) {
        best = release;
      }
    }
    if (best == null) throw ApiException('未找到可用的发布版本');
    return best;
  }

  Future<Object?> _getGithub(
    String url, {
    Map<String, dynamic>? query,
  }) {
    return _get(
      url,
      query: query,
      headers: _githubHeaders,
      source: ReleaseSource.github,
    );
  }

  Future<Object?> _getGitee(
    String url, {
    Map<String, dynamic>? query,
  }) {
    return _get(
      url,
      query: query,
      headers: const <String, String>{},
      source: ReleaseSource.gitee,
    );
  }

  Future<Object?> _get(
    String url, {
    Map<String, dynamic>? query,
    required Map<String, String> headers,
    required ReleaseSource source,
  }) async {
    final Response<dynamic> response;
    try {
      response = await _dio.get<dynamic>(
        url,
        queryParameters: query,
        options: Options(headers: headers),
      );
    } on DioException catch (error) {
      final bool offline = await NetworkStatus.isOffline();
      throw ApiException.fromDio(error, offline: offline);
    }

    final int status = response.statusCode ?? 0;
    if (status < 200 || status >= 300) {
      throw ApiException(_errorText(response, source));
    }

    final Object? raw = response.data;
    if (raw is String) {
      try {
        return jsonDecode(raw);
      } catch (_) {
        throw ApiException('版本检查返回数据格式异常');
      }
    }
    return raw;
  }

  ReleaseInfo _parseRelease(Map<String, dynamic> json) {
    final ReleaseInfo release = ReleaseInfo.fromJson(json);
    if (release.version.isEmpty) throw ApiException('Release 中未找到版本号');
    if (release.assets.isEmpty) throw ApiException('Release 中未找到安装包');
    return release;
  }

  Map<String, dynamic> _asMap(Object? body) {
    if (body is! Map) throw ApiException('版本检查返回数据格式异常');
    return body.cast<String, dynamic>();
  }

  ApiException _bothFailed(Object githubError, Object giteeError) {
    String message(Object error) =>
        error is ApiException ? error.message : error.toString();
    final String githubMessage = message(githubError);
    final String giteeMessage = message(giteeError);
    if (githubMessage == giteeMessage) return ApiException(githubMessage);
    return ApiException('GitHub：$githubMessage；Gitee：$giteeMessage');
  }

  /// Human-readable failure text built from status/headers only.
  String _errorText(Response<dynamic> response, ReleaseSource source) {
    final String label = source == ReleaseSource.gitee ? 'Gitee' : 'GitHub';
    final int status = response.statusCode ?? 0;
    if (status == 401) {
      return '$label 拒绝访问（HTTP 401），请确认仓库已公开';
    }
    if (status == 404) {
      return '未找到发布信息（仓库或 Release 不存在，或仓库未公开）';
    }
    if (status == 403 || status == 429) {
      final String remaining =
          response.headers.value('x-ratelimit-remaining') ?? '';
      if (status == 429 || remaining == '0') {
        final int resetSeconds =
            int.tryParse(response.headers.value('x-ratelimit-reset') ?? '') ??
            0;
        String resetAt = '';
        if (resetSeconds > 0) {
          final DateTime time = DateTime.fromMillisecondsSinceEpoch(
            resetSeconds * 1000,
          );
          String two(int value) => value.toString().padLeft(2, '0');
          resetAt = '${two(time.hour)}:${two(time.minute)}';
        }
        return '$label API 请求已达限额${resetAt.isEmpty ? '' : '（预计 $resetAt 恢复）'}，请稍后重试';
      }
      return '$label 拒绝访问（HTTP 403）';
    }
    return '版本检查请求失败（HTTP $status）';
  }
}

final Provider<UpdateApi> updateApiProvider = Provider<UpdateApi>(
  (Ref ref) => UpdateApi(),
);

/// True for installable packages of the running platform: Windows setup exes
/// on desktop, Android APKs elsewhere. Used to skip releases that carry no
/// package this device can install (e.g. APK-only Gitee releases on Windows).
bool _isPlatformPackage(String name) {
  final String lower = name.toLowerCase();
  return io.Platform.isWindows
      ? lower.endsWith('.exe')
      : lower.endsWith('.apk');
}
