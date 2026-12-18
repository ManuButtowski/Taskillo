// Timeline en la pestaña Social (spec 009, T019; research R9; FR-010, FR-013, FR-018): estados,
// texto plano, me gusta, ocultar, bloquear, cargar más y la foto que falla. Guardia (QA del bloque
// 4, nota): con la foto fallando, ningún `FlutterError` ni ninguna línea de `debugPrint` lleva la
// URL firmada ni `X-Amz-`.
import 'dart:async';

import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/alarms/time_zones.dart';
import 'package:taskillo/features/social/social_providers.dart';
import 'package:taskillo/features/social/social_repository.dart';
import 'package:taskillo/features/social/social_screen.dart';
import 'package:taskillo/features/tasks/tasks_providers.dart';
import 'package:taskillo/features/timeline/post_photo.dart';
import 'package:taskillo/features/timeline/timeline_providers.dart';
import 'package:taskillo/features/timeline/timeline_view.dart';

import '../social/social_fixtures.dart';
import 'timeline_fixtures.dart';

const _firmada =
    'https://cuenta.r2.cloudflarestorage.com/fotos/p/1.webp?X-Amz-Signature=secreta';

List<Override> _base(
  TimelineRepoFalso repo, {
  SocialRepoFalso? social,
  void Function()? alRefrescar,
}) => [
  sesionSocial(),
  timelineOwnerProvider.overrideWithValue(yo),
  timelineRepositoryProvider.overrideWithValue(repo),
  socialRepositoryProvider.overrideWithValue(social ?? SocialRepoFalso()),
  socialRefresherProvider.overrideWithValue(alRefrescar ?? () {}),
  userTimeZoneProvider.overrideWithValue('Europe/Madrid'),
  clockProvider.overrideWithValue(() => DateTime.utc(2026, 12, 17, 12)),
];

Future<void> _montar(
  WidgetTester tester,
  TimelineRepoFalso repo, {
  SocialRepoFalso? social,
  Size tamano = const Size(400, 900),
}) => montarSocial(
  tester,
  const SocialScreen(),
  tamano: tamano,
  overrides: _base(repo, social: social),
  extra: {
    '/social/publicaciones/:postId': (s) =>
        Scaffold(body: Text('ruta:publicacion/${s.pathParameters['postId']}')),
  },
);

void main() {
  testWidgets('el timeline es el primer segmento y el elegido', (tester) async {
    final repo = TimelineRepoFalso(
      paginas: {
        null: pagina([
          publicacion(
            'p1',
            comentario: 'Hecho <b>ya</b>\n**sin** [enlace](https://x.test)',
          ),
        ]),
      },
    );
    await _montar(tester, repo);
    final seg = tester.widget<SegmentedButton<SocialSegment>>(
      find.byKey(const Key('social-segmento')),
    );
    expect(seg.segments.map((s) => s.value), [
      SocialSegment.timeline,
      SocialSegment.ranking,
      SocialSegment.friends,
    ]);
    expect(seg.selected, {SocialSegment.timeline});
    expect(find.byKey(const Key('post-p1')), findsOneWidget);
    expect(find.text('Beto'), findsOneWidget);
    expect(find.text('hoy a las 08:42'), findsOneWidget);
    expect(find.text('Deporte'), findsOneWidget);
    // Texto plano: tal cual, con sus saltos de línea.
    expect(
      find.text('Hecho <b>ya</b>\n**sin** [enlace](https://x.test)'),
      findsOneWidget,
    );
  });

  testWidgets('la publicación de otro día lleva el día del autor', (
    tester,
  ) async {
    final repo = TimelineRepoFalso(
      paginas: {
        null: pagina([
          publicacion(
            'p1',
            completedAt: '2026-12-16T22:30:00.000Z',
            completedOn: '2026-12-16',
          ),
        ]),
      },
    );
    await _montar(tester, repo);
    expect(find.text('ayer a las 23:30'), findsOneWidget);
  });

  testWidgets('vacío: cómo publicar y "Añadir amigos"', (tester) async {
    await _montar(tester, TimelineRepoFalso(paginas: {null: pagina([])}));
    expect(find.byKey(const Key('timeline-vacio')), findsOneWidget);
    expect(find.text(textoTimelineVacio), findsOneWidget);
    await tester.tap(find.byKey(const Key('timeline-anadir-amigos')));
    await tester.pumpAndSettle();
    expect(find.text('ruta:anadir'), findsOneWidget);
  });

  testWidgets('sin conexión: aviso y ningún dato', (tester) async {
    final repo = TimelineRepoFalso(
      error: const SocialException('network', 'Necesitas conexión para esto.'),
    );
    await _montar(tester, repo);
    expect(find.byKey(const Key('timeline-sin-red')), findsOneWidget);
    expect(find.text(textoTimelineSinRed), findsOneWidget);
    expect(find.byKey(const Key('timeline-lista')), findsNothing);

    repo.error = null;
    repo.paginas[null] = pagina([publicacion('p1')]);
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('post-p1')), findsOneWidget);
  });

  testWidgets('error del servidor: su texto', (tester) async {
    await _montar(
      tester,
      TimelineRepoFalso(
        error: const SocialException('internal_error', 'Error del servidor.'),
      ),
    );
    expect(find.byKey(const Key('timeline-error')), findsOneWidget);
    expect(find.text('Error del servidor.'), findsOneWidget);
  });

  testWidgets('me gusta: suma al momento e ignora los toques en vuelo', (
    tester,
  ) async {
    final repo = TimelineRepoFalso(
      paginas: {
        null: pagina([publicacion('p1')]),
      },
    )..likeRetenido = Completer<void>();
    await _montar(tester, repo);
    await tester.tap(find.byKey(const Key('post-like-p1')));
    await tester.pump();
    expect(
      find.descendant(
        of: find.byKey(const Key('post-like-p1')),
        matching: find.text('1'),
      ),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('post-like-p1')));
    await tester.pump();
    repo.likeRetenido!.complete();
    await tester.pumpAndSettle();
    expect(repo.llamadas.where((l) => l.startsWith('like')), ['like p1 true']);
  });

  testWidgets('ocultar publicación', (tester) async {
    final repo = TimelineRepoFalso(
      paginas: {
        null: pagina([publicacion('p1'), publicacion('p2', autor: 'Carla')]),
      },
    );
    await _montar(tester, repo);
    await tester.tap(find.byKey(const Key('post-menu-p1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('post-ocultar')));
    await tester.pumpAndSettle();
    expect(repo.llamadas, contains('hide p1'));
    expect(find.byKey(const Key('post-p1')), findsNothing);
    expect(find.byKey(const Key('post-p2')), findsOneWidget);
  });

  testWidgets('bloquear pide confirmación y quita todo lo suyo', (
    tester,
  ) async {
    final repo = TimelineRepoFalso(
      paginas: {
        null: pagina([
          publicacion('p1'),
          publicacion('p2', autor: 'Carla', autorId: idCarla),
          publicacion('p3'),
        ]),
      },
    );
    final social = SocialRepoFalso();
    await _montar(tester, repo, social: social);
    await tester.tap(find.byKey(const Key('post-menu-p1')));
    await tester.pumpAndSettle();
    expect(find.text('Bloquear a Beto'), findsOneWidget);
    await tester.tap(find.byKey(const Key('post-bloquear')));
    await tester.pumpAndSettle();
    expect(find.text('¿Bloquear a Beto?'), findsOneWidget);
    await tester.tap(find.byKey(const Key('confirmar-bloquear')));
    await tester.pumpAndSettle();
    expect(social.bloqueados, [idBeto]);
    expect(find.byKey(const Key('post-p1')), findsNothing);
    expect(find.byKey(const Key('post-p3')), findsNothing);
    expect(find.byKey(const Key('post-p2')), findsOneWidget);
  });

  testWidgets('mi propia publicación no tiene menú', (tester) async {
    await _montar(
      tester,
      TimelineRepoFalso(
        paginas: {
          null: pagina([publicacion('p1', mia: true)]),
        },
      ),
    );
    expect(find.byKey(const Key('post-menu-p1')), findsNothing);
  });

  testWidgets('carga más al llegar al final', (tester) async {
    final repo = TimelineRepoFalso(
      paginas: {
        null: pagina([
          for (var i = 0; i < 6; i++) publicacion('a$i'),
        ], siguiente: 'c2'),
        'c2': pagina([publicacion('b0'), publicacion('b1')]),
      },
    );
    await _montar(tester, repo);
    await tester.scrollUntilVisible(
      find.byKey(const Key('post-b1')),
      500,
      scrollable: find.descendant(
        of: find.byKey(const Key('timeline-lista')),
        matching: find.byType(Scrollable),
      ),
    );
    expect(repo.llamadas, contains('timeline c2'));
    expect(find.byKey(const Key('timeline-mas')), findsNothing);
  });

  testWidgets(
    'tocar una publicación abre su detalle; en amplio, a la derecha',
    (tester) async {
      final repo = TimelineRepoFalso(
        paginas: {
          null: pagina([publicacion('p1')]),
        },
      );
      await _montar(tester, repo);
      await tester.tap(find.byKey(const Key('post-comentarios-p1')));
      await tester.pumpAndSettle();
      expect(find.text('ruta:publicacion/p1'), findsOneWidget);
    },
  );

  testWidgets('amplio: timeline a la izquierda y la publicación a la derecha', (
    tester,
  ) async {
    final repo = TimelineRepoFalso(
      paginas: {
        null: pagina([publicacion('p1')]),
      },
    );
    await _montar(tester, repo, tamano: const Size(1300, 900));
    expect(find.byKey(const Key('social-sin-publicacion')), findsOneWidget);
    await tester.tap(find.text('Beto'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('social-publicacion')), findsOneWidget);
  });

  group('foto', () {
    testWidgets('que no carga: aviso, reintentar y una renovación por URL', (
      tester,
    ) async {
      final repo = TimelineRepoFalso(
        paginas: {
          null: pagina([publicacion('p1', foto: _firmada)]),
        },
      );
      await _montar(tester, repo);
      await tester.pumpAndSettle();
      expect(find.text(textoFotoNoCargada), findsOneWidget);
      expect(repo.llamadas.where((l) => l == 'post p1'), hasLength(1));
      await tester.tap(find.byKey(const Key('foto-reintentar')));
      await tester.pumpAndSettle();
      // La misma URL no se renueva dos veces (T034).
      expect(repo.llamadas.where((l) => l == 'post p1'), hasLength(1));
    });

    testWidgets('guardia: la URL firmada no llega a ningún log', (
      tester,
    ) async {
      final informes = <String>[];
      final antes = FlutterError.onError;
      final antesPrint = debugPrint;
      FlutterError.onError = (d) => informes.add(d.toString());
      debugPrint = (String? m, {int? wrapWidth}) => informes.add(m ?? '');
      try {
        final repo = TimelineRepoFalso(
          paginas: {
            null: pagina([publicacion('p1', foto: _firmada)]),
          },
        );
        await _montar(tester, repo);
        await tester.pumpAndSettle();
      } finally {
        FlutterError.onError = antes;
        debugPrint = antesPrint;
      }
      expect(
        informes.where((i) => i.contains('X-Amz-') || i.contains(_firmada)),
        isEmpty,
      );
      expect(find.text(textoFotoNoCargada), findsOneWidget);
    });
  });
}
