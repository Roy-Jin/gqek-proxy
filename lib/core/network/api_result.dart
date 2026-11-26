import 'api_exception.dart';

/// Mirrors the axios/fetch result envelope used by the Vue3 client.
class ApiResult {
  const ApiResult({
    required this.ok,
    required this.status,
    required this.headers,
    required this.data,
    required this.raw,
  });

  final bool ok;
  final int status;
  final Map<String, String> headers;
  final Object? data;
  final String raw;

  int? get code {
    final Object? body = data;
    if (body is Map) {
      final Object? value = body['code'];
      if (value is int) return value;
      return int.tryParse('${value ?? ''}');
    }
    return null;
  }

  String get message {
    final Object? body = data;
    if (body is Map) {
      final Object? value = body['msg'] ?? body['message'];
      if (value != null) return '$value';
    }
    return '';
  }

  bool get isSuccess => code == 200;

  Map<String, dynamic>? get map {
    final Object? body = data;
    return body is Map ? body.cast<String, dynamic>() : null;
  }

  /// `body.data` of the API envelope.
  Object? get payload => map?['data'];

  /// Rows of a paged envelope; empty when the server returns none.
  List<Map<String, dynamic>> get rows {
    final Object? value = map?['rows'];
    if (value is! List) return const <Map<String, dynamic>>[];
    return value
        .whereType<Map>()
        .map((Map item) => item.cast<String, dynamic>())
        .toList(growable: false);
  }

  int get total {
    final Object? value = map?['total'];
    if (value is num) return value.toInt();
    return int.tryParse('${value ?? ''}') ?? 0;
  }

  /// Throws [ApiException] unless the business code is 200.
  void ensureSuccess() {
    if (code == 200) return;
    final String text = message;
    throw ApiException(text.isNotEmpty ? text : '请求失败（${code ?? '未知'}）');
  }
}
