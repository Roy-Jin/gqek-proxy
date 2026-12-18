import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers/app_providers.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_result.dart';
import '../domain/admin_dicts.dart';
import '../domain/admin_models.dart';

class AdminCommonApi {
  AdminCommonApi(this._client);

  final ApiClient _client;

  final Map<String, List<AdminDictItem>> _dictCache =
      <String, List<AdminDictItem>>{};
  final Map<String, List<AdminClassifyOption>> _classifyCache =
      <String, List<AdminClassifyOption>>{};
  final Map<String, List<AdminDeptOption>> _deptCache =
      <String, List<AdminDeptOption>>{};
  final Map<String, List<AdminCollegeOption>> _collegeCache =
      <String, List<AdminCollegeOption>>{};
  final Map<String, List<AdminMajorOption>> _majorCache =
      <String, List<AdminMajorOption>>{};
  final Map<String, List<AdminClassOption>> _classCache =
      <String, List<AdminClassOption>>{};
  final Map<String, List<AdminSchoolOption>> _schoolCache =
      <String, List<AdminSchoolOption>>{};
  final Map<String, List<AdminProcessOption>> _processCache =
      <String, List<AdminProcessOption>>{};
  final Map<String, List<AdminTeamOption>> _teamCache =
      <String, List<AdminTeamOption>>{};

  Future<List<AdminDictItem>> fetchDict(String type) async {
    final List<AdminDictItem>? fixed = AdminDicts.fixedOf(type);
    if (fixed != null) return fixed;
    final List<AdminDictItem>? cached = _dictCache[type];
    if (cached != null) return cached;
    final ApiResult result = await _client.get('/system/dict/data/type/$type');
    result.ensureSuccess();
    final List<AdminDictItem> items = adminList(result)
        .map(AdminDictItem.fromJson)
        .where(
          (AdminDictItem item) =>
              item.value.isNotEmpty || item.label.isNotEmpty,
        )
        .toList(growable: false);
    _dictCache[type] = items;
    return items;
  }

  Future<List<AdminClassifyOption>> fetchClassifies(String schoolId) async {
    final List<AdminClassifyOption>? cached = _classifyCache[schoolId];
    if (cached != null) return cached;
    final ApiResult result = await _client.get(
      '/system/classify/list/all',
      params: <String, Object?>{'schoolId': schoolId},
    );
    result.ensureSuccess();
    final List<AdminClassifyOption> items = adminList(result)
        .map(AdminClassifyOption.fromJson)
        .where((AdminClassifyOption item) => item.classifyId.isNotEmpty)
        .toList(growable: false);
    _classifyCache[schoolId] = items;
    return items;
  }

  Future<List<AdminDeptOption>> fetchDepts(
    String schoolId, {
    String? orgType,
  }) async {
    final String key = '$schoolId:${orgType ?? ''}';
    final List<AdminDeptOption>? cached = _deptCache[key];
    if (cached != null) return cached;
    final ApiResult result = await _client.get(
      '/system/dept/list',
      params: <String, Object?>{'schoolId': schoolId, 'orgType': ?orgType},
    );
    result.ensureSuccess();
    final List<AdminDeptOption> items = adminList(result)
        .map(AdminDeptOption.fromJson)
        .where((AdminDeptOption item) => item.deptId.isNotEmpty)
        .toList(growable: false);
    _deptCache[key] = items;
    return items;
  }

  Future<List<AdminCollegeOption>> fetchColleges(String schoolId) async {
    final List<AdminCollegeOption>? cached = _collegeCache[schoolId];
    if (cached != null) return cached;
    final ApiResult result = await _client.get(
      '/teach/college/queryCollegeNameList',
      params: <String, Object?>{'schoolId': schoolId},
    );
    result.ensureSuccess();
    final List<AdminCollegeOption> items = adminList(result)
        .map(AdminCollegeOption.fromJson)
        .where((AdminCollegeOption item) => item.collegeId.isNotEmpty)
        .toList(growable: false);
    _collegeCache[schoolId] = items;
    return items;
  }

  Future<List<AdminMajorOption>> fetchMajors(String collegeId) async {
    final List<AdminMajorOption>? cached = _majorCache[collegeId];
    if (cached != null) return cached;
    final ApiResult result = await _client.get(
      '/teach/major/queryMajorNameList',
      params: <String, Object?>{'collegeId': collegeId},
    );
    result.ensureSuccess();
    final List<AdminMajorOption> items = adminList(result)
        .map(AdminMajorOption.fromJson)
        .where((AdminMajorOption item) => item.majorId.isNotEmpty)
        .toList(growable: false);
    _majorCache[collegeId] = items;
    return items;
  }

  Future<List<AdminClassOption>> fetchClasses(String majorId) async {
    final List<AdminClassOption>? cached = _classCache[majorId];
    if (cached != null) return cached;
    final ApiResult result = await _client.get(
      '/teach/class/queryClassNameList',
      params: <String, Object?>{'majorId': majorId},
    );
    result.ensureSuccess();
    final List<AdminClassOption> items = adminList(result)
        .map(AdminClassOption.fromJson)
        .where((AdminClassOption item) => item.classId.isNotEmpty)
        .toList(growable: false);
    _classCache[majorId] = items;
    return items;
  }

  Future<List<AdminClassOption>> searchClasses({
    required String schoolId,
    String className = '',
    String? classId,
  }) async {
    final ApiResult result = await _client.get(
      '/teach/class/queryClassList',
      params: <String, Object?>{
        'schoolId': schoolId,
        if (className.isNotEmpty) 'className': className,
        if (classId != null && classId.isNotEmpty) 'classId': classId,
      },
    );
    result.ensureSuccess();
    return adminList(result)
        .map(AdminClassOption.fromJson)
        .where((AdminClassOption item) => item.classId.isNotEmpty)
        .toList(growable: false);
  }

  Future<List<AdminSchoolOption>> fetchSchools({String schoolName = ''}) async {
    final List<AdminSchoolOption>? cached = _schoolCache[schoolName];
    if (cached != null) return cached;
    final ApiResult result = await _client.get(
      '/system/school/queryBySchoolName',
      params: <String, Object?>{
        if (schoolName.isNotEmpty) 'schoolName': schoolName,
      },
    );
    result.ensureSuccess();
    final List<AdminSchoolOption> items = adminList(result)
        .map(AdminSchoolOption.fromJson)
        .where((AdminSchoolOption item) => item.schoolId.isNotEmpty)
        .toList(growable: false);
    _schoolCache[schoolName] = items;
    return items;
  }

  Future<List<AdminProcessOption>> fetchProcesses({
    required String schoolId,
    required String proType,
    String opeType = '60',
    String status = '0',
  }) async {
    final String key = '$schoolId:$proType:$opeType:$status';
    final List<AdminProcessOption>? cached = _processCache[key];
    if (cached != null) return cached;
    final ApiResult result = await _client.get(
      '/system/definition/list',
      params: <String, Object?>{
        'schoolId': schoolId,
        'proType': proType,
        if (opeType.isNotEmpty) 'opeType': opeType,
        'status': status,
        'pageNum': 1,
        'pageSize': 100,
      },
    );
    result.ensureSuccess();
    final List<AdminProcessOption> items = adminList(result)
        .map(AdminProcessOption.fromJson)
        .where((AdminProcessOption item) => item.processId.isNotEmpty)
        .toList(growable: false);
    _processCache[key] = items;
    return items;
  }

  Future<List<AdminUserOption>> searchUsers({
    required String schoolId,
    required String userName,
    String? userType,
  }) async {
    final ApiResult result = await _client.get(
      '/system/user/getPageUserList',
      params: <String, Object?>{
        'userName': userName,
        'schoolId': schoolId,
        'userType': ?userType,
        'pageNum': 1,
        'pageSize': 20,
      },
    );
    result.ensureSuccess();
    return adminList(result)
        .map(AdminUserOption.fromJson)
        .where((AdminUserOption item) => item.userId.isNotEmpty)
        .toList(growable: false);
  }

  Future<AdminUserOption?> fetchUserDetail(String userId) async {
    final ApiResult result = await _client.get('/system/user/student/$userId');
    result.ensureSuccess();
    final Map<String, dynamic>? payload = adminPayloadMap(result);
    final Map<String, dynamic>? raw =
        (payload?['user'] as Map?)?.cast<String, dynamic>() ??
        (payload?['data'] as Map?)?.cast<String, dynamic>() ??
        payload;
    if (raw == null) return null;
    return AdminUserOption.fromJson(raw);
  }

  Future<List<AdminTeamOption>> fetchTeams() async {
    final List<AdminTeamOption>? cached = _teamCache['all'];
    if (cached != null) return cached;
    final ApiResult result = await _client.get(
      '/system/team/schoolAlllist',
      params: <String, Object?>{'pageNum': 1, 'pageSize': 9999},
    );
    result.ensureSuccess();
    final List<AdminTeamOption> items = adminList(result)
        .map(AdminTeamOption.fromJson)
        .where((AdminTeamOption item) => item.teamId.isNotEmpty)
        .toList(growable: false);
    _teamCache['all'] = items;
    return items;
  }

  Future<bool> isSchoolAdministrator(String userId) async {
    if (userId.isEmpty) return false;
    try {
      final ApiResult result = await _client.get(
        '/system/school/isSchoolAdministrator',
        params: <String, Object?>{'userId': userId},
      );
      if (result.code != 200) return false;
      return adminBool(result.payload);
    } catch (_) {
      return false;
    }
  }
}

final Provider<AdminCommonApi> adminCommonApiProvider =
    Provider<AdminCommonApi>((Ref ref) {
      return AdminCommonApi(ref.watch(apiClientProvider));
    });

/// Cached dictionary lists for admin screens; fixed dictionaries resolve
/// locally and the remaining ones are fetched once per session.
final adminDictProvider = FutureProvider.family<List<AdminDictItem>, String>((
  Ref ref,
  String type,
) async {
  final List<AdminDictItem>? fixed = AdminDicts.fixedOf(type);
  if (fixed != null) return fixed;
  return ref.watch(adminCommonApiProvider).fetchDict(type);
});
