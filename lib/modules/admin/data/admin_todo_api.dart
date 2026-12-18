import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers/app_providers.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_result.dart';

class AdminTodoApi {
  AdminTodoApi(this._client);

  final ApiClient _client;

  Future<ApiResult> list({
    int pageNum = 1,
    int pageSize = 10,
    String businessName = '',
    String initiatorUserName = '',
    String businessTypeCode = '',
    String operationTypeCode = '',
    String auditResult = '',
    String initiatorBeginTime = '',
    String initiatorEndTime = '',
  }) {
    return _client.get(
      '/audit/auditInfo/list',
      params: <String, Object?>{
        'pageNum': pageNum,
        'pageSize': pageSize,
        'businessName': businessName,
        'initiatorUserName': initiatorUserName,
        'businessTypeCode': businessTypeCode,
        'operationTypeCode': operationTypeCode,
        'auditResult': auditResult,
        'initiatorBeginTime': initiatorBeginTime,
        'initiatorEndTime': initiatorEndTime,
        'platform': '0',
        'value': '',
      },
    );
  }

  Future<ApiResult> businessTypeTree() =>
      _client.get('/audit/auditInfo/getBusinessTypeTree');

  Future<ApiResult> audit({
    required List<String> ids,
    required String auditStatus,
    String auditOption = '',
  }) {
    return _client.post(
      '/audit/auditInfo/audit',
      data: <String, Object?>{
        'ids': ids,
        'auditStatus': auditStatus,
        'auditOption': auditOption,
      },
    );
  }

  Future<ApiResult> trajectory(String auditId) {
    return _client.get(
      '/audit/auditNode/queryAuditTrajectory',
      params: <String, Object?>{'auditId': auditId},
    );
  }

  Future<ApiResult> listOssByIds(List<String> ossIds) => _client.get(
    '/system/oss/listByIds/${ossIds.join(',')}',
  );
}

final Provider<AdminTodoApi> adminTodoApiProvider = Provider<AdminTodoApi>((
  Ref ref,
) {
  return AdminTodoApi(ref.watch(apiClientProvider));
});
