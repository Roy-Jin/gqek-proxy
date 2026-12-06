import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/app_config.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/utils/network_status.dart';
import '../domain/update_models.dart';

/// Release lookup over a plain Dio client; the app ApiClient adds signing and
/// encryption that the GitHub API must not receive.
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
  static const Map<String, String> _headers = <String, String>{
    'Accept': 'application/vnd.github+json',
    'X-GitHub-Api-Version': _apiVersion,
  };

  /// Newest release honoring the user's prerelease preference.
  ///
  /// Without prereleases the lookup reads `/releases/latest`, which never
  /// returns one. With prereleases enabled it lists all releases (the same for
  /// automatic and manual checks) and keeps the highest version.
  Future<ReleaseInfo> fetchLatest({bool includePrerelease = false}) async {
    if (!includePrerelease) {
      final Object? body = await _get(AppConfig.latestReleaseApiUrl);
      return _parseRelease(_asMap(body));
    }

    final Object? body = await _get(
      AppConfig.releasesApiUrl,
      query: const <String, dynamic>{'per_page': 30},
    );
    if (body is! List) throw ApiException('版本检查返回数据格式异常');

    ReleaseInfo? best;
    for (final Object? item in body) {
      if (item is! Map) continue;
      final Map<String, dynamic> json = item.cast<String, dynamic>();
      if (json['draft'] == true) continue;
      final ReleaseInfo release = ReleaseInfo.fromJson(json);
      if (release.version.isEmpty) continue;
      if (best == null ||
          compareVersions(release.version, best.version) > 0) {
        best = release;
      }
    }
    if (best == null) throw ApiException('未找到可用的发布版本');
    return best;
  }

  /// Published releases for the in-app changelog, newest first.
  Future<List<ReleaseInfo>> fetchReleases({int perPage = 30}) async {
    final Object? body = await _get(
      AppConfig.releasesApiUrl,
      query: <String, dynamic>{'per_page': perPage},
    );
    if (body is! List) throw ApiException('更新日志返回数据格式异常');

    final List<ReleaseInfo> releases = <ReleaseInfo>[
      for (final Object? item in body)
        if (item is Map && item['draft'] != true)
          ReleaseInfo.fromJson(item.cast<String, dynamic>()),
    ];
    releases.removeWhere((ReleaseInfo release) => release.version.isEmpty);
    releases.sort(
      (ReleaseInfo a, ReleaseInfo b) =>
          compareVersions(b.version, a.version),
    );
    return releases;
  }

  /// Public GitHub profile for [login].
  Future<GitHubProfile> fetchUserProfile(String login) async {
    final Object? body = await _get(AppConfig.userProfileApiUrl(login));
    if (body is! Map) throw ApiException('用户信息返回数据格式异常');
    return GitHubProfile.fromJson(body.cast<String, dynamic>());
  }

  Future<Object?> _get(
    String url, {
    Map<String, dynamic>? query,
  }) async {
    final Response<dynamic> response;
    try {
      response = await _dio.get<dynamic>(
        url,
        queryParameters: query,
        options: Options(headers: _headers),
      );
    } on DioException catch (error) {
      final bool offline = await NetworkStatus.isOffline();
      throw ApiException.fromDio(error, offline: offline);
    }

    final int status = response.statusCode ?? 0;
    if (status < 200 || status >= 300) {
      throw ApiException(_errorText(response));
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

  /// Human-readable failure text built from status/headers only.
  String _errorText(Response<dynamic> response) {
    final int status = response.statusCode ?? 0;
    if (status == 401) {
      return 'GitHub 拒绝访问（HTTP 401），请确认仓库已公开';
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
        return 'GitHub API 请求已达限额${resetAt.isEmpty ? '' : '（预计 $resetAt 恢复）'}，请稍后重试';
      }
      return 'GitHub 拒绝访问（HTTP 403）';
    }
    return '版本检查请求失败（HTTP $status）';
  }
}

final Provider<UpdateApi> updateApiProvider = Provider<UpdateApi>(
  (Ref ref) => UpdateApi(),
);
