import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'core/utils/database_paths.dart';
import 'data/database/app_database.dart';
import 'data/providers.dart';
import 'domain/models/app_settings.dart';
import 'domain/services/recurring_processor.dart';
import 'features/auth/lock_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 1. Aseguramos que existan las carpetas de datos y copias de seguridad.
  await DatabasePaths.ensureDirectories();

  // 2. Abrimos (o creamos) la base de datos SQLite local.
  final database = AppDatabase.open(DatabasePaths.databaseFile);

  // 2b. Nos aseguramos de que exista el perfil del administrador (por ejemplo,
  // si la base de datos viene de una versión anterior de la aplicación).
  try {
    await database.adminDao.ensureProfile();
  } catch (error, stack) {
    debugPrint('No se pudo preparar el perfil del administrador: $error\n$stack');
  }

  // 3. Generamos los movimientos de las reglas recurrentes que ya vencieron.
  try {
    await RecurringProcessor(database).processDue(DateTime.now());
  } catch (error, stack) {
    debugPrint('No se pudieron procesar las reglas recurrentes: $error\n$stack');
  }

  // 4. Entregamos esa base de datos a Riverpod y arrancamos la interfaz.
  final container = ProviderContainer(
    overrides: [
      databaseProvider.overrideWith(
        () => DatabaseController.withInstance(database),
      ),
    ],
  );
  runApp(
    UncontrolledProviderScope(
      container: container,
      child: const MoneyBoxApp(),
    ),
  );
}

/// Aplicación MoneyBox: tema claro/oscuro, idioma español y navegación.
class MoneyBoxApp extends ConsumerWidget {
  const MoneyBoxApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider);
    final router = ref.watch(routerProvider);

    return MaterialApp.router(
      title: 'MoneyBox',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: switch (settings.themeMode) {
        AppThemeMode.system => ThemeMode.system,
        AppThemeMode.light => ThemeMode.light,
        AppThemeMode.dark => ThemeMode.dark,
      },
      locale: const Locale('es'),
      supportedLocales: const [Locale('es')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      routerConfig: router,
      // Si el administrador tiene PIN, la aplicación queda cubierta por la
      // pantalla de bloqueo hasta que lo introduce.
      builder: (context, child) =>
          AccessGate(child: child ?? const SizedBox.shrink()),
    );
  }
}
