import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:pointycastle/export.dart';

/// Pure crypto primitives, byte-for-byte compatible with the Vue3 crypto-js layer.
class CryptoService {
  CryptoService._();

  static const String _chars =
      'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';
  static const int aesKeyLength = 32;
  static const int _aesBlockLength = 16;

  static const String fixedCbcKey = '7t4k7fuicte66zqaue1kbl0vf13lfwwt';
  static const String fixedCbcIv = '1342581267345768';

  static const String rsaPublicKeyBase64 =
      'MIGfMA0GCSqGSIb3DQEBAQUAA4GNADCBiQKBgQCmPffUpxZgfuSjYy3McBNyKmY9aRTY99hzRhiWqAU5Lj/bYYGnflwODnw7wkde4ypbq/2bXw2/BafmT4cMKvKyoMhezKVd5friYRQVv1d+JIBos649uuKiZEeu+RVfQwV9i7HfzJngMv2fE9TlvfvvNBpQzxyqZmMgGT0Zl319ZwIDAQAB';

  static final Random _random = Random.secure();
  static RSAPublicKey? _rsaPublic;

  /// 32-char [A-Za-z0-9] key with rejection sampling (no modulo bias).
  static String generateAesKey() {
    const int limit = 256 - (256 % 62);
    final StringBuffer out = StringBuffer();
    while (out.length < aesKeyLength) {
      for (int i = 0; i < aesKeyLength * 2 && out.length < aesKeyLength; i++) {
        final int b = _random.nextInt(256);
        if (b < limit) out.write(_chars[b % _chars.length]);
      }
    }
    return out.toString();
  }

  static String encryptBase64(String value) => base64Encode(utf8.encode(value));

  static String decryptBase64(String value) =>
      utf8.decode(base64Decode(value), allowMalformed: true);

  static String aesEcbEncrypt(String plain, String key) {
    _assertAesKey(key);
    final Uint8List cipher = _aesEcb(
      Uint8List.fromList(utf8.encode(plain)),
      Uint8List.fromList(utf8.encode(key)),
      true,
    );
    return base64Encode(cipher);
  }

  static String aesEcbDecrypt(String cipherBase64, String key) {
    _assertAesKey(key);
    final Uint8List plain = _aesEcb(
      _decodeBase64(cipherBase64),
      Uint8List.fromList(utf8.encode(key)),
      false,
    );
    return utf8.decode(plain);
  }

  static String aesCbcEncrypt(
    String plain, {
    String key = fixedCbcKey,
    String iv = fixedCbcIv,
  }) {
    _assertAesKey(key);
    _assertIv(iv);
    final Uint8List cipher = _aesCbc(
      Uint8List.fromList(utf8.encode(plain)),
      Uint8List.fromList(utf8.encode(key)),
      Uint8List.fromList(utf8.encode(iv)),
      true,
    );
    return base64Encode(cipher);
  }

  static String aesCbcDecrypt(
    String cipherBase64, {
    String key = fixedCbcKey,
    String iv = fixedCbcIv,
  }) {
    _assertAesKey(key);
    _assertIv(iv);
    final Uint8List plain = _aesCbc(
      _decodeBase64(cipherBase64),
      Uint8List.fromList(utf8.encode(key)),
      Uint8List.fromList(utf8.encode(iv)),
      false,
    );
    return utf8.decode(plain);
  }

  /// RSA PKCS#1 v1.5 encryption with the embedded 1024-bit public key.
  static String rsaEncrypt(String plain) {
    final PKCS1Encoding engine = PKCS1Encoding(RSAEngine())
      ..init(true, PublicKeyParameter<RSAPublicKey>(_publicKey));
    final Uint8List out = engine.process(
      Uint8List.fromList(utf8.encode(plain)),
    );
    return base64Encode(out);
  }

  static String md5(String value) =>
      crypto.md5.convert(utf8.encode(value)).toString();

  static String sha256(String value) =>
      crypto.sha256.convert(utf8.encode(value)).toString();

  static String buildEncryptFlag(String aesKey) =>
      rsaEncrypt(encryptBase64(aesKey));

  /// Fixed-key AES-CBC second pass used by the backend response wrapper.
  static Object? axiosDecrypt(Object? data) {
    if (data == null || data == false || data == '' || data == 0) return data;
    if (data is! String) return data;
    try {
      return jsonDecode(aesCbcDecrypt(data));
    } catch (_) {
      return data;
    }
  }

  static void _assertAesKey(String key) {
    if (key.length != aesKeyLength) {
      throw ArgumentError('AES-256 需要 $aesKeyLength 字节 key');
    }
  }

  static void _assertIv(String iv) {
    if (iv.length != _aesBlockLength) {
      throw ArgumentError('AES-CBC 需要 $_aesBlockLength 字节 IV');
    }
  }

  static Uint8List _decodeBase64(String value) {
    final String normalized = value.replaceAll(RegExp(r'\s'), '');
    return base64Decode(base64.normalize(normalized));
  }

  static Uint8List _aesEcb(Uint8List input, Uint8List key, bool encrypt) {
    final BlockCipher cipher = ECBBlockCipher(AESEngine())
      ..init(encrypt, KeyParameter(key));
    return _processPadded(cipher, input, encrypt);
  }

  static Uint8List _aesCbc(
    Uint8List input,
    Uint8List key,
    Uint8List iv,
    bool encrypt,
  ) {
    final BlockCipher cipher = CBCBlockCipher(AESEngine())
      ..init(encrypt, ParametersWithIV<KeyParameter>(KeyParameter(key), iv));
    return _processPadded(cipher, input, encrypt);
  }

  /// Manual PKCS7 pipeline: pointycastle's `PaddedBlockCipherImpl.process`
  /// throws on empty input, while crypto-js pads it to a full block.
  static Uint8List _processPadded(
    BlockCipher cipher,
    Uint8List input,
    bool encrypt,
  ) {
    final int blockSize = cipher.blockSize;
    final Padding padding = PKCS7Padding()..init();

    if (encrypt) {
      final int total = input.length + blockSize - (input.length % blockSize);
      final Uint8List out = Uint8List(total)..setRange(0, input.length, input);
      padding.addPadding(out, input.length);
      for (int offset = 0; offset < total; offset += blockSize) {
        cipher.processBlock(out, offset, out, offset);
      }
      return out;
    }

    if (input.isEmpty || input.length % blockSize != 0) {
      throw ArgumentError('AES 密文长度必须是块大小的整数倍');
    }
    final Uint8List out = Uint8List(input.length);
    for (int offset = 0; offset < input.length; offset += blockSize) {
      cipher.processBlock(input, offset, out, offset);
    }
    final int padCount = padding.padCount(out);
    return Uint8List.sublistView(out, 0, out.length - padCount);
  }

  static RSAPublicKey get _publicKey {
    final RSAPublicKey? cached = _rsaPublic;
    if (cached != null) return cached;

    final _DerReader spki = _DerReader(base64Decode(rsaPublicKeyBase64));
    final Uint8List spkiContent = spki.read(0x30);
    final _DerReader spkiInner = _DerReader(spkiContent);
    spkiInner.read(0x30); // AlgorithmIdentifier
    final Uint8List bitString = spkiInner.read(0x03);
    if (bitString.isEmpty) throw const FormatException('RSA 公钥格式错误');

    final _DerReader keyReader = _DerReader(
      Uint8List.sublistView(bitString, 1),
    );
    final _DerReader keySeq = _DerReader(keyReader.read(0x30));
    final BigInt modulus = _bigInt(keySeq.read(0x02));
    final BigInt exponent = _bigInt(keySeq.read(0x02));

    final RSAPublicKey key = RSAPublicKey(modulus, exponent);
    _rsaPublic = key;
    return key;
  }

  static BigInt _bigInt(Uint8List bytes) {
    if (bytes.isEmpty) return BigInt.zero;
    return BigInt.parse(
      bytes.map((int b) => b.toRadixString(16).padLeft(2, '0')).join(),
      radix: 16,
    );
  }
}

class _DerReader {
  _DerReader(this._bytes);

  final Uint8List _bytes;
  int _offset = 0;

  Uint8List read(int expectedTag) {
    final int tag = _readByte();
    if (tag != expectedTag) {
      throw FormatException(
        'DER tag 0x${tag.toRadixString(16)} != 0x${expectedTag.toRadixString(16)}',
      );
    }
    int length = _readByte();
    if (length & 0x80 != 0) {
      final int count = length & 0x7f;
      length = 0;
      for (int i = 0; i < count; i++) {
        length = (length << 8) | _readByte();
      }
    }
    if (_offset + length > _bytes.length) {
      throw const FormatException('DER 数据越界');
    }
    final Uint8List out = Uint8List.sublistView(
      _bytes,
      _offset,
      _offset + length,
    );
    _offset += length;
    return out;
  }

  int _readByte() {
    if (_offset >= _bytes.length) throw const FormatException('DER 数据不完整');
    return _bytes[_offset++];
  }
}
