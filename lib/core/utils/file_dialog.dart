import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

// Diálogo nativo "Abrir" de Windows (comdlg32!GetOpenFileNameW) llamado
// directamente con dart:ffi. Así no hace falta ningún plugin nativo, que es
// justo lo que necesitamos para evitar problemas de enlaces simbólicos y
// compilación con plugins en este proyecto.

const int _ofnHideReadOnly = 0x00000004;
const int _ofnNoChangeDir = 0x00000008;
const int _ofnPathMustExist = 0x00000800;
const int _ofnFileMustExist = 0x00001000;
const int _ofnExplorer = 0x00080000;

const int _maxPathLength = 1024;

/// Equivalente a la estructura `OPENFILENAMEW` de 64 bits (152 bytes).
final class _OpenFileNameW extends Struct {
  @Uint32()
  external int lStructSize;

  external Pointer<Void> hwndOwner;
  external Pointer<Void> hInstance;
  external Pointer<Utf16> lpstrFilter;
  external Pointer<Utf16> lpstrCustomFilter;

  @Uint32()
  external int nMaxCustFilter;

  @Uint32()
  external int nFilterIndex;

  external Pointer<Utf16> lpstrFile;

  @Uint32()
  external int nMaxFile;

  external Pointer<Utf16> lpstrFileTitle;

  @Uint32()
  external int nMaxFileTitle;

  external Pointer<Utf16> lpstrInitialDir;
  external Pointer<Utf16> lpstrTitle;

  @Uint32()
  external int flags;

  @Uint16()
  external int nFileOffset;

  @Uint16()
  external int nFileExtension;

  external Pointer<Utf16> lpstrDefExt;

  /// `LPARAM lCustData` (tamaño de puntero). No lo usamos: siempre va a null.
  external Pointer<Void> lCustData;
  external Pointer<Void> lpfnHook;
  external Pointer<Utf16> lpTemplateName;
  external Pointer<Void> pvReserved;

  @Uint32()
  external int dwReserved;

  @Uint32()
  external int flagsEx;
}

typedef _GetOpenFileNameNative = Int32 Function(Pointer<_OpenFileNameW>);
typedef _GetOpenFileNameDart = int Function(Pointer<_OpenFileNameW>);
typedef _GetForegroundWindowNative = Pointer<Void> Function();
typedef _GetForegroundWindowDart = Pointer<Void> Function();

/// Tamaño en bytes de la estructura nativa (comprobado en las pruebas).
int get openFileNameStructSize => sizeOf<_OpenFileNameW>();

/// Muestra el diálogo nativo de Windows para elegir una imagen.
///
/// Devuelve la ruta del archivo seleccionado o `null` si el usuario cancela
/// (o si la plataforma no es Windows). No debe llamarse desde los tests.
Future<String?> pickImageFile({
  String title = 'Selecciona una foto de perfil',
}) async {
  if (!Platform.isWindows) return null;

  final comdlg32 = DynamicLibrary.open('comdlg32.dll');
  final user32 = DynamicLibrary.open('user32.dll');
  final getOpenFileName = comdlg32
      .lookupFunction<_GetOpenFileNameNative, _GetOpenFileNameDart>(
    'GetOpenFileNameW',
  );
  final getForegroundWindow = user32
      .lookupFunction<_GetForegroundWindowNative, _GetForegroundWindowDart>(
    'GetForegroundWindow',
  );

  final params = calloc<_OpenFileNameW>();
  final fileBuffer = calloc<Uint16>(_maxPathLength);
  // El filtro de Windows es una lista de pares "descripción\0patrón\0"
  // terminada en doble NUL. En Dart el byte nulo se escribe \x00.
  final filter = 'Imágenes\x00*.png;*.jpg;*.jpeg;*.webp;*.gif;*.bmp\x00'
          'Todos los archivos\x00*.*\x00\x00'
      .toNativeUtf16();
  final titlePtr = title.toNativeUtf16();
  final defaultExtension = 'png'.toNativeUtf16();
  try {
    params.ref
      ..lStructSize = sizeOf<_OpenFileNameW>()
      ..hwndOwner = getForegroundWindow()
      ..lpstrFilter = filter
      ..nFilterIndex = 1
      ..lpstrFile = fileBuffer.cast<Utf16>()
      ..nMaxFile = _maxPathLength
      ..lpstrTitle = titlePtr
      ..lpstrDefExt = defaultExtension
      ..flags = _ofnExplorer |
          _ofnFileMustExist |
          _ofnPathMustExist |
          _ofnNoChangeDir |
          _ofnHideReadOnly;

    final accepted = getOpenFileName(params);
    if (accepted == 0) return null;
    final selected = fileBuffer.cast<Utf16>().toDartString();
    return selected.isEmpty ? null : selected;
  } finally {
    calloc.free(params);
    calloc.free(fileBuffer);
    calloc.free(filter);
    calloc.free(titlePtr);
    calloc.free(defaultExtension);
  }
}

// ---------------------------------------------------------------------------
// Diálogo nativo para elegir una carpeta (shell32!SHBrowseForFolderW)
// ---------------------------------------------------------------------------

const int _bifReturnOnlyFsDirs = 0x00000001;
const int _bifEditBox = 0x00000010;
const int _bifNewDialogStyle = 0x00000040;
const int _coinitApartmentThreaded = 0x00000002;

/// Equivalente a la estructura `BROWSEINFOW` de 64 bits (64 bytes).
final class _BrowseInfoW extends Struct {
  external Pointer<Void> hwndOwner;
  external Pointer<Void> pidlRoot;
  external Pointer<Utf16> pszDisplayName;
  external Pointer<Utf16> lpszTitle;

  @Uint32()
  external int ulFlags;

  external Pointer<Void> lpfn;
  external Pointer<Void> lParam;

  @Int32()
  external int iImage;
}

typedef _SHBrowseForFolderNative = Pointer<Void> Function(
  Pointer<_BrowseInfoW>,
);
typedef _SHBrowseForFolderDart = Pointer<Void> Function(
  Pointer<_BrowseInfoW>,
);
typedef _SHGetPathFromIDListNative = Int32 Function(
  Pointer<Void>,
  Pointer<Utf16>,
);
typedef _SHGetPathFromIDListDart = int Function(Pointer<Void>, Pointer<Utf16>);
typedef _CoTaskMemFreeNative = Void Function(Pointer<Void>);
typedef _CoTaskMemFreeDart = void Function(Pointer<Void>);
typedef _CoInitializeExNative = Int32 Function(Pointer<Void>, Uint32);
typedef _CoInitializeExDart = int Function(Pointer<Void>, int);
typedef _CoUninitializeNative = Void Function();
typedef _CoUninitializeDart = void Function();

/// Tamaño en bytes de la estructura nativa (comprobado en las pruebas).
int get browseInfoStructSize => sizeOf<_BrowseInfoW>();

/// Firma del selector nativo de carpetas; se puede sustituir en las pruebas.
typedef FolderPicker = Future<String?> Function({String title});

/// Muestra el diálogo nativo de Windows para elegir una carpeta existente.
///
/// Devuelve la ruta de la carpeta seleccionada o `null` si el usuario cancela
/// (o si la plataforma no es Windows). No debe llamarse desde los tests.
Future<String?> pickFolder({
  String title = 'Selecciona una carpeta',
}) async {
  if (!Platform.isWindows) return null;

  final shell32 = DynamicLibrary.open('shell32.dll');
  final ole32 = DynamicLibrary.open('ole32.dll');
  final user32 = DynamicLibrary.open('user32.dll');
  final browseForFolder = shell32
      .lookupFunction<_SHBrowseForFolderNative, _SHBrowseForFolderDart>(
    'SHBrowseForFolderW',
  );
  final getPathFromIdList = shell32
      .lookupFunction<_SHGetPathFromIDListNative, _SHGetPathFromIDListDart>(
    'SHGetPathFromIDListW',
  );
  final coTaskMemFree = ole32
      .lookupFunction<_CoTaskMemFreeNative, _CoTaskMemFreeDart>(
    'CoTaskMemFree',
  );
  final coInitializeEx = ole32
      .lookupFunction<_CoInitializeExNative, _CoInitializeExDart>(
    'CoInitializeEx',
  );
  final coUninitialize = ole32
      .lookupFunction<_CoUninitializeNative, _CoUninitializeDart>(
    'CoUninitialize',
  );
  final getForegroundWindow = user32
      .lookupFunction<_GetForegroundWindowNative, _GetForegroundWindowDart>(
    'GetForegroundWindow',
  );

  // El estilo moderno del diálogo (BIF_NEWDIALOGSTYLE) necesita COM en este
  // hilo. El runner ya lo inicializó, pero por si acaso lo aseguramos.
  final hr = coInitializeEx(nullptr, _coinitApartmentThreaded);
  final shouldUninitialize = hr == 0; // S_OK (S_FALSE ya estaba iniciado)

  final params = calloc<_BrowseInfoW>();
  final displayBuffer = calloc<Uint16>(_maxPathLength);
  final pathBuffer = calloc<Uint16>(_maxPathLength);
  final titlePtr = title.toNativeUtf16();
  try {
    params.ref
      ..hwndOwner = getForegroundWindow()
      ..pidlRoot = nullptr
      ..pszDisplayName = displayBuffer.cast<Utf16>()
      ..lpszTitle = titlePtr
      ..ulFlags = _bifReturnOnlyFsDirs | _bifEditBox | _bifNewDialogStyle
      ..lpfn = nullptr
      ..lParam = nullptr
      ..iImage = 0;

    final pidl = browseForFolder(params);
    if (pidl == nullptr) return null;
    try {
      final written = getPathFromIdList(pidl, pathBuffer.cast<Utf16>());
      if (written == 0) return null;
      final selected = pathBuffer.cast<Utf16>().toDartString();
      return selected.isEmpty ? null : selected;
    } finally {
      // El PIDL devuelto por SHBrowseForFolderW se libera con CoTaskMemFree.
      coTaskMemFree(pidl);
    }
  } finally {
    calloc.free(params);
    calloc.free(displayBuffer);
    calloc.free(pathBuffer);
    calloc.free(titlePtr);
    if (shouldUninitialize) coUninitialize();
  }
}
