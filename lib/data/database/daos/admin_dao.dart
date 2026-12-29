import 'package:drift/drift.dart';

import '../../../domain/exceptions.dart';
import '../../../domain/services/pin_hasher.dart';
import '../app_database.dart';
import '../tables.dart';

part 'admin_dao.g.dart';

/// Acceso al perfil del único administrador: nombre, foto y PIN opcional.
@DriftAccessor(tables: [AdminProfiles])
class AdminDao extends DatabaseAccessor<AppDatabase> with _$AdminDaoMixin {
  AdminDao(super.db);

  /// Identificador fijo de la única fila de la tabla.
  static const int adminId = 1;

  static const String defaultName = 'Administrador';

  Stream<AdminProfile?> watchProfile() {
    return (select(adminProfiles)..where((t) => t.id.equals(adminId)))
        .watchSingleOrNull();
  }

  Future<AdminProfile?> getProfile() {
    return (select(adminProfiles)..where((t) => t.id.equals(adminId)))
        .getSingleOrNull();
  }

  /// Crea la fila del administrador con los valores por defecto si no existe.
  Future<void> ensureProfile() async {
    final existing = await getProfile();
    if (existing != null) return;
    await into(adminProfiles).insertOnConflictUpdate(
      AdminProfilesCompanion.insert(id: Value(adminId), name: defaultName),
    );
  }

  /// Guarda el nombre y la foto de perfil. [photo] a `null` elimina la foto.
  Future<void> updateProfile({required String name, Uint8List? photo}) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw const ValidationException('El nombre es obligatorio.');
    }
    if (trimmed.length > 60) {
      throw const ValidationException('El nombre no puede superar los 60 caracteres.');
    }
    await ensureProfile();
    await (update(adminProfiles)..where((t) => t.id.equals(adminId))).write(
      AdminProfilesCompanion(
        name: Value(trimmed),
        photo: Value(photo),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  /// Activa (o cambia) el PIN de acceso. Debe tener exactamente 6 dígitos.
  Future<void> setPin(String pin) async {
    PinHasher.ensureValidFormat(pin);
    await ensureProfile();
    final salt = PinHasher.generateSalt();
    final hash = PinHasher.hash(pin, salt);
    await (update(adminProfiles)..where((t) => t.id.equals(adminId))).write(
      AdminProfilesCompanion(
        pinSalt: Value(PinHasher.encode(salt)),
        pinHash: Value(PinHasher.encode(hash)),
        pinIterations: Value(PinHasher.iterations),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  /// Desactiva el PIN de acceso: la aplicación volverá a abrirse sin código.
  Future<void> clearPin() async {
    await ensureProfile();
    await (update(adminProfiles)..where((t) => t.id.equals(adminId))).write(
      const AdminProfilesCompanion(
        pinSalt: Value(null),
        pinHash: Value(null),
        pinIterations: Value(0),
      ),
    );
  }

  /// Devuelve `true` si [pin] coincide con el PIN guardado. Si no hay PIN
  /// configurado siempre devuelve `false`.
  Future<bool> verifyPin(String pin) async {
    if (!PinHasher.isValidFormat(pin)) return false;
    final profile = await getProfile();
    final hash = profile?.pinHash;
    final salt = profile?.pinSalt;
    if (profile == null || hash == null || salt == null) return false;
    try {
      final expected = PinHasher.decode(hash);
      final actual = PinHasher.hash(
        pin,
        PinHasher.decode(salt),
        iterations: profile.pinIterations > 0
            ? profile.pinIterations
            : PinHasher.iterations,
      );
      return PinHasher.constantTimeEquals(expected, actual);
    } on FormatException {
      // Datos corruptos: mejor denegar el acceso que dejar pasar.
      return false;
    }
  }
}
