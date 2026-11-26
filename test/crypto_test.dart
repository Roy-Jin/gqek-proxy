import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gqek_proxy/core/crypto/crypto_service.dart';
import 'package:gqek_proxy/core/crypto/temp_key.dart';
import 'package:gqek_proxy/core/network/request_crypto.dart';

/// Golden vectors produced by the original Vue3 project (crypto-js 4.2.0).
void main() {
  const String sampleKey = 'abcdefghijklmnopqrstuvwxyz123456';

  group('MD5', () {
    test('utf-8 and signature payloads', () {
      expect(CryptoService.md5('你好abc'), '3279671701c597eb10647083484dbdfb');
      expect(
        CryptoService.md5(Uri.encodeComponent('')),
        'd41d8cd98f00b204e9800998ecf8427e',
      );
      expect(
        CryptoService.md5(Uri.encodeComponent('params=abc+def==')),
        'ecfabf1175b0c0d3c53a2ed51e312a41',
      );
      expect(
        CryptoService.md5(Uri.encodeComponent(jsonEncode('XYZ=='))),
        '20634058527d55dd45be20099e8f3118',
      );
    });
  });

  group('AES', () {
    test('ECB PKCS7 matches crypto-js', () {
      expect(
        CryptoService.aesEcbEncrypt('{"a":1,"b":"中文"}', sampleKey),
        'v1BFyHJg8F7VVJe1wMwauvk3LMZjuw3ON5pVZB10thY=',
      );
      expect(
        CryptoService.aesEcbEncrypt('', sampleKey),
        'ywBqd/C/M2wq0OmeJhAsOw==',
      );
      expect(
        CryptoService.aesEcbDecrypt('v1BFyHJg8F7VVJe1wMwauvk3LMZjuw3ON5pVZB10thY=', sampleKey),
        '{"a":1,"b":"中文"}',
      );
    });

    test('CBC PKCS7 with fixed key/iv matches crypto-js', () {
      expect(CryptoService.aesCbcEncrypt('hello'), 'VHa0V0kV5HZA2IVBmlX5rw==');
      expect(CryptoService.aesCbcEncrypt(''), 'KeDmgGjIjDyO8L8AYib1Ig==');
      expect(CryptoService.aesCbcDecrypt('VHa0V0kV5HZA2IVBmlX5rw=='), 'hello');
    });

    test('base64 helpers stay utf-8 safe', () {
      expect(CryptoService.encryptBase64('中文abc'), '5Lit5paHYWJj');
      expect(CryptoService.decryptBase64('5Lit5paHYWJj'), '中文abc');
    });
  });

  group('RSA', () {
    test('encrypt-flag is a 1024-bit pkcs1 block', () {
      final String flag = CryptoService.buildEncryptFlag(sampleKey);
      expect(base64Decode(flag).length, 128);
    });

    test('signature is deterministic in structure', () {
      final String signature = CryptoService.rsaEncrypt('abc|1700000000000');
      expect(base64Decode(signature).length, 128);
    });
  });

  group('signature base', () {
    test('get query is decoded, sorted and encoded', () {
      expect(
        RequestCrypto.buildSignatureBase(
          reqUrl: '/system/x?a=1&b=%2B',
          method: 'get',
        ),
        'a%3D1%26b%3D%2B',
      );
    });

    test('post body is JSON stringified again', () {
      expect(
        RequestCrypto.buildSignatureBase(
          reqUrl: '/system/x',
          method: 'post',
          reqBody: 'XYZ==',
        ),
        '%22XYZ%3D%3D%22',
      );
    });

    test('empty request signs empty string', () {
      expect(
        RequestCrypto.buildSignatureBase(reqUrl: '/a', method: 'get'),
        '',
      );
    });
  });

  group('temp key', () {
    const String payload =
        'PUEPzPkfpGxh4gUta8sRAyFk3pTwKLBEIc7tMkJICymXlOJExxlCtWCpsgQ499+TarTFVDN7ooFwRxxqhr1Cmg==';

    test('decrypts a key created by the Vue3 implementation', () {
      final Map<String, dynamic> json = jsonDecode(
        CryptoService.aesCbcDecrypt(payload),
      ) as Map<String, dynamic>;
      expect(json['t'], 'tok_abc');
      expect(json['e'], 1900000000000);
      expect(json['s'], '315984965c387bdf');
    });

    test('parses a valid key before expiry', () {
      final TempKeyParseResult result = TempKey.parse(
        _tempKeyFromPayload(payload),
        now: 1899999999999,
      );
      expect(result.ok, isTrue, reason: result.message);
      expect(result.token, 'tok_abc');
      expect(result.expiresAt, 1900000000000);
    });

    test('reports expiry', () {
      final String key = _tempKeyFromPayload(payload);
      final TempKeyParseResult result =
          TempKey.parse(key, now: 1900000000000);
      expect(result.ok, isFalse);
      expect(result.message, '临时密钥已过期，请向分享者重新获取');
    });

    test('detects tampering', () {
      final TempKeyParseResult result = TempKey.parse('${TempKey.prefix}bad');
      expect(result.ok, isFalse);
      expect(result.message, '临时密钥已损坏，请确认已完整复制');
    });

    test('round-trips with create', () {
      final TempKeyInfo info = TempKey.create('token-1');
      final TempKeyParseResult result = TempKey.parse(info.key);
      expect(result.ok, isTrue, reason: result.message);
      expect(result.token, 'token-1');
    });
  });
}

String _tempKeyFromPayload(String payload) {
  final String base64Url = base64UrlEncode(base64Decode(payload));
  return '${TempKey.prefix}$base64Url';
}
