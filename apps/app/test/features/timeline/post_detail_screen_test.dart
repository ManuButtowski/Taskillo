// Detalle de una publicación (spec 009, T020; FR-014, FR-015, FR-019): tarjeta, comentarios en
// orden con autor y hora, "Borrar" solo con `canDelete` y con confirmación, el campo con su
// contador, el texto que se conserva si falla (422, 429, sin red), el doble toque que no duplica,
// el texto sin caracteres visibles que no se puede enviar y la publicación que ya no está.
import 'dart:async';

import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/alarms/time_zones.dart';
import 'package:taskillo/data/generated/models/post_comment.dart';
import 'package:taskillo/features/social/social_providers.dart';
import 'package:taskillo/features/social/social_repository.dart';
import 'package:taskillo/features/tasks/tasks_providers.dart';
import 'package:taskillo/features/timeline/post_detail_screen.dart';
import 'package:taskillo/features/timeline/timeline_providers.dart';

import '../social/social_fixtures.dart';
import 'timeline_fixtures.dart';

List<Override> _base(TimelineRepoFalso repo) => [
  sesionSocial(),
  timelineOwnerProvider.overrideWithValue(yo),
  timelineRepositoryProvider.overrideWithValue(repo),
  socialRepositoryProvider.overrideWithValue(SocialRepoFalso()),
  socialRefresherProvider.overrideWithValue(() {}),
  userTimeZoneProvider.overrideWithValue('Europe/Madrid'),
  clockProvider.overrideWithValue(() => DateTime.utc(2026, 12, 17, 12)),
];

/// Abre el detalle de [postId] desde una pantalla de partida, para poder
/// volver atrás.
Future<void> _abrir(
  WidgetTester tester,
  TimelineRepoFalso repo, {
  String postId = 'p1',
}) async {
  await montarSocial(
    tester,
    Builder(
      builder: (context) => Scaffold(
        body: TextButton(
          onPressed: () => context.push('/social/publicaciones/$postId'),
          child: const Text('abrir'),
        ),
      ),
    ),
    overrides: _base(repo),
    extra: {
      '/social/publicaciones/:postId': (s) =>
          PostDetailScreen(postId: s.pathParameters['postId']!),
    },
  );
  await tester.tap(find.text('abrir'));
  await tester.pumpAndSettle();
}

TimelineRepoFalso _repo({List<PostComment>? comentarios}) => TimelineRepoFalso(
  publicaciones: {'p1': publicacion('p1', comentarios: 2)},
  comentarios: {
    'p1':
        comentarios ??
        [
          comentario('c1', texto: 'Primero', createdAt: '2026-12-17T08:00:00Z'),
          comentario(
            'c2',
            autor: 'Yo',
            mio: true,
            texto: 'Segundo',
            canDelete: true,
            createdAt: '2026-12-17T09:15:00Z',
          ),
        ],
  },
);

Finder _campo() => find.byKey(const Key('comentario-campo'));

IconButton _enviar(WidgetTester tester) =>
    tester.widget<IconButton>(find.byKey(const Key('comentario-enviar')));

void main() {
  testWidgets('tarjeta y comentarios en orden, con autor y hora', (
    tester,
  ) async {
    await _abrir(tester, _repo());
    expect(find.byKey(const Key('pantalla-publicacion')), findsOneWidget);
    expect(find.byKey(const Key('post-p1')), findsOneWidget);
    final y1 = tester.getTopLeft(find.byKey(const Key('comentario-c1'))).dy;
    final y2 = tester.getTopLeft(find.byKey(const Key('comentario-c2'))).dy;
    expect(y1, lessThan(y2));
    expect(find.text('Carla'), findsOneWidget);
    expect(find.text('hoy a las 09:00'), findsOneWidget);
    expect(find.text('hoy a las 10:15'), findsOneWidget);
    // "Borrar" solo en el que se puede borrar.
    expect(find.byKey(const Key('comentario-borrar-c1')), findsNothing);
    expect(find.byKey(const Key('comentario-borrar-c2')), findsOneWidget);
    expect(find.text('0/500'), findsOneWidget);
  });

  testWidgets('borrar un comentario pide confirmación', (tester) async {
    final repo = _repo();
    await _abrir(tester, repo);
    await tester.tap(find.byKey(const Key('comentario-borrar-c2')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(repo.llamadas.where((l) => l.startsWith('deleteComment')), isEmpty);

    await tester.tap(find.byKey(const Key('comentario-borrar-c2')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirmar-borrar-comentario')));
    await tester.pumpAndSettle();
    expect(repo.llamadas, contains('deleteComment p1 c2'));
    expect(find.byKey(const Key('comentario-c2')), findsNothing);
  });

  testWidgets('enviar: aparece al final, se vacía el campo y suma uno', (
    tester,
  ) async {
    final repo = _repo(comentarios: []);
    await _abrir(tester, repo);
    expect(find.byKey(const Key('comentarios-vacio')), findsOneWidget);
    expect(_enviar(tester).onPressed, isNull);
    await tester.enterText(_campo(), '  Muy bien  ');
    await tester.pump();
    expect(find.text('12/500'), findsOneWidget);
    await tester.tap(find.byKey(const Key('comentario-enviar')));
    await tester.pumpAndSettle();
    expect(repo.enviados.single.body, '  Muy bien  ');
    expect(
      find.text('Muy bien'),
      findsNothing,
    ); // el texto del fake es el crudo
    expect(find.byKey(const Key('comentario-n1')), findsOneWidget);
    expect(tester.widget<TextField>(_campo()).controller!.text, isEmpty);
    expect(
      find.descendant(
        of: find.byKey(const Key('post-comentarios-p1')),
        matching: find.text('3'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('un texto sin caracteres visibles no se puede enviar', (
    tester,
  ) async {
    final repo = _repo(comentarios: []);
    await _abrir(tester, repo);
    // Espacio de ancho cero, invertir el sentido y espacios.
    await tester.enterText(
      _campo(),
      String.fromCharCodes([0x200B, 0x202E, 0x20, 0x20]),
    );
    await tester.pump();
    expect(_enviar(tester).onPressed, isNull);
    expect(repo.enviados, isEmpty);
  });

  testWidgets('doble toque: un solo envío', (tester) async {
    final repo = _repo(comentarios: [])..comentarioRetenido = Completer<void>();
    await _abrir(tester, repo);
    await tester.enterText(_campo(), 'Hola');
    await tester.pump();
    await tester.tap(find.byKey(const Key('comentario-enviar')));
    await tester.tap(
      find.byKey(const Key('comentario-enviar')),
      warnIfMissed: false,
    );
    await tester.pump();
    repo.comentarioRetenido!.complete();
    await tester.pumpAndSettle();
    expect(repo.enviados, hasLength(1));
  });

  for (final (nombre, error) in [
    (
      '422',
      const SocialException(
        'validation_error',
        'El comentario debe tener entre 1 y 500 caracteres.',
        status: 422,
      ),
    ),
    (
      '429',
      const SocialException(
        'rate_limited',
        'Has escrito muchos comentarios seguidos. Espera un momento.',
        status: 429,
      ),
    ),
    (
      'sin red',
      const SocialException('network', 'Necesitas conexión para esto.'),
    ),
  ]) {
    testWidgets('falla con $nombre: su texto, se conserva el campo y el '
        'reintento usa la misma clave', (tester) async {
      final repo = _repo(comentarios: [])..errorAlComentar = error;
      await _abrir(tester, repo);
      await tester.enterText(_campo(), 'Hola');
      await tester.pump();
      await tester.tap(find.byKey(const Key('comentario-enviar')));
      await tester.pumpAndSettle();
      expect(find.text(error.message), findsOneWidget);
      expect(tester.widget<TextField>(_campo()).controller!.text, 'Hola');

      repo.errorAlComentar = null;
      await tester.tap(find.byKey(const Key('comentario-enviar')));
      await tester.pumpAndSettle();
      expect(repo.enviados, hasLength(2));
      expect(repo.enviados[0].clientId, repo.enviados[1].clientId);
      expect(find.byKey(const Key('comentario-error')), findsNothing);
    });
  }

  testWidgets('la publicación ya no está: aviso y vuelta atrás', (
    tester,
  ) async {
    await _abrir(tester, TimelineRepoFalso(), postId: 'no-esta');
    expect(find.text(textoPublicacionNoDisponible), findsWidgets);
    expect(find.text('abrir'), findsOneWidget);
    expect(find.byKey(const Key('pantalla-publicacion')), findsNothing);
  });
}
