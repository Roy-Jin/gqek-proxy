import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers/app_providers.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/api_result.dart';
import '../../../core/utils/json_read.dart';
import '../domain/org_info.dart';
import '../domain/team_info.dart';

class AboutApi {
  AboutApi(this._client);

  final ApiClient _client;

  /// GET /system/team/list — every team the signed-in user belongs to.
  Future<List<TeamInfo>> fetchTeams() async {
    final ApiResult result = await _client.get(
      '/system/team/list',
      params: <String, Object?>{'pageSize': 9999, 'pageNum': 1},
    );
    final int? code = result.code;
    if (code != 200) {
      throw ApiException(
        result.message.isNotEmpty ? result.message : '请求失败（${code ?? '未知'}）',
      );
    }
    return result.rows
        .map(TeamInfo.fromJson)
        .where((TeamInfo team) => team.teamId.isNotEmpty)
        .toList(growable: false);
  }

  /// GET /system/deptApply/list — every organisation the user belongs to.
  Future<List<OrgInfo>> fetchMyOrgs({
    required String userId,
    required String schoolId,
  }) async {
    final ApiResult result = await _client.get(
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
    result.ensureSuccess();
    final Object? payload = result.payload;
    final List<Map<String, dynamic>> rows = payload is List
        ? payload
              .whereType<Map>()
              .map((Map item) => item.cast<String, dynamic>())
              .toList(growable: false)
        : result.rows;
    return rows
        .map(OrgInfo.fromJson)
        .where((OrgInfo org) => org.deptId.isNotEmpty)
        .toList(growable: false);
  }

  /// Resolves an OSS file id, such as the profile avatar, to its URL.
  Future<String> ossFileUrl(String ossId) async {
    final ApiResult result = await _client.get('/system/oss/listByIds/$ossId');
    result.ensureSuccess();
    final Object? payload = result.payload;
    if (payload is List) {
      for (final Object? item in payload) {
        if (item is Map) {
          final String url = jsonText(item['url']);
          if (url.isNotEmpty) return url;
        }
      }
    }
    return '';
  }
}

final Provider<AboutApi> aboutApiProvider = Provider<AboutApi>(
  (Ref ref) => AboutApi(ref.watch(apiClientProvider)),
);
