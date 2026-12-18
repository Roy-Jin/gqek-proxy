import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers/app_providers.dart';
import '../../../core/storage/app_storage.dart';
import '../domain/school_option.dart';

final NotifierProvider<SchoolSelectionController, SchoolSelection>
selectedSchoolProvider =
    NotifierProvider<SchoolSelectionController, SchoolSelection>(
      SchoolSelectionController.new,
    );

class SchoolSelectionController extends Notifier<SchoolSelection> {
  @override
  SchoolSelection build() {
    final Map<String, dynamic>? json = ref
        .watch(appStorageProvider)
        .readJson(AppStorage.selectedSchoolKey);
    return json == null
        ? const SchoolSelection()
        : SchoolSelection.fromJson(json);
  }

  void select(SchoolOption school) {
    final SchoolSelection next = SchoolSelection.fromSchool(school);
    if (next.schoolId == state.schoolId &&
        next.schoolName == state.schoolName) {
      return;
    }
    state = next;
    ref
        .read(appStorageProvider)
        .writeJson(AppStorage.selectedSchoolKey, next.toJson());
  }
}
