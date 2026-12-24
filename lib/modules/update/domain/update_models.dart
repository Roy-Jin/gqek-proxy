import 'package:pub_semver/pub_semver.dart';

import '../../../core/config/app_config.dart';

/// A single downloadable file attached to a GitHub release.
class ReleaseAsset {
  const ReleaseAsset({
    required this.name,
    required this.url,
    required this.size,
  });

  final String name;
  final String url;
  final int size;

  factory ReleaseAsset.fromJson(Map<String, dynamic> json) {
    return ReleaseAsset(
      name: _string(json['name']),
      url: _string(json['browser_download_url']),
      size: _int(json['size']),
    );
  }
}

/// Channel a release was fetched from.
enum ReleaseSource { github, gitee }

/// A GitHub or Gitee release normalized into what the updater needs.
class ReleaseInfo {
  const ReleaseInfo({
    required this.tag,
    required this.version,
    this.name = '',
    this.notes = '',
    this.pageUrl = '',
    this.publishedAt = '',
    this.prerelease = false,
    this.assets = const <ReleaseAsset>[],
    this.source = ReleaseSource.github,
  });

  /// Raw tag, e.g. `v1.2.0-beta.1`.
  final String tag;

  /// Tag without the leading `v`, used for semantic comparison.
  final String version;
  final String name;
  final String notes;
  final String pageUrl;
  final String publishedAt;
  final bool prerelease;
  final List<ReleaseAsset> assets;
  final ReleaseSource source;

  String get displayVersion => version.isEmpty ? tag : version;

  factory ReleaseInfo.fromJson(Map<String, dynamic> json) {
    final String tag = _string(json['tag_name']);
    final Object? rawAssets = json['assets'];
    final List<ReleaseAsset> assets = <ReleaseAsset>[
      if (rawAssets is List)
        for (final Object? item in rawAssets)
          if (item is Map) ReleaseAsset.fromJson(item.cast<String, dynamic>()),
    ];
    final String rawName = _string(json['name']);
    return ReleaseInfo(
      tag: tag,
      version: tag.replaceFirst(RegExp('^[vV]'), ''),
      name: rawName.isEmpty ? tag : rawName,
      notes: _string(json['body']),
      pageUrl: _string(json['html_url']),
      publishedAt: _string(json['published_at']),
      prerelease: json['prerelease'] == true,
      assets: assets,
    );
  }

  factory ReleaseInfo.fromGiteeJson(Map<String, dynamic> json) {
    final String tag = _string(json['tag_name']);
    final String version = tag.replaceFirst(RegExp('^[vV]'), '');
    final Object? rawAssets = json['assets'];
    final List<ReleaseAsset> assets = <ReleaseAsset>[
      if (rawAssets is List)
        for (final Object? item in rawAssets)
          if (item is Map) ReleaseAsset.fromJson(item.cast<String, dynamic>()),
    ];
    final String rawName = _string(json['name']);
    final String publishedAt = _string(json['published_at']).isNotEmpty
        ? _string(json['published_at'])
        : _string(json['created_at']);
    return ReleaseInfo(
      tag: tag,
      version: version,
      name: rawName.isEmpty ? tag : rawName,
      notes: _string(json['body']),
      pageUrl:
          '${AppConfig.giteeRepoUrl}/releases/tag/${Uri.encodeComponent(tag)}',
      publishedAt: publishedAt,
      // Gitee mirrors do not always carry the prerelease flag; trust the tag.
      prerelease:
          json['prerelease'] == true ||
          (parseVersion(version)?.isPreRelease ?? false),
      assets: assets,
      source: ReleaseSource.gitee,
    );
  }

  /// APK for the device, matching [abis] in preference order.
  ///
  /// Falls back to the universal build, then to any APK in the release.
  ReleaseAsset? assetForAbi(List<String> abis) {
    ReleaseAsset? universal;
    final Map<String, ReleaseAsset> byAbi = <String, ReleaseAsset>{};
    ReleaseAsset? anyApk;

    for (final ReleaseAsset asset in assets) {
      final String name = asset.name.toLowerCase();
      if (!name.endsWith('.apk')) continue;
      anyApk ??= asset;
      if (name.contains('universal')) {
        universal ??= asset;
        continue;
      }
      for (final String abi in _knownAbis) {
        if (name.contains(abi)) {
          byAbi[abi] = asset;
          break;
        }
      }
    }

    for (final String abi in abis) {
      final ReleaseAsset? match = byAbi[abi.toLowerCase()];
      if (match != null) return match;
    }
    return universal ?? anyApk;
  }

  /// Windows installer package: the x64 setup exe first, then any other
  /// Windows installer, then any exe in the release.
  ReleaseAsset? assetForWindows() {
    ReleaseAsset? x64;
    ReleaseAsset? anyWindows;
    ReleaseAsset? anyExe;

    for (final ReleaseAsset asset in assets) {
      final String name = asset.name.toLowerCase();
      if (!name.endsWith('.exe')) continue;
      anyExe ??= asset;
      if (!name.contains('windows')) continue;
      anyWindows ??= asset;
      if (name.contains('x64')) x64 ??= asset;
    }
    return x64 ?? anyWindows ?? anyExe;
  }

  static const List<String> _knownAbis = <String>[
    'arm64-v8a',
    'armeabi-v7a',
    'x86_64',
    'x86',
  ];
}

/// Public GitHub profile of the project owner, shown on the about page.
class GitHubProfile {
  const GitHubProfile({
    required this.login,
    this.name = '',
    this.avatarUrl = '',
    this.bio = '',
    this.htmlUrl = '',
    this.publicRepos = 0,
    this.followers = 0,
  });

  final String login;
  final String name;
  final String avatarUrl;
  final String bio;
  final String htmlUrl;
  final int publicRepos;
  final int followers;

  String get displayName => name.trim().isEmpty ? login : name;

  factory GitHubProfile.fromJson(Map<String, dynamic> json) {
    return GitHubProfile(
      login: _string(json['login']),
      name: _string(json['name']),
      avatarUrl: _string(json['avatar_url']),
      bio: _string(json['bio']),
      htmlUrl: _string(json['html_url']),
      publicRepos: _int(json['public_repos']),
      followers: _int(json['followers']),
    );
  }
}

String _string(Object? value) => value is String ? value : '';

int _int(Object? value) => value is num ? value.toInt() : 0;

/// Parsed [tag]-style version, or null when it is not valid semver.
Version? parseVersion(String value) {
  final String cleaned = value.trim().replaceFirst(RegExp('^[vV]'), '');
  if (cleaned.isEmpty) return null;
  try {
    return Version.parse(cleaned);
  } catch (_) {
    return null;
  }
}

/// Positive when [a] is newer than [b]; prereleases sort below releases.
int compareVersions(String a, String b) {
  final Version? va = parseVersion(a);
  final Version? vb = parseVersion(b);
  if (va != null && vb != null) return va.compareTo(vb);
  return _legacyCompare(a, b);
}

int _legacyCompare(String a, String b) {
  final List<String> pa = a
      .replaceFirst(RegExp('^[vV]'), '')
      .split('.');
  final List<String> pb = b
      .replaceFirst(RegExp('^[vV]'), '')
      .split('.');
  final int length = pa.length > pb.length ? pa.length : pb.length;
  for (int i = 0; i < length; i++) {
    final int diff = _part(pa, i) - _part(pb, i);
    if (diff != 0) return diff;
  }
  return 0;
}

int _part(List<String> parts, int index) {
  if (index >= parts.length) return 0;
  final String raw = parts[index].split(RegExp('[-+]')).first;
  return int.tryParse(raw) ?? 0;
}

enum UpdatePhase { idle, checking, upToDate, available, error }

enum DownloadPhase { idle, preparing, downloading, ready, installing, failed }

/// Persisted update preferences; field names match the Vue3 pinia store.
class UpdateSettings {
  const UpdateSettings({
    this.proxyEnabled = AppConfig.proxyEnabled,
    this.autoCheckEnabled = true,
    this.prereleaseEnabled = false,
    this.proxyOrder = const <String>[],
  });

  final bool proxyEnabled;
  final bool autoCheckEnabled;

  /// Includes beta-style prereleases in both automatic and manual checks.
  final bool prereleaseEnabled;

  /// Custom proxy priority; empty means the configured default order.
  final List<String> proxyOrder;

  /// Effective probe order: custom order, with newly added defaults appended.
  List<String> get orderedProxies {
    final List<String> defaults = AppConfig.downloadProxies;
    final List<String> custom = proxyOrder
        .where((String proxy) => defaults.contains(proxy))
        .toList(growable: false);
    final List<String> added = defaults
        .where((String proxy) => !custom.contains(proxy))
        .toList(growable: false);
    return <String>[...custom, ...added];
  }

  UpdateSettings copyWith({
    bool? proxyEnabled,
    bool? autoCheckEnabled,
    bool? prereleaseEnabled,
    List<String>? proxyOrder,
  }) {
    return UpdateSettings(
      proxyEnabled: proxyEnabled ?? this.proxyEnabled,
      autoCheckEnabled: autoCheckEnabled ?? this.autoCheckEnabled,
      prereleaseEnabled: prereleaseEnabled ?? this.prereleaseEnabled,
      proxyOrder: proxyOrder ?? this.proxyOrder,
    );
  }

  factory UpdateSettings.fromJson(Map<String, dynamic>? json) {
    final Object? order = json?['proxyOrder'];
    return UpdateSettings(
      proxyEnabled: _readBool(json?['proxyEnabled'], AppConfig.proxyEnabled),
      autoCheckEnabled: _readBool(json?['autoCheckEnabled'], true),
      prereleaseEnabled: _readBool(json?['prereleaseEnabled'], false),
      proxyOrder: order is List
          ? order.whereType<String>().toList(growable: false)
          : const <String>[],
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'proxyEnabled': proxyEnabled,
    'autoCheckEnabled': autoCheckEnabled,
    'prereleaseEnabled': prereleaseEnabled,
    'proxyOrder': proxyOrder,
  };

  static bool _readBool(Object? value, bool fallback) =>
      value is bool ? value : fallback;
}

class UpdateState {
  const UpdateState({
    this.phase = UpdatePhase.idle,
    this.currentVersion = '',
    this.release,
    this.asset,
    this.deviceAbi = '',
    this.error = '',
    this.downloadPhase = DownloadPhase.idle,
    this.downloadProgress,
    this.downloadedBytes = 0,
    this.totalBytes = 0,
    this.downloadError = '',
    this.fileName = '',
    this.downloadedVersion = '',
    this.readyPrompt = false,
    this.settings = const UpdateSettings(),
  });

  final UpdatePhase phase;
  final String currentVersion;
  final ReleaseInfo? release;

  /// Installable package picked for this platform; null when the release has
  /// none.
  final ReleaseAsset? asset;

  /// Primary ABI reported by the platform, empty when unknown.
  final String deviceAbi;
  final String error;

  final DownloadPhase downloadPhase;

  /// 0..1, null while the size is still unknown.
  final double? downloadProgress;
  final int downloadedBytes;
  final int totalBytes;
  final String downloadError;

  /// Downloaded package file name, kept even before a release check completes.
  final String fileName;

  /// Version the downloaded package belongs to.
  final String downloadedVersion;

  /// True once the package is ready and the install prompt still needs showing.
  final bool readyPrompt;

  final UpdateSettings settings;

  bool get hasUpdate {
    final ReleaseInfo? latest = release;
    if (latest == null || currentVersion.isEmpty) return false;
    return compareVersions(latest.version, currentVersion) > 0;
  }

  bool get isPrerelease => release?.prerelease ?? false;

  bool get isBusy =>
      downloadPhase == DownloadPhase.preparing ||
      downloadPhase == DownloadPhase.downloading ||
      downloadPhase == DownloadPhase.installing;

  UpdateState copyWith({
    UpdatePhase? phase,
    String? currentVersion,
    ReleaseInfo? release,
    bool clearRelease = false,
    ReleaseAsset? asset,
    bool clearAsset = false,
    String? deviceAbi,
    String? error,
    DownloadPhase? downloadPhase,
    double? downloadProgress,
    bool clearProgress = false,
    int? downloadedBytes,
    int? totalBytes,
    String? downloadError,
    String? fileName,
    String? downloadedVersion,
    bool? readyPrompt,
    UpdateSettings? settings,
  }) {
    return UpdateState(
      phase: phase ?? this.phase,
      currentVersion: currentVersion ?? this.currentVersion,
      release: clearRelease ? null : (release ?? this.release),
      asset: clearAsset ? null : (asset ?? this.asset),
      deviceAbi: deviceAbi ?? this.deviceAbi,
      error: error ?? this.error,
      downloadPhase: downloadPhase ?? this.downloadPhase,
      downloadProgress: clearProgress
          ? null
          : (downloadProgress ?? this.downloadProgress),
      downloadedBytes: downloadedBytes ?? this.downloadedBytes,
      totalBytes: totalBytes ?? this.totalBytes,
      downloadError: downloadError ?? this.downloadError,
      fileName: fileName ?? this.fileName,
      downloadedVersion: downloadedVersion ?? this.downloadedVersion,
      readyPrompt: readyPrompt ?? this.readyPrompt,
      settings: settings ?? this.settings,
    );
  }
}
