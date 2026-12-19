import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers/app_providers.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_result.dart';

class AdminStudentApi {
  AdminStudentApi(this._client);

  final ApiClient _client;

  Future<ApiResult> list({
    int pageNum = 1,
    int pageSize = 10,
    String userName = '',
    String phonenumber = '',
    String status = '',
    required String schoolId,
    String collegeId = '',
    String majorId = '',
    String classId = '',
    String grade = '',
    String beginTime = '',
    String endTime = '',
  }) {
    return _client.get(
      '/system/user/listStudent',
      params: <String, Object?>{
        'pageNum': pageNum,
        'pageSize': pageSize,
        'userName': userName,
        'phonenumber': phonenumber,
        'status': status,
        'schoolId': schoolId,
        'collegeId': collegeId,
        'majorId': majorId,
        'classId': classId,
        'grade': grade,
        'userType': '1',
        if (beginTime.isNotEmpty) 'params[beginTime]': beginTime,
        if (endTime.isNotEmpty) 'params[endTime]': endTime,
      },
    );
  }

  Future<ApiResult> detail(String userId) =>
      _client.get('/system/user/student/$userId');

  Future<ApiResult> update(Map<String, Object?> data) =>
      _client.put('/system/user', data: data);

  Future<ApiResult> resetPassword({
    required String userId,
    required String userType,
    required String password,
  }) {
    return _client.put(
      '/system/user/resetPwd',
      data: <String, Object?>{
        'userId': userId,
        'userType': userType,
        'password': password,
      },
    );
  }

  Future<ApiResult> reportStudent({
    required String schoolId,
    required String userId,
  }) {
    return _client.get(
      '/system/recordDetails/stuList',
      params: <String, Object?>{'schoolId': schoolId, 'userId': userId},
    );
  }

  Future<ApiResult> reportStatistics({
    required String schoolId,
    required String userId,
  }) {
    return _client.get(
      '/system/recordDetails/statistics',
      params: <String, Object?>{'schoolId': schoolId, 'userId': userId},
    );
  }

  Future<ApiResult> reportRecords({
    required String schoolId,
    required String userId,
    int pageNum = 1,
    int pageSize = 1000,
  }) {
    return _client.get(
      '/system/recordDetails/list',
      params: <String, Object?>{
        'schoolId': schoolId,
        'userId': userId,
        'pageNum': pageNum,
        'pageSize': pageSize,
      },
    );
  }

  Future<ApiResult> reportVolunteers(String userId) {
    return _client.get(
      '/activity/volunteer/myVolunteerActivitiyInfoBase',
      params: <String, Object?>{'studentId': userId},
    );
  }

  Future<ApiResult> reportCreditStandard(String userId) {
    return _client.get(
      '/system/credit/standards',
      params: <String, Object?>{'userId': userId},
    );
  }

  Future<ApiResult> reportPrizeApplies(String userId) {
    return _client.get(
      '/prizemanage/apply/list',
      params: <String, Object?>{'userId': userId},
    );
  }
}

final Provider<AdminStudentApi> adminStudentApiProvider =
    Provider<AdminStudentApi>((Ref ref) {
      return AdminStudentApi(ref.watch(apiClientProvider));
    });
