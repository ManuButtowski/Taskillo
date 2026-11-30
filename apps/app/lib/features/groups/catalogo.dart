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
/// icono de Material que la representa. Una clave desconocida se muestra sin
/// icono (`iconoDeGrupo` devuelve null).
const Map<String, IconData> catalogoIconos = {
  'work': Icons.work,
  'home': Icons.home,
  'school': Icons.school,
  'fitness_center': Icons.fitness_center,
  'shopping_cart': Icons.shopping_cart,
  'favorite': Icons.favorite,
  'flight': Icons.flight,
  'restaurant': Icons.restaurant,
  'savings': Icons.savings,
  'pets': Icons.pets,
  'directions_car': Icons.directions_car,
  'build': Icons.build,
  'code': Icons.code,
  'book': Icons.book,
  'music_note': Icons.music_note,
  'palette': Icons.palette,
  'celebration': Icons.celebration,
  'medical_services': Icons.medical_services,
  'group': Icons.group,
  'star': Icons.star,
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
