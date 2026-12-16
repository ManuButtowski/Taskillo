import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/core/theme.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/features/groups/catalogo.dart';

void main() {
  _tonoPorTema();
  contrasteDelBlancoConLaPaleta();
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

  test(
    'los 20 iconos conservan su clave y son de Material Symbols Rounded',
    () {
      expect(catalogoIconos.keys, [
        'work', 'home', 'school', 'fitness_center', 'shopping_cart', //
        'favorite', 'flight', 'restaurant', 'savings', 'pets',
        'directions_car', 'build', 'code', 'book', 'music_note',
        'palette', 'celebration', 'medical_services', 'group', 'star',
      ]);
      for (final icono in catalogoIconos.values) {
        expect(icono.fontFamily, 'MaterialSymbolsRounded');
        expect(icono.fontPackage, 'material_symbols_icons');
      }
    },
  );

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
      isVisibleToFriends: false,
      privateScheduleMode: 'BUSY',
      id: 'g',
      name: 'Casa',
      colorHex: '#16A34A',
      sortOrder: 0,
      isVisibleInWidget: true,
    );
    expect(colorDeGrupo(g), const Color(0xFF16A34A));
  });

  test('colorDeHex: un #RRGGBB da su color; nulo o ilegible, el neutro', () {
    expect(colorDeHex('#16A34A'), const Color(0xFF16A34A));
    expect(colorDeHex(null), colorSinGrupo);
    expect(colorDeHex('verde'), colorSinGrupo);
    expect(colorDeHex('#12'), colorSinGrupo);
  });

  test('colorDeGrupo: un color ilegible cae al neutro', () {
    const g = LocalTaskGroup(
      isVisibleToFriends: false,
      privateScheduleMode: 'BUSY',
      id: 'g',
      name: 'Casa',
      colorHex: 'verde',
      sortOrder: 0,
      isVisibleInWidget: true,
    );
    expect(colorDeGrupo(g), colorSinGrupo);
  });

  test('todos los colores de la paleta llegan a 3:1 sobre las superficies '
      'de los temas claro y oscuro', () {
    final superficies = {
      'blanco': const Color(0xFFFFFFFF),
      'oscuro M3': const Color(0xFF1C1B1F),
      'claro del tema': temaClaro().colorScheme.surface,
      'oscuro del tema': temaOscuro().colorScheme.surface,
    };
    for (final hex in paletaGrupos) {
      final color = Color(0xFF000000 | int.parse(hex.substring(1), radix: 16));
      superficies.forEach((nombre, fondo) {
        expect(
          _contraste(color, fondo),
          greaterThanOrEqualTo(3.0),
          reason: '$hex sobre $nombre',
        );
      });
    }
  });

  test('colorSinGrupo llega a 3:1 sobre las superficies de los dos temas', () {
    final superficies = {
      'blanco': const Color(0xFFFFFFFF),
      'oscuro M3': const Color(0xFF1C1B1F),
      'claro del tema': temaClaro().colorScheme.surface,
      'oscuro del tema': temaOscuro().colorScheme.surface,
    };
    superficies.forEach((nombre, fondo) {
      expect(
        _contraste(colorSinGrupo, fondo),
        greaterThanOrEqualTo(3.0),
        reason: 'colorSinGrupo sobre $nombre',
      );
    });
  });

  test('colorSobre da un primer plano con 4,5:1 sobre los 12 colores y el '
      'neutro', () {
    final fondos = [
      for (final hex in paletaGrupos)
        Color(0xFF000000 | int.parse(hex.substring(1), radix: 16)),
      colorSinGrupo,
    ];
    for (final fondo in fondos) {
      expect(
        _contraste(colorSobre(fondo), fondo),
        greaterThanOrEqualTo(4.5),
        reason: '$fondo',
      );
    }
  });

  test('colorSobre elige el primer plano de mayor contraste', () {
    expect(colorSobre(const Color(0xFFFFFFFF)), const Color(0xFF000000));
    expect(colorSobre(const Color(0xFF000000)), const Color(0xFFFFFFFF));
    // Ámbar: con blanco da 3,49 y con negro más de 5.
    expect(colorSobre(const Color(0xFFBA7D03)), const Color(0xFF000000));
  });
}

double _contraste(Color a, Color b) => contrasteWcag(a, b);

void _tonoPorTema() {
  group('colorDeGrupo por tema (PU-24)', () {
    Color de(String hex) =>
        Color(0xFF000000 | int.parse(hex.substring(1), radix: 16));
    LocalTaskGroup grupo(String hex) => LocalTaskGroup(
      isVisibleToFriends: false,
      privateScheduleMode: 'BUSY',
      id: 'g',
      name: 'G',
      colorHex: hex,
      sortOrder: 0,
      isVisibleInWidget: true,
    );

    test('en el tema claro es el color guardado, sin tocar', () {
      for (final hex in paletaGrupos) {
        expect(colorDeGrupo(grupo(hex)), de(hex));
        expect(colorDeGrupo(grupo(hex), brillo: Brightness.light), de(hex));
      }
    });

    test(
      'en el oscuro es más claro, con 3:1 sobre la superficie y texto a 4,5:1',
      () {
        final fondo = temaOscuro().colorScheme.surface;
        for (final hex in paletaGrupos) {
          final c = colorDeGrupo(grupo(hex), brillo: Brightness.dark);
          expect(
            c.computeLuminance(),
            greaterThan(de(hex).computeLuminance()),
            reason: hex,
          );
          expect(
            contrasteWcag(c, fondo),
            greaterThanOrEqualTo(3.0),
            reason: hex,
          );
          expect(
            contrasteWcag(colorSobre(c), c),
            greaterThanOrEqualTo(4.5),
            reason: hex,
          );
        }
      },
    );

    test('el neutro de "sin grupo" también cumple en el oscuro', () {
      final fondo = temaOscuro().colorScheme.surface;
      final c = colorDeGrupo(null, brillo: Brightness.dark);
      expect(contrasteWcag(c, fondo), greaterThanOrEqualTo(3.0));
      expect(contrasteWcag(colorSobre(c), c), greaterThanOrEqualTo(4.5));
    });
  });
}

/// Guardia (principio IX): el blanco de la inicial y del icono de un grupo
/// llega a 3:1 (texto grande en negrita / elemento gráfico) con los 12 colores
/// de la paleta. Se pinta sobre el color tal cual, también en el tema oscuro
/// (`GroupSquare` no lo aclara).
void contrasteDelBlancoConLaPaleta() {
  test('el blanco llega a 3:1 sobre los 12 colores de la paleta', () {
    const blanco = Color(0xFFFFFFFF);
    final fallos = [
      for (final hex in paletaGrupos)
        if (contrasteWcag(blanco, colorDeHex(hex)) < 3) hex,
    ];
    expect(fallos, isEmpty, reason: 'sin 3:1 con blanco: $fallos');
  });
}
