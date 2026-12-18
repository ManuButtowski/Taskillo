// Historial de completados y hoja del completado (spec 009, T018; research R9; FR-003, FR-004).
import 'dart:typed_data';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/data/generated/models/photo_url.dart';
import 'package:taskillo/data/generated/models/user.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/features/completions/completion_providers.dart';
import 'package:taskillo/features/completions/completion_sheet.dart';
import 'package:taskillo/features/completions/completion_social_repository.dart';
import 'package:taskillo/features/completions/photo_compressor.dart';
import 'package:taskillo/features/completions/photo_source.dart';

import '../../support/app_harness.dart';
import '../../support/fake_adapter.dart';
import '../../support/fakes.dart';

final _webp = Uint8List.fromList([82, 73, 70, 70, 7]);

User _usuario({bool fotos = true}) =>
    User.fromJson({...usuarioEjemplo().toJson(), 'photosEnabled': fotos});

/// Repositorio social que anota lo que se le pide y puede fallar.
class _Repo implements CompletionSocialRepository {
  final llamadas = <String>[];
  CompletionSocialException? error;

  Future<void> _anotar(String que) async {
    llamadas.add(que);
    final e = error;
    if (e != null) throw e;
  }

  @override
  Future<void> publish(String id) => _anotar('publish $id');
  @override
  Future<void> unpublish(String id) => _anotar('unpublish $id');
  @override
  Future<void> setComment(String id, String? c) => _anotar('comment $id $c');
  @override
  Future<void> uploadPhoto(String id, Uint8List b) =>
      _anotar('photo $id ${b.length}');
  @override
  Future<void> removePhoto(String id) => _anotar('removePhoto $id');
  @override
  Future<PhotoUrl> photoUrl(String id) async => PhotoUrl(
    url: 'https://r2.test/f.webp?X-Amz-Signature=x',
    expiresAt: DateTime.utc(2030),
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Selector implements PhotoPicker {
  @override
  Future<Uint8List?> pick(PhotoOrigin origin) async => Uint8List(3);
}

Handler _red = rutas({
  'GET /me/sessions': (o) async => json(200, {'sessions': []}),
});

Future<void> _grupo(AppDatabase db, {bool visible = true}) => db
    .into(db.taskGroups)
    .insert(
      TaskGroupsCompanion.insert(
        id: 'g',
        name: 'Casa',
        colorHex: '#2F6FEB',
        icon: const Value('home'),
        sortOrder: 0,
        isVisibleToFriends: Value(visible),
        version: const Value(1),
      ),
    );

Future<void> _tarea(AppDatabase db, String id, String titulo) => db
    .into(db.tasks)
    .insert(
      TasksCompanion.insert(
        id: id,
        title: titulo,
        groupId: const Value('g'),
        scheduledDate: const Value('2026-12-10'),
        version: const Value(1),
      ),
    );

Future<void> _completado(
  AppDatabase db,
  String id, {
  String taskId = 't1',
  DateTime? cuando,
  String? comment,
  int? publishedAt,
  String? postId,
  bool hasPhoto = false,
  int? copa,
}) => db
    .into(db.taskCompletions)
    .insert(
      TaskCompletionsCompanion.insert(
        id: id,
        taskId: taskId,
        occurrenceDate: '2026-12-10',
        completedAt: (cuando ?? DateTime.utc(2026, 12, 10, 17, 32))
            .millisecondsSinceEpoch,
        version: const Value(1),
        comment: Value(comment),
        publishedAt: Value(publishedAt),
        postId: Value(postId),
        hasPhoto: Value(hasPhoto),
        pointsAwarded: Value(copa),
      ),
    );

Finder _icono(String etiqueta) =>
    find.byWidgetPredicate((w) => w is Icon && w.semanticLabel == etiqueta);

typedef _App = ({AppDePrueba app, _Repo repo});

Future<_App> _abrir(
  WidgetTester tester, {
  Future<void> Function(AppDatabase db)? datos,
  bool hayRed = true,
  bool fotos = true,
}) async {
  final repo = _Repo();
  final app = await montarApp(
    tester,
    usuario: _usuario(fotos: fotos),
    handler: _red,
    hayRed: hayRed,
    overrides: [
      completionSocialRepositoryProvider.overrideWithValue(repo),
      photoPickerProvider.overrideWithValue(_Selector()),
      photoCompressorProvider.overrideWithValue((_) async => _webp),
      photoCameraAvailableProvider.overrideWithValue(false),
    ],
  );
  await datos?.call(app.db);
  await tester.pumpAndSettle();
  await irAPestana(tester, 'Perfil');
  await tocar(tester, find.byKey(const Key('perfil-historial')));
  return (app: app, repo: repo);
}

Future<void> _hoja(WidgetTester tester, String id) =>
    tocar(tester, find.byKey(Key('historial-$id')));

void main() {
  testWidgets('vacío', (tester) async {
    await _abrir(tester);
    expect(find.byKey(const Key('pantalla-historial')), findsOneWidget);
    expect(find.byKey(const Key('historial-vacio')), findsOneWidget);
  });

  testWidgets('del más reciente al más antiguo, por días, con sus iconos', (
    tester,
  ) async {
    await _abrir(
      tester,
      datos: (db) async {
        await _grupo(db);
        await _tarea(db, 't1', 'Regar');
        await _tarea(db, 't2', 'Leer');
        await _completado(
          db,
          'viejo',
          cuando: DateTime.utc(2026, 12, 9, 8),
          copa: 1,
        );
        await _completado(
          db,
          'nuevo',
          taskId: 't2',
          comment: 'Un capítulo',
          publishedAt: 1,
          hasPhoto: true,
        );
      },
    );
    final nuevo = tester.getTopLeft(find.byKey(const Key('historial-nuevo')));
    final viejo = tester.getTopLeft(find.byKey(const Key('historial-viejo')));
    expect(nuevo.dy, lessThan(viejo.dy));
    expect(find.text('JUEVES, 10 DE DICIEMBRE DE 2026'), findsOneWidget);
    expect(find.text('MIÉRCOLES, 9 DE DICIEMBRE DE 2026'), findsOneWidget);
    expect(find.text('18:32'), findsOneWidget);
    expect(_icono('Publicado'), findsOneWidget);
    expect(_icono('Con foto'), findsOneWidget);
    expect(_icono('Con comentario'), findsOneWidget);
    expect(_icono('Copa'), findsOneWidget);
  });

  testWidgets('de 50 en 50', (tester) async {
    await _abrir(
      tester,
      datos: (db) async {
        await _grupo(db);
        await _tarea(db, 't1', 'Regar');
        for (var i = 0; i < 55; i++) {
          await _completado(
            db,
            'c$i',
            cuando: DateTime.utc(
              2026,
              12,
              10,
              17,
              32,
            ).subtract(Duration(hours: i)),
          );
        }
      },
    );
    final mas = find.byKey(const Key('historial-mas'));
    await tester.scrollUntilVisible(mas, 400);
    expect(find.byKey(const Key('historial-c49')), findsOneWidget);
    expect(
      find.byKey(const Key('historial-c50'), skipOffstage: false),
      findsNothing,
    );
    await tocar(tester, find.byKey(const Key('historial-mas')));
    await tester.scrollUntilVisible(
      find.byKey(const Key('historial-c54')),
      400,
    );
    expect(find.byKey(const Key('historial-mas')), findsNothing);
  });

  testWidgets('tarea borrada: sin acciones', (tester) async {
    await _abrir(
      tester,
      datos: (db) => _completado(db, 'huerfano', taskId: 'no-existe'),
    );
    expect(find.text(textoTareaBorrada), findsOneWidget);
    await tester.tap(find.byKey(const Key('historial-huerfano')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('hoja-completado')), findsNothing);
  });

  group('hoja', () {
    Future<void> datos(AppDatabase db) async {
      await _grupo(db);
      await _tarea(db, 't1', 'Regar');
      await _completado(db, 'c1', comment: 'Bien');
    }

    testWidgets('publicar', (tester) async {
      final a = await _abrir(tester, datos: datos);
      await _hoja(tester, 'c1');
      await tocar(tester, find.byKey(const Key('hoja-publicar')));
      expect(a.repo.llamadas, ['publish c1']);
    });

    testWidgets('sin grupo visible no se ofrece publicar', (tester) async {
      await _abrir(
        tester,
        datos: (db) async {
          await _grupo(db, visible: false);
          await _tarea(db, 't1', 'Regar');
          await _completado(db, 'c1');
        },
      );
      await _hoja(tester, 'c1');
      expect(find.byKey(const Key('hoja-publicar')), findsNothing);
      expect(find.byKey(const Key('hoja-comentario')), findsOneWidget);
    });

    testWidgets('retirar pide confirmación; ver publicación abre el detalle', (
      tester,
    ) async {
      final a = await _abrir(
        tester,
        datos: (db) async {
          await _grupo(db);
          await _tarea(db, 't1', 'Regar');
          await _completado(db, 'c1', publishedAt: 1, postId: 'p1');
        },
      );
      await _hoja(tester, 'c1');
      expect(find.byKey(const Key('hoja-publicar')), findsNothing);
      await tocar(tester, find.byKey(const Key('hoja-retirar')));
      expect(find.text(textoConfirmarRetirar), findsOneWidget);
      await tocar(tester, find.byKey(const Key('hoja-confirmar-cancelar')));
      expect(a.repo.llamadas, isEmpty);
      await tocar(tester, find.byKey(const Key('hoja-retirar')));
      await tocar(tester, find.byKey(const Key('hoja-confirmar-aceptar')));
      expect(a.repo.llamadas, ['unpublish c1']);
      expect(find.byKey(const Key('hoja-ver-publicacion')), findsOneWidget);
    });

    testWidgets('cambiar el comentario', (tester) async {
      final a = await _abrir(tester, datos: datos);
      await _hoja(tester, 'c1');
      await tocar(tester, find.byKey(const Key('hoja-comentario')));
      await tester.enterText(
        find.byKey(const Key('hoja-campo-comentario')),
        'Mejor',
      );
      await tocar(tester, find.byKey(const Key('hoja-guardar-comentario')));
      expect(a.repo.llamadas, ['comment c1 Mejor']);
    });

    testWidgets('poner foto; quitarla pide confirmación', (tester) async {
      final a = await _abrir(
        tester,
        datos: (db) async {
          await _grupo(db);
          await _tarea(db, 't1', 'Regar');
          await _completado(db, 'c1');
          await _completado(
            db,
            'c2',
            hasPhoto: true,
            cuando: DateTime.utc(2026, 12, 10, 9),
          );
        },
      );
      await _hoja(tester, 'c1');
      await tocar(tester, find.byKey(const Key('hoja-foto')));
      expect(a.repo.llamadas, ['photo c1 ${_webp.length}']);
      Navigator.of(tester.element(find.byKey(const Key('hoja-completado'))))
          .pop();
      await tester.pumpAndSettle();

      await _hoja(tester, 'c2');
      expect(find.text('Cambiar foto'), findsOneWidget);
      await tocar(tester, find.byKey(const Key('hoja-quitar-foto')));
      expect(find.text(textoConfirmarQuitarFoto), findsOneWidget);
      await tocar(tester, find.byKey(const Key('hoja-confirmar-aceptar')));
      expect(a.repo.llamadas.last, 'removePhoto c2');
    });

    testWidgets('sin fotos en la cuenta no se ofrece la foto', (tester) async {
      await _abrir(tester, datos: datos, fotos: false);
      await _hoja(tester, 'c1');
      expect(find.byKey(const Key('hoja-foto')), findsNothing);
    });

    testWidgets('sin red: acciones desactivadas y "Necesitas conexión"', (
      tester,
    ) async {
      final a = await _abrir(tester, datos: datos, hayRed: false);
      await _hoja(tester, 'c1');
      expect(find.byKey(const Key('hoja-sin-red')), findsOneWidget);
      expect(find.text(textoNecesitasConexion), findsOneWidget);
      await tester.tap(find.byKey(const Key('hoja-publicar')));
      await tester.pumpAndSettle();
      expect(a.repo.llamadas, isEmpty);
    });

    for (final (codigo, texto) in [
      (
        'group_not_visible',
        'El grupo de esta tarea no es visible para tus amigos.',
      ),
      (
        'photo_quota',
        'Has llegado al máximo de 20 fotos en 24 horas. Se subirá más tarde.',
      ),
      ('network', textoNecesitasConexion),
    ]) {
      testWidgets('error $codigo: texto de §6', (tester) async {
        final a = await _abrir(tester, datos: datos);
        a.repo.error = CompletionSocialException(codigo, texto);
        await _hoja(tester, 'c1');
        await tocar(tester, find.byKey(const Key('hoja-publicar')));
        expect(
          find.descendant(
            of: find.byKey(const Key('hoja-error')),
            matching: find.text(texto),
          ),
          findsOneWidget,
        );
      });
    }

    testWidgets('una foto que no se puede usar avisa y no se sube', (
      tester,
    ) async {
      final repo = _Repo();
      final app = await montarApp(
        tester,
        usuario: _usuario(),
        handler: _red,
        hayRed: true,
        overrides: [
          completionSocialRepositoryProvider.overrideWithValue(repo),
          photoPickerProvider.overrideWithValue(_Selector()),
          photoCompressorProvider.overrideWithValue(
            (_) async => throw const PhotoCompressionException(
              PhotoCompressionFailure.undecodable,
            ),
          ),
          photoCameraAvailableProvider.overrideWithValue(false),
        ],
      );
      await datos(app.db);
      await tester.pumpAndSettle();
      await irAPestana(tester, 'Perfil');
      await tocar(tester, find.byKey(const Key('perfil-historial')));
      await _hoja(tester, 'c1');
      await tocar(tester, find.byKey(const Key('hoja-foto')));
      expect(find.text(textoImagenNoAdmitida), findsOneWidget);
      expect(repo.llamadas, isEmpty);
    });
  });

  testWidgets('los avisos del completado salen uno a uno en el armazón', (
    tester,
  ) async {
    final a = await _abrir(tester);
    a.app.container.read(completionNoticesProvider.notifier).addAll('u1', [
      notPublishedText('Regar'),
      'No se pudo subir la foto de «Leer». La publicación sigue, sin foto.',
    ]);
    await tester.pump();
    await tester.pump();
    expect(find.text(notPublishedText('Regar')), findsOneWidget);
    expect(a.app.container.read(completionNoticesProvider), hasLength(1));
  });
}
