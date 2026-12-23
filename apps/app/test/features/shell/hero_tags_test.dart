import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/core/router.dart';
import 'package:taskillo/data/local/database.dart';

import '../../support/app_harness.dart';
import '../../support/fake_adapter.dart';
import '../../support/fakes.dart';

/// Guardia del hallazgo 1 del QA del bloque 6 de la 005: las ramas de la
/// navegación por pestañas siguen montadas, así que dos botones flotantes con
/// la etiqueta Hero por defecto hacían saltar "multiple heroes that share the
/// same tag" al abrir cualquier ruta encima del armazón.
void main() {
  const destinos = ['Calendario', 'Cuadrante', 'Grupos', 'Social', 'Perfil'];

  Future<AppDePrueba> montar(WidgetTester tester) async {
    final a = await montarApp(
      tester,
      usuario: usuarioEjemplo(),
      handler: rutas({
        'GET /me/sessions': (o) async => json(200, {'sessions': []}),
      }),
    );
    await a.db
        .into(a.db.taskGroups)
        .insert(
          TaskGroupsCompanion.insert(
            id: 'g1',
            name: 'Trabajo',
            colorHex: '#3B82F6',
            sortOrder: 0,
          ),
        );
    // Compacto: los editores se abren como rutas encima del armazón.
    tester.view.physicalSize = const Size(400, 800);
    await tester.pumpAndSettle();
    // Todas las ramas con botón flotante quedan montadas.
    for (final d in destinos) {
      await irAPestana(tester, d);
    }
    expect(tester.takeException(), isNull);
    return a;
  }

  /// Abre una ruta con [abrir] y comprueba que ni el primer fotograma ni la
  /// transición entera lanzan; después vuelve atrás.
  Future<void> abrirSinAserciones(
    WidgetTester tester,
    AppDePrueba a,
    String que,
    Future<void> Function() abrir,
  ) async {
    await abrir();
    await tester.pump();
    expect(tester.takeException(), isNull, reason: que);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: que);
    a.container.read(routerProvider).pop();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: '$que (al volver)');
  }

  test('todo FloatingActionButton de lib/ declara su heroTag', () {
    final sinEtiqueta = <String>[];
    final ficheros = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'));
    final fab = RegExp(r'FloatingActionButton(\.\w+)?\(');
    for (final f in ficheros) {
      final lineas = f.readAsLinesSync();
      for (var i = 0; i < lineas.length; i++) {
        if (!fab.hasMatch(lineas[i])) continue;
        final cuerpo = lineas.skip(i).take(8).join('\n');
        if (!cuerpo.contains('heroTag:')) sinEtiqueta.add('${f.path}:${i + 1}');
      }
    }
    expect(sinEtiqueta, isEmpty);
  });

  testWidgets('tras recorrer las cinco pestañas, cada editor se abre sin '
      'aserciones de Hero', (tester) async {
    final a = await montar(tester);

    await irAPestana(tester, 'Grupos');
    await abrirSinAserciones(tester, a, 'fila de grupo', () async {
      await tester.tap(find.text('Trabajo'));
    });
    await abrirSinAserciones(tester, a, '"Nuevo grupo"', () async {
      await tester.tap(find.byKey(const Key('grupos-nuevo')));
    });

    await irAPestana(tester, 'Calendario');
    await abrirSinAserciones(tester, a, '+ del Calendario', () async {
      await tester.tap(find.byKey(const Key('calendario-nueva-tarea')));
    });

    await abrirSinAserciones(
      tester,
      a,
      'Asistente desde el Calendario',
      () async {
        await tester.tap(find.byKey(const Key('abrir-asistente')).hitTestable());
      },
    );

    await irAPestana(tester, 'Cuadrante');
    await abrirSinAserciones(
      tester,
      a,
      'Asistente desde el Cuadrante',
      () async {
        await tester.tap(
          find.byKey(const Key('abrir-asistente')).hitTestable(),
        );
      },
    );
    await abrirSinAserciones(tester, a, '+ del Cuadrante', () async {
      await tester.tap(find.byKey(const Key('cuadrante-nueva-tarea')));
    });

    await irAPestana(tester, 'Calendario');
    await abrirSinAserciones(tester, a, 'Plantillas', () async {
      a.container.read(routerProvider).push('/plantillas');
    });
    await abrirSinAserciones(tester, a, 'Sin fecha', () async {
      a.container.read(routerProvider).push('/sin-fecha');
    });

    // Y el + de Plantillas y de Sin fecha, con su pantalla ya encima.
    a.container.read(routerProvider).push('/plantillas');
    await tester.pumpAndSettle();
    await abrirSinAserciones(tester, a, '+ de Plantillas', () async {
      await tester.tap(find.byKey(const Key('plantillas-nueva-tarea')));
    });
    a.container.read(routerProvider).pop();
    await tester.pumpAndSettle();
    a.container.read(routerProvider).push('/sin-fecha');
    await tester.pumpAndSettle();
    await abrirSinAserciones(tester, a, '+ de Sin fecha', () async {
      await tester.tap(find.byKey(const Key('sin-fecha-nueva-tarea')));
    });
  });
}
