import 'dart:ffi';

import 'package:flutter_test/flutter_test.dart';
import 'package:money_box/core/utils/file_dialog.dart';

void main() {
  test('la estructura OPENFILENAMEW tiene el tamaño esperado', () {
    // En Windows de 64 bits OPENFILENAMEW mide 152 bytes. Si este valor no
    // coincide, GetOpenFileNameW leería campos en posiciones incorrectas.
    if (sizeOf<IntPtr>() == 8) {
      expect(openFileNameStructSize, 152);
    } else {
      expect(openFileNameStructSize, 88);
    }
  });

  test('la estructura BROWSEINFOW tiene el tamaño esperado', () {
    // BROWSEINFOW mide 64 bytes en Windows x64 y 32 en x86. Si no coincide,
    // SHBrowseForFolderW leería mal los campos del diálogo de carpetas.
    if (sizeOf<IntPtr>() == 8) {
      expect(browseInfoStructSize, 64);
    } else {
      expect(browseInfoStructSize, 32);
    }
  });
}
