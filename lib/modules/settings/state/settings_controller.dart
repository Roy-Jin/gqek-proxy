import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers/app_providers.dart';
import '../../../core/storage/app_storage.dart';

enum DefaultEntry { activity, todo, about }

/// How a page is refreshed by hand.
enum ManualRefreshMode { pull, button }

extension ManualRefreshModeLabel on ManualRefreshMode {
  String get label => switch (this) {
    ManualRefreshMode.pull => '下拉刷新',
    ManualRefreshMode.button => '按钮刷新',
  };
}

extension DefaultEntryPath on DefaultEntry {
  String get path => switch (this) {
    DefaultEntry.activity => '/activity',
    DefaultEntry.todo => '/todo',
    DefaultEntry.about => '/about',
  };

  String get label => switch (this) {
    DefaultEntry.activity => '活动',
    DefaultEntry.todo => '待办',
    DefaultEntry.about => '关于',
  };
}

class SettingsState {
  const SettingsState({
    this.defaultEntry = DefaultEntry.activity,
    this.autoRefresh = true,
    this.manualRefreshMode = ManualRefreshMode.pull,
  });

  final DefaultEntry defaultEntry;

  /// Whether pages refresh when they become visible again.
  final bool autoRefresh;

  /// Whether the manual refresh lives on the title bar or on a pull gesture.
  final ManualRefreshMode manualRefreshMode;

  SettingsState copyWith({
    DefaultEntry? defaultEntry,
    bool? autoRefresh,
    ManualRefreshMode? manualRefreshMode,
  }) => SettingsState(
    defaultEntry: defaultEntry ?? this.defaultEntry,
    autoRefresh: autoRefresh ?? this.autoRefresh,
    manualRefreshMode: manualRefreshMode ?? this.manualRefreshMode,
  );

  factory SettingsState.fromJson(Map<String, dynamic> json) {
    final String raw = (json['defaultEntry'] as String?) ?? 'activity';
    final String rawMode = (json['manualRefreshMode'] as String?) ?? 'pull';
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
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'defaultEntry': defaultEntry.name,
    'autoRefresh': autoRefresh,
    'manualRefreshMode': manualRefreshMode.name,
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

  /// Back to factory values and drops the stored record.
  void reset() {
    state = const SettingsState();
    ref.read(appStorageProvider).remove(AppStorage.settingsKey);
  }
}
