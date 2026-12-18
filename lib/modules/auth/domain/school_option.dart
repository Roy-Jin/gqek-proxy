import '../../../core/config/app_config.dart';
import '../../../core/utils/json_read.dart';

/// A school available on the login page.
class SchoolOption {
  const SchoolOption({
    required this.schoolId,
    required this.schoolName,
    this.sort = 0,
  });

  final String schoolId;
  final String schoolName;
  final int sort;

  factory SchoolOption.fromJson(Map<String, dynamic> json) {
    return SchoolOption(
      schoolId: jsonText(json['schoolId']),
      schoolName: jsonText(json['schoolName']),
      sort: jsonInt(json['sort']),
    );
  }
}

/// The school last chosen at login, persisted across launches.
class SchoolSelection {
  const SchoolSelection({this.schoolId = '', this.schoolName = ''});

  final String schoolId;
  final String schoolName;

  bool get isEmpty => schoolId.isEmpty;

  factory SchoolSelection.fromSchool(SchoolOption school) {
    return SchoolSelection(
      schoolId: school.schoolId,
      schoolName: school.schoolName,
    );
  }

  factory SchoolSelection.fromJson(Map<String, dynamic> json) {
    return SchoolSelection(
      schoolId: jsonText(json['schoolId']),
      schoolName: jsonText(json['schoolName']),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'schoolId': schoolId,
    'schoolName': schoolName,
  };

  /// Profile school wins, then the last login choice, then the built-in default.
  static String resolveSchoolId(String userSchoolId, String selectedSchoolId) {
    if (userSchoolId.isNotEmpty) return userSchoolId;
    if (selectedSchoolId.isNotEmpty) return selectedSchoolId;
    return AppConfig.defaultSchoolId;
  }
}
