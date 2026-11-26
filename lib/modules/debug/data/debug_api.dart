import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers/app_providers.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_result.dart';

/// Raw debug requests: never throws on business codes, only on transport errors.
class DebugApi {
  DebugApi(this._client);

  final ApiClient _client;

  Future<ApiResult> probeCaptcha() =>
      _client.get('/captchaImage', isToken: false, timeout: 20000);

  Future<ApiResult> probeInfo() => _client.get('/getInfo');

  Future<ApiResult> send({
    required String method,
    required String path,
    Object? data,
  }) {
    if (method == 'post') {
      return _client.post(path, data: data);
    }
    return _client.get(
      path,
      params: data is Map ? data.cast<String, Object?>() : null,
    );
  }
}

final Provider<DebugApi> debugApiProvider = Provider<DebugApi>(
  (Ref ref) => DebugApi(ref.watch(apiClientProvider)),
);
