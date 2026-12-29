import 'package:material_ui/material_ui.dart';

/// Logotipo de MoneyBox: el mismo icono de la aplicación y del instalador.
///
/// El archivo `assets/images/app_icon.png` se genera a partir de `icono.png`;
/// el icono de Windows e Inno Setup vive en `windows/runner/resources/app_icon.ico`.
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 36});

  final double size;

  static const String assetPath = 'assets/images/app_icon.png';

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      assetPath,
      width: size,
      height: size,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.high,
      excludeFromSemantics: true,
    );
  }
}
