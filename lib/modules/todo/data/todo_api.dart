import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers/app_providers.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_result.dart';

class TodoListConfig {
  TodoListConfig._();

  static const int pageSize = 10;
}

class TodoApi {
  TodoApi(this._client);

  final ApiClient _client;

  Future<ApiResult> listTodo({
    required int pageNum,
    required int messageStatus,
    String? messageTitle,
  }) {
    return _client.get(
      '/message/message/todolistApp',
      params: <String, Object?>{
        'pageSize': TodoListConfig.pageSize,
        'pageNum': pageNum,
        'platform': 1,
        'messageStatus': messageStatus,
        'messageTitle': messageTitle,
      },
    );
  }

  Future<ApiResult> audit({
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
}

final Provider<TodoApi> todoApiProvider = Provider<TodoApi>(
  (Ref ref) => TodoApi(ref.watch(apiClientProvider)),
);
