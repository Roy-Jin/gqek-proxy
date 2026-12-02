import 'dart:async';

import 'package:dio/dio.dart';

enum ProxyProbeStatus { available, timeout, unavailable }

class ProxyProbeResult {
  const ProxyProbeResult({
    required this.proxy,
    required this.url,
    required this.status,
    required this.durationMs,
    this.receivedBytes = 0,
    this.httpStatus,
    this.reason,
  });

  final String proxy;
  final String url;
  final ProxyProbeStatus status;
  final int durationMs;

  /// Bytes actually read from the body; proves the proxy can stream data.
  final int receivedBytes;
  final int? httpStatus;
  final String? reason;

  int get rank => switch (status) {
    ProxyProbeStatus.available => 0,
    ProxyProbeStatus.timeout => 1,
    ProxyProbeStatus.unavailable => 2,
  };

  /// Sampled throughput in bytes per second; 0 when nothing was read.
  int get bytesPerSecond =>
      durationMs <= 0 ? 0 : (receivedBytes * 1000 / durationMs).round();
}

/// Short budget: a usable proxy returns headers and a sample chunk quickly.
const Duration defaultProbeTimeout = Duration(seconds: 3);

/// Enough bytes to prove the body flows without downloading the APK.
const int _sampleBytes = 32 * 1024;

/// Proxy prefix + original URL; slash handling keeps exactly one separator.
String buildProxyUrl(String proxyPrefix, String targetUrl) {
  if (proxyPrefix.isEmpty || targetUrl.isEmpty) return targetUrl;
  final String prefix = proxyPrefix.endsWith('/')
      ? proxyPrefix
      : '$proxyPrefix/';
  return prefix + targetUrl.replaceFirst(RegExp('^/+'), '');
}

bool _isUsableStatus(int? status) =>
    status != null && status >= 200 && status < 400;

bool _isHtml(Headers headers) {
  final String type = (headers.value(Headers.contentTypeHeader) ?? '')
      .toLowerCase();
  return type.contains('text/html');
}

bool _isTimeout(DioException error) => switch (error.type) {
  DioExceptionType.connectionTimeout ||
  DioExceptionType.sendTimeout ||
  DioExceptionType.receiveTimeout => true,
  _ => false,
};

/// Verifies a proxy by reading a small body sample.
///
/// A proxy may answer HEAD or return an error web page while the real APK
/// transfer hangs, so only a proxy that actually streams bytes counts.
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
      maxRedirects: 8,
      validateStatus: (int? _) => true,
      headers: const <String, String>{
        'Cache-Control': 'no-store',
        'Accept': 'application/octet-stream',
      },
    ),
  );
  final Stopwatch stopwatch = Stopwatch()..start();

  int? status;
  int received = 0;
  bool timedOut = false;
  bool html = false;
  String? failure;

  try {
    try {
      final Response<ResponseBody> response = await dio.get<ResponseBody>(
        url,
        cancelToken: cancelToken,
        options: Options(
          responseType: ResponseType.stream,
          headers: const <String, String>{'Range': 'bytes=0-$_sampleBytes'},
        ),
      );
      status = response.statusCode;
      html = _isHtml(response.headers);
      final ResponseBody? body = response.data;
      if (body != null) {
        if (_isUsableStatus(status) && !html) {
          received = await _readSample(body, _sampleBytes, timeout);
        } else {
          await _discard(body);
        }
      }
    } on DioException catch (error) {
      if (CancelToken.isCancel(error)) rethrow;
      timedOut = _isTimeout(error);
      failure = error.message;
    }

    stopwatch.stop();
    final int elapsed = stopwatch.elapsedMilliseconds;
    if (_isUsableStatus(status) && received > 0) {
      return ProxyProbeResult(
        proxy: proxy,
        url: url,
        status: ProxyProbeStatus.available,
        durationMs: elapsed,
        receivedBytes: received,
        httpStatus: status,
      );
    }
    // Headers arrived but the body stays silent: the full download would hang
    // the same way, so report a timeout instead of a false "available".
    if (timedOut || (_isUsableStatus(status) && !html && received == 0)) {
      return ProxyProbeResult(
        proxy: proxy,
        url: url,
        status: ProxyProbeStatus.timeout,
        durationMs: elapsed,
        receivedBytes: received,
        httpStatus: status,
        reason: received == 0 && failure == null ? '未收到数据' : failure,
      );
    }
    return ProxyProbeResult(
      proxy: proxy,
      url: url,
      status: ProxyProbeStatus.unavailable,
      durationMs: elapsed,
      receivedBytes: received,
      httpStatus: status,
      reason: html ? '代理返回了网页而非安装包' : failure,
    );
  } finally {
    stopwatch.stop();
    dio.close(force: true);
  }
}

/// Reads at most [limit] bytes or waits [timeout] for the first data.
Future<int> _readSample(ResponseBody body, int limit, Duration timeout) async {
  final Completer<int> done = Completer<int>();
  int received = 0;
  bool finished = false;

  void complete() {
    if (finished) return;
    finished = true;
    done.complete(received);
  }

  final Timer timer = Timer(timeout, complete);
  late final StreamSubscription<List<int>> subscription;
  subscription = body.stream.listen(
    (List<int> chunk) {
      received += chunk.length;
      if (received >= limit) complete();
    },
    onError: (Object _) => complete(),
    onDone: complete,
    cancelOnError: true,
  );

  final int total = await done.future;
  timer.cancel();
  try {
    await subscription.cancel();
  } catch (_) {
    // Body already closed by the server.
  }
  return total;
}

Future<void> _discard(ResponseBody body) async {
  try {
    await body.stream.listen(null).cancel();
  } catch (_) {
    // Body already closed by the server.
  }
}

/// Available proxies first (fastest sample wins), then timeouts, then
/// failures, keeping the configured order for ties.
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
    if (rankA == 0) {
      final int speedA = ra!.bytesPerSecond;
      final int speedB = rb!.bytesPerSecond;
      if (speedA != speedB) return speedB.compareTo(speedA);
    }
    final int durationA = ra?.durationMs ?? 1 << 30;
    final int durationB = rb?.durationMs ?? 1 << 30;
    if (durationA != durationB) return durationA.compareTo(durationB);
    return proxies.indexOf(a).compareTo(proxies.indexOf(b));
  });
  return ranked;
}
