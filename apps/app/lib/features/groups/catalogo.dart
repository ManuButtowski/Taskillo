import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/core/theme.dart';
import 'package:taskillo/data/local/database.dart';

/// Paleta fija de 12 colores para los grupos (research.md R13). Todos llegan a
/// 3:1 (contraste de elementos gráficos, WCAG 1.4.11) tanto sobre las
/// superficies del tema claro como del oscuro; lo comprueba
/// `catalogo_test.dart`. Siempre `#RRGGBB` en mayúsculas, como los guarda la
/// API.
///
/// Los grupos ya guardados conservan su valor aunque ya no esté en la paleta
/// (el servidor acepta cualquier `#RRGGBB`): se pintan con él y el formulario
/// de edición no marca ninguna muestra hasta que se elija otra.
const List<String> paletaGrupos = [
  '#EF4444', // rojo
  '#EA580C', // naranja
  '#BA7D03', // ámbar
  '#5A9409', // lima
  '#168F3F', // verde
  '#0D9488', // turquesa
  '#0891B2', // cian
  '#2F6FEB', // azul
  '#6366F1', // índigo
  '#8B5CF6', // violeta
  '#C026D3', // fucsia
  '#E11D48', // carmesí
];

/// Iconos que puede elegir un grupo: clave guardada (`^[a-z0-9_]{1,50}$`) y el
/// icono de Material Symbols Rounded que la representa (research R7; las
/// claves guardadas no cambian, FR-026). Una clave desconocida se muestra sin
/// icono (`iconoDeGrupo` devuelve null).
const Map<String, IconData> catalogoIconos = {
  'work': Symbols.work_rounded,
  'home': Symbols.home_rounded,
  'school': Symbols.school_rounded,
  'fitness_center': Symbols.fitness_center_rounded,
  'shopping_cart': Symbols.shopping_cart_rounded,
  'favorite': Symbols.favorite_rounded,
  'flight': Symbols.flight_rounded,
  'restaurant': Symbols.restaurant_rounded,
  'savings': Symbols.savings_rounded,
  'pets': Symbols.pets_rounded,
  'directions_car': Symbols.directions_car_rounded,
  'build': Symbols.build_rounded,
  'code': Symbols.code_rounded,
  'book': Symbols.book_rounded,
  'music_note': Symbols.music_note_rounded,
  'palette': Symbols.palette_rounded,
  'celebration': Symbols.celebration_rounded,
  'medical_services': Symbols.medical_services_rounded,
  'group': Symbols.group_rounded,
  'star': Symbols.star_rounded,
};

IconData? iconoDeGrupo(String? clave) =>
    clave == null ? null : catalogoIconos[clave];

/// Nombre de cada color de [paletaGrupos], en el mismo orden (para lectores de
/// pantalla: el color nunca es la única pista).
const List<String> nombresColoresGrupos = [
  'Rojo',
  'Naranja',
  'Ámbar',
  'Lima',
  'Verde',
  'Turquesa',
  'Cian',
  'Azul',
  'Índigo',
  'Violeta',
  'Fucsia',
  'Carmesí',
];

/// Nombre en español de cada clave de [catalogoIconos].
const Map<String, String> nombresIconos = {
  'work': 'Trabajo',
  'home': 'Casa',
  'school': 'Estudios',
  'fitness_center': 'Deporte',
  'shopping_cart': 'Compras',
  'favorite': 'Favorito',
  'flight': 'Viajes',
  'restaurant': 'Comida',
  'savings': 'Ahorros',
  'pets': 'Mascotas',
  'directions_car': 'Coche',
  'build': 'Herramientas',
  'code': 'Código',
  'book': 'Libro',
  'music_note': 'Música',
  'palette': 'Arte',
  'celebration': 'Fiesta',
  'medical_services': 'Salud',
  'group': 'Personas',
  'star': 'Estrella',
};

/// Color de un `#RRGGBB` (el de un grupo o una muestra de la paleta); si es nulo
/// o no se puede leer, el neutro [colorSinGrupo]. Sin ajuste por tema.
Color colorDeHex(String? hex) =>
    hex == null || !RegExp(r'^#[0-9A-Fa-f]{6}$').hasMatch(hex)
    ? colorSinGrupo
    : Color(0xFF000000 | int.parse(hex.substring(1), radix: 16));

/// Color con el que se pinta lo que pertenece a [grupo]: el del grupo o, si es
/// nulo (tarea sin grupo o grupo que no existe en local) o su color no se puede
/// leer, el neutro [colorSinGrupo] (US1-4).
///
/// En el tema oscuro ([brillo]) el color se aclara un 20 % hacia el blanco: sobre
/// una superficie oscura sigue distinguiéndose (más de 3:1, lo comprueba
/// `catalogo_test.dart`) y el texto que se pone encima se elige por contraste con
/// `colorSobre`, así que no baja de 4,5:1 en ningún caso. En el claro no cambia.
Color colorDeGrupo(LocalTaskGroup? grupo, {Brightness brillo = Brightness.light}) {
  final base = colorDeHex(grupo?.colorHex);
  return brillo == Brightness.dark
      ? Color.lerp(base, const Color(0xFFFFFFFF), 0.2)!
      : base;
}
