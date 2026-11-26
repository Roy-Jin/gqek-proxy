import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers/app_providers.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/api_result.dart';
import '../domain/team_info.dart';

class AboutApi {
  AboutApi(this._client);

  final ApiClient _client;

  /// GET /system/team/list — the first row is the signed-in user's team.
  Future<TeamInfo?> fetchTeam() async {
    final ApiResult result = await _client.get(
      '/system/team/list',
      params: <String, Object?>{'pageSize': 10, 'pageNum': 1},
    );
    final int? code = result.code;
    if (code != 200) {
      throw ApiException(
        result.message.isNotEmpty ? result.message : '请求失败（${code ?? '未知'}）',
      );
    }
    final List<Map<String, dynamic>> rows = result.rows;
    if (rows.isEmpty) return null;
    return TeamInfo.fromJson(rows.first);
  }
}

final Provider<AboutApi> aboutApiProvider = Provider<AboutApi>(
  (Ref ref) => AboutApi(ref.watch(apiClientProvider)),
);
