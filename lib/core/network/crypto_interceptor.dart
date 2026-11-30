import 'package:dio/dio.dart';

import '../crypto/crypto_service.dart';
import '../utils/app_logger.dart';
import 'request_crypto.dart';

/// Per-request switches that mirror the Vue3 `RequestOptions`.
class CryptoMeta {
  const CryptoMeta({
    this.isToken = true,
    this.isEncrypt,
    this.timestampDifference = 0,
    this.token,
    this.skipCrypto = false,
  });

  final bool isToken;

  /// `null` means encrypt (same as the original `typeof isEncrypt === "undefined"`).
  final bool? isEncrypt;
  final int timestampDifference;
  final String? token;

  /// Multipart uploads cannot be serialized or encrypted; they still carry the
  /// token and a signature.
  final bool skipCrypto;
}

/// Port of the axios request interceptor: encrypts payloads, signs and decrypts responses.
class CryptoInterceptor extends Interceptor {
  CryptoInterceptor({required this.resolveToken, required this.onUnauthorized});

  final String? Function() resolveToken;
  final void Function(String token) onUnauthorized;

  static const String metaExtra = 'gqek.crypto.meta';
  static const String aesKeyExtra = 'gqek.crypto.aesKey';
  static const String usedTokenExtra = 'gqek.crypto.usedToken';
  static const String tokenFlagExtra = 'gqek.crypto.tokenFlag';
  static const String rawExtra = 'gqek.crypto.raw';

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    final CryptoMeta meta =
        (options.extra[metaExtra] as CryptoMeta?) ?? const CryptoMeta();
    final String? token = meta.token ?? resolveToken();
    final bool tokenFlag = meta.isToken;
    final bool needEncrypt = meta.isEncrypt != true;

    if (meta.skipCrypto) {
      if (tokenFlag && token != null && token.isNotEmpty) {
        options.headers['Authorization'] = 'Bearer $token';
      }
      // Multipart bodies cannot be encrypted, but the gateway still expects a
      // signature; the H5 client signs the empty object a FormData serializes to.
      final int timestamp =
          DateTime.now().millisecondsSinceEpoch - meta.timestampDifference;
      final String digest = CryptoService.md5(Uri.encodeComponent('{}'));
      options.headers['Signature'] = CryptoService.rsaEncrypt(
        '$digest|$timestamp',
      );
      AppLogger.instance.add(
        'http',
        '${options.method.toUpperCase()} ${options.path} (multipart)',
      );
      handler.next(options);
      return;
    }

    final Map<String, String> headers = <String, String>{};
    for (final MapEntry<String, dynamic> entry in options.headers.entries) {
      final Object? value = entry.value;
      if (value != null) headers[entry.key] = '$value';
    }

    final PreparedRequest prepared = await RequestCrypto.prepareAsync(
      url: options.path,
      method: options.method,
      params: options.queryParameters.isEmpty
          ? null
          : options.queryParameters.cast<String, Object?>(),
      data: options.data,
      headers: headers,
      tokenFlag: tokenFlag,
      needEncrypt: needEncrypt,
      token: token,
      timestampDifference: meta.timestampDifference,
    );

    options.path = prepared.url;
    options.queryParameters = <String, dynamic>{};
    options.data = prepared.body;
    options.headers
      ..clear()
      ..addAll(prepared.headers);
    options.extra[aesKeyExtra] = prepared.aesKey;
    options.extra[tokenFlagExtra] = tokenFlag;
    options.extra[usedTokenExtra] =
        tokenFlag && token != null && token.isNotEmpty ? token : null;

    AppLogger.instance.add(
      'http',
      '${options.method.toUpperCase()} ${prepared.url}',
    );

    handler.next(options);
  }

  @override
  Future<void> onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) async {
    final RequestOptions options = response.requestOptions;
    final String? aesKey = options.extra[aesKeyExtra] as String?;
    final String raw = response.data is String ? response.data as String : '';

    final Map<String, String> headers = <String, String>{};
    response.headers.forEach((String name, List<String> values) {
      headers[name.toLowerCase()] = values.join(', ');
    });

    final DecodedResponse decoded = await RequestCrypto.decodeAsync(
      raw,
      headers,
      aesKey,
    );

    response.data = decoded.data;
    response.extra[rawExtra] = decoded.raw;

    final int status = response.statusCode ?? 0;
    final Object? body = decoded.data;
    final Object? businessCode = body is Map
        ? (body['code'] ?? body['status'])
        : null;
    final String? usedToken = options.extra[usedTokenExtra] as String?;
    if (usedToken != null &&
        (status == 401 || '${businessCode ?? ''}' == '401')) {
      onUnauthorized(usedToken);
    }

    final Object? msg = body is Map ? body['msg'] : null;
    final Object? code = body is Map ? body['code'] : null;
    AppLogger.instance.add('body', 'code=$code msg=$msg');

    handler.next(response);
  }
}

Map<String, String> flattenHeaders(Map<String, List<String>> source) {
  final Map<String, String> out = <String, String>{};
  source.forEach((String name, List<String> values) {
    out[name.toLowerCase()] = values.join(', ');
  });
  return out;
}
