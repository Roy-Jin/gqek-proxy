import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers/app_providers.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_result.dart';

class AdminActivityApi {
  AdminActivityApi(this._client);

  final ApiClient _client;

  Future<ApiResult> listActivities({
    required bool volunteer,
    int pageNum = 1,
    int pageSize = 10,
    String activityName = '',
    String status = '',
    String studentId = '',
    String activityClassifyId = '',
    String undertakeId = '',
    String scoreFlag = '',
    String historyFlag = '',
    String processId = '',
    String startTime = '',
    String endTime = '',
    int schoolTypeList = 1,
  }) {
    final String path = volunteer
        ? '/activity/volunteer/list'
        : '/activity/activityInfo/list';
    return _client.get(
      path,
      params: <String, Object?>{
        'pageNum': pageNum,
        'pageSize': pageSize,
        'activityName': activityName,
        'status': status,
        'studentId': studentId,
        'schoolTypeList': schoolTypeList,
        if (activityClassifyId.isNotEmpty)
          'activityClassifyId': activityClassifyId,
        if (undertakeId.isNotEmpty) 'undertakeId': undertakeId,
        if (scoreFlag.isNotEmpty) 'scoreFlag': scoreFlag,
        if (historyFlag.isNotEmpty) 'historyFlag': historyFlag,
        if (processId.isNotEmpty) 'processId': processId,
        if (startTime.isNotEmpty) 'activityStartTime': startTime,
        if (endTime.isNotEmpty) 'activityEndTime': endTime,
      },
    );
  }

  Future<ApiResult> listDrafts() =>
      _client.get('/activity/activityInfo/myActivitiyInfoByDraft');

  Future<ApiResult> createQualityActivity(Map<String, Object?> data) =>
      _client.post('/activity/activityInfo', data: data);

  Future<ApiResult> updateQualityActivity(Map<String, Object?> data) =>
      _client.put('/activity/activityInfo', data: data);

  Future<ApiResult> createVolunteerActivity(Map<String, Object?> data) =>
      _client.post('/activity/volunteer', data: data);

  Future<ApiResult> updateVolunteerActivity(Map<String, Object?> data) =>
      _client.put('/activity/volunteer', data: data);

  Future<ApiResult> detail({
    required bool volunteer,
    required String activityId,
  }) {
    final String path = volunteer
        ? '/activity/volunteer/$activityId'
        : '/activity/activityInfo/$activityId';
    return _client.get(path);
  }

  Future<ApiResult> cancelActivity({
    required bool volunteer,
    required String activityId,
    required String reason,
  }) {
    final String path = volunteer
        ? '/activity/volunteer/activityCancellation'
        : '/activity/activityInfo/activityCancellation';
    return _client.get(
      path,
      params: <String, Object?>{'activityId': activityId, 'reason': reason},
    );
  }

  Future<ApiResult> deleteActivity({
    required bool volunteer,
    required String activityId,
  }) {
    final String path = volunteer
        ? '/activity/volunteer/$activityId'
        : '/activity/activityInfo/$activityId';
    return _client.delete(path);
  }

  Future<ApiResult> toggleSuggest(String activityId) =>
      _client.get('/activity/activityInfo/suggest/$activityId');

  Future<ApiResult> audit({
    required String auditId,
    required String auditStatus,
    String auditOption = '',
  }) {
    return _client.post(
      '/audit/auditInfo/audit',
      data: <String, Object?>{
        'ids': <String>[auditId],
        'auditStatus': auditStatus,
        'auditOption': auditOption,
      },
    );
  }

  Future<ApiResult> submitFinishReport({
    required bool reApply,
    required String activityId,
    required String fund,
    required String reportContent,
    required List<String> attachmentIds,
    String? activityAvatar,
  }) {
    final String path = reApply
        ? '/activity/activityInfo/reApplyFinishActivity'
        : '/activity/activityInfo/finish';
    return _client.post(
      path,
      data: <String, Object?>{
        'activityId': activityId,
        'fund': fund,
        'reportContent': reportContent,
        'reportAttchment': attachmentIds.join(','),
      },
    );
  }

  Future<ApiResult> processTrajectory({
    required String activityId,
    required int type,
  }) {
    return _client.get(
      '/activity/activityInfo/getProcessByActivityId',
      params: <String, Object?>{'activityId': activityId, 'type': type},
    );
  }

  Future<ApiResult> listMembers({
    required String activityId,
    int pageNum = 1,
    int pageSize = 10,
    String status = '',
    String studentName = '',
  }) {
    return _client.get(
      '/activity/member/getApplicationList',
      params: <String, Object?>{
        'pageNum': pageNum,
        'pageSize': pageSize,
        'status': status,
        'studentName': studentName,
        'activityId': activityId,
      },
    );
  }

  Future<ApiResult> listTeamMembers({
    required String activityId,
    int pageNum = 1,
    int pageSize = 10,
    String status = '',
    String studentName = '',
  }) {
    return _client.get(
      '/activity/member/getTeamApplicationList',
      params: <String, Object?>{
        'pageNum': pageNum,
        'pageSize': pageSize,
        'status': status,
        'studentName': studentName,
        'activityId': activityId,
      },
    );
  }

  Future<ApiResult> listTeamMemberDetail({
    required String teamId,
    required String activityId,
  }) {
    return _client.get(
      '/system/teamMember/listByActivityId',
      params: <String, Object?>{'teamId': teamId, 'activityId': activityId},
    );
  }

  Future<ApiResult> deleteMember({
    required String studentId,
    required String activityId,
    String amount = '',
  }) {
    return _client.delete(
      '/activity/member/$studentId/$activityId',
      params: <String, Object?>{'amount': amount},
    );
  }

  Future<ApiResult> deleteMembersBatch({
    required String activityId,
    required List<String> memberIds,
  }) {
    return _client.delete(
      '/activity/member/delete/${memberIds.join(',')}/$activityId',
    );
  }

  Future<ApiResult> deleteTeamApplication({
    required String activityId,
    required String teamId,
  }) {
    return _client.delete(
      '/activity/member/deleteApplicationByTeamId/$activityId/$teamId',
    );
  }

  Future<ApiResult> deleteTeamStudents({
    required String teamId,
    required String activityId,
    required List<String> studentIds,
  }) {
    return _client.delete(
      '/activity/member/deleteApplicationByStudentId',
      data: <String, Object?>{
        'teamId': teamId,
        'studentIds': studentIds,
        'activityId': activityId,
      },
    );
  }

  Future<ApiResult> listDeletedMembers({
    required String activityId,
    int pageNum = 1,
    int pageSize = 10,
    String studentName = '',
  }) {
    return _client.get(
      '/activity/member/listDeleted',
      params: <String, Object?>{
        'pageNum': pageNum,
        'pageSize': pageSize,
        'studentName': studentName,
        'activityId': activityId,
      },
    );
  }

  Future<ApiResult> recoverMember({
    required String activityId,
    required String studentId,
  }) {
    return _client.get(
      '/activity/member/recover',
      params: <String, Object?>{
        'activityId': activityId,
        'studentId': studentId,
      },
    );
  }

  Future<ApiResult> deleteAllMembersAndDeduct(String activityId) {
    return _client.delete(
      '/activity/member/deleteAllMemberAndDeductCredits',
      params: <String, Object?>{'activityId': activityId},
    );
  }

  Future<ApiResult> deleteMembersAndDeduct({
    required String activityId,
    required List<String> memberIds,
  }) {
    return _client.delete(
      '/activity/member/deleteMemberAndDeductCredits',
      data: <String, Object?>{
        'activityId': activityId,
        'memberIds': memberIds,
      },
    );
  }

  Future<ApiResult> updateMemberCredits({
    required String activityId,
    required String userId,
    required String schoolScore,
  }) {
    return _client.put(
      '/activity/member/updateMemberCredits',
      data: <String, Object?>{
        'activityId': activityId,
        'userId': userId,
        'schoolScore': schoolScore,
      },
    );
  }

  Future<ApiResult> performanceList({
    required String activityId,
    required String schoolId,
    int pageNum = 1,
    int pageSize = 10,
    String signFlag = '',
    String studentIdentity = '',
    String jobFlag = '',
    String userName = '',
  }) {
    return _client.get(
      '/activity/member/performanceList',
      params: <String, Object?>{
        'signFlag': signFlag,
        'studentIdentity': studentIdentity,
        'schoolId': schoolId,
        'jobFlag': jobFlag,
        'userName': userName,
        'pageSize': pageSize,
        'pageNum': pageNum,
        'activityId': activityId,
      },
    );
  }

  Future<ApiResult> signInfo(String activityId) =>
      _client.get('/activitiy/sign/signInfo/$activityId');

  Future<ApiResult> signList({
    required String studentId,
    required String activityId,
  }) {
    return _client.get(
      '/activitiy/sign/list',
      params: <String, Object?>{'studentId': studentId, 'activityId': activityId},
    );
  }

  Future<ApiResult> taskList({
    required String studentId,
    required String activityId,
  }) {
    return _client.get(
      '/activity/taskInfo/list',
      params: <String, Object?>{'studentId': studentId, 'activityId': activityId},
    );
  }

  Future<ApiResult> confirmCreditHours(String activityId) {
    return _client.post(
      '/activity/activityInfo/creditHourConfirmation',
      params: <String, Object?>{'activityId': activityId},
    );
  }

  Future<ApiResult> shiftHours({
    required String activityId,
    required String activityClassifyId,
    required String normalScore,
    required String coordinatorScore,
    required String administratorScore,
  }) {
    return _client.post(
      '/activity/activityInfo/shiftOfHours',
      data: <String, Object?>{
        'activityId': activityId,
        'activityClassifyId': activityClassifyId,
        'normalScore': normalScore,
        'coordinatorScore': coordinatorScore,
        'administratorScore': administratorScore,
        'type': '2',
      },
    );
  }

  Future<ApiResult> updateClassHour({
    required String activityId,
    required List<String> studentIds,
    required String score,
  }) {
    return _client.post(
      '/activity/member/updateClassHour',
      data: <String, Object?>{
        'activityId': activityId,
        'studentIds': studentIds,
        'score': score,
      },
    );
  }

  Future<ApiResult> memberDetail(String memberId) =>
      _client.get('/activity/member/$memberId');

  Future<ApiResult> finishReport(String activityId) {
    return _client.get(
      '/activity/finishReport/queryByActivityId',
      params: <String, Object?>{'activityId': activityId},
    );
  }

  Future<ApiResult> evaluateList(String activityId) {
    return _client.get(
      '/activity/evaluate/list',
      params: <String, Object?>{'activityId': activityId},
    );
  }

  Future<ApiResult> evaluateScore(String activityId) =>
      _client.get('/activity/evaluate/score/$activityId');

  Future<ApiResult> addMember({
    required String activityId,
    required String userId,
    String addScore = '',
  }) {
    return _client.get(
      '/activity/member',
      params: <String, Object?>{
        'activityId': activityId,
        'userId': userId,
        if (addScore.isNotEmpty) 'addScore': addScore,
      },
    );
  }

  Future<ApiResult> listOssByIds(List<String> ossIds) => _client.get(
    '/system/oss/listByIds/${ossIds.join(',')}',
  );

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
}

final Provider<AdminActivityApi> adminActivityApiProvider =
    Provider<AdminActivityApi>((Ref ref) {
      return AdminActivityApi(ref.watch(apiClientProvider));
    });
