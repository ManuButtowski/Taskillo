/// Nombres contables que no son de tiempo (G0, regla 5): un número que va
/// seguido de uno de ellos («3 a 5 personas», «a las 3 tiendas») no es fecha
/// ni hora. Ya normalizados (minúsculas, sin tildes).
const countableNouns = <String>{
  'personas', 'persona', 'gente', 'euros', 'euro', 'eur', 'dolares', 'kilos', //
  'kilo', 'kg', 'gramos', 'gr', 'litros', 'litro', 'metros', 'metro', 'km',
  'kilometros', 'cm', 'unidades', 'unidad', 'veces', 'vez', 'paginas',
  'pagina', 'huevos', 'manzanas', 'tiendas', 'platos', 'entradas', 'billetes',
  'copias', 'cosas', 'libros', 'cajas', 'pastillas', 'paquetes', 'bolsas',
  'sobres', 'tareas', 'fotos', 'mensajes', 'correos', 'llamadas', 'pisos',
  'casas', 'habitaciones', 'sillas', 'mesas', 'amigos', 'invitados', 'alumnos',
  'ninos', 'tazas', 'vasos', 'botellas', 'latas', 'piezas', 'puntos',
  'goles', 'coches', 'camisetas', 'pares', 'rondas', 'capitulos', 'temas',
};

final RegExp _palabraSiguiente = RegExp(r'\s*([a-z]+)');

/// ¿La palabra que sigue a [pos] en [norm] es un nombre contable?
bool followedByCountable(String norm, int pos) {
  final m = _palabraSiguiente.matchAsPrefix(norm, pos);
  return m != null && countableNouns.contains(m.group(1));
}
