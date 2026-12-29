import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

/// Avatar circular del administrador: muestra la foto de perfil o, si no hay,
/// la inicial de su nombre sobre un degradado con los colores de la app.
class AdminAvatar extends StatelessWidget {
  const AdminAvatar({
    super.key,
    required this.name,
    this.photo,
    this.size = 48,
  });

  final String name;
  final Uint8List? photo;
  final double size;

  @override
  Widget build(BuildContext context) {
    final bytes = photo;
    if (bytes != null && bytes.isNotEmpty) {
      return ClipOval(
        child: Image.memory(
          bytes,
          width: size,
          height: size,
          fit: BoxFit.cover,
          gaplessPlayback: true,
          errorBuilder: (context, error, stackTrace) => _fallback(),
        ),
      );
    }
    return _fallback();
  }

  Widget _fallback() {
    final trimmed = name.trim();
    final initial = trimmed.isEmpty ? '' : trimmed.substring(0, 1).toUpperCase();
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          colors: [Color(0xFF0F766E), Color(0xFF14B8A6)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: initial.isEmpty
          ? Icon(Icons.person_rounded, size: size * 0.55, color: Colors.white)
          : Text(
              initial,
              style: TextStyle(
                color: Colors.white,
                fontSize: size * 0.42,
                fontWeight: FontWeight.w700,
                height: 1,
              ),
            ),
    );
  }
}
