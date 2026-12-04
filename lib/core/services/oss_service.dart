import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers/app_providers.dart';
import '../network/api_client.dart';
import '../network/api_result.dart';
import '../utils/json_read.dart';

/// Resolves OSS file ids to their public URLs.
class OssService {
  OssService(this._client);

  final ApiClient _client;

  /// Batch lookup; ids without a returned URL are absent from the result.
  Future<Map<String, String>> resolveUrls(List<String> ossIds) async {
    final List<String> ids = ossIds
        .where((String id) => id.isNotEmpty)
        .toSet()
        .toList(growable: false);
    if (ids.isEmpty) return const <String, String>{};

    final ApiResult result = await _client.get(
      '/system/oss/listByIds/${ids.join(',')}',
    );
    result.ensureSuccess();

    final Map<String, String> urls = <String, String>{};
    final Object? payload = result.payload;
    if (payload is List) {
      for (final Object? item in payload) {
        if (item is! Map) continue;
        final String ossId = jsonText(item['ossId']);
        final String url = jsonText(item['url']);
        if (ossId.isNotEmpty && url.isNotEmpty) urls[ossId] = url;
      }
    }
    return urls;
  }
}

final Provider<OssService> ossServiceProvider = Provider<OssService>(
  (Ref ref) => OssService(ref.watch(apiClientProvider)),
);
