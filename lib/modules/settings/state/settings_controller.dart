import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers/app_providers.dart';
import '../../../core/storage/app_storage.dart';

enum DefaultEntry { activity, todo, manage, about }

/// How a page is refreshed by hand.
enum ManualRefreshMode { pull, button }

extension ManualRefreshModeLabel on ManualRefreshMode {
  String get label => switch (this) {
    ManualRefreshMode.pull => '下拉刷新',
    ManualRefreshMode.button => '按钮刷新',
  };
}

/// Where third-party web pages are opened.
enum ThirdPartyLinkMode { inApp, systemBrowser }

extension ThirdPartyLinkModeLabel on ThirdPartyLinkMode {
  String get label => switch (this) {
    ThirdPartyLinkMode.inApp => '应用内',
    ThirdPartyLinkMode.systemBrowser => '系统浏览器',
  };
}

extension DefaultEntryPath on DefaultEntry {
  String get path => switch (this) {
    DefaultEntry.activity => '/activity',
    DefaultEntry.todo => '/todo',
    DefaultEntry.manage => '/manage',
    DefaultEntry.about => '/about',
  };

  String get label => switch (this) {
    DefaultEntry.activity => '活动',
    DefaultEntry.todo => '待办',
    DefaultEntry.manage => '管理',
    DefaultEntry.about => '关于',
  };
}

class SettingsState {
  const SettingsState({
    this.defaultEntry = DefaultEntry.activity,
    this.autoRefresh = true,
    this.manualRefreshMode = ManualRefreshMode.pull,
    this.thirdPartyLinkMode = ThirdPartyLinkMode.inApp,
  });

  final DefaultEntry defaultEntry;

  /// Whether pages refresh when they become visible again.
  final bool autoRefresh;

  /// Whether the manual refresh lives on the title bar or on a pull gesture.
  final ManualRefreshMode manualRefreshMode;

  /// Where third-party pages open.
  final ThirdPartyLinkMode thirdPartyLinkMode;

  SettingsState copyWith({
    DefaultEntry? defaultEntry,
    bool? autoRefresh,
    ManualRefreshMode? manualRefreshMode,
    ThirdPartyLinkMode? thirdPartyLinkMode,
  }) => SettingsState(
    defaultEntry: defaultEntry ?? this.defaultEntry,
    autoRefresh: autoRefresh ?? this.autoRefresh,
    manualRefreshMode: manualRefreshMode ?? this.manualRefreshMode,
    thirdPartyLinkMode: thirdPartyLinkMode ?? this.thirdPartyLinkMode,
  );

  factory SettingsState.fromJson(Map<String, dynamic> json) {
    final String raw = (json['defaultEntry'] as String?) ?? 'activity';
    final String rawMode = (json['manualRefreshMode'] as String?) ?? 'pull';
    final String rawLinkMode =
        (json['thirdPartyLinkMode'] as String?) ?? 'inApp';
    return SettingsState(
      defaultEntry: DefaultEntry.values.firstWhere(
        (DefaultEntry entry) => entry.name == raw,
        orElse: () => DefaultEntry.activity,
      ),
      autoRefresh: (json['autoRefresh'] as bool?) ?? true,
      manualRefreshMode: ManualRefreshMode.values.firstWhere(
        (ManualRefreshMode mode) => mode.name == rawMode,
        orElse: () => ManualRefreshMode.pull,
      ),
      thirdPartyLinkMode: ThirdPartyLinkMode.values.firstWhere(
        (ThirdPartyLinkMode mode) => mode.name == rawLinkMode,
        orElse: () => ThirdPartyLinkMode.inApp,
      ),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'defaultEntry': defaultEntry.name,
    'autoRefresh': autoRefresh,
    'manualRefreshMode': manualRefreshMode.name,
    'thirdPartyLinkMode': thirdPartyLinkMode.name,
  };
}

final NotifierProvider<SettingsController, SettingsState> settingsProvider =
    NotifierProvider<SettingsController, SettingsState>(SettingsController.new);

class SettingsController extends Notifier<SettingsState> {
  @override
  SettingsState build() {
    final Map<String, dynamic>? json = ref
        .watch(appStorageProvider)
        .readJson(AppStorage.settingsKey);
    return SettingsState.fromJson(json ?? <String, dynamic>{});
  }

  void setDefaultEntry(DefaultEntry entry) {
    state = state.copyWith(defaultEntry: entry);
    ref
        .read(appStorageProvider)
        .writeJson(AppStorage.settingsKey, state.toJson());
  }

  void setAutoRefresh(bool value) {
    if (state.autoRefresh == value) return;
    state = state.copyWith(autoRefresh: value);
    ref
        .read(appStorageProvider)
        .writeJson(AppStorage.settingsKey, state.toJson());
  }

  void setManualRefreshMode(ManualRefreshMode mode) {
    if (state.manualRefreshMode == mode) return;
    state = state.copyWith(manualRefreshMode: mode);
    ref
        .read(appStorageProvider)
        .writeJson(AppStorage.settingsKey, state.toJson());
  }

  void setThirdPartyLinkMode(ThirdPartyLinkMode mode) {
    if (state.thirdPartyLinkMode == mode) return;
    state = state.copyWith(thirdPartyLinkMode: mode);
    ref
        .read(appStorageProvider)
        .writeJson(AppStorage.settingsKey, state.toJson());
  }

  /// Back to factory values and drops the stored record.
  void reset() {
    state = const SettingsState();
    ref.read(appStorageProvider).remove(AppStorage.settingsKey);
  }
}
