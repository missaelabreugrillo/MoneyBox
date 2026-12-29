# MoneyBox

Aplicación de escritorio para Windows de **finanzas personales**, hecha con Flutter y con
almacenamiento 100 % local en SQLite. Interfaz en español y moneda principal **USD**
(configurable en Ajustes entre USD, EUR, MXN, COP, ARS, PEN, CLP, GBP y BRL)..

## Funcionalidades (MVP intermedio)

- **Panel**: saldo total de cuentas activas, ingresos/gastos/ahorro del mes, variación frente
  al mes anterior, flujo de los últimos 6 meses, gastos por categoría, próximos recurrentes y
  metas de ahorro.
- **Movimientos**: ingresos, gastos y transferencias entre cuentas; filtros por texto, tipo,
  cuenta, categoría y rango de fechas; edición y eliminación con confirmación.
- **Cuentas**: efectivo, banco, ahorros, tarjeta de crédito y otras, con saldo inicial, color,
  activación/desactivación y protección frente a borrado si tienen movimientos o reglas.
- **Categorías**: sección propia para crear, editar y eliminar categorías de gasto y de
  ingreso (con nombre, color e icono). Incluye 15 categorías por defecto (10 de gasto y 5 de
  ingreso); las nuevas se añaden al final. Al eliminar una categoría los movimientos y reglas
  que la usaban quedan «Sin categoría» y se eliminan sus presupuestos mensuales, con un aviso
  previo que indica cuántos elementos se ven afectados.
- **Presupuestos**: límite mensual por categoría de gasto, con barra de progreso, avisos al
  acercarse al límite y opción de copiar los presupuestos del mes anterior.
- **Metas de ahorro**: objetivo, fecha límite opcional, aportes con fecha y nota, progreso y
  días restantes.
- **Recurrentes**: reglas semanales, mensuales y anuales de ingreso o gasto. Se procesan al
  abrir la aplicación, cada 15 minutos y al guardar una regla (máximo 120 movimientos por regla
  y ejecución).
- **Informes**: periodos predefinidos (últimos 6 o 12 meses, año actual) o rango personalizado;
  serie mensual de ingresos/gastos, desglose por categoría, tasa de ahorro y promedios.
- **Ajustes**: tema claro/oscuro/sistema, moneda, carpeta configurable para las copias de
  seguridad (con el selector nativo de carpetas de Windows), copias locales en un clic,
  restauración y exportación de movimientos a CSV (UTF-8 con BOM, separador `;`, coma decimal,
  protegido contra fórmulas).
- **Perfil del administrador y PIN opcional**: una única cuenta de administrador con nombre y
  foto de perfil (PNG, JPG, WebP, GIF o BMP de hasta 4 MB, elegida con el diálogo nativo de
  Windows). El perfil se edita desde la barra lateral o desde Ajustes → Perfil. El PIN de acceso
  de 6 dígitos se activa, cambia o desactiva dentro del propio perfil: si está activo,
  MoneyBox pide el PIN al abrirse en seis casillas que se marcan con asteriscos al escribir
  y se comprueba solo al completar los seis dígitos; también se puede bloquear la sesión en
  cualquier momento con el candado de la barra lateral.
- **Ventana de escritorio**: icono propio en la barra de tareas y recuerda su posición, tamaño y
  estado (normal, maximizada o minimizada) entre una ejecución y la siguiente.

## Requisitos

- Windows 10/11 (x64).
- Flutter 3.50 o superior (canal estable) con soporte de escritorio Windows y Visual Studio
  2022 con la carga de trabajo «Desarrollo para escritorio con C++».
- No se usan plugins nativos: la base de datos se abre con `sqlite3` directamente y la ventana
  se configura en el runner de C++.

## Puesta en marcha

```powershell
# Si pub.dev no es accesible desde tu red, usa el espejo:
$env:PUB_HOSTED_URL = 'https://pub.flutter-io.cn'

flutter pub get
flutter run -d windows
```

### Compilar la versión release

```powershell
flutter build windows --release
```

El ejecutable queda en `build\windows\x64\runner\Release\money_box.exe`; para distribuirlo
copia la carpeta `Release` completa (incluye `flutter_windows.dll`, `data\` y `sqlite3.dll`).

### Crear el instalador (Inno Setup)

Con la versión release ya compilada y Inno Setup 6 instalado:

```powershell
& 'C:\Program Files (x86)\Inno Setup 6\ISCC.exe' installer\MoneyBox.iss
```

El instalador queda en `dist\MoneyBox-Setup-1.0.0.exe`. Instala la aplicación en
`C:\Program Files\MoneyBox` (o la carpeta que elija el usuario), crea los accesos directos del
menú Inicio y, opcionalmente, del escritorio, y añade el desinstalador. El script
`installer\MoneyBox.iss` incluye todo lo necesario de la carpeta `Release`; si se cambia la
versión en `pubspec.yaml`, actualiza también `MyAppVersion` en el script. Al desinstalar no
se borran los datos del usuario en `%APPDATA%\MoneyBox`.

### Pruebas y análisis

```powershell
flutter analyze
flutter test
```

Las pruebas usan bases de datos SQLite en memoria (`NativeDatabase.memory()`), por lo que no
tocan tus datos reales. Cubren cálculo de saldos y presupuestos, metas, informes, panel, DAOs,
procesador de recurrentes, exportación CSV, copias de seguridad y pruebas de widgets de la
navegación y los flujos principales.

### Regenerar código de Drift

Si cambias las tablas o consultas de `lib/data/database`:

```powershell
$env:PUB_HOSTED_URL = 'https://pub.flutter-io.cn'
dart run build_runner build
```

## Dónde se guardan los datos

| Qué | Ubicación |
| --- | --- |
| Base de datos | `%APPDATA%\MoneyBox\money_box.sqlite` |
| Copias de seguridad | Carpeta configurada en Ajustes; por defecto `%APPDATA%\MoneyBox\backups\money_box_yyyyMMdd_HHmmss.sqlite` |
| Exportaciones CSV | `%USERPROFILE%\Documents\MoneyBox\movimientos_<fecha>.csv` |
| Estado de la ventana | Registro de Windows: `HKCU\Software\MoneyBox\Window` |

Las copias se crean con `VACUUM INTO`, así que son archivos SQLite completos y consistentes que
pueden abrirse con cualquier visor de SQLite. Restaurar una copia cierra la base actual, la
sustituye y vuelve a abrir la aplicación con los datos restaurados. Al elegir otra carpeta de
copias en Ajustes, las copias nuevas se guardan ahí y la lista muestra solo las copias de esa
carpeta; las copias anteriores no se mueven y se puede volver a la carpeta predeterminada cuando
se quiera.

## Estructura del proyecto

```
lib/
  main.dart                 Arranque: rutas de datos, procesado de recurrentes y ProviderScope
  core/                     Tema, router (go_router), barra lateral (shell), widgets compartidos
                            y utilidades (dinero, fechas, diálogo nativo de archivos, imágenes)
  data/
    database/               Tablas Drift, vistas, seed y DAOs (incluido AdminDao)
    providers.dart          Contenedor de base de datos, sesión y providers de Riverpod
  domain/
    models/                 Modelos de dominio y enumeraciones
    services/               Cálculos puros: finanzas, presupuestos, metas, panel, informes,
                            recurrentes, copias de seguridad, CSV y PIN (PBKDF2)
  features/                 Pantallas y diálogos por sección (panel, movimientos, cuentas,
                            categorías, presupuestos, metas, recurrentes, informes, ajustes,
                            perfil y bloqueo con PIN)
test/
  unit/                     Pruebas de utilidades, DAOs, servicios, CSV, PIN e imágenes
  widget_test.dart          Pruebas de interfaz con base de datos en memoria
windows/runner/             Runner nativo: título, tamaño mínimo, icono de la aplicación y
                           memoria de la posición/estado de la ventana (normal, maximizada o
                           minimizada)
```

## Notas de diseño

- Los importes se guardan como **enteros de centavos** para evitar errores de redondeo.
- El saldo de cada cuenta se calcula: saldo inicial + ingresos − gastos − transferencias
  enviadas + transferencias recibidas. Las tarjetas de crédito pueden quedar en negativo.
- Una transferencia es **un solo registro** con cuenta origen y cuenta destino, sin categoría.
- Las cuentas con movimientos o reglas no se eliminan: se pueden desactivar y dejan de contar en
  el saldo total, pero su historial se conserva.
- Las categorías de transferencia no existen; al borrar una categoría se limpian las
  referencias en movimientos, reglas y presupuestos.
- El PIN del administrador **nunca se guarda en claro**: se almacena un hash PBKDF2-HMAC-SHA256
  con sal aleatoria. La foto de perfil se guarda como bytes dentro de la propia base de datos
  SQLite, así que las copias de seguridad incluyen el perfil y el PIN. El PIN se configura
  únicamente desde el perfil del administrador.
- La pantalla de bloqueo no tiene botón de desbloqueo: al escribir los seis dígitos se marcan las
  seis casillas y, al completar la sexta, el PIN se comprueba automáticamente.
- El PIN es una protección de acceso a la aplicación, no cifra la base de datos: si lo olvidas,
  la única forma de entrar es sustituir el archivo `money_box.sqlite` por una copia de
  seguridad anterior (o empezar de cero con una base nueva).
- La carpeta de copias personalizada se guarda en la tabla `settings` (clave `backup_directory`);
  antes de aceptarla se comprueba que se puede escribir en ella.
- La posición, el tamaño y el estado de la ventana se guardan en el registro de Windows al
  cerrarla y se restauran al abrirla, ajustándolos siempre al área visible del monitor.
- La base de datos usa migraciones de Drift (versión 2 añade la tabla `admin_profiles`); las
  instalaciones anteriores se actualizan solas al abrir la nueva versión.
- La aplicación se llamaba antes **MoneyStorage**. Al abrir MoneyBox por primera vez, si existe
  una instalación anterior en `%APPDATA%\MoneyStorage\money_storage.sqlite` y todavía no hay
  base en `%APPDATA%\MoneyBox`, se copian la base de datos y las copias de seguridad
  predeterminadas a las rutas nuevas (la carpeta antigua no se borra). Las copias con el nombre
  antiguo `money_storage_*.sqlite`, también las de una carpeta personalizada, se siguen
  mostrando y restaurando; las nuevas se crean como `money_box_*.sqlite`.
