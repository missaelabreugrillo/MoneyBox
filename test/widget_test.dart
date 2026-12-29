import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:money_box/core/utils/database_paths.dart';
import 'package:money_box/core/utils/image_validation.dart';
import 'package:money_box/core/widgets/surface_card.dart';
import 'package:money_box/data/database/app_database.dart';
import 'package:money_box/data/providers.dart';
import 'package:money_box/domain/models/app_settings.dart';
import 'package:money_box/main.dart';

void main() {
  late AppDatabase db;
  late ProviderContainer container;

  void createContainer({
    List<Override> extraOverrides = const [],
    bool mockEmptyBackups = true,
  }) {
    container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWith(
          () => DatabaseController.withInstance(db),
        ),
        // Evitamos leer la carpeta real de copias de seguridad en los tests.
        if (mockEmptyBackups)
          backupsProvider.overrideWith((ref) async => const <BackupEntry>[]),
        ...extraOverrides,
      ],
    );
  }

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    createContainer();
  });

  tearDown(() {
    // El contenedor cierra la base de datos en su dispose.
    container.dispose();
  });

  Future<void> pumpApp(
    WidgetTester tester, {
    Size size = const Size(1440, 1000),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MoneyBoxApp(),
      ),
    );
    await tester.pumpAndSettle();
    addTearDown(() async {
      // Desmontamos la interfaz antes de que tearDown cierre la base de datos.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  }

  /// Pulsa una entrada de la barra lateral (la primera aparición del texto,
  /// ya que la barra está antes que la página en el árbol de widgets).
  Future<void> goToSection(WidgetTester tester, String label) async {
    await tester.tap(find.text(label).first);
    await tester.pumpAndSettle();
  }

  testWidgets('muestra el panel con los datos iniciales', (tester) async {
    await pumpApp(tester);

    expect(find.text('MoneyBox'), findsOneWidget);
    expect(find.text('Panel'), findsWidgets);
    expect(find.text('Saldo total'), findsWidgets);
    expect(find.text('Ingresos del mes'), findsOneWidget);
    expect(find.text('Gastos del mes'), findsOneWidget);
    expect(find.text('Ahorro del mes'), findsOneWidget);
    expect(find.text('Flujo de los últimos 6 meses'), findsOneWidget);
    expect(find.text('Aún no hay movimientos'), findsOneWidget);
    expect(find.text('Aún no tienes metas de ahorro'), findsOneWidget);
    expect(find.text('Próximos recurrentes'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Nuevo movimiento'), findsOneWidget);
    // La cuenta "Efectivo" existe y el saldo total arranca en cero.
    expect(find.text(r'$0.00'), findsWidgets);
  });

  testWidgets('navega por todas las secciones desde la barra lateral', (tester) async {
    await pumpApp(tester);

    await goToSection(tester, 'Movimientos');
    expect(find.text('Registrar el primero'), findsOneWidget);

    await goToSection(tester, 'Cuentas');
    expect(find.text('Patrimonio neto'), findsOneWidget);
    expect(find.text('Efectivo'), findsWidgets);

    await goToSection(tester, 'Categorías');
    expect(find.text('Gastos (10)'), findsOneWidget);
    expect(find.text('Ingresos (5)'), findsOneWidget);
    expect(find.text('Comida'), findsOneWidget);
    expect(find.text('Pulsa una categoría para editarla.'), findsOneWidget);

    await goToSection(tester, 'Presupuestos');
    expect(find.textContaining('Sin presupuestos para'), findsOneWidget);

    await goToSection(tester, 'Metas de ahorro');
    expect(find.text('Aún no tienes metas de ahorro'), findsOneWidget);

    await goToSection(tester, 'Recurrentes');
    expect(find.text('Aún no tienes reglas recurrentes'), findsOneWidget);

    await goToSection(tester, 'Informes');
    expect(find.text('Sin movimientos en este periodo'), findsOneWidget);
    expect(find.text('Últimos 6 meses'), findsOneWidget);

    await goToSection(tester, 'Ajustes');
    expect(find.text('Apariencia'), findsOneWidget);
    expect(find.text('Datos y copias de seguridad'), findsOneWidget);
    expect(find.text('Exportar movimientos a CSV'), findsOneWidget);
    expect(find.text('Ubicación de la base de datos'), findsNothing);
    expect(find.byTooltip('Abrir carpeta de datos'), findsNothing);

    await goToSection(tester, 'Panel');
    expect(find.text('Flujo de los últimos 6 meses'), findsOneWidget);
  });

  testWidgets('registra un gasto desde el panel, lo muestra y lo elimina', (tester) async {
    await pumpApp(tester);

    await tester.tap(find.widgetWithText(FilledButton, 'Nuevo movimiento'));
    await tester.pumpAndSettle();
    expect(
      find.text('Registra un ingreso, un gasto o una transferencia.'),
      findsOneWidget,
    );

    // Importe.
    final amountField = find.ancestor(
      of: find.text('Importe'),
      matching: find.byType(TextFormField),
    );
    await tester.enterText(amountField.first, '125.50');

    // Categoría: el desplegable arranca en "Sin categoría".
    await tester.tap(find.text('Sin categoría').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Comida').last);
    await tester.pumpAndSettle();

    // Nota.
    final noteField = find.ancestor(
      of: find.text('Nota (opcional)'),
      matching: find.byType(TextFormField),
    );
    await tester.enterText(noteField.first, 'Cena');

    await tester.tap(find.widgetWithText(FilledButton, 'Guardar'));
    await tester.pumpAndSettle();

    expect(find.text('Movimiento guardado correctamente.'), findsOneWidget);
    // El gasto resta del saldo total y suma en "Gastos del mes".
    expect(find.text(r'-$125.50'), findsWidgets);
    expect(find.text(r'$125.50'), findsWidgets);
    expect(find.text('Comida'), findsWidgets);

    // En Movimientos aparece agrupado con su título, nota e importe.
    await goToSection(tester, 'Movimientos');
    expect(find.text('1 movimiento'), findsWidgets);
    expect(find.text('Comida'), findsWidgets);
    expect(find.text('Efectivo · Cena'), findsOneWidget);
    expect(find.text(r'-$125.50'), findsWidgets);

    // Eliminar el movimiento con el menú contextual y confirmar.
    await tester.tap(find.byIcon(Icons.more_vert_rounded).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Eliminar'));
    await tester.pumpAndSettle();
    expect(find.text('¿Eliminar movimiento?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Eliminar'));
    await tester.pumpAndSettle();

    expect(find.text('Movimiento eliminado.'), findsOneWidget);
    expect(find.text('Aún no hay movimientos'), findsOneWidget);
    expect(find.text('Registrar el primero'), findsOneWidget);
  });

  testWidgets('valida el importe vacío en el diálogo de movimiento', (tester) async {
    await pumpApp(tester);

    await tester.tap(find.widgetWithText(FilledButton, 'Nuevo movimiento'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Guardar'));
    await tester.pumpAndSettle();

    expect(
      find.text('Introduce un importe válido mayor que cero.'),
      findsOneWidget,
    );
    // El diálogo sigue abierto.
    expect(
      find.text('Registra un ingreso, un gasto o una transferencia.'),
      findsOneWidget,
    );
  });

  testWidgets('crea una cuenta desde la sección Cuentas', (tester) async {
    await pumpApp(tester);
    await goToSection(tester, 'Cuentas');

    await tester.tap(find.widgetWithText(FilledButton, 'Nueva cuenta'));
    await tester.pumpAndSettle();
    expect(find.text('Añade una cuenta para registrar tus movimientos.'), findsOneWidget);

    final fields = find.descendant(
      of: find.byType(Dialog),
      matching: find.byType(TextFormField),
    );
    expect(fields, findsNWidgets(2));
    await tester.enterText(fields.at(0), 'Banco');
    await tester.enterText(fields.at(1), '1500');

    await tester.tap(find.widgetWithText(FilledButton, 'Crear cuenta'));
    await tester.pumpAndSettle();

    expect(find.text('Cuenta creada correctamente.'), findsOneWidget);
    expect(find.text('Banco'), findsOneWidget);
    expect(find.text('Efectivo'), findsWidgets);
    expect(find.text('2 cuentas activas'), findsOneWidget);
    expect(find.text(r'$1,500.00'), findsWidgets);
  });

  testWidgets('crea un presupuesto mensual desde la sección Presupuestos', (tester) async {
    await pumpApp(tester);
    await goToSection(tester, 'Presupuestos');

    await tester.tap(find.widgetWithText(FilledButton, 'Nuevo presupuesto'));
    await tester.pumpAndSettle();
    expect(find.text('Categoría de gasto'), findsOneWidget);

    final limitField = find.descendant(
      of: find.byType(Dialog),
      matching: find.byType(TextFormField),
    );
    await tester.enterText(limitField.first, '500');
    await tester.tap(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.widgetWithText(FilledButton, 'Crear presupuesto'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Presupuesto creado correctamente.'), findsOneWidget);
    expect(find.textContaining('Sin presupuestos para'), findsNothing);
    expect(find.text('Comida'), findsWidgets);
    expect(find.text(r'$500.00'), findsWidgets);
    expect(find.textContaining('Quedan'), findsOneWidget);
  });

  testWidgets('la sección Ajustes cambia el tema a oscuro', (tester) async {
    await pumpApp(tester);
    await goToSection(tester, 'Ajustes');

    expect(
      tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
      ThemeMode.system,
    );

    await tester.tap(find.text('Oscuro'));
    await tester.pumpAndSettle();

    expect(
      tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
      ThemeMode.dark,
    );
    final theme = Theme.of(tester.element(find.text('Ajustes').first));
    expect(theme.brightness, Brightness.dark);
  });

  testWidgets('crea, edita y elimina una categoría de gasto', (tester) async {
    await pumpApp(tester);
    await goToSection(tester, 'Categorías');

    // Crear.
    await tester.tap(find.widgetWithText(FilledButton, 'Nueva categoría'));
    await tester.pumpAndSettle();
    expect(find.text('Las categorías te ayudan a clasificar tus ingresos y gastos.'), findsOneWidget);
    final nameField = find.descendant(
      of: find.byType(Dialog),
      matching: find.byType(TextFormField),
    );
    await tester.enterText(nameField, 'Mascotas');
    await tester.tap(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.widgetWithText(FilledButton, 'Crear categoría'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Categoría creada correctamente.'), findsOneWidget);
    expect(find.text('Gastos (11)'), findsOneWidget);
    expect(find.text('Mascotas'), findsOneWidget);
    expect(find.text('Sin movimientos · Personalizada'), findsWidgets);

    // Editar tocando la tarjeta.
    await tester.tap(find.text('Mascotas'));
    await tester.pumpAndSettle();
    expect(find.text('Editar categoría'), findsOneWidget);
    expect(find.text('Categoría de gasto'), findsOneWidget);
    expect(
      find.text('Cambia el nombre, el color o el icono. El tipo no se puede modificar.'),
      findsOneWidget,
    );
    final editField = find.descendant(
      of: find.byType(Dialog),
      matching: find.byType(TextFormField),
    );
    await tester.enterText(editField, 'Mascotas y veterinario');
    await tester.tap(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.widgetWithText(FilledButton, 'Guardar cambios'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Categoría actualizada.'), findsOneWidget);
    expect(find.text('Mascotas y veterinario'), findsOneWidget);
    expect(find.text('Mascotas'), findsNothing);

    // Eliminar desde el menú de la tarjeta.
    final card = find.ancestor(
      of: find.text('Mascotas y veterinario'),
      matching: find.byType(SurfaceCard),
    );
    await tester.tap(find.descendant(of: card, matching: find.byTooltip('Opciones')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Eliminar'));
    await tester.pumpAndSettle();
    expect(find.text('¿Eliminar categoría?'), findsOneWidget);
    expect(
      find.textContaining('Se eliminará la categoría "Mascotas y veterinario". No tiene movimientos'),
      findsOneWidget,
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Eliminar'));
    await tester.pumpAndSettle();

    expect(find.text('Categoría eliminada.'), findsOneWidget);
    expect(find.text('Mascotas y veterinario'), findsNothing);
    expect(find.text('Gastos (10)'), findsOneWidget);
  });

  testWidgets('crea una categoría de ingreso y valida nombres duplicados', (tester) async {
    await pumpApp(tester);
    await goToSection(tester, 'Categorías');

    await tester.tap(find.text('Ingresos (5)'));
    await tester.pumpAndSettle();
    expect(find.text('Salario'), findsOneWidget);
    expect(find.text('Comida'), findsNothing);

    // La nueva categoría hereda el tipo de la pestaña activa (ingreso).
    await tester.tap(find.widgetWithText(FilledButton, 'Nueva categoría'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(of: find.byType(Dialog), matching: find.byType(TextFormField)),
      'Bonos',
    );
    await tester.tap(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.widgetWithText(FilledButton, 'Crear categoría'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Categoría creada correctamente.'), findsOneWidget);
    expect(find.text('Ingresos (6)'), findsOneWidget);
    expect(find.text('Bonos'), findsOneWidget);

    // Nombre duplicado (sin distinguir mayúsculas) dentro del mismo tipo.
    await tester.tap(find.widgetWithText(FilledButton, 'Nueva categoría'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(of: find.byType(Dialog), matching: find.byType(TextFormField)),
      'salario',
    );
    await tester.tap(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.widgetWithText(FilledButton, 'Crear categoría'),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('Ya existe una categoría llamada "Salario" de ese tipo.'),
      findsOneWidget,
    );
    expect(find.text('Cancelar'), findsOneWidget);

    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();

    // La categoría de ingreso no aparece entre las de gasto.
    await tester.tap(find.text('Gastos (10)'));
    await tester.pumpAndSettle();
    expect(find.text('Bonos'), findsNothing);
    expect(find.text('Comida'), findsOneWidget);
  });

  testWidgets('eliminar una categoría usada avisa y conserva los movimientos sin categoría', (tester) async {
    await pumpApp(tester);

    // Gasto de $50 con la categoría "Comida".
    await tester.tap(find.widgetWithText(FilledButton, 'Nuevo movimiento'));
    await tester.pumpAndSettle();
    final amountField = find.ancestor(
      of: find.text('Importe'),
      matching: find.byType(TextFormField),
    );
    await tester.enterText(amountField.first, '50');
    await tester.tap(find.text('Sin categoría').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Comida').last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Guardar'));
    await tester.pumpAndSettle();
    expect(find.text('Movimiento guardado correctamente.'), findsOneWidget);

    await goToSection(tester, 'Categorías');
    expect(find.text('1 movimiento · Predeterminada'), findsOneWidget);

    final card = find.ancestor(of: find.text('Comida'), matching: find.byType(SurfaceCard));
    await tester.tap(find.descendant(of: card, matching: find.byTooltip('Opciones')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Eliminar'));
    await tester.pumpAndSettle();
    expect(find.text('¿Eliminar categoría?'), findsOneWidget);
    expect(
      find.textContaining(
        'El movimiento que la usa se conservará como "Sin categoría".',
      ),
      findsOneWidget,
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Eliminar'));
    await tester.pumpAndSettle();

    expect(find.text('Categoría eliminada.'), findsOneWidget);
    expect(find.text('Comida'), findsNothing);
    expect(find.text('Gastos (9)'), findsOneWidget);

    // El movimiento sigue existiendo, ahora sin categoría.
    await goToSection(tester, 'Movimientos');
    expect(find.text('Gasto sin categoría'), findsOneWidget);
    expect(find.text(r'-$50.00'), findsWidgets);
  });

  // -------------------------------------------------------------------------
  // Perfil del administrador y PIN de acceso
  // -------------------------------------------------------------------------

  Finder dialogButton(String label) => find.descendant(
        of: find.byType(Dialog),
        matching: find.widgetWithText(FilledButton, label),
      );

  Finder dialogOutlineButton(String label) => find.descendant(
        of: find.byType(Dialog),
        matching: find.widgetWithText(OutlinedButton, label),
      );

  Finder dialogTextButton(String label) => find.descendant(
        of: find.byType(Dialog),
        matching: find.widgetWithText(TextButton, label),
      );

  Finder pinField(String label) => find.descendant(
        of: find.byType(Dialog),
        matching: find.ancestor(
          of: find.text(label),
          matching: find.byType(TextFormField),
        ),
      );

  Finder pinBox(int index) => find.byKey(ValueKey('pin_box_$index'));

  bool pinBoxMarked(WidgetTester tester, int index) => find
      .descendant(of: pinBox(index), matching: find.text('*'))
      .evaluate()
      .isNotEmpty;

  /// Pulsa «Editar perfil» en Ajustes y abre el diálogo del administrador.
  Future<void> openProfileFromSettings(WidgetTester tester) async {
    await tester.tap(find.widgetWithText(OutlinedButton, 'Editar perfil'));
    await tester.pumpAndSettle();
    expect(find.text('Perfil de administrador'), findsOneWidget);
  }

  testWidgets('edita el perfil del administrador desde Ajustes', (tester) async {
    await pumpApp(tester);
    await goToSection(tester, 'Ajustes');

    expect(find.text('Perfil'), findsOneWidget);
    expect(find.text('Perfil y seguridad'), findsNothing);
    expect(find.text('Administrador · único usuario'), findsOneWidget);
    expect(
      find.text('Sin PIN de acceso (la aplicación se abre directamente)'),
      findsOneWidget,
    );
    expect(find.text('Administrador'), findsWidgets);
    // El PIN ya no se configura desde Ajustes, sino dentro del perfil.
    expect(find.text('Activar PIN'), findsNothing);
    expect(find.text('Cambiar PIN'), findsNothing);
    expect(find.text('Desactivar PIN'), findsNothing);

    await openProfileFromSettings(tester);

    expect(find.widgetWithText(OutlinedButton, 'Elegir foto...'), findsOneWidget);
    expect(find.textContaining('Formatos: $profilePhotoFormatsLabel'), findsOneWidget);
    expect(find.text('Quitar foto'), findsNothing);
    // La tarjeta del PIN vive dentro del perfil del administrador.
    expect(find.text('PIN de acceso'), findsOneWidget);
    expect(
      find.text('Desactivado: la aplicación se abre sin pedir código.'),
      findsOneWidget,
    );
    expect(dialogOutlineButton('Activar PIN'), findsOneWidget);

    final nameField = find.descendant(
      of: find.byType(Dialog),
      matching: find.byType(TextFormField),
    );

    // Nombre vacío: error de validación y el diálogo sigue abierto.
    await tester.enterText(nameField, '   ');
    await tester.tap(dialogButton('Guardar cambios'));
    await tester.pumpAndSettle();
    expect(find.text('El nombre es obligatorio.'), findsOneWidget);
    expect(find.text('Perfil de administrador'), findsOneWidget);

    await tester.enterText(nameField, 'María López');
    await tester.tap(dialogButton('Guardar cambios'));
    await tester.pumpAndSettle();

    expect(find.text('Perfil actualizado.'), findsOneWidget);
    expect(find.text('María López'), findsWidgets); // barra lateral y Ajustes
    expect(find.text('Perfil de administrador'), findsNothing);
    expect((await db.adminDao.getProfile())!.name, 'María López');
  });

  testWidgets('muestra la foto de perfil y permite quitarla', (tester) async {
    // PNG 1x1 válido.
    final photo = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
    );
    await db.adminDao.updateProfile(name: 'Ana', photo: photo);
    await pumpApp(tester);
    await goToSection(tester, 'Ajustes');

    // La barra lateral y Ajustes muestran la foto.
    expect(find.byType(Image), findsWidgets);

    await openProfileFromSettings(tester);
    expect(find.widgetWithText(OutlinedButton, 'Cambiar foto...'), findsOneWidget);
    expect(find.widgetWithText(TextButton, 'Quitar foto'), findsOneWidget);

    await tester.tap(find.widgetWithText(TextButton, 'Quitar foto'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(OutlinedButton, 'Elegir foto...'), findsOneWidget);
    expect(find.text('Quitar foto'), findsNothing);

    await tester.tap(dialogButton('Guardar cambios'));
    await tester.pumpAndSettle();
    expect(find.text('Perfil actualizado.'), findsOneWidget);

    final profile = await db.adminDao.getProfile();
    expect(profile!.name, 'Ana');
    expect(profile.photo, isNull);
  });

  testWidgets('activa el PIN desde el perfil, bloquea la sesión y la desbloquea escribiendo', (tester) async {
    await pumpApp(tester);
    await goToSection(tester, 'Ajustes');
    await openProfileFromSettings(tester);

    await tester.tap(dialogOutlineButton('Activar PIN'));
    await tester.pumpAndSettle();
    expect(find.text('Configurar PIN de acceso'), findsOneWidget);

    // PIN incompleto.
    await tester.enterText(pinField('PIN'), '123');
    await tester.enterText(pinField('Confirmar PIN'), '123');
    await tester.tap(dialogButton('Activar PIN'));
    await tester.pumpAndSettle();
    expect(find.text('El PIN debe tener exactamente 6 dígitos.'), findsOneWidget);

    // PIN que no coinciden.
    await tester.enterText(pinField('PIN'), '123456');
    await tester.enterText(pinField('Confirmar PIN'), '654321');
    await tester.tap(dialogButton('Activar PIN'));
    await tester.pumpAndSettle();
    expect(find.text('Los PIN no coinciden. Vuelve a escribirlo.'), findsOneWidget);
    expect(find.text('Configurar PIN de acceso'), findsOneWidget);

    // PIN correcto: el diálogo de PIN se cierra y el perfil sigue abierto.
    await tester.enterText(pinField('PIN'), '246810');
    await tester.enterText(pinField('Confirmar PIN'), '246810');
    await tester.tap(dialogButton('Activar PIN'));
    await tester.pumpAndSettle();

    expect(find.text('Configurar PIN de acceso'), findsNothing);
    expect(find.text('Perfil de administrador'), findsOneWidget);
    expect(
      find.text('PIN activado. Se pedirá al abrir la aplicación.'),
      findsOneWidget,
    );
    expect(await db.adminDao.verifyPin('246810'), isTrue);
    // Damos un turno real al stream de la base de datos y repintamos.
    await tester.pumpAndSettle();
    expect(dialogOutlineButton('Cambiar PIN'), findsOneWidget);
    expect(dialogTextButton('Desactivar PIN'), findsOneWidget);
    expect(dialogOutlineButton('Activar PIN'), findsNothing);
    expect(find.text('PIN activado'), findsOneWidget); // barra lateral
    expect(find.byTooltip('Bloquear sesión'), findsOneWidget);

    // Cerramos el perfil: Ajustes refleja el estado del PIN.
    await tester.tap(dialogTextButton('Cancelar'));
    await tester.pumpAndSettle();
    expect(
      find.text('PIN de acceso activado (se pide al abrir la aplicación)'),
      findsOneWidget,
    );

    // Bloquear la sesión desde la barra lateral.
    await tester.tap(find.byTooltip('Bloquear sesión'));
    await tester.pumpAndSettle();

    expect(find.text('Hola, Administrador'), findsOneWidget);
    expect(
      find.text('Escribe tu PIN de 6 dígitos para acceder a MoneyBox.'),
      findsOneWidget,
    );
    // Sin botón de desbloqueo: seis casillas que se marcan al escribir.
    expect(find.text('Desbloquear'), findsNothing);
    expect(find.widgetWithText(FilledButton, 'Desbloquear'), findsNothing);
    for (var i = 0; i < 6; i++) {
      expect(pinBox(i), findsOneWidget);
      expect(pinBoxMarked(tester, i), isFalse);
    }
    expect(find.text('Panel'), findsNothing);
    expect(find.text('Ajustes'), findsNothing);

    // Al escribir se van iluminando las casillas con asteriscos.
    await tester.enterText(find.byType(TextField), '12');
    await tester.pump();
    expect(pinBoxMarked(tester, 0), isTrue);
    expect(pinBoxMarked(tester, 1), isTrue);
    expect(pinBoxMarked(tester, 2), isFalse);

    // PIN incorrecto: se completa solo, se marca el error y se vacían.
    await tester.enterText(find.byType(TextField), '111111');
    await tester.pump(const Duration(milliseconds: 40));
    for (var i = 0; i < 6; i++) {
      expect(pinBoxMarked(tester, i), isTrue);
    }
    await tester.pumpAndSettle();
    expect(find.text('PIN incorrecto. Inténtalo de nuevo.'), findsOneWidget);
    for (var i = 0; i < 6; i++) {
      expect(pinBoxMarked(tester, i), isFalse);
    }
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller!.text, isEmpty);
    expect(field.focusNode!.hasFocus, isTrue);

    // PIN correcto: al completar los 6 dígitos se desbloquea sin pulsar nada.
    await tester.enterText(find.byType(TextField), '246810');
    await tester.pump(const Duration(milliseconds: 40));
    for (var i = 0; i < 6; i++) {
      expect(pinBoxMarked(tester, i), isTrue);
    }
    await tester.pumpAndSettle();
    expect(find.text('Hola, Administrador'), findsNothing);
    expect(find.text('Perfil'), findsOneWidget);
    expect(find.byTooltip('Bloquear sesión'), findsOneWidget);
  });

  testWidgets('arranca bloqueada si el administrador tiene PIN', (tester) async {
    await db.adminDao.updateProfile(name: 'Ana', photo: null);
    await db.adminDao.setPin('123456');
    await pumpApp(tester);

    expect(find.text('Hola, Ana'), findsOneWidget);
    expect(find.text('Desbloquear'), findsNothing);
    expect(find.text('Panel'), findsNothing);
    expect(find.text('Nuevo movimiento'), findsNothing);
    // El campo invisible que recibe el teclado recibe el foco al arrancar.
    expect(
      tester.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus,
      isTrue,
    );

    // Con 5 dígitos todavía no se comprueba nada.
    await tester.enterText(find.byType(TextField), '12345');
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Hola, Ana'), findsOneWidget);
    expect(pinBoxMarked(tester, 4), isTrue);
    expect(pinBoxMarked(tester, 5), isFalse);

    await tester.enterText(find.byType(TextField), '123456');
    await tester.pumpAndSettle();

    expect(find.text('Hola, Ana'), findsNothing);
    expect(find.widgetWithText(FilledButton, 'Nuevo movimiento'), findsOneWidget);
  });

  testWidgets('cambia y desactiva el PIN desde el perfil', (tester) async {
    await db.adminDao.setPin('123456');
    await pumpApp(tester);

    // Desbloqueamos escribiendo el PIN y entramos al perfil desde Ajustes.
    await tester.enterText(find.byType(TextField), '123456');
    await tester.pumpAndSettle();
    await goToSection(tester, 'Ajustes');
    await openProfileFromSettings(tester);

    // Cambiar PIN: primero con el PIN actual equivocado.
    await tester.tap(dialogOutlineButton('Cambiar PIN'));
    await tester.pumpAndSettle();
    expect(find.text('Cambiar PIN de acceso'), findsOneWidget);
    await tester.enterText(pinField('PIN actual'), '000000');
    await tester.enterText(pinField('PIN nuevo'), '654321');
    await tester.enterText(pinField('Confirmar PIN'), '654321');
    await tester.tap(dialogButton('Cambiar PIN'));
    await tester.pumpAndSettle();
    expect(find.text('El PIN actual no es correcto.'), findsOneWidget);
    expect(await db.adminDao.verifyPin('123456'), isTrue);

    await tester.enterText(pinField('PIN actual'), '123456');
    await tester.tap(dialogButton('Cambiar PIN'));
    await tester.pumpAndSettle();
    expect(find.text('Cambiar PIN de acceso'), findsNothing);
    expect(find.text('Perfil de administrador'), findsOneWidget);
    expect(find.text('PIN actualizado.'), findsOneWidget);
    expect(await db.adminDao.verifyPin('123456'), isFalse);
    expect(await db.adminDao.verifyPin('654321'), isTrue);
    await tester.pumpAndSettle();
    expect(dialogOutlineButton('Cambiar PIN'), findsOneWidget);

    // Desactivar PIN: con el PIN actual equivocado y luego con el correcto.
    await tester.tap(dialogTextButton('Desactivar PIN'));
    await tester.pumpAndSettle();
    expect(find.text('Desactivar PIN de acceso'), findsOneWidget);
    await tester.enterText(pinField('PIN actual'), '123456');
    await tester.tap(dialogButton('Desactivar PIN'));
    await tester.pumpAndSettle();
    expect(find.text('El PIN actual no es correcto.'), findsOneWidget);

    await tester.enterText(pinField('PIN actual'), '654321');
    await tester.tap(dialogButton('Desactivar PIN'));
    await tester.pumpAndSettle();
    expect(find.text('Desactivar PIN de acceso'), findsNothing);
    expect(find.text('Perfil de administrador'), findsOneWidget);
    expect(
      find.text('PIN desactivado. La aplicación se abrirá sin pedir código.'),
      findsOneWidget,
    );
    await tester.pumpAndSettle();
    expect(dialogOutlineButton('Activar PIN'), findsOneWidget);
    expect(dialogOutlineButton('Cambiar PIN'), findsNothing);
    expect(dialogTextButton('Desactivar PIN'), findsNothing);
    expect(find.byTooltip('Bloquear sesión'), findsNothing);
    expect((await db.adminDao.getProfile())!.pinHash, isNull);

    await tester.tap(dialogTextButton('Cancelar'));
    await tester.pumpAndSettle();
    expect(
      find.text('Sin PIN de acceso (la aplicación se abre directamente)'),
      findsOneWidget,
    );
  });

  testWidgets('el perfil y el PIN caben en el tamaño mínimo de ventana', (tester) async {
    await db.adminDao.setPin('123456');
    await pumpApp(tester, size: const Size(1024, 680));

    // Pantalla de bloqueo en ventana pequeña: se desbloquea escribiendo.
    expect(find.text('Hola, Administrador'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '123456');
    await tester.pumpAndSettle();

    // En una ventana baja la barra lateral se desplaza para llegar a Ajustes.
    await tester.drag(find.text('Panel').first, const Offset(0, -300));
    await tester.pumpAndSettle();
    await goToSection(tester, 'Ajustes');
    expect(find.text('Perfil'), findsOneWidget);
    expect(find.byTooltip('Bloquear sesión'), findsOneWidget);

    await openProfileFromSettings(tester);
    expect(find.text('Cambiar PIN'), findsOneWidget);
    await tester.ensureVisible(find.text('Desactivar PIN'));
    await tester.pumpAndSettle();
    expect(find.text('Desactivar PIN'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  // -------------------------------------------------------------------------
  // Carpeta de copias de seguridad configurable
  // -------------------------------------------------------------------------

  testWidgets('muestra la carpeta de copias, permite cambiarla y volver a la predeterminada', (tester) async {
    final tempRoot = Directory.systemTemp.createTempSync('ms_backup_ui_');
    addTearDown(() {
      if (tempRoot.existsSync()) tempRoot.deleteSync(recursive: true);
    });
    final customDir = Directory('${tempRoot.path}${Platform.pathSeparator}copias');
    final customBackup = File(
      '${customDir.path}${Platform.pathSeparator}money_box_20260501_093000.sqlite',
    );

    createContainer(
      mockEmptyBackups: false,
      extraOverrides: [
        folderPickerProvider.overrideWithValue(({String title = ''}) async {
          return customDir.path;
        }),
        // Lista simulada: sin E/S real, para que el provider resuelva en el
        // mismo instante en que cambia la carpeta configurada.
        backupsProvider.overrideWith((ref) async {
          final directory = ref.watch(backupDirectoryProvider);
          if (directory != customDir.path) return const <BackupEntry>[];
          return [BackupEntry(file: customBackup, sizeBytes: 2048)];
        }),
      ],
    );
    await pumpApp(tester);
    await goToSection(tester, 'Ajustes');

    expect(find.text('Carpeta de copias de seguridad'), findsOneWidget);
    expect(find.text(DatabasePaths.backupsDirectory), findsOneWidget);
    expect(find.text('Personalizada'), findsNothing);
    expect(find.text('Usar predeterminada'), findsNothing);

    // Cambiar a una carpeta personalizada mediante el selector nativo.
    await tester.ensureVisible(
      find.widgetWithText(OutlinedButton, 'Cambiar carpeta...'),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(OutlinedButton, 'Cambiar carpeta...'));
    await tester.pump();
    // La validación de la carpeta usa E/S real (crear la carpeta y escribir
    // una prueba). Alternamos tiempo real y frames para dejar que el handler
    // avance sin abrir el diálogo nativo de Windows.
    for (var i = 0; i < 80; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 15)),
      );
      await tester.pump();
      final saved = await db.settingsDao.getAll();
      if (saved[SettingKeys.backupDirectory] == customDir.path) break;
    }
    await tester.pumpAndSettle();

    expect(
      (await db.settingsDao.getAll())[SettingKeys.backupDirectory],
      customDir.path,
    );
    expect(find.text(customDir.path), findsOneWidget);
    expect(find.text('Personalizada'), findsOneWidget);
    expect(find.text('Carpeta de copias actualizada.'), findsOneWidget);
    expect(find.widgetWithText(TextButton, 'Usar predeterminada'), findsOneWidget);
    // La lista ahora muestra las copias de la carpeta personalizada.
    expect(find.text('01/05/2026 09:30:00'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Restaurar'), findsOneWidget);

    // Volver a la carpeta predeterminada.
    await tester.ensureVisible(
      find.widgetWithText(TextButton, 'Usar predeterminada'),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Usar predeterminada'));
    await tester.pumpAndSettle();

    expect((await db.settingsDao.getAll())[SettingKeys.backupDirectory], '');
    expect(find.text(DatabasePaths.backupsDirectory), findsOneWidget);
    expect(find.text('Personalizada'), findsNothing);
    expect(find.text('Usar predeterminada'), findsNothing);
    expect(
      find.text('Se usarán de nuevo las copias de la carpeta predeterminada.'),
      findsOneWidget,
    );
    expect(find.text('01/05/2026 09:30:00'), findsNothing);
  });

  testWidgets('cancelar el selector de carpeta no cambia la carpeta de copias', (tester) async {
    createContainer(
      extraOverrides: [
        folderPickerProvider.overrideWithValue(({String title = ''}) async => null),
      ],
    );
    await pumpApp(tester);
    await goToSection(tester, 'Ajustes');

    await tester.ensureVisible(
      find.widgetWithText(OutlinedButton, 'Cambiar carpeta...'),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(OutlinedButton, 'Cambiar carpeta...'));
    await tester.pumpAndSettle();

    expect((await db.settingsDao.getAll())[SettingKeys.backupDirectory], isNull);
    expect(find.text(DatabasePaths.backupsDirectory), findsOneWidget);
    expect(find.text('Personalizada'), findsNothing);
    expect(find.text('Carpeta de copias actualizada.'), findsNothing);
  });
}
