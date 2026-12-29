import 'dart:typed_data';

/// Tamaño máximo permitido para la foto de perfil (4 MB).
const int maxProfilePhotoBytes = 4 * 1024 * 1024;

const String profilePhotoFormatsLabel = 'PNG, JPG, WebP, GIF o BMP';

/// Comprueba que [bytes] sea una imagen de un formato soportado y que no
/// supere el tamaño máximo. Devuelve un mensaje de error listo para mostrar
/// al usuario, o `null` si la imagen es válida.
String? validateProfilePhoto(Uint8List bytes) {
  if (bytes.isEmpty) {
    return 'El archivo de imagen está vacío.';
  }
  if (bytes.length > maxProfilePhotoBytes) {
    return 'La imagen no puede superar los 4 MB.';
  }
  if (!looksLikeSupportedImage(bytes)) {
    return 'El archivo no es una imagen compatible. Usa $profilePhotoFormatsLabel.';
  }
  return null;
}

/// Reconoce PNG, JPEG, GIF, BMP y WebP por su firma (cabecera binaria).
bool looksLikeSupportedImage(Uint8List bytes) {
  bool startsWith(List<int> signature) {
    if (bytes.length < signature.length) return false;
    for (var i = 0; i < signature.length; i++) {
      if (bytes[i] != signature[i]) return false;
    }
    return true;
  }

  // PNG: 89 50 4E 47 0D 0A 1A 0A
  if (startsWith(const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])) {
    return true;
  }
  // JPEG: FF D8 FF
  if (startsWith(const [0xFF, 0xD8, 0xFF])) return true;
  // GIF: "GIF87a" o "GIF89a"
  if (startsWith(const [0x47, 0x49, 0x46, 0x38, 0x37, 0x61]) ||
      startsWith(const [0x47, 0x49, 0x46, 0x38, 0x39, 0x61])) {
    return true;
  }
  // BMP: "BM"
  if (startsWith(const [0x42, 0x4D])) return true;
  // WebP: "RIFF" + 4 bytes de tamaño + "WEBP"
  if (bytes.length >= 12 &&
      startsWith(const [0x52, 0x49, 0x46, 0x46]) &&
      bytes[8] == 0x57 &&
      bytes[9] == 0x45 &&
      bytes[10] == 0x42 &&
      bytes[11] == 0x50) {
    return true;
  }
  return false;
}
