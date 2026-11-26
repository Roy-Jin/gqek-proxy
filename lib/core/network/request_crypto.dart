import 'dart:convert';
import 'dart:isolate';

import '../crypto/crypto_service.dart';

/// Prepared wire payload after the axios-style encryption pipeline.
class PreparedRequest {
  const PreparedRequest({
    required this.url,
    required this.body,
    required this.headers,
    required this.aesKey,
  });

  final String url;
  final String? body;
  final Map<String, String> headers;
  final String? aesKey;
}

class DecodedResponse {
  const DecodedResponse({required this.data, required this.raw});

  final Object? data;
  final String raw;
}

class RequestCrypto {
  RequestCrypto._();

  /// Runs on a background isolate so big payload encryption never blocks frames.
  static Future<PreparedRequest> prepareAsync({
    required String url,
    required String method,
    Map<String, Object?>? params,
    Object? data,
    required Map<String, String> headers,
    required bool tokenFlag,
    required bool needEncrypt,
    String? token,
    int timestampDifference = 0,
    int? timestamp,
  }) {
    final Map<String, Object?> args = <String, Object?>{
      'url': url,
      'method': method,
      'params': params,
      'data': data,
      'headers': headers,
      'tokenFlag': tokenFlag,
      'needEncrypt': needEncrypt,
      'token': token,
      'timestampDifference': timestampDifference,
      'timestamp': timestamp,
    };
    return Isolate.run(() => prepare(args));
  }

  static Future<DecodedResponse> decodeAsync(
    String raw,
    Map<String, String> headers,
    String? aesKey,
  ) {
    return Isolate.run(() => decode(raw, headers, aesKey));
  }

  /// Synchronous pipeline, kept public for golden-vector testing.
  static PreparedRequest prepare(Map<String, Object?> args) {
    final String url = args['url'] as String;
    final String method = (args['method'] as String).toLowerCase();
    final Map<String, Object?>? params = (args['params'] as Map?)
        ?.cast<String, Object?>();
    final Object? data = args['data'];
    final Map<String, String> sourceHeaders =
        ((args['headers'] as Map?) ?? <String, String>{})
            .cast<String, String>();
    final bool tokenFlag = args['tokenFlag'] as bool;
    final bool needEncrypt = args['needEncrypt'] as bool;
    final String? token = args['token'] as String?;
    final int timestampDifference = (args['timestampDifference'] as int?) ?? 0;
    final int timestamp =
        (args['timestamp'] as int?) ?? DateTime.now().millisecondsSinceEpoch;

    final Map<String, String> headers = Map<String, String>.of(sourceHeaders);
    headers.remove('isToken');

    String? aesKey;
    if (needEncrypt) {
      aesKey = CryptoService.generateAesKey();
      headers['encrypt-flag'] = CryptoService.buildEncryptFlag(aesKey);
    }

    if (tokenFlag && token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }

    String reqUrl = url;
    String? reqBody;

    if (method == 'get') {
      final Object? source = params ?? data;
      if (source is Map && source.isNotEmpty) {
        final String plainQuery = _trimTrailingAmp(_tansParams(source));
        final String cipher = needEncrypt
            ? CryptoService.aesEcbEncrypt(
                plainQuery,
                aesKey!,
              ).replaceAll('+', '%2B')
            : plainQuery;
        reqUrl = '$url?params=$cipher';
      }
    } else {
      if (params != null && params.isNotEmpty) {
        final String q = _trimTrailingAmp(_tansParams(params));
        reqUrl = '$url${url.contains('?') ? '&' : '?'}$q';
      }
      if (data != null) {
        final String serialized = _serializeBody(data);
        reqBody = needEncrypt
            ? CryptoService.aesEcbEncrypt(serialized, aesKey!)
            : serialized;
        if (!headers.containsKey('Content-Type')) {
          headers['Content-Type'] = 'application/json;charset=UTF-8';
        }
      }
    }

    headers['Signature'] = _signature(
      reqUrl: reqUrl,
      method: method,
      reqBody: reqBody,
      timestamp: timestamp - timestampDifference,
    );

    return PreparedRequest(
      url: reqUrl,
      body: reqBody,
      headers: headers,
      aesKey: aesKey,
    );
  }

  static DecodedResponse decode(
    String raw,
    Map<String, String> headers,
    String? aesKey,
  ) {
    String? encryptFlag;
    for (final MapEntry<String, String> entry in headers.entries) {
      if (entry.key.toLowerCase() == 'encrypt-response') {
        encryptFlag = entry.value;
        break;
      }
    }
    final bool encrypted = (encryptFlag ?? '').toLowerCase() == 'true';

    String decoded = raw;
    if (aesKey != null && encrypted && raw.isNotEmpty) {
      try {
        decoded = CryptoService.aesEcbDecrypt(raw, aesKey);
      } catch (_) {
        // Keep the original payload when decryption fails.
      }
    }

    Object? body;
    try {
      body = jsonDecode(decoded);
    } catch (_) {
      body = decoded;
    }

    return DecodedResponse(data: CryptoService.axiosDecrypt(body), raw: raw);
  }

  /// The URI-encoded md5 input, exposed for golden-vector verification.
  static String buildSignatureBase({
    required String reqUrl,
    required String method,
    String? reqBody,
  }) {
    final List<String> parts = <String>[];
    if (reqUrl.contains('?')) parts.addAll(_parseQuery(reqUrl));
    if (method != 'get' && reqBody != null) {
      parts.add(jsonEncode(reqBody));
    }
    parts.sort();
    return Uri.encodeComponent(parts.join('&'));
  }

  static String _signature({
    required String reqUrl,
    required String method,
    required String? reqBody,
    required int timestamp,
  }) {
    final String base = buildSignatureBase(
      reqUrl: reqUrl,
      method: method,
      reqBody: reqBody,
    );
    final String digest = CryptoService.md5(base);
    return CryptoService.rsaEncrypt('$digest|$timestamp');
  }

  static String _serializeBody(Object data) {
    if (data is Map || data is List) return jsonEncode(data);
    if (data is String) return data;
    return jsToString(data);
  }

  static String _tansParams(Map<Object?, Object?> source) {
    final StringBuffer buffer = StringBuffer();
    for (final MapEntry<Object?, Object?> entry in source.entries) {
      final Object? value = entry.value;
      if (value == null) continue;
      buffer
        ..write(jsToString(entry.key))
        ..write('=')
        ..write(jsToString(value))
        ..write('&');
    }
    return buffer.toString();
  }

  static String _trimTrailingAmp(String value) =>
      value.endsWith('&') ? value.substring(0, value.length - 1) : value;

  static List<String> _parseQuery(String url) {
    final List<String> out = <String>[];
    final int index = url.lastIndexOf('?');
    if (index == -1) return out;
    final String query = url.substring(index + 1).replaceAll('+', ' ');
    for (final String token in query.split('&')) {
      if (token.isEmpty) continue;
      final int eq = token.indexOf('=');
      String key = token;
      String value = '';
      if (eq > -1) {
        key = token.substring(0, eq);
        value = token.substring(eq + 1);
      }
      if (value.isNotEmpty && value.contains('%')) {
        try {
          value = Uri.decodeComponent(value);
        } catch (_) {
          // Ignore malformed escapes, matching the original.
        }
      }
      out.add('$key=$value');
    }
    return out;
  }

  /// Mirrors JavaScript template-string coercion for the values we send.
  static String jsToString(Object? value) {
    if (value == null) return 'null';
    if (value is String) return value;
    if (value is bool) return value ? 'true' : 'false';
    if (value is int) return value.toString();
    if (value is double) {
      if (value.isFinite && value == value.truncateToDouble()) {
        return value.toInt().toString();
      }
      return value.toString();
    }
    if (value is List) {
      return value
          .map((Object? item) => item == null ? '' : jsToString(item))
          .join(',');
    }
    return '[object Object]';
  }
}
