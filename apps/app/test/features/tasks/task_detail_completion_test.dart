// Completar desde la ficha con comentario, foto y "Publicar en el timeline", el completado hecho
// en la ficha y el indicador de publicado en la lista (spec 009, T017; research R9; FR-001,
// FR-002, FR-004, FR-022; SC-004).
import 'dart:typed_data';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/alarms/time_zones.dart';
import 'package:taskillo/data/generated/models/photo_url.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/domain/ids.dart';
import 'package:taskillo/domain/occurrences/engine.dart';
import 'package:taskillo/features/completions/completion_composer.dart';
import 'package:taskillo/features/completions/completion_done_section.dart';
import 'package:taskillo/features/completions/completion_marks.dart';
import 'package:taskillo/features/completions/completion_providers.dart';
import 'package:taskillo/features/completions/completion_social_repository.dart';
import 'package:taskillo/features/completions/photo_compressor.dart';
import 'package:taskillo/features/completions/photo_source.dart';
import 'package:taskillo/features/schedule/calendar_screen.dart';
import 'package:taskillo/features/tasks/task_tile.dart';
import 'package:taskillo/features/tasks/uncomplete_dialog.dart';

import '../../support/fake_tasks_repo.dart';

final hoy = hoyDePrueba; // miércoles 10-3-2027
final _original = Uint8List.fromList([1, 2, 3]);
final _webp = Uint8List.fromList([82, 73, 70, 70, 9]);

LocalTaskGroup _grupo({bool visible = true}) => LocalTaskGroup(
  isVisibleToFriends: visible,
  privateScheduleMode: 'BUSY',
  id: 'g',
  name: 'Casa',
  colorHex: '#2F6FEB',
  icon: 'home',
  sortOrder: 0,
  isVisibleInWidget: true,
);

class _Selector implements PhotoPicker {
  final pedidos = <PhotoOrigin>[];
  @override
  Future<Uint8List?> pick(PhotoOrigin origin) async {
    pedidos.add(origin);
    return _original;
  }
}

/// Repositorio social que solo responde a la URL de la foto.
class _RepoFoto implements CompletionSocialRepository {
  _RepoFoto(this.respuesta);
  final Future<PhotoUrl> Function() respuesta;

  @override
  Future<PhotoUrl> photoUrl(String completionId) => respuesta();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

typedef _Montaje = ({FakeTasksRepo repo, AppDatabase db, _Selector selector});

Future<_Montaje> _montar(
  WidgetTester tester, {
  LocalTaskGroup? grupo,
  String? grupoDeLaTarea = 'g',
  bool social = true,
  bool fotos = true,
  bool camara = false,
  Future<Uint8List> Function(Uint8List)? comprimir,
  void Function(FakeTasksRepo)? preparar,
  List<Override> overrides = const [],
}) async {
  final selector = _Selector();
  final (repo, _) = await montarVista(
    tester,
    pantalla: const CalendarScreen(),
    tamano: const Size(400, 1200),
    grupos: [grupo ?? _grupo()],
    preparar:
        preparar ??
        (r) => r.anadir(
          'p',
          'Regar las plantas',
          fecha: hoy,
          hora: 600,
          grupo: grupoDeLaTarea,
        ),
    overrides: [
      socialFlagsProvider.overrideWithValue((
        socialEnabled: social,
        photosEnabled: fotos,
      )),
      photoPickerProvider.overrideWithValue(selector),
      photoCompressorProvider.overrideWithValue(
        comprimir ?? (_) async => _webp,
      ),
      photoCameraAvailableProvider.overrideWithValue(camara),
      userTimeZoneProvider.overrideWithValue('Europe/Madrid'),
      ...overrides,
    ],
  );
  final db = ProviderScope.containerOf(
    tester.element(find.byType(CalendarScreen)),
  ).read(appDatabaseProvider);
  return (repo: repo, db: db, selector: selector);
}

Future<void> _abrir(WidgetTester tester) async {
  await tester.tap(find.text('Regar las plantas'));
  await tester.pumpAndSettle();
}

Future<void> _completado(
  AppDatabase db, {
  String? comment,
  int? publishedAt,
  bool publishPending = false,
  bool hasPhoto = false,
}) => db
    .into(db.taskCompletions)
    .insert(
      TaskCompletionsCompanion.insert(
        id: completionId('p', hoy),
        taskId: 'p',
        occurrenceDate: hoy.toString(),
        // 10-3-2027 18:32 en Madrid (UTC+1).
        completedAt: DateTime.utc(2027, 3, 10, 17, 32).millisecondsSinceEpoch,
        version: const Value(1),
        comment: Value(comment),
        publishedAt: Value(publishedAt),
        publishPending: Value(publishPending),
        hasPhoto: Value(hasPhoto),
      ),
    );

void _hecha(FakeTasksRepo r) {
  r.anadir('p', 'Regar las plantas', fecha: hoy, hora: 600, grupo: 'g');
  r.completados.add(EngineCompletion(taskId: 'p', occurrenceDate: hoy));
}

final _casilla = find.byKey(const Key('completar-publicar'));
final _completar = find.byKey(const Key('detalle-completar'));

void main() {
  pruebaDeVista('sin tocar nada se completa como antes', (tester) async {
    final m = await _montar(tester);
    await _abrir(tester);
    expect(find.byKey(const Key('completar-comentario')), findsNothing);
    final casilla = tester.widget<CheckboxListTile>(_casilla);
    expect(casilla.value, isFalse, reason: 'la casilla viene desmarcada');

    await tester.tap(_completar);
    await tester.pumpAndSettle();

    final c = m.repo.completadosConExtras.single;
    expect(c.taskId, 'p');
    expect(c.comment, isNull);
    expect(c.publish, isFalse);
    expect(c.photo, isNull);
  });

  group('la casilla no aparece', () {
    pruebaDeVista('con el grupo no visible para los amigos', (tester) async {
      await _montar(tester, grupo: _grupo(visible: false));
      await _abrir(tester);
      expect(_casilla, findsNothing);
      expect(_completar, findsOneWidget);
    });

    pruebaDeVista('sin grupo', (tester) async {
      await _montar(tester, grupoDeLaTarea: null);
      await _abrir(tester);
      expect(_casilla, findsNothing);
    });

    pruebaDeVista('con el grupo borrado', (tester) async {
      await _montar(tester, grupoDeLaTarea: 'borrado');
      await _abrir(tester);
      expect(_casilla, findsNothing);
    });
  });

  pruebaDeVista('al marcarla explica qué verán los amigos', (tester) async {
    await _montar(tester);
    await _abrir(tester);
    expect(find.byKey(const Key('completar-explicacion')), findsNothing);
    await tester.tap(_casilla);
    await tester.pumpAndSettle();
    expect(
      find.text(textoQueVeranTusAmigos('Regar las plantas', 'Casa')),
      findsOneWidget,
    );
    expect(find.byKey(const Key('completar-social-apagado')), findsNothing);
  });

  pruebaDeVista('con lo social apagado avisa de que nadie lo verá', (
    tester,
  ) async {
    await _montar(tester, social: false);
    await _abrir(tester);
    await tester.tap(_casilla);
    await tester.pumpAndSettle();
    expect(find.text(textoSocialApagadoAlPublicar), findsOneWidget);
  });

  pruebaDeVista('comentario, foto y publicar llegan juntos al completar', (
    tester,
  ) async {
    final m = await _montar(tester);
    await _abrir(tester);
    await tester.tap(find.byKey(const Key('completar-extras')));
    await tester.pumpAndSettle();
    expect(find.text('0/200'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('completar-comentario')),
      '  Todas regadas  ',
    );
    await tester.tap(find.byKey(const Key('completar-galeria')));
    await tester.pumpAndSettle();
    expect(m.selector.pedidos, [PhotoOrigin.gallery]);
    expect(find.byKey(const Key('completar-miniatura')), findsOneWidget);
    expect(find.byKey(const Key('completar-camara')), findsNothing);
    await tester.tap(_casilla);
    await tester.ensureVisible(_completar);
    await tester.tap(_completar);
    await tester.pumpAndSettle();

    final c = m.repo.completadosConExtras.single;
    expect(c.comment, 'Todas regadas');
    expect(c.publish, isTrue);
    expect(c.photo, _webp);
  });

  pruebaDeVista('quitar la foto elegida', (tester) async {
    final m = await _montar(tester);
    await _abrir(tester);
    await tester.tap(find.byKey(const Key('completar-extras')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('completar-galeria')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('completar-quitar-foto')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('completar-miniatura')), findsNothing);
    await tester.ensureVisible(_completar);
    await tester.tap(_completar);
    await tester.pumpAndSettle();
    expect(m.repo.completadosConExtras.single.photo, isNull);
  });

  pruebaDeVista('en Android también se ofrece la cámara', (tester) async {
    final m = await _montar(tester, camara: true);
    await _abrir(tester);
    await tester.tap(find.byKey(const Key('completar-extras')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('completar-camara')));
    await tester.pumpAndSettle();
    expect(m.selector.pedidos, [PhotoOrigin.camera]);
  });

  pruebaDeVista('una foto que no se puede comprimir avisa y no se envía', (
    tester,
  ) async {
    final m = await _montar(
      tester,
      comprimir: (_) async => throw const PhotoCompressionException(
        PhotoCompressionFailure.undecodable,
      ),
    );
    await _abrir(tester);
    await tester.tap(find.byKey(const Key('completar-extras')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('completar-galeria')));
    await tester.pumpAndSettle();
    expect(find.text(textoImagenNoAdmitida), findsOneWidget);
    expect(find.byKey(const Key('completar-miniatura')), findsNothing);
    await tester.ensureVisible(_completar);
    await tester.tap(_completar);
    await tester.pumpAndSettle();
    expect(m.repo.completadosConExtras.single.photo, isNull);
  });

  pruebaDeVista('sin fotos en la cuenta no se ofrece la foto', (tester) async {
    await _montar(tester, fotos: false);
    await _abrir(tester);
    expect(find.text('Añadir comentario'), findsOneWidget);
    await tester.tap(find.byKey(const Key('completar-extras')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('completar-comentario')), findsOneWidget);
    expect(find.byKey(const Key('completar-galeria')), findsNothing);
  });

  group('completado hecho', () {
    pruebaDeVista('publicado: icono en la lista y en la ficha, con hora y '
        'comentario', (tester) async {
      final m = await _montar(tester, preparar: _hecha);
      await _completado(
        m.db,
        comment: 'Con <b>agua</b>\nde lluvia',
        publishedAt: 1,
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('publicacion-published')), findsOneWidget);

      await _abrir(tester);
      expect(find.text('Completada a las 18:32'), findsOneWidget);
      expect(find.text('Con <b>agua</b>\nde lluvia'), findsOneWidget);
      expect(
        find.byKey(const Key('detalle-publicacion-published')),
        findsOneWidget,
      );
      expect(find.text('Publicado en el timeline'), findsOneWidget);
      expect(_casilla, findsNothing);
    });

    pruebaDeVista('pendiente de publicar', (tester) async {
      final m = await _montar(tester, preparar: _hecha);
      await _completado(m.db, publishPending: true);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('publicacion-pending')), findsOneWidget);
      await _abrir(tester);
      expect(find.text('Publicación pendiente'), findsOneWidget);
    });

    pruebaDeVista('sin publicar no hay icono', (tester) async {
      final m = await _montar(tester, preparar: _hecha);
      await _completado(m.db);
      await tester.pumpAndSettle();
      expect(find.byType(PublishBadge), findsNothing);
    });

    pruebaDeVista('foto pendiente: se ve desde la base local', (tester) async {
      final m = await _montar(tester, preparar: _hecha);
      await _completado(m.db);
      await m.db
          .into(m.db.pendingPhotos)
          .insert(
            PendingPhotosCompanion.insert(
              completionId: completionId('p', hoy),
              bytes: _webp,
              createdAt: 1,
            ),
          );
      await tester.pumpAndSettle();
      await _abrir(tester);
      expect(find.byKey(const Key('detalle-foto-pendiente')), findsOneWidget);
      expect(find.text('Foto pendiente de subir'), findsOneWidget);
    });

    pruebaDeVista('foto subida sin red: aviso y reintentar', (tester) async {
      var pedidas = 0;
      final m = await _montar(
        tester,
        preparar: _hecha,
        overrides: [
          completionSocialRepositoryProvider.overrideWithValue(
            _RepoFoto(() async {
              pedidas++;
              throw const CompletionSocialException('network', 'x');
            }),
          ),
        ],
      );
      await _completado(m.db, hasPhoto: true);
      await tester.pumpAndSettle();
      await _abrir(tester);
      expect(find.text(textoFotoSinRed), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('foto-reintentar')));
      await tester.tap(find.byKey(const Key('foto-reintentar')));
      await tester.pumpAndSettle();
      expect(pedidas, 2);
    });
  });

  group('desmarcar', () {
    pruebaDeVista('publicado o con foto pide confirmación; cancelar no '
        'desmarca', (tester) async {
      final m = await _montar(
        tester,
        preparar: (r) {
          _hecha(r);
          r.pierdenSocial.add('p');
        },
      );
      await _abrir(tester);
      await tester.ensureVisible(_completar);
      await tester.tap(_completar);
      await tester.pumpAndSettle();
      expect(find.text(textoConfirmarDesmarcar), findsOneWidget);
      await tester.tap(find.byKey(const Key('desmarcar-cancelar')));
      await tester.pumpAndSettle();
      expect(m.repo.completados, hasLength(1));

      await tester.tap(_completar);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('desmarcar-confirmar')));
      await tester.pumpAndSettle();
      expect(m.repo.completados, isEmpty);
    });

    pruebaDeVista('sin nada social desmarca sin preguntar', (tester) async {
      final m = await _montar(tester, preparar: _hecha);
      await _abrir(tester);
      await tester.ensureVisible(_completar);
      await tester.tap(_completar);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('desmarcar-dialogo')), findsNothing);
      expect(m.repo.completados, isEmpty);
    });
  });

  // SC-004: completar con comentario, foto y publicación en menos de 45 s.
  // Se cuentan los gestos desde abrir la ficha: con siete o menos cabe de
  // sobra (unos 3 s por gesto más lo que se tarda en escribir).
  pruebaDeVista('SC-004: de abrir la ficha a completar con todo, 7 gestos', (
    tester,
  ) async {
    final m = await _montar(tester);
    var gestos = 0;
    Future<void> toca(Finder f) async {
      await tester.ensureVisible(f);
      await tester.tap(f);
      await tester.pumpAndSettle();
      gestos++;
    }

    await toca(find.text('Regar las plantas')); // abrir la ficha
    await toca(find.byKey(const Key('completar-extras')));
    await toca(find.byKey(const Key('completar-comentario')));
    await tester.enterText(
      find.byKey(const Key('completar-comentario')),
      'Hecho',
    );
    gestos++; // escribir
    await toca(find.byKey(const Key('completar-galeria')));
    await toca(_casilla);
    await toca(_completar);

    expect(gestos, lessThanOrEqualTo(7));
    final c = m.repo.completadosConExtras.single;
    expect((c.comment, c.publish, c.photo), ('Hecho', true, _webp));
  });
}
