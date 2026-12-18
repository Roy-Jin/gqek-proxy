import 'dart:async';

import 'package:dio/dio.dart';

import '../config/app_config.dart';
import '../utils/network_status.dart';
import 'api_exception.dart';
import 'api_result.dart';
import 'crypto_interceptor.dart';

/// Per-request base URL override; consumed before the crypto interceptor.
const String apiBaseUrlExtra = 'gqek.api.baseUrl';

class _BaseUrlInterceptor extends Interceptor {
  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final Object? override = options.extra[apiBaseUrlExtra];
    if (override is String && override.isNotEmpty) {
      options.baseUrl = override;
    }
    handler.next(options);
  }
}

/// Dio wrapper that reproduces the Vue3 client semantics.
class ApiClient {
  ApiClient({
    String baseUrl = AppConfig.apiBaseUrl,
    String Function()? baseUrlResolver,
    required String? Function() tokenResolver,
    required void Function(String token) onUnauthorized,
    Dio? dio,
  }) : _dio =
           dio ??
           Dio(
             BaseOptions(
               baseUrl: baseUrl,
               connectTimeout: const Duration(milliseconds: 30000),
               sendTimeout: const Duration(milliseconds: 30000),
               receiveTimeout: const Duration(milliseconds: 30000),
               responseType: ResponseType.plain,
               validateStatus: (int? _) => true,
             ),
           ),
       _baseUrlResolver = baseUrlResolver ?? (() => baseUrl) {
    _dio.interceptors.add(_BaseUrlInterceptor());
    _dio.interceptors.add(
      CryptoInterceptor(
        resolveToken: tokenResolver,
        onUnauthorized: onUnauthorized,
      ),
    );
  }

  final Dio _dio;
  final String Function() _baseUrlResolver;

  String get _resolvedBaseUrl {
    final String base = _baseUrlResolver();
    return base.isEmpty ? AppConfig.apiBaseUrl : base;
  }

  Future<ApiResult> request(
    String url, {
    String method = 'get',
    Map<String, Object?>? params,
    Object? data,
    Map<String, String>? headers,
    bool isToken = true,
    bool? isEncrypt,
    String? token,
    int timeout = 30000,
    int timestampDifference = 0,
    bool skipCrypto = false,
    String? baseUrl,
  }) async {
    // Only reads are retried; replaying writes could duplicate side effects.
    final bool canRetry = method.toLowerCase() == 'get';

    Future<ApiResult> attempt() async {
      try {
        final Response<dynamic> response = await _send(
          url,
          method: method,
          params: params,
          data: data,
          headers: headers,
          isToken: isToken,
          isEncrypt: isEncrypt,
          token: token,
          timeout: timeout,
          timestampDifference: timestampDifference,
          skipCrypto: skipCrypto,
          baseUrl: baseUrl,
        );
        return _toResult(response);
      } on TimeoutException {
        throw ApiException('系统接口请求超时', kind: ApiErrorKind.timeout);
      } on DioException catch (error) {
        final Object? inner = error.error;
        if (inner is ApiException) throw inner;
        throw ApiException.fromDio(
          error,
          offline: await NetworkStatus.isOffline(),
        );
      }
    }

    for (int attemptIndex = 0; attemptIndex < 2; attemptIndex++) {
      try {
        final ApiResult result = await attempt();
        // A missing envelope means the gateway returned something unusable.
        final bool unknownEnvelope = result.code == null;
        if (!canRetry || !unknownEnvelope || attemptIndex == 1) {
          return result;
        }
      } on ApiException catch (error) {
        final bool retryable =
            canRetry &&
            error.kind == ApiErrorKind.transport &&
            attemptIndex == 0;
        if (!retryable) rethrow;
      }
      // Short pause so a transient failure has a chance to clear.
      await Future<void>.delayed(const Duration(milliseconds: 300));
    }
    throw ApiException('请求失败（未知）');
  }

  Future<Response<dynamic>> _send(
    String url, {
    required String method,
    Map<String, Object?>? params,
    Object? data,
    Map<String, String>? headers,
    required bool isToken,
    bool? isEncrypt,
    String? token,
    required int timeout,
    required int timestampDifference,
    bool skipCrypto = false,
    String? baseUrl,
  }) {
    final String resolvedBase = baseUrl == null || baseUrl.isEmpty
        ? _resolvedBaseUrl
        : baseUrl;
    return _dio
        .request<dynamic>(
          url,
          data: data,
          queryParameters: params,
          options: Options(
            method: method.toUpperCase(),
            headers: headers,
            responseType: ResponseType.plain,
            sendTimeout: Duration(milliseconds: timeout),
            receiveTimeout: Duration(milliseconds: timeout),
            validateStatus: (int? _) => true,
            extra: <String, Object?>{
              apiBaseUrlExtra: resolvedBase,
              CryptoInterceptor.metaExtra: CryptoMeta(
                isToken: isToken,
                isEncrypt: isEncrypt,
                token: token,
                timestampDifference: timestampDifference,
                skipCrypto: skipCrypto,
              ),
            },
          ),
        )
        .timeout(Duration(milliseconds: timeout + 1000));
  }

  ApiResult _toResult(Response<dynamic> response) {
    final int status = response.statusCode ?? 0;
    return ApiResult(
      ok: status >= 200 && status < 300,
      status: status,
      headers: flattenHeaders(response.headers.map),
      data: response.data,
      raw: '${response.extra[CryptoInterceptor.rawExtra] ?? ''}',
    );
  }

  Future<ApiResult> get(
    String url, {
    Map<String, Object?>? params,
    Map<String, String>? headers,
    bool isToken = true,
    bool? isEncrypt,
    String? token,
    int timeout = 30000,
    int timestampDifference = 0,
    String? baseUrl,
  }) {
    return request(
      url,
      params: params,
      headers: headers,
      isToken: isToken,
      isEncrypt: isEncrypt,
      token: token,
      timeout: timeout,
      timestampDifference: timestampDifference,
      baseUrl: baseUrl,
    );
  }

  Future<ApiResult> post(
    String url, {
    Object? data,
    Map<String, Object?>? params,
    Map<String, String>? headers,
    bool isToken = true,
    bool? isEncrypt,
    String? token,
    int timeout = 30000,
    int timestampDifference = 0,
    bool skipCrypto = false,
    String? baseUrl,
  }) {
    return request(
      url,
      method: 'post',
      data: data,
      params: params,
      headers: headers,
      isToken: isToken,
      isEncrypt: isEncrypt,
      token: token,
      timeout: timeout,
      timestampDifference: timestampDifference,
      skipCrypto: skipCrypto,
      baseUrl: baseUrl,
    );
  }

  Future<ApiResult> put(
    String url, {
    Object? data,
    Map<String, Object?>? params,
    Map<String, String>? headers,
    bool isToken = true,
    bool? isEncrypt,
    String? token,
    int timeout = 30000,
    int timestampDifference = 0,
    String? baseUrl,
  }) {
    return request(
      url,
      method: 'put',
      data: data,
      params: params,
      headers: headers,
      isToken: isToken,
      isEncrypt: isEncrypt,
      token: token,
      timeout: timeout,
      timestampDifference: timestampDifference,
      baseUrl: baseUrl,
    );
  }

  Future<ApiResult> delete(
    String url, {
    Object? data,
    Map<String, Object?>? params,
    Map<String, String>? headers,
    bool isToken = true,
    bool? isEncrypt,
    String? token,
    int timeout = 30000,
    int timestampDifference = 0,
    String? baseUrl,
  }) {
    return request(
      url,
      method: 'delete',
      data: data,
      params: params,
      headers: headers,
      isToken: isToken,
      isEncrypt: isEncrypt,
      token: token,
      timeout: timeout,
      timestampDifference: timestampDifference,
      baseUrl: baseUrl,
    );
  }
}
