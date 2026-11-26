import 'dart:convert';

import '../crypto/crypto_service.dart';

/// Shareable temp key: `GQKT1.` + base64url(AES-CBC payload).
class TempKey {
  TempKey._();

  static const String prefix = 'GQKT1.';
  static const int ttlMs = 10 * 60 * 1000;
  static const String _signSalt = 'gqek-temp-key-v1';
  static const int _signLength = 16;

  static bool isTempKey(String value) => value.trim().startsWith(prefix);

  static TempKeyInfo create(String token, {int ttl = ttlMs}) {
    if (token.isEmpty) throw StateError('当前没有可分享的密钥');
    final int expiresAt = DateTime.now().millisecondsSinceEpoch + ttl;
    final String encoded = _toBase64Url(
      CryptoService.aesCbcEncrypt(
        jsonEncode(<String, Object>{
          't': token,
          'e': expiresAt,
          's': _signature(token, expiresAt),
        }),
      ),
    );
    return TempKeyInfo(key: prefix + encoded, expiresAt: expiresAt);
  }

  static TempKeyParseResult parse(String input, {int? now}) {
    final String raw = input.trim();
    if (!raw.startsWith(prefix)) {
      return const TempKeyParseResult.failure('临时密钥格式不正确');
    }
    final String encoded = raw.substring(prefix.length);
    if (encoded.isEmpty) {
      return const TempKeyParseResult.failure('临时密钥内容为空');
    }

    Object? payload;
    try {
      payload = jsonDecode(
        CryptoService.aesCbcDecrypt(_fromBase64Url(encoded)),
      );
    } catch (_) {
      return const TempKeyParseResult.failure('临时密钥已损坏，请确认已完整复制');
    }

    if (payload is! Map) {
      return const TempKeyParseResult.failure('临时密钥已损坏，请确认已完整复制');
    }

    final Object? t = payload['t'];
    final Object? e = payload['e'];
    final Object? s = payload['s'];
    if (t is! String || t.isEmpty || e is! num || !e.isFinite || s is! String) {
      return const TempKeyParseResult.failure('临时密钥已损坏，请确认已完整复制');
    }

    final int expiresAt = e.toInt();
    if (s != _signature(t, expiresAt)) {
      return const TempKeyParseResult.failure('临时密钥校验失败，可能已被篡改');
    }

    final int current = now ?? DateTime.now().millisecondsSinceEpoch;
    if (current >= expiresAt) {
      return const TempKeyParseResult.failure('临时密钥已过期，请向分享者重新获取');
    }
    return TempKeyParseResult.success(token: t, expiresAt: expiresAt);
  }

  static String _signature(String token, int expiresAt) => CryptoService.md5(
    '$token|$expiresAt|$_signSalt',
  ).substring(0, _signLength);

  static String _toBase64Url(String value) => value
      .replaceAll('+', '-')
      .replaceAll('/', '_')
      .replaceAll(RegExp(r'=+$'), '');

  static String _fromBase64Url(String value) {
    final String b64 = value.replaceAll('-', '+').replaceAll('_', '/');
    final int rest = b64.length % 4;
    return rest == 0 ? b64 : b64 + '=' * (4 - rest);
  }
}

class TempKeyInfo {
  const TempKeyInfo({required this.key, required this.expiresAt});

  final String key;
  final int expiresAt;
}

class TempKeyParseResult {
  const TempKeyParseResult.success({
    required this.token,
    required this.expiresAt,
  }) : ok = true,
       message = '';

  const TempKeyParseResult.failure(this.message)
    : ok = false,
      token = '',
      expiresAt = 0;

  final bool ok;
  final String token;
  final int expiresAt;
  final String message;
}
