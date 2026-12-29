import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:money_box/core/utils/image_validation.dart';

void main() {
  final png = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0, 0]);
  final jpeg = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 0, 0]);
  final gif87 = Uint8List.fromList('GIF87a'.codeUnits);
  final gif89 = Uint8List.fromList('GIF89a'.codeUnits);
  final bmp = Uint8List.fromList([0x42, 0x4D, 0, 0]);
  final webp = Uint8List.fromList('RIFF\x24\x00\x00\x00WEBPVP8 '.codeUnits);

  group('looksLikeSupportedImage', () {
    test('acepta PNG, JPEG, GIF, BMP y WebP por su firma', () {
      expect(looksLikeSupportedImage(png), isTrue);
      expect(looksLikeSupportedImage(jpeg), isTrue);
      expect(looksLikeSupportedImage(gif87), isTrue);
      expect(looksLikeSupportedImage(gif89), isTrue);
      expect(looksLikeSupportedImage(bmp), isTrue);
      expect(looksLikeSupportedImage(webp), isTrue);
    });

    test('rechaza archivos que no son imágenes compatibles', () {
      expect(looksLikeSupportedImage(Uint8List(0)), isFalse);
      expect(looksLikeSupportedImage(Uint8List.fromList('hola mundo'.codeUnits)), isFalse);
      expect(looksLikeSupportedImage(Uint8List.fromList([0x89, 0x50, 0x4E])), isFalse);
      // RIFF pero no WebP (por ejemplo un WAV).
      expect(
        looksLikeSupportedImage(Uint8List.fromList('RIFF\x24\x00\x00\x00WAVE'.codeUnits)),
        isFalse,
      );
      // Empieza como WebP pero sin la firma WEBP completa.
      expect(
        looksLikeSupportedImage(Uint8List.fromList('RIFF\x24\x00\x00\x00WEBX'.codeUnits)),
        isFalse,
      );
    });
  });

  group('validateProfilePhoto', () {
    test('devuelve null para una imagen válida', () {
      expect(validateProfilePhoto(png), isNull);
      expect(validateProfilePhoto(jpeg), isNull);
    });

    test('avisa si el archivo está vacío', () {
      expect(validateProfilePhoto(Uint8List(0)), 'El archivo de imagen está vacío.');
    });

    test('avisa si supera los 4 MB', () {
      final huge = Uint8List(maxProfilePhotoBytes + 1)..setRange(0, png.length, png);
      expect(validateProfilePhoto(huge), 'La imagen no puede superar los 4 MB.');
    });

    test('avisa si el formato no es compatible', () {
      final text = Uint8List.fromList('esto no es una imagen'.codeUnits);
      expect(
        validateProfilePhoto(text),
        'El archivo no es una imagen compatible. Usa $profilePhotoFormatsLabel.',
      );
    });
  });
}
