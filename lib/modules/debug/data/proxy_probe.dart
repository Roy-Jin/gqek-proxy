import 'package:dio/dio.dart';

import '../../update/domain/update_models.dart' show buildProxyUrl;

enum ProxyProbeStatus { available, timeout, unavailable }

class ProxyProbeResult {
  const ProxyProbeResult({
    required this.proxy,
    required this.url,
    required this.status,
    required this.durationMs,
    this.httpStatus,
    this.reason,
  });

  final String proxy;
  final String url;
  final ProxyProbeStatus status;
  final int durationMs;
  final int? httpStatus;
  final String? reason;

  int get rank => switch (status) {
    ProxyProbeStatus.available => 0,
    ProxyProbeStatus.timeout => 1,
    ProxyProbeStatus.unavailable => 2,
  };
}

const Duration defaultProbeTimeout = Duration(seconds: 4);

bool _isUsableStatus(int? status) =>
    status != null && status >= 200 && status < 400;

bool _isTimeout(DioException error) => switch (error.type) {
  DioExceptionType.connectionTimeout ||
  DioExceptionType.sendTimeout ||
  DioExceptionType.receiveTimeout => true,
  _ => false,
};

/// Lightweight probe with a clean, unencrypted Dio instance.
/// HEAD first, then a ranged GET when HEAD is unsupported or blocked.
Future<ProxyProbeResult> probeProxy(
  String proxy,
  String targetUrl, {
  Duration timeout = defaultProbeTimeout,
  CancelToken? cancelToken,
}) async {
  final String url = buildProxyUrl(proxy, targetUrl);
  final Dio dio = Dio(
    BaseOptions(
      connectTimeout: timeout,
      sendTimeout: timeout,
      receiveTimeout: timeout,
      followRedirects: true,
      validateStatus: (int? _) => true,
      headers: const <String, String>{'Cache-Control': 'no-store'},
    ),
  );
  final Stopwatch stopwatch = Stopwatch()..start();

  int? status;
  bool timedOut = false;
  String? failure;

  try {
    try {
      final Response<dynamic> response = await dio.head<dynamic>(
        url,
        cancelToken: cancelToken,
      );
      status = response.statusCode;
    } on DioException catch (error) {
      if (CancelToken.isCancel(error)) rethrow;
      timedOut = _isTimeout(error);
      failure = error.message;
    }

    if (!_isUsableStatus(status)) {
      try {
        final Response<ResponseBody> response = await dio.get<ResponseBody>(
          url,
          cancelToken: cancelToken,
          options: Options(
            responseType: ResponseType.stream,
            headers: const <String, String>{'Range': 'bytes=0-1023'},
          ),
        );
        status = response.statusCode;
        // Drop the body right away: a probe must not download the APK.
        try {
          await response.data?.stream.listen(null).cancel();
        } catch (_) {
          // Body already closed by the server.
        }
      } on DioException catch (error) {
        if (CancelToken.isCancel(error)) rethrow;
        timedOut = timedOut || _isTimeout(error);
        failure = error.message;
      }
    }

    final int elapsed = stopwatch.elapsedMilliseconds;
    if (_isUsableStatus(status)) {
      return ProxyProbeResult(
        proxy: proxy,
        url: url,
        status: ProxyProbeStatus.available,
        durationMs: elapsed,
        httpStatus: status,
      );
    }
    if (timedOut) {
      return ProxyProbeResult(
        proxy: proxy,
        url: url,
        status: ProxyProbeStatus.timeout,
        durationMs: elapsed,
      );
    }
    return ProxyProbeResult(
      proxy: proxy,
      url: url,
      status: ProxyProbeStatus.unavailable,
      durationMs: elapsed,
      httpStatus: status,
      reason: failure,
    );
  } finally {
    stopwatch.stop();
    dio.close(force: true);
  }
}

/// Available proxies first (fastest wins), then timeouts, then failures.
List<String> rankProxies(
  List<String> proxies,
  Map<String, ProxyProbeResult> results,
) {
  final List<String> ranked = List<String>.of(proxies);
  ranked.sort((String a, String b) {
    final ProxyProbeResult? ra = results[a];
    final ProxyProbeResult? rb = results[b];
    final int rankA = ra?.rank ?? 3;
    final int rankB = rb?.rank ?? 3;
    if (rankA != rankB) return rankA.compareTo(rankB);
    final int durationA = ra?.durationMs ?? 1 << 30;
    final int durationB = rb?.durationMs ?? 1 << 30;
    if (durationA != durationB) return durationA.compareTo(durationB);
    return proxies.indexOf(a).compareTo(proxies.indexOf(b));
  });
  return ranked;
}
