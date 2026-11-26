import 'package:dio/dio.dart';

class ApiException implements Exception {
  ApiException(this.message, {this.status, this.kind = ApiErrorKind.unknown});

  final String message;
  final int? status;
  final ApiErrorKind kind;

  @override
  String toString() => message;

  static ApiException fromDio(DioException error, {required bool offline}) {
    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return ApiException('系统接口请求超时', kind: ApiErrorKind.timeout);
      case DioExceptionType.cancel:
        return ApiException('请求已取消', kind: ApiErrorKind.cancel);
      default:
        if (offline) {
          return ApiException('网络不可用，请检查您的网络连接', kind: ApiErrorKind.offline);
        }
        return ApiException(
          '后端接口连接异常: ${_detail(error)}',
          kind: ApiErrorKind.transport,
        );
    }
  }

  static String _detail(DioException error) {
    final Object? cause = error.error ?? error.message;
    final String text = cause?.toString() ?? '未知错误';
    final int cut = text.indexOf('\n');
    return cut > 0 ? text.substring(0, cut) : text;
  }
}

enum ApiErrorKind { timeout, cancel, offline, transport, unknown }
