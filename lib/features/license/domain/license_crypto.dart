import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:pointycastle/digests/sha256.dart';
import 'package:pointycastle/ecc/curves/prime256v1.dart';
import 'package:pointycastle/key_generators/ec_key_generator.dart';
import 'package:pointycastle/pointycastle.dart';
import 'package:pointycastle/random/fortuna_random.dart';
import 'package:pointycastle/signers/ecdsa_signer.dart';

final class P256KeyPair {
  const P256KeyPair({required this.privateKey, required this.publicKey});

  final Uint8List privateKey;
  final Uint8List publicKey;
}

final class SignedPayload {
  const SignedPayload({required this.payload, required this.signature});

  final Map<String, Object?> payload;
  final Uint8List signature;
}

abstract final class LicenseCrypto {
  static final ECDomainParameters _curve = ECCurve_prime256v1();
  static final math.Random _random = math.Random.secure();

  static P256KeyPair generateKeyPair() {
    final ECKeyGenerator generator = ECKeyGenerator();
    generator.init(
      ParametersWithRandom<ECKeyGeneratorParameters>(
        ECKeyGeneratorParameters(_curve),
        _secureRandom(),
      ),
    );
    final AsymmetricKeyPair<PublicKey, PrivateKey> pair = generator
        .generateKeyPair();
    final ECPrivateKey privateKey = pair.privateKey as ECPrivateKey;
    final ECPublicKey publicKey = pair.publicKey as ECPublicKey;
    return P256KeyPair(
      privateKey: _fixedBytes(privateKey.d!, 32),
      publicKey: _encodePublicKey(publicKey),
    );
  }

  static Uint8List publicKeyForPrivate(Uint8List privateKey) {
    final ECPrivateKey key = _privateKey(privateKey);
    return _encodePublicKey(ECPublicKey(_curve.G * key.d!, _curve));
  }

  static Uint8List sign(Uint8List privateKey, List<int> message) {
    final ECDSASigner signer = ECDSASigner(SHA256Digest());
    signer.init(
      true,
      ParametersWithRandom<PrivateKeyParameter<PrivateKey>>(
        PrivateKeyParameter<PrivateKey>(_privateKey(privateKey)),
        _secureRandom(),
      ),
    );
    final ECSignature signature =
        signer.generateSignature(Uint8List.fromList(message)) as ECSignature;
    return ASN1Sequence(
      elements: <ASN1Object>[
        ASN1Integer(signature.r),
        ASN1Integer(signature.s),
      ],
    ).encode();
  }

  static bool verify(
    Uint8List publicKey,
    List<int> message,
    Uint8List signature,
  ) {
    try {
      final ECDSASigner signer = ECDSASigner(SHA256Digest());
      signer.init(false, PublicKeyParameter<PublicKey>(_publicKey(publicKey)));
      return signer.verifySignature(
        Uint8List.fromList(message),
        _decodeSignature(signature),
      );
    } catch (_) {
      return false;
    }
  }

  static String encodeSignedCode(
    String prefix,
    Map<String, Object?> payload,
    Uint8List privateKey,
  ) {
    final Uint8List signature = sign(
      privateKey,
      utf8.encode(canonicalJson(payload)),
    );
    return encodeSignedCodeWithSignature(prefix, payload, signature);
  }

  static String encodeSignedCodeWithSignature(
    String prefix,
    Map<String, Object?> payload,
    Uint8List signature,
  ) {
    final Map<String, Object?> envelope = <String, Object?>{
      ...payload,
      'signature': base64Url.encode(signature).replaceAll('=', ''),
    };
    return '$prefix.${base64Url.encode(utf8.encode(jsonEncode(envelope))).replaceAll('=', '')}';
  }

  static SignedPayload decodeSignedCode(String code, String expectedPrefix) {
    final String clean = code.trim();
    if (clean.isEmpty || clean.length > 24000) {
      throw const FormatException('کد واردشده معتبر نیست.');
    }
    final List<String> parts = clean.split('.');
    if (parts.length != 2 || parts.first != expectedPrefix) {
      throw const FormatException('نوع کد واردشده معتبر نیست.');
    }
    final Object? decoded = jsonDecode(utf8.decode(_decodeBase64Url(parts[1])));
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('ساختار کد معتبر نیست.');
    }
    final Map<String, Object?> envelope = <String, Object?>{
      for (final MapEntry<String, dynamic> entry in decoded.entries)
        entry.key: entry.value,
    };
    final Object? signatureValue = envelope.remove('signature');
    if (signatureValue is! String || signatureValue.isEmpty) {
      throw const FormatException('امضای کد وجود ندارد.');
    }
    return SignedPayload(
      payload: envelope,
      signature: _decodeBase64Url(signatureValue),
    );
  }

  static String canonicalJson(Object? value) {
    if (value is Map<String, Object?>) {
      final List<String> keys = value.keys.toList()..sort();
      return '{${keys.map((String key) => '${jsonEncode(key)}:${canonicalJson(value[key])}').join(',')}}';
    }
    if (value is List<Object?>) {
      return '[${value.map(canonicalJson).join(',')}]';
    }
    return jsonEncode(value);
  }

  static Uint8List randomBytes(int length) {
    return Uint8List.fromList(
      List<int>.generate(length, (_) => _random.nextInt(256)),
    );
  }

  static String randomId() {
    return randomBytes(
      16,
    ).map((int byte) => byte.toRadixString(16).padLeft(2, '0')).join();
  }

  static bool constantTimeEquals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    int difference = 0;
    for (int i = 0; i < a.length; i++) {
      difference |= a[i] ^ b[i];
    }
    return difference == 0;
  }

  static ECDomainParameters get curve => _curve;

  static SecureRandom _secureRandom() {
    return FortunaRandom()..seed(KeyParameter(randomBytes(32)));
  }

  static Uint8List _decodeBase64Url(String value) {
    final String normalized = value.replaceAll('-', '+').replaceAll('_', '/');
    final int padding = (4 - normalized.length % 4) % 4;
    return base64.decode(normalized + ('=' * padding));
  }

  static ECPrivateKey _privateKey(Uint8List bytes) {
    if (bytes.length != 32) {
      throw const FormatException('کلید خصوصی P-256 معتبر نیست.');
    }
    final BigInt d = _decodeBigInt(bytes);
    if (d <= BigInt.zero || d >= _curve.n) {
      throw const FormatException('کلید خصوصی P-256 معتبر نیست.');
    }
    return ECPrivateKey(d, _curve);
  }

  static ECPublicKey _publicKey(Uint8List bytes) {
    if (bytes.length != 65 || bytes.first != 4) {
      throw const FormatException('کلید عمومی P-256 معتبر نیست.');
    }
    final ECPoint? point = _curve.curve.decodePoint(bytes);
    if (point == null || point.isInfinity) {
      throw const FormatException('کلید عمومی P-256 معتبر نیست.');
    }
    return ECPublicKey(point, _curve);
  }

  static Uint8List _encodePublicKey(ECPublicKey key) {
    return Uint8List.fromList(<int>[
      4,
      ..._fixedBytes(key.Q!.x!.toBigInteger()!, 32),
      ..._fixedBytes(key.Q!.y!.toBigInteger()!, 32),
    ]);
  }

  static ECSignature _decodeSignature(Uint8List bytes) {
    if (bytes.length == 64) {
      return ECSignature(
        _decodeBigInt(Uint8List.sublistView(bytes, 0, 32)),
        _decodeBigInt(Uint8List.sublistView(bytes, 32, 64)),
      );
    }
    final ASN1Sequence sequence =
        ASN1Parser(bytes).nextObject() as ASN1Sequence;
    final List<ASN1Object>? elements = sequence.elements;
    if (elements == null || elements.length != 2) {
      throw const FormatException('امضای ECDSA معتبر نیست.');
    }
    return ECSignature(
      (elements[0] as ASN1Integer).integer!,
      (elements[1] as ASN1Integer).integer!,
    );
  }

  static Uint8List _fixedBytes(BigInt value, int length) {
    final String hex = value.toRadixString(16).padLeft(length * 2, '0');
    return Uint8List.fromList(
      List<int>.generate(
        length,
        (int i) => int.parse(hex.substring(i * 2, i * 2 + 2), radix: 16),
      ),
    );
  }

  static BigInt _decodeBigInt(Uint8List bytes) {
    BigInt value = BigInt.zero;
    for (final int byte in bytes) {
      value = (value << 8) | BigInt.from(byte);
    }
    return value;
  }
}
