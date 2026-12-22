// Pestaña Social (spec 008, T022; research R9): apagado, Ranking y Amigos, sin red, amplio e
// insignia de solicitudes.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/data/generated/exports.dart';
import 'package:taskillo/features/social/social_providers.dart';
import 'package:taskillo/features/social/social_repository.dart';
import 'package:taskillo/features/social/social_screen.dart';

import 'social_fixtures.dart';

class _Segmento extends SocialSegmentChoice {
  _Segmento(this.inicial);
  final SocialSegment inicial;

  @override
  SocialSegment build() => inicial;
}

void main() {
  var refrescos = 0;
  setUp(() => refrescos = 0);

  List<Override> datos({
    FriendsResponse? lista,
    FriendRanking Function(RankingPeriod)? clasificacion,
    bool sinRed = false,
    bool enabled = true,
    Object? errorRanking,
    // Estos tests son del Ranking y Amigos (008); el timeline (009) va primero.
    SocialSegment segmento = SocialSegment.ranking,
  }) => [
    sesionSocial(enabled: enabled),
    socialSegmentProvider.overrideWith(() => _Segmento(segmento)),
    socialRefresherProvider.overrideWithValue(() => refrescos++),
    friendsListSourceProvider.overrideWith((ref, _) async {
      final l = lista ?? amigos();
      return sinRed
          ? SocialSnapshot.stale(l, guardadoEl)
          : SocialSnapshot.fresh(l);
    }),
    friendRankingSourceProvider.overrideWith((ref, k) async {
      final p = k.period;
      if (errorRanking != null) throw errorRanking;
      final r =
          (clasificacion ??
          (_) => ranking([fila(yo, 'Manuel', 1, 3, esYo: true)]))(p);
      return sinRed
          ? SocialSnapshot.stale(r, guardadoEl)
          : SocialSnapshot.fresh(r);
    }),
  ];

  testWidgets('lo social apagado: explicación y botón a Privacidad', (
    tester,
  ) async {
    await montarSocial(
      tester,
      const SocialScreen(),
      overrides: datos(enabled: false),
    );
    expect(find.byKey(const Key('social-apagado')), findsOneWidget);
    expect(find.byKey(const Key('social-segmento')), findsNothing);
    expect(refrescos, 0);

    await tester.tap(find.byKey(const Key('social-ir-privacidad')));
    await tester.pumpAndSettle();
    expect(find.text('ruta:privacidad'), findsOneWidget);
  });

  testWidgets('encendido: refresca al abrir y enseña el ranking de la semana', (
    tester,
  ) async {
    await montarSocial(
      tester,
      const SocialScreen(),
      overrides: datos(
        lista: amigos(friends: [amigo(ana, 'Ana')]),
        clasificacion: (_) => ranking([
          fila(ana, 'Ana', 1, 9, racha: 4),
          fila(yo, 'Manuel', 2, 3, esYo: true, racha: 1),
        ]),
      ),
    );
    expect(refrescos, 1);
    expect(find.byKey(const Key('vista-ranking')), findsOneWidget);
    expect(find.text('14–20 dic'), findsOneWidget);
    expect(find.text('Tú'), findsOneWidget);
    expect(find.text('Ana'), findsOneWidget);
    expect(
      find.text(
        'Las copas registradas con más de 7 días de retraso no cuentan aquí.',
      ),
      findsOneWidget,
    );
    // El periodo actual no tiene siguiente.
    expect(
      tester
          .widget<IconButton>(find.byKey(const Key('ranking-siguiente')))
          .onPressed,
      isNull,
    );
  });

  testWidgets('empates: la misma posición que manda el servidor', (
    tester,
  ) async {
    await montarSocial(
      tester,
      const SocialScreen(),
      overrides: datos(
        clasificacion: (_) => ranking([
          fila(ana, 'Ana', 1, 5),
          fila(yo, 'Manuel', 1, 5, esYo: true),
          fila(beto, 'Beto', 3, 2),
        ]),
      ),
    );
    String posicion(String id) => tester
        .widget<Text>(
          find
              .descendant(
                of: find.byKey(Key('ranking-fila-$id')),
                matching: find.byType(Text),
              )
              .first,
        )
        .data!;
    expect([posicion(ana), posicion(yo), posicion(beto)], ['1', '1', '3']);
  });

  testWidgets('cambiar de periodo y retroceder', (tester) async {
    await montarSocial(
      tester,
      const SocialScreen(),
      overrides: datos(
        clasificacion: (p) => switch (p) {
          RankingPeriod.month => ranking(
            [fila(yo, 'Manuel', 1, 3, esYo: true)],
            period: p,
            from: '2026-12-01',
            to: '2026-12-31',
          ),
          _ => ranking([fila(yo, 'Manuel', 1, 3, esYo: true)]),
        },
      ),
    );
    await tester.tap(find.text('Mes'));
    await tester.pumpAndSettle();
    expect(find.text('Diciembre de 2026'), findsOneWidget);

    await tester.tap(find.byKey(const Key('ranking-anterior')));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<IconButton>(find.byKey(const Key('ranking-siguiente')))
          .onPressed,
      isNotNull,
    );
  });

  testWidgets('sin amigos: "Añade amigos" lleva a añadir', (tester) async {
    await montarSocial(tester, const SocialScreen(), overrides: datos());
    expect(find.byKey(const Key('ranking-vacio')), findsOneWidget);
    expect(find.text('Añade amigos'), findsOneWidget);
    await tester.tap(find.byKey(const Key('ranking-anadir')));
    await tester.pumpAndSettle();
    expect(find.text('ruta:anadir'), findsOneWidget);
  });

  testWidgets('tocar una fila de un amigo abre su detalle; la propia no', (
    tester,
  ) async {
    await montarSocial(
      tester,
      const SocialScreen(),
      overrides: datos(
        clasificacion: (_) => ranking([
          fila(ana, 'Ana', 1, 9),
          fila(yo, 'Manuel', 2, 3, esYo: true),
        ]),
      ),
    );
    await tester.tap(find.byKey(const Key('ranking-fila-$yo')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('vista-ranking')), findsOneWidget);

    await tester.tap(find.byKey(const Key('ranking-fila-$ana')));
    await tester.pumpAndSettle();
    expect(find.text('ruta:amigo/$ana'), findsOneWidget);
  });

  testWidgets('Amigos: lista, solicitudes con su número y añadir', (
    tester,
  ) async {
    await montarSocial(
      tester,
      const SocialScreen(),
      overrides: datos(
        lista: amigos(
          friends: [amigo(ana, 'Ana', comparte: true), amigo(beto, 'Beto')],
          incoming: [recibida(carla, 'Carla')],
        ),
      ),
    );
    await tester.tap(find.text('Amigos'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('vista-amigos')), findsOneWidget);
    expect(find.text('AMIGOS (2)'), findsOneWidget);
    expect(find.text('Solicitudes (1)'), findsOneWidget);
    expect(find.text('@ana · comparte su cuadrante'), findsOneWidget);
    expect(find.text('@beto'), findsOneWidget);

    await tester.tap(find.byKey(const Key('amigos-solicitudes')));
    await tester.pumpAndSettle();
    expect(find.text('ruta:solicitudes'), findsOneWidget);
  });

  testWidgets('el segmento elegido se conserva al volver', (tester) async {
    final router = await montarSocial(
      tester,
      const SocialScreen(),
      overrides: datos(lista: amigos(friends: [amigo(ana, 'Ana')])),
    );
    await tester.tap(find.text('Amigos'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('amigo-$ana')));
    await tester.pumpAndSettle();
    expect(find.text('ruta:amigo/$ana'), findsOneWidget);
    router.pop();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('vista-amigos')), findsOneWidget);
  });

  testWidgets('sin red: copia con su fecha y acciones desactivadas', (
    tester,
  ) async {
    await montarSocial(
      tester,
      const SocialScreen(),
      overrides: datos(
        sinRed: true,
        lista: amigos(friends: [amigo(ana, 'Ana')]),
        clasificacion: (_) => ranking([
          fila(ana, 'Ana', 1, 9),
          fila(yo, 'Manuel', 2, 3, esYo: true),
        ]),
      ),
    );
    const texto = 'Sin conexión · actualizado el 16 de diciembre a las 10:05';
    expect(find.text(texto), findsOneWidget);

    await tester.tap(find.text('Amigos'));
    await tester.pumpAndSettle();
    expect(find.text(texto), findsOneWidget);
    for (final k in ['amigos-anadir', 'amigos-solicitudes']) {
      expect(
        tester.widget<ButtonStyleButton>(find.byKey(Key(k))).onPressed,
        isNull,
        reason: k,
      );
    }
    expect(
      find.text('Necesitas conexión para añadir amigos o ver solicitudes.'),
      findsOneWidget,
    );
  });

  testWidgets('error del ranking: aviso con su texto y reintentar', (
    tester,
  ) async {
    await montarSocial(
      tester,
      const SocialScreen(),
      overrides: datos(
        errorRanking: const SocialException('network', 'Sin conexión.'),
      ),
    );
    expect(find.byKey(const Key('ranking-error')), findsOneWidget);
    expect(find.text('Sin conexión.'), findsOneWidget);
  });

  testWidgets('amplio: la lista a la izquierda y el detalle a la derecha', (
    tester,
  ) async {
    await montarSocial(
      tester,
      const SocialScreen(),
      tamano: const Size(1280, 800),
      overrides: datos(lista: amigos(friends: [amigo(ana, 'Ana')])),
    );
    expect(find.byKey(const Key('social-amplio')), findsOneWidget);
    expect(find.byKey(const Key('social-sin-amigo')), findsOneWidget);

    await tester.tap(find.text('Amigos'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(Key('amigo-$ana')));
    await tester.pumpAndSettle();
    // No navega: el detalle es estado.
    expect(find.text('ruta:amigo/$ana'), findsNothing);
    expect(find.byKey(const Key('social-sin-amigo')), findsNothing);
    expect(find.byKey(const Key('detalle-amigo-$ana')), findsOneWidget);
    await tester.tap(find.byKey(const Key('detalle-cerrar')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('social-sin-amigo')), findsOneWidget);
  });

  // Guardia (QA de cierre 008, hallazgo 1): al cambiar de cuenta sin reiniciar
  // la app, la pantalla no enseña nada de la anterior ni mientras la nueva
  // carga ni si su petición falla.
  testWidgets('cambio de cuenta: nada de la anterior, cargando ni con error', (
    tester,
  ) async {
    final quien = NotifierProvider<_Quien, String>(_Quien.new);
    final retenida = Completer<void>();
    Future<T> deU2<T>() async {
      await retenida.future;
      throw const SocialException('internal_error', 'Error del servidor.');
    }

    await montarSocial(
      tester,
      const SocialScreen(),
      overrides: [
        socialSessionProvider.overrideWith(
          (ref) => (userId: ref.watch(quien), enabled: true),
        ),
        socialSegmentProvider.overrideWith(
          () => _Segmento(SocialSegment.ranking),
        ),
        socialRefresherProvider.overrideWithValue(() {}),
        friendsListSourceProvider.overrideWith(
          (ref, owner) async => owner == 'u1'
              ? SocialSnapshot.fresh(
                  amigos(
                    friends: [amigo(ana, 'Bea DeU1')],
                    incoming: [recibida(beto, 'Ezequiel DeU1')],
                  ),
                )
              : deU2(),
        ),
        friendRankingSourceProvider.overrideWith(
          (ref, k) async => k.owner == 'u1'
              ? SocialSnapshot.fresh(
                  ranking([
                    fila(ana, 'Bea DeU1', 1, 9),
                    fila(yo, 'Yo DeU1', 2, 3, esYo: true),
                  ]),
                )
              : deU2(),
        ),
      ],
    );
    expect(find.textContaining('DeU1'), findsWidgets);
    await tester.tap(find.text('Amigos'));
    await tester.pumpAndSettle();
    expect(find.textContaining('DeU1'), findsWidgets);

    final c = ProviderScope.containerOf(
      tester.element(find.byType(SocialScreen)),
    );
    c.read(quien.notifier).set('u2');
    await tester.pump();
    expect(find.textContaining('DeU1'), findsNothing, reason: 'cargando');
    expect(find.text('Tú'), findsNothing);

    retenida.complete();
    await tester.pumpAndSettle();
    expect(find.textContaining('DeU1'), findsNothing, reason: 'con error');
    await tester.tap(find.text('Ranking'));
    await tester.pumpAndSettle();
    expect(find.textContaining('DeU1'), findsNothing, reason: 'ranking');
    expect(find.text('Tú'), findsNothing);
  });
}

class _Quien extends Notifier<String> {
  @override
  String build() => 'u1';

  void set(String v) => state = v;
}
