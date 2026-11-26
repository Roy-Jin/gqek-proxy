import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers/app_providers.dart';
import '../../../core/storage/app_storage.dart';

enum DefaultEntry { activity, todo, about }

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
  const SettingsState({this.defaultEntry = DefaultEntry.activity});

  final DefaultEntry defaultEntry;

  SettingsState copyWith({DefaultEntry? defaultEntry}) =>
      SettingsState(defaultEntry: defaultEntry ?? this.defaultEntry);

  factory SettingsState.fromJson(Map<String, dynamic> json) {
    final String raw = (json['defaultEntry'] as String?) ?? 'activity';
    return SettingsState(
      defaultEntry: DefaultEntry.values.firstWhere(
        (DefaultEntry entry) => entry.name == raw,
        orElse: () => DefaultEntry.activity,
      ),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'defaultEntry': defaultEntry.name,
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

  /// Back to factory values and drops the stored record.
  void reset() {
    state = const SettingsState();
    ref.read(appStorageProvider).remove(AppStorage.settingsKey);
  }
}
