import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_result.dart';
import '../domain/activity_models.dart';

class ActivityListConfig {
  ActivityListConfig._();

  static const int pageSize = 10;

  /// Pull one extra page when a batch yields fewer own-org rows than this.
  static const int minBatchItems = 3;
}

class ActivityApi {
  ActivityApi(this._client);

  final ApiClient _client;

  Future<ApiResult> listActivities({
    required ActivityTab tab,
    required int pageNum,
    required String userId,
    String activityName = '',
  }) {
    // The official console filters by activityName on the same endpoints, so
    // the search does not have to page through every row locally.
    final Map<String, Object?> filter = <String, Object?>{
      if (activityName.isNotEmpty) 'activityName': activityName,
    };
    if (tab == ActivityTab.volunteer) {
      return _client.get(
        '/activity/volunteer/myActivitiyInfoByStudent',
        params: <String, Object?>{
          'pageSize': ActivityListConfig.pageSize,
          'pageNum': pageNum,
          'type': 1,
          'userId': userId,
          ...filter,
        },
      );
    }
    return _client.get(
      '/activity/activityInfo/myActivitiyInfoByStudent',
      params: <String, Object?>{
        'pageSize': ActivityListConfig.pageSize,
        'pageNum': pageNum,
        'type': 1,
        ...filter,
      },
    );
  }

  Future<ApiResult> detail({
    required ActivityTab tab,
    required String activityId,
  }) {
    final String path = tab == ActivityTab.volunteer
        ? '/activity/volunteer/$activityId'
        : '/activity/activityInfo/$activityId';
    return _client.get(path);
  }

  Future<ApiResult> signFlagChange({
    required String activityId,
    required String signFlag,
    required String signOutFlag,
  }) {
    return _client.post(
      '/activity/activityInfo/signFlagChange',
      data: <String, Object?>{
        'activityId': activityId,
        'signFlag': signFlag,
        'signOutFlag': signOutFlag,
      },
    );
  }

  Future<ApiResult> signQrCode(String activityId) {
    return _client.get('/activitiy/sign/qrCode/$activityId');
  }

  Future<ApiResult> listMembers(String activityId) {
    return _client.get(
      '/activity/member/performanceListForApp',
      params: <String, Object?>{
        'activityId': activityId,
        'signFlag': '',
        'userName': '',
      },
    );
  }

  Future<ApiResult> countersign({
    required String activityId,
    required String signType,
    required List<String> studentIds,
  }) {
    return _client.post(
      '/activitiy/sign/countersign',
      data: <String, Object?>{
        'activityId': activityId,
        'signMode': '1',
        'signType': signType,
        'studentIds': studentIds,
        'signFlag': 1,
      },
    );
  }

  Future<ApiResult> insertMembers({
    required String activityId,
    required List<Map<String, Object?>> list,
  }) {
    return _client.post(
      '/activity/member/insertByList',
      data: <String, Object?>{'activityId': activityId, 'list': list},
    );
  }

  Future<ApiResult> deleteMember({
    required String activityId,
    required String userId,
  }) {
    return _client.delete(
      '/activity/member/$userId/$activityId',
      params: <String, Object?>{'amount': ''},
    );
  }

  Future<ApiResult> searchStudents({
    required String schoolId,
    required String nameOrNo,
  }) {
    return _client.post(
      '/qualityexpansion/blacklist/studentList',
      data: <String, Object?>{
        'schoolId': schoolId,
        'nameOrNo': nameOrNo,
        'userType': 1,
      },
    );
  }

  Future<ApiResult> listSignupTodos({
    required int pageNum,
    required int pageSize,
  }) {
    return _client.get(
      '/message/message/todolistApp',
      params: <String, Object?>{
        'pageSize': pageSize,
        'pageNum': pageNum,
        'platform': 1,
        'messageStatus': 0,
        'messageTitle': '活动单人报名',
      },
    );
  }

  Future<ApiResult> auditInfo({
    required List<String> ids,
    required int auditStatus,
  }) {
    return _client.post(
      '/audit/auditInfo/audit',
      data: <String, Object?>{
        'ids': ids,
        'auditStatus': auditStatus,
        'auditOption': '',
      },
    );
  }

  /// Uploads one attachment as multipart, so it skips request encryption.
  Future<ApiResult> uploadAttachment({
    required String fileName,
    String? filePath,
    Uint8List? bytes,
  }) async {
    final MultipartFile part = bytes != null
        ? MultipartFile.fromBytes(bytes, filename: fileName)
        : await MultipartFile.fromFile(filePath!, filename: fileName);
    final FormData form = FormData.fromMap(<String, Object?>{'file': part});
    return _client.post(
      '/system/oss/upload',
      data: form,
      skipCrypto: true,
      timeout: 120000,
    );
  }

  /// Recycles an uploaded attachment that was never submitted.
  Future<ApiResult> deleteAttachment(String ossId) {
    return _client.delete('/system/oss/$ossId');
  }

  Future<ApiResult> listOssByIds(List<String> ossIds) {
    return _client.get('/system/oss/listByIds/${ossIds.join(',')}');
  }

  Future<ApiResult> listTeams() {
    return _client.get(
      '/system/team/list',
      params: <String, Object?>{'pageSize': 9999, 'pageNum': 1},
    );
  }

  Future<ApiResult> listClassifies(String schoolId) {
    return _client.get(
      '/system/classify/list/all',
      params: <String, Object?>{'schoolId': schoolId},
    );
  }

  Future<ApiResult> listActivityProcesses(
    String schoolId, {
    required String proType,
    String? status,
    int? opeType,
  }) {
    return _client.get(
      '/system/definition/definitionList',
      params: <String, Object?>{
        'schoolId': schoolId,
        'proType': proType,
        if (status != null) 'status': status,
        if (opeType != null) 'opeType': opeType,
      },
    );
  }

  /// Organisations the user belongs to; used as the cultural host options so
  /// only the reader's own organisations can be picked.
  Future<ApiResult> listOwnDepartments({
    required String userId,
    required String schoolId,
  }) {
    return _client.get(
      '/system/deptApply/list',
      params: <String, Object?>{
        'pageSize': 9999,
        'pageNum': 1,
        'schoolId': schoolId,
        'userId': userId,
        'operType': '6',
        'status': '1',
      },
    );
  }

  Future<ApiResult> searchUsers({
    required String schoolId,
    required String userName,
  }) {
    return _client.get(
      '/system/user/getPageUserList',
      params: <String, Object?>{
        'schoolId': schoolId,
        'userName': userName,
        'pageNum': 1,
        'pageSize': 20,
      },
    );
  }

  Future<ApiResult> searchTeachers({
    required String schoolId,
    required String nameOrNo,
  }) {
    return _client.post(
      '/qualityexpansion/blacklist/studentList',
      data: <String, Object?>{
        'schoolId': schoolId,
        'nameOrNo': nameOrNo,
        'userType': 0,
      },
    );
  }

  Future<ApiResult> createVolunteerActivity(Map<String, Object?> data) {
    return _client.post('/activity/volunteer', data: data);
  }

  Future<ApiResult> createCulturalActivity(Map<String, Object?> data) {
    return _client.post('/activity/activityInfo', data: data);
  }

  Future<ApiResult> updateVolunteerActivity(Map<String, Object?> data) {
    return _client.put('/activity/volunteer', data: data);
  }

  Future<ApiResult> updateCulturalActivity(Map<String, Object?> data) {
    return _client.put('/activity/activityInfo', data: data);
  }

  Future<ApiResult> cancelActivity(String activityId, {String reason = ''}) {
    return _client.get(
      '/activity/activityInfo/activityCancellation',
      params: <String, Object?>{'activityId': activityId, 'reason': reason},
    );
  }

  Future<ApiResult> finishActivity({
    required String activityId,
    required num fund,
    required String reportContent,
    required List<String> attachmentIds,
  }) {
    return _client.post(
      '/activity/activityInfo/finish',
      data: <String, Object?>{
        'activityId': activityId,
        'fund': fund,
        'reportContent': reportContent,
        'reportAttchment': attachmentIds.join(','),
      },
    );
  }

  /// Resubmits the finish report after the previous one was rejected.
  Future<ApiResult> reApplyFinishActivity({
    required String activityId,
    required num fund,
    required String reportContent,
    required List<String> attachmentIds,
  }) {
    return _client.post(
      '/activity/activityInfo/reApplyFinishActivity',
      data: <String, Object?>{
        'activityId': activityId,
        'fund': fund,
        'reportContent': reportContent,
        'reportAttchment': attachmentIds.join(','),
      },
    );
  }
}
