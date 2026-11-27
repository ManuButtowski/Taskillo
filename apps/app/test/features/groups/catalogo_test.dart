import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/core/theme.dart';
import 'package:taskillo/data/local/database.dart';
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

  test(
    'colorDeGrupo: sin grupo (nulo o inexistente en local) es el neutro',
    () {
      expect(colorDeGrupo(null), colorSinGrupo);
    },
  );

  test('colorDeGrupo: un grupo local da su color', () {
    const g = LocalTaskGroup(
      id: 'g',
      name: 'Casa',
      colorHex: '#16A34A',
      sortOrder: 0,
    );
    expect(colorDeGrupo(g), const Color(0xFF16A34A));
  });

  test('colorDeGrupo: un color ilegible cae al neutro', () {
    const g = LocalTaskGroup(
      id: 'g',
      name: 'Casa',
      colorHex: 'verde',
      sortOrder: 0,
    );
    expect(colorDeGrupo(g), colorSinGrupo);
  });
}
