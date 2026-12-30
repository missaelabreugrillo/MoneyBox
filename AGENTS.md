# AGENTS.md

Flutter Windows desktop personal-finance app **MoneyBox**: Spanish UI, USD default, 100% local SQLite. Not a git repo.

## Commands (PowerShell)

pub.dev returns 403 here; always set the mirror before any pub/test/build/codegen command:

```powershell
$env:PUB_HOSTED_URL = 'https://pub.flutter-io.cn'
& 'C:\flutter\bin\flutter.bat' analyze
& 'C:\flutter\bin\flutter.bat' test
& 'C:\flutter\bin\flutter.bat' test test\widget_test.dart --plain-name "texto del test"
& 'C:\flutter\bin\flutter.bat' build windows --release
& 'C:\Program Files (x86)\Inno Setup 6\ISCC.exe' installer\MoneyBox.iss
```

- Verify order: `analyze` → `test` → `build windows --release`. Release exe: `build\windows\x64\runner\Release\money_box.exe`; distribute the whole `Release` folder.
- Installer: `installer\MoneyBox.iss` (Inno Setup 6, Spanish, per-machine install to `{autopf}\MoneyBox`) packages the `Release` folder and outputs `dist\MoneyBox-Setup-1.0.0.exe`. Bump `MyAppVersion`/`VersionInfoVersion` in the script together with `pubspec.yaml`, and rebuild the release before compiling the installer. The installer must not delete `%APPDATA%\MoneyBox` on uninstall.
- After changing Drift tables/queries in `lib/data/database/`: `dart run build_runner build` (no `--delete-conflicting-outputs`); keep `app_database.g.dart` in sync.
- Tests must not touch the user's real data. Real exe smoke tests do read `%APPDATA%\MoneyBox\money_box.sqlite` and `HKCU\Software\MoneyBox\Window`; never corrupt them and remove the registry key you created after testing.

## Architecture

- `lib/main.dart`: opens DB, ensures admin profile, processes recurring rules, then `runApp` with an `UncontrolledProviderScope`. `MoneyBoxApp` lives in the same file.
- `lib/data/providers.dart`: `databaseProvider` (`DatabaseController`), `appSettingsProvider`, session/PIN, backups and the `folderPickerProvider` test hook.
- `lib/data/database/`: Drift schema v2 (`AdminProfiles` added in v2), migrations in `app_database.dart`, `views.dart` (computed balances), `daos/`, `seed_data.dart`.
- `lib/domain/services/`: pure calculation/export/backup/PIN logic (unit-testable, no Flutter deps). `lib/features/<section>/`: pages and dialogs. `lib/core/`: theme, router, shell/sidebar, shared widgets, utils.
- Use `package:material_ui/material_ui.dart` for UI imports (not `flutter/material.dart`).
- Riverpod 3.5: `Override` is not exported by `flutter_riverpod.dart`; import `package:flutter_riverpod/misc.dart show Override`.
- **No Flutter plugins** (no symlinks/Developer Mode). Native Windows features must be hand-written:
  - Dart side via `dart:ffi` manual `DynamicLibrary` bindings in `lib/core/utils/file_dialog.dart` (comdlg32 `GetOpenFileNameW`, shell32 `SHBrowseForFolderW` + ole32).
  - Window/taskbar behavior in the C++ runner (`windows/runner/`).
- Money is stored as integer cents; transaction `amountCents` is positive; a transfer is one row with `accountId` + `toAccountId` and no category. Only active accounts count toward total balance.

## Product rules that are easy to break

- PIN is configured only in the admin profile (`ProfileDialog`, opened from sidebar or Ajustes → Perfil → «Editar perfil»), never in Ajustes. Lock screen has **no unlock button**: six `_PinBox` boxes (`ValueKey('pin_box_$i')`) over an invisible autofocus `TextField`, `*` marks as you type, auto-verify 140 ms after 6 digits.
- Backup folder setting lives in `settings` table under `backup_directory`; empty/absent = default `%APPDATA%\MoneyBox\backups`. Changing it never moves old backups; the list shows only the current folder (use `BackupService.resolveDirectory`).
- All user-facing strings and `README.md` are Spanish; keep them that way.
- The app was renamed from **MoneyStorage** to **MoneyBox**. `DatabasePaths.ensureDirectories()` copies a legacy `%APPDATA%\MoneyStorage\money_storage.sqlite` (plus backups) into `%APPDATA%\MoneyBox` when no new DB exists; the old folder is left in place. Backup listing/describing accepts both `money_box_*` and legacy `money_storage_*` names (sorted by timestamp), and `LoadSavedPlacement` falls back to `HKCU\Software\MoneyStorage\Window`. Keep these legacy paths working; don't reintroduce "MoneyStorage" as visible branding.

## Widget tests (`test/widget_test.dart`)

- In-memory DB: `AppDatabase(NativeDatabase.memory())`; override `databaseProvider` with `DatabaseController.withInstance(db)`. Use `createContainer(extraOverrides: ..., mockEmptyBackups: ...)`; overriding `backupsProvider` while `mockEmptyBackups` is true fails with "Tried to override a provider twice", so pass `mockEmptyBackups: false`.
- Icons are not rendered in tests (no font); assert on text, keys, tooltips, widget types.
- Never `await` real file/async work directly inside `testWidgets` (fake async hangs/times out). Create temp dirs with `Directory.systemTemp.createTempSync(...)`, and for real I/O handlers (e.g. folder picker) loop `tester.runAsync(() => Future.delayed(...))` + `tester.pump()` until the DB setting updates, or inject fakes via provider overrides.

## Native runner (`windows/runner/`)

- MSVC builds with C++17 `/W4 /WX`; warnings are errors. Min window is 1024×680 logical px (DPI-scaled).
- External link libs: add to `windows/runner/CMakeLists.txt` (currently `dwmapi.lib`; user32/shell32/ole32 come via default Windows libs).
- `app_icon.ico` is generated from `icono.png` with 10 frames (16, 20, 24, 32, 40, 48, 64, 96, 128 and 256 px). Frames below 256 px must be 32-bit BMP/DIB and the 256 px frame PNG; Windows' shell mishandles PNG frames at taskbar sizes. The small frames crop the outer shadow and are sharpened for clarity. Taskbar identity needs `SetCurrentProcessExplicitAppUserModelID` in `main.cpp` plus `HICON` big/small in the `WNDCLASSEXW` and `WM_SETICON`.
- Window placement (normal/maximized/minimized + normal rect) is stored as binary `WINDOWPLACEMENT` in `HKCU\Software\MoneyBox\Window\Placement`, saved in `WM_DESTROY`, clamped to the monitor work area on load.
- Maximized restore has a deliberate trick: `ApplySavedPlacement` pre-maximizes the still-hidden window (`WS_MAXIMIZE` + `SetWindowPos` to work area inflated by `SM_CXFRAME`/`SM_CXPADDEDBORDER` via `GetSystemMetricsForDpi`) before Flutter creates its view, because resizing Flutter after showing causes a white flash. `Show()` then re-applies `SetWindowPlacement(SW_SHOWMAXIMIZED)` with the saved normal rect to fix the restore bounds. Do not "simplify" this back to `SetWindowPlacement` before `Show()` (it shows the window early) or to `ShowWindow(SW_SHOWMAXIMIZED)` on a normal-sized hidden window (white flash). Verify changes with a real launch and check `GetWindowPlacement` normal rect + restore behavior.
- `LoadSavedPlacement`/`NormalizeShowCommand` map any saved show state to normal/maximized/minimized; `SetWindowPlacement` makes a hidden window visible, so only `ShowWindow` may reveal it (after Flutter's first frame).
