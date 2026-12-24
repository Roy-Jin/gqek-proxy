import '../network/api_backend.dart';

/// Immutable application constants ported from the Vue3 config layer.
class AppConfig {
  AppConfig._();

  static const String appName = '赣青二课代理平台';
  static const String logoText = '青';
  static const String defaultSchoolId = '14241';

  static const String contactQq = '724011786';
  static const String statementTitle = '免责声明';

  static const String aboutSubtitle = '应用信息与账号管理';
  static const String aboutDescription =
      '面向组织（团队）负责人的赣青二课辅助工具，用于管理活动、处理待办与快速切换账号等。';

  static const String apiBaseUrl = 'https://gqhw.jxmediacenter.com/prod-api';
  static const String adminApiBaseUrl =
      'https://gqpc.jxmediacenter.com/prod-api';

  static String baseUrlFor(ApiBackend backend) =>
      backend == ApiBackend.admin ? adminApiBaseUrl : apiBaseUrl;

  /// Release repository, injected at build time:
  /// --dart-define=UPDATE_REPO_OWNER=... --dart-define=UPDATE_REPO_NAME=...
  static const String updateRepoOwner = String.fromEnvironment(
    'UPDATE_REPO_OWNER',
    defaultValue: 'Roy-Jin',
  );
  static const String updateRepoName = String.fromEnvironment(
    'UPDATE_REPO_NAME',
    defaultValue: 'gqek-proxy',
  );

  static String get repoUrl =>
      'https://github.com/$updateRepoOwner/$updateRepoName';

  /// Mirror repository on Gitee, used as the fallback release channel with
  /// manually uploaded attachments.
  static const String giteeOwner = 'roy-jin';
  static const String giteeRepo = 'gqek-proxy';

  static String get giteeRepoUrl => 'https://gitee.com/$giteeOwner/$giteeRepo';

  static String get giteeReleasesApiUrl =>
      'https://gitee.com/api/v5/repos/$giteeOwner/$giteeRepo/releases';

  static String giteeReleaseTagApiUrl(String tag) =>
      '$giteeReleasesApiUrl/tags/${Uri.encodeComponent(tag)}';

  /// Public GitHub profile URL of the project owner.
  static String get ownerProfileUrl => 'https://github.com/$updateRepoOwner';

  /// GitHub REST: public profile of any GitHub user.
  static String userProfileApiUrl(String login) =>
      'https://api.github.com/users/$login';

  /// GitHub REST: newest stable release (prereleases are excluded).
  static String get latestReleaseApiUrl =>
      'https://api.github.com/repos/$updateRepoOwner/$updateRepoName/releases/latest';

  /// GitHub REST: all releases, used when the user checks manually.
  static String get releasesApiUrl =>
      'https://api.github.com/repos/$updateRepoOwner/$updateRepoName/releases';

  /// Stable probe target for the download proxy speed test.
  static String get probeDownloadUrl =>
      'https://github.com/$updateRepoOwner/$updateRepoName/releases/latest/download/gqek-proxy-universal.apk';

  static const bool proxyEnabled = true;
  static const List<String> downloadProxies = <String>[
    'https://gh.inkchills.cn/',
    'https://gh-proxy.com/',
    'https://ghproxy.net/',
  ];

  static const String emptyText = '暂无数据';
  static const String loadingText = '加载中...';
  static const int toastDurationMs = 3000;
}
