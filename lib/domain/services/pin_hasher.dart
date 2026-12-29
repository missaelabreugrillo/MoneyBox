import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../exceptions.dart';

/// Utilidades para proteger el PIN de acceso del administrador.
///
/// El PIN nunca se guarda en claro: se deriva una clave con
/// PBKDF2-HMAC-SHA256 y una sal aleatoria de 16 bytes, y se almacenan la sal,
/// el número de iteraciones y el hash resultante (todo en base 64).
class PinHasher {
  PinHasher._();

  /// Longitud exacta que debe tener el PIN.
  static const int pinLength = 6;

  /// Iteraciones de PBKDF2. Un valor alto hace más lento probar combinaciones
  /// por fuerza bruta sin que el desbloqueo deje de ser instantáneo.
  static const int iterations = 20000;

  static const int _saltLength = 16;

  /// Longitud de la clave derivada (un bloque completo de SHA-256).
  static const int _keyLength = 32;

  static final RegExp _digitsOnly = RegExp(r'^\d{6}$');

  /// `true` si [pin] son exactamente 6 dígitos numéricos.
  static bool isValidFormat(String pin) => _digitsOnly.hasMatch(pin);

  /// Lanza [ValidationException] si el PIN no tiene exactamente 6 dígitos.
  static void ensureValidFormat(String pin) {
    if (!isValidFormat(pin)) {
      throw const ValidationException('El PIN debe tener exactamente 6 dígitos.');
    }
  }

  /// Genera una sal aleatoria criptográficamente segura.
  static Uint8List generateSalt() {
    final random = Random.secure();
    return Uint8List.fromList(
      List<int>.generate(_saltLength, (_) => random.nextInt(256)),
    );
  }

  /// Deriva la clave del PIN con PBKDF2-HMAC-SHA256 (un único bloque).
  static Uint8List hash(
    String pin,
    Uint8List salt, {
    int iterations = PinHasher.iterations,
  }) {
    if (iterations < 1) {
      throw ArgumentError.value(iterations, 'iterations', 'Debe ser al menos 1');
    }
    final hmac = Hmac(sha256, utf8.encode(pin));
    // Bloque = sal || INT_32_BE(1)
    final block = Uint8List(salt.length + 4)..setRange(0, salt.length, salt);
    block[salt.length + 3] = 1;

    var u = hmac.convert(block).bytes;
    final result = Uint8List.fromList(u);
    for (var i = 1; i < iterations; i++) {
      u = hmac.convert(u).bytes;
      for (var j = 0; j < _keyLength; j++) {
        result[j] ^= u[j];
      }
    }
    return result;
  }

  static String encode(Uint8List bytes) => base64Encode(bytes);

  static Uint8List decode(String value) => base64Decode(value);

  /// Compara dos secuencias en tiempo constante (evita filtrar el contenido
  /// del hash por el tiempo de comparación).
  static bool constantTimeEquals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var difference = 0;
    for (var i = 0; i < a.length; i++) {
      difference |= a[i] ^ b[i];
    }
    return difference == 0;
  }
}
