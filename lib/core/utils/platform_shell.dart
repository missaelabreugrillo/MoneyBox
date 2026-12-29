import 'dart:io';

/// Abre el Explorador de Windows en una carpeta o seleccionando un archivo.
///
/// No usa plugins: lanza `explorer.exe` como proceso independiente.
Future<void> openInFileExplorer(String path) async {
  if (!Platform.isWindows) return;
  final target = path.replaceAll('/', r'\');
  final isFile = await FileSystemEntity.isFile(target);
  if (isFile) {
    await Process.start(
      'explorer.exe',
      ['/select,', target],
      mode: ProcessStartMode.detached,
    );
  } else {
    await Process.start(
      'explorer.exe',
      [target],
      mode: ProcessStartMode.detached,
    );
  }
}
