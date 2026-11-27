import 'package:flutter_test/flutter_test.dart';
import 'package:taskillo/features/groups/catalogo.dart';

void main() {
  test('la paleta tiene 12 colores #RRGGBB en mayúsculas y sin repetir', () {
    expect(paletaGrupos, hasLength(12));
    expect(paletaGrupos.toSet(), hasLength(12));
    for (final c in paletaGrupos) {
      expect(RegExp(r'^#[0-9A-F]{6}$').hasMatch(c), isTrue, reason: c);
    }
  });

  test('las claves del catálogo cumplen el formato de la API', () {
    for (final k in catalogoIconos.keys) {
      expect(RegExp(r'^[a-z0-9_]{1,50}$').hasMatch(k), isTrue, reason: k);
    }
  });

  test('una clave desconocida o nula no da icono', () {
    expect(iconoDeGrupo('work'), isNotNull);
    expect(iconoDeGrupo('no_existe'), isNull);
    expect(iconoDeGrupo(null), isNull);
  });
}
