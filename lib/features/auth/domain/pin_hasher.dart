import 'dart:convert';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// PBKDF2-HMAC-SHA256 helper for hashing the PIN with a random salt.
///
/// The derivation runs in a background isolate so the UI never freezes.
abstract final class PinHasher {
  static const int defaultIterations = 60000;
  static const int saltLength = 16;

  static Uint8List generateSalt() {
    final Random random = Random.secure();
    return Uint8List.fromList(
      List<int>.generate(saltLength, (_) => random.nextInt(256)),
    );
  }

  /// Derives a 32-byte key from [pin] and [salt].
  static Future<Uint8List> derive(String pin, Uint8List salt, int iterations) {
    final Uint8List password = Uint8List.fromList(utf8.encode(pin));
    return Isolate.run<Uint8List>(() => _pbkdf2(password, salt, iterations));
  }

  static Uint8List _pbkdf2(Uint8List password, Uint8List salt, int iterations) {
    final Hmac hmac = Hmac(sha256, password);

    // Single output block (32 bytes == SHA-256 digest size): INT(1) suffix.
    final Uint8List first = Uint8List(salt.length + 4)
      ..setRange(0, salt.length, salt);
    first[salt.length + 3] = 1;

    List<int> u = hmac.convert(first).bytes;
    final Uint8List result = Uint8List.fromList(u);
    for (int i = 1; i < iterations; i++) {
      u = hmac.convert(u).bytes;
      for (int j = 0; j < result.length; j++) {
        result[j] ^= u[j];
      }
    }
    return result;
  }

  /// Compares two byte arrays without short-circuiting on the first mismatch.
  static bool constantTimeEquals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    int diff = 0;
    for (int i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }
}
