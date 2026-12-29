import 'package:flutter_test/flutter_test.dart';
import 'package:money_box/domain/models/app_settings.dart';

void main() {
  group('AppSettings', () {
    test('valores por defecto: USD, tema del sistema y carpeta de copias predeterminada', () {
      const settings = AppSettings.defaults;
      expect(settings.currencyCode, 'USD');
      expect(settings.currency.symbol, r'$');
      expect(settings.themeMode, AppThemeMode.system);
      expect(settings.backupDirectory, isNull);
    });

    test('fromMap interpreta la carpeta de copias personalizada', () {
      final custom = AppSettings.fromMap({
        SettingKeys.backupDirectory: r'  D:\Copias\MoneyBox  ',
      });
      expect(custom.backupDirectory, r'D:\Copias\MoneyBox');

      final empty = AppSettings.fromMap({SettingKeys.backupDirectory: '   '});
      expect(empty.backupDirectory, isNull);
    });

    test('fromMap interpreta moneda y tema guardados', () {
      final dark = AppSettings.fromMap({
        SettingKeys.currency: 'EUR',
        SettingKeys.themeMode: 'dark',
      });
      expect(dark.currencyCode, 'EUR');
      expect(dark.currency.symbol, '€');
      expect(dark.themeMode, AppThemeMode.dark);

      final light = AppSettings.fromMap({SettingKeys.themeMode: 'light'});
      expect(light.currencyCode, 'USD');
      expect(light.themeMode, AppThemeMode.light);
    });

    test('fromMap usa los valores por defecto ante datos ausentes o inválidos', () {
      final empty = AppSettings.fromMap(const {});
      expect(empty.currencyCode, 'USD');
      expect(empty.themeMode, AppThemeMode.system);

      final invalid = AppSettings.fromMap({
        SettingKeys.currency: 'XYZ',
        SettingKeys.themeMode: 'neon',
      });
      expect(invalid.currencyCode, 'USD');
      expect(invalid.themeMode, AppThemeMode.system);
    });

    test('copyWith solo cambia lo indicado', () {
      final changed = AppSettings.defaults.copyWith(
        currencyCode: 'PEN',
        themeMode: AppThemeMode.dark,
        backupDirectory: r'E:\Copias',
      );
      expect(changed.currencyCode, 'PEN');
      expect(changed.themeMode, AppThemeMode.dark);
      expect(changed.backupDirectory, r'E:\Copias');

      final same = changed.copyWith();
      expect(same.currencyCode, 'PEN');
      expect(same.themeMode, AppThemeMode.dark);
      expect(same.backupDirectory, r'E:\Copias');
    });
  });
}
