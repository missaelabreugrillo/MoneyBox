import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:money_box/domain/exceptions.dart';
import 'package:money_box/domain/services/pin_hasher.dart';

String _hex(List<int> bytes) =>
    bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

void main() {
  group('PinHasher', () {
    test('valida que el PIN tenga exactamente 6 dígitos', () {
      expect(PinHasher.isValidFormat('000000'), isTrue);
      expect(PinHasher.isValidFormat('123456'), isTrue);
      expect(PinHasher.isValidFormat('999999'), isTrue);

      for (final invalid in [
        '',
        '12345',
        '1234567',
        '12a456',
        ' 12345',
        '123 456',
        '-12345',
      ]) {
        expect(
          PinHasher.isValidFormat(invalid),
          isFalse,
          reason: 'PIN inválido: "$invalid"',
        );
        expect(
          () => PinHasher.ensureValidFormat(invalid),
          throwsA(
            isA<ValidationException>().having(
              (e) => e.message,
              'message',
              'El PIN debe tener exactamente 6 dígitos.',
            ),
          ),
        );
      }

      expect(() => PinHasher.ensureValidFormat('123456'), returnsNormally);
    });

    test('genera sales aleatorias de 16 bytes', () {
      final first = PinHasher.generateSalt();
      final second = PinHasher.generateSalt();

      expect(first, hasLength(16));
      expect(second, hasLength(16));
      expect(first, isNot(equals(second)));
    });

    test('PBKDF2-HMAC-SHA256 coincide con los vectores de referencia', () {
      // Vectores estándar de PBKDF2-HMAC-SHA256 con contraseña "password",
      // sal "salt" y 32 bytes de salida.
      final salt = Uint8List.fromList('salt'.codeUnits);

      expect(
        _hex(PinHasher.hash('password', salt, iterations: 1)),
        '120fb6cffcf8b32c43e7225256c4f837a86548c92ccc35480805987cb70be17b',
      );
      expect(
        _hex(PinHasher.hash('password', salt, iterations: 2)),
        'ae4d0c95af6b46d32d0adff928f06dd02a303f8ef3c251dfd6e2d85a95474c43',
      );
      expect(
        _hex(PinHasher.hash('password', salt, iterations: 4096)),
        'c5e478d59288c841aa530db6845c4c8d962893a001ce4e11a4963873aa98134a',
      );
    });

    test('rechaza un número de iteraciones menor que 1', () {
      expect(
        () => PinHasher.hash('123456', PinHasher.generateSalt(), iterations: 0),
        throwsArgumentError,
      );
    });

    test('el mismo PIN con la misma sal produce siempre el mismo hash', () {
      final salt = PinHasher.generateSalt();
      final a = PinHasher.hash('123456', salt, iterations: 10);
      final b = PinHasher.hash('123456', salt, iterations: 10);
      final c = PinHasher.hash('654321', salt, iterations: 10);

      expect(a, equals(b));
      expect(a, isNot(equals(c)));
      expect(a, hasLength(32));
      // El hash nunca contiene el PIN en claro.
      expect(String.fromCharCodes(a), isNot(contains('123456')));
    });

    test('codifica y decodifica en base 64', () {
      final bytes = PinHasher.hash('123456', PinHasher.generateSalt());
      expect(PinHasher.decode(PinHasher.encode(bytes)), equals(bytes));
    });

    test('compara en tiempo constante', () {
      expect(PinHasher.constantTimeEquals([1, 2, 3], [1, 2, 3]), isTrue);
      expect(PinHasher.constantTimeEquals([1, 2, 3], [1, 2, 4]), isFalse);
      expect(PinHasher.constantTimeEquals([1, 2, 3], [1, 2]), isFalse);
      expect(PinHasher.constantTimeEquals([], []), isTrue);
    });
  });
}
