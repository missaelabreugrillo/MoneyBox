import 'package:material_ui/material_ui.dart';

/// Icono seleccionable para categorías y metas.
///
/// En la base de datos se guarda la POSICIÓN de esta lista (`iconIndex`).
/// Por eso los nuevos iconos deben añadirse siempre al final para no alterar
/// el significado de los índices ya guardados.
class CatalogIcon {
  const CatalogIcon(this.key, this.icon, this.label);

  final String key;
  final IconData icon;
  final String label;
}

const List<CatalogIcon> kIconCatalog = [
  CatalogIcon('restaurant', Icons.restaurant_rounded, 'Comida'),
  CatalogIcon('cart', Icons.shopping_cart_rounded, 'Supermercado'),
  CatalogIcon('car', Icons.directions_car_rounded, 'Coche'),
  CatalogIcon('home', Icons.home_rounded, 'Vivienda'),
  CatalogIcon('bolt', Icons.bolt_rounded, 'Servicios'),
  CatalogIcon('health', Icons.medical_services_rounded, 'Salud'),
  CatalogIcon('movie', Icons.movie_rounded, 'Ocio'),
  CatalogIcon('school', Icons.school_rounded, 'Educación'),
  CatalogIcon('clothes', Icons.checkroom_rounded, 'Ropa'),
  CatalogIcon('more', Icons.more_horiz_rounded, 'Otros'),
  CatalogIcon('work', Icons.work_rounded, 'Trabajo'),
  CatalogIcon('laptop', Icons.laptop_mac_rounded, 'Freelance'),
  CatalogIcon('invest', Icons.trending_up_rounded, 'Inversiones'),
  CatalogIcon('gift', Icons.card_giftcard_rounded, 'Regalos'),
  CatalogIcon('money', Icons.payments_rounded, 'Dinero'),
  CatalogIcon('bus', Icons.directions_bus_rounded, 'Transporte público'),
  CatalogIcon('fuel', Icons.local_gas_station_rounded, 'Combustible'),
  CatalogIcon('water', Icons.water_drop_rounded, 'Agua'),
  CatalogIcon('wifi', Icons.wifi_rounded, 'Internet'),
  CatalogIcon('phone', Icons.phone_android_rounded, 'Teléfono'),
  CatalogIcon('fitness', Icons.fitness_center_rounded, 'Deporte'),
  CatalogIcon('games', Icons.sports_esports_rounded, 'Videojuegos'),
  CatalogIcon('flight', Icons.flight_rounded, 'Viajes'),
  CatalogIcon('pets', Icons.pets_rounded, 'Mascotas'),
  CatalogIcon('kids', Icons.child_care_rounded, 'Hijos'),
  CatalogIcon('coffee', Icons.local_cafe_rounded, 'Café'),
  CatalogIcon('bank', Icons.account_balance_rounded, 'Banco'),
  CatalogIcon('card', Icons.credit_card_rounded, 'Tarjeta'),
  CatalogIcon('savings', Icons.savings_rounded, 'Ahorro'),
  CatalogIcon('wallet', Icons.account_balance_wallet_rounded, 'Cartera'),
  CatalogIcon('receipt', Icons.receipt_long_rounded, 'Facturas'),
  CatalogIcon('celebration', Icons.celebration_rounded, 'Celebración'),
];

/// Índice de un icono del catálogo a partir de su clave.
int iconIndexFor(String key) {
  final index = kIconCatalog.indexWhere((item) => item.key == key);
  return index < 0 ? 0 : index;
}

/// Icono correspondiente a un índice guardado en la base de datos.
IconData iconAt(int index) {
  if (index < 0 || index >= kIconCatalog.length) return kIconCatalog.first.icon;
  return kIconCatalog[index].icon;
}

/// Paleta de colores disponible para cuentas, categorías y metas.
const List<Color> kColorPalette = [
  Color(0xFF0F766E), // verde azulado
  Color(0xFF16A34A), // verde
  Color(0xFF2563EB), // azul
  Color(0xFF4F46E5), // índigo
  Color(0xFF7C3AED), // violeta
  Color(0xFFDB2777), // rosa
  Color(0xFFDC2626), // rojo
  Color(0xFFEA580C), // naranja
  Color(0xFFD97706), // ámbar
  Color(0xFFCA8A04), // amarillo
  Color(0xFF65A30D), // lima
  Color(0xFF0891B2), // cian
  Color(0xFF92400E), // marrón
  Color(0xFF475569), // pizarra
];

/// Colores semánticos para ingresos, gastos y transferencias.
class FinanceColors {
  static const Color income = Color(0xFF16A34A);
  static const Color expense = Color(0xFFDC2626);
  static const Color transfer = Color(0xFF2563EB);
  static const Color warning = Color(0xFFD97706);
}
