// Detalle y cuadrante de un amigo (spec 008, T024; research R9; US3, US4-3).
import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/data/generated/exports.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/social/friend_detail_screen.dart';
import 'package:taskillo/features/social/friend_schedule_screen.dart';
import 'package:taskillo/features/social/social_providers.dart';
import 'package:taskillo/features/social/social_repository.dart';
import 'package:taskillo/features/tasks/tasks_providers.dart';

import 'social_fixtures.dart';

Map<String, Object?> _visible(
  String id,
  String hora,
  int? duracion, {
  String titulo = 'Gimnasio',
  String date = '2026-12-16',
}) => {
  'id': id,
  'date': date,
  'startTime': hora,
  'durationMinutes': duracion,
  'masked': false,
  'title': titulo,
  'groupName': 'Deporte',
  'colorHex': '#22C55E',
};

Map<String, Object?> _ocupado(
  String id,
  String hora,
  int? duracion, {
  String date = '2026-12-16',
}) => {
  'id': id,
  'date': date,
  'startTime': hora,
  'durationMinutes': duracion,
  'masked': true,
  // Lo privado no trae grupo; título y color fijos (contrato).
  'title': 'OCUPADO',
  'colorHex': '#9CA3AF',
};

class _Repo extends SocialRepository {
  _Repo() : super(dio: Dio());

  final llamadas = <String>[];
  FriendCups? copas;
  SocialException? errorCopas;
  List<Map<String, Object?>> elementos = const [];
  SocialException? errorCuadrante;

  @override
  Future<FriendCups> cups(
    String userId,
    RankingPeriod period,
    LocalDate date,
  ) async {
    llamadas.add('cups:$userId:${period.value}:$date');
    if (errorCopas != null) throw errorCopas!;
    return copas!;
  }

  @override
  Future<FriendScheduleResponse> schedule(String userId, LocalDate date) async {
    llamadas.add('schedule:$userId:$date');
    if (errorCuadrante != null) throw errorCuadrante!;
    return FriendScheduleResponse.fromJson({
      'date': '$date',
      'items': elementos,
    });
  }

  @override
  Future<void> removeFriend(String userId) async =>
      llamadas.add('remove:$userId');

  @override
  Future<void> block(String userId) async => llamadas.add('block:$userId');
}

FriendCups _copas() => FriendCups.fromJson({
  'period': 'week',
  'from': '2026-12-14',
  'to': '2026-12-20',
  'total': 9,
  // Dos grupos visibles que se llaman igual: salen por separado.
  'groups': [
    {'name': 'Deporte', 'colorHex': '#22C55E', 'cups': 4},
    {'name': 'Deporte', 'colorHex': '#3B82F6', 'cups': 3},
  ],
  'others': 2,
});

void main() {
  late _Repo repo;
  var refrescos = 0;
  setUp(() {
    repo = _Repo()..copas = _copas();
    refrescos = 0;
  });

  List<Override> base({List<Friend>? lista}) => [
    sesionSocial(),
    currentDayProvider.overrideWith(HoyFijo.new),
    socialRepositoryProvider.overrideWithValue(repo),
    socialRefresherProvider.overrideWithValue(() => refrescos++),
    friendsListSourceProvider.overrideWith(
      (ref, _) async => SocialSnapshot.fresh(
        amigos(friends: lista ?? [amigo(ana, 'Ana', comparte: true)]),
      ),
    ),
    friendRankingSourceProvider.overrideWith(
      (ref, _) async => SocialSnapshot.fresh(
        ranking([
          fila(ana, 'Ana', 1, 9, racha: 4),
          fila(yo, 'Manuel', 2, 3, esYo: true),
        ]),
      ),
    ),
  ];

  Future<void> abrirDetalle(WidgetTester tester, {List<Friend>? lista}) async {
    final router = await montarSocial(
      tester,
      const Text('lista social'),
      overrides: base(lista: lista),
      extra: {
        '/social/amigos/:id': (s) =>
            FriendDetailScreen(userId: s.pathParameters['id']!),
        '/social/amigos/:id/cuadrante': (s) =>
            Text('ruta:cuadrante/${s.pathParameters['id']}'),
      },
    );
    unawaited(router.push('/social/amigos/$ana'));
    await tester.pumpAndSettle();
  }

  group('Detalle', () {
    testWidgets('copas con su desglose (mismo nombre por separado y Otros), '
        'racha y Ver cuadrante', (tester) async {
      await abrirDetalle(tester);
      expect(repo.llamadas, ['cups:$ana:week:2026-12-16']);
      expect(find.text('9 copas'), findsOneWidget);
      expect(find.text('Racha: 4 días seguidos'), findsOneWidget);
      expect(find.byKey(const Key('detalle-grupo-0')), findsOneWidget);
      expect(find.byKey(const Key('detalle-grupo-1')), findsOneWidget);
      expect(find.text('Deporte'), findsNWidgets(2));
      expect(find.text('4 copas'), findsOneWidget);
      expect(find.text('3 copas'), findsOneWidget);
      expect(find.byKey(const Key('detalle-otros')), findsOneWidget);
      expect(find.text('2 copas'), findsOneWidget);

      await tester.tap(find.byKey(const Key('detalle-ver-cuadrante')));
      await tester.pumpAndSettle();
      expect(find.text('ruta:cuadrante/$ana'), findsOneWidget);
    });

    testWidgets('si no comparte, no hay "Ver cuadrante"', (tester) async {
      await abrirDetalle(tester, lista: [amigo(ana, 'Ana')]);
      expect(find.byKey(const Key('detalle-ver-cuadrante')), findsNothing);
      expect(find.text('No comparte su cuadrante.'), findsOneWidget);
    });

    testWidgets('eliminar con confirmación cierra el detalle', (tester) async {
      await abrirDetalle(tester);
      await tester.ensureVisible(find.byKey(const Key('detalle-eliminar')));
      await tester.tap(find.byKey(const Key('detalle-eliminar')));
      await tester.pumpAndSettle();
      expect(find.text('¿Eliminar a Ana de tus amigos?'), findsOneWidget);
      await tester.tap(find.byKey(const Key('confirmar-eliminar')));
      await tester.pumpAndSettle();
      expect(repo.llamadas.last, 'remove:$ana');
      expect(refrescos, 1);
      expect(find.text('lista social'), findsOneWidget);
    });

    testWidgets('bloquear con confirmación', (tester) async {
      await abrirDetalle(tester);
      await tester.ensureVisible(find.byKey(const Key('detalle-bloquear')));
      await tester.tap(find.byKey(const Key('detalle-bloquear')));
      await tester.pumpAndSettle();
      expect(find.text('¿Bloquear a Ana?'), findsOneWidget);
      await tester.tap(find.byKey(const Key('confirmar-bloquear')));
      await tester.pumpAndSettle();
      expect(repo.llamadas.last, 'block:$ana');
      expect(find.text('lista social'), findsOneWidget);
    });

    testWidgets('quien no es amigo: "No puedes ver esta información."', (
      tester,
    ) async {
      await abrirDetalle(tester, lista: const []);
      expect(find.byKey(const Key('detalle-sin-permiso')), findsOneWidget);
      expect(find.text(textoSinPermiso), findsOneWidget);
      expect(repo.llamadas, isEmpty);
    });

    testWidgets('404 de las copas: texto uniforme y Volver', (tester) async {
      repo.errorCopas = const SocialException(
        'not_found',
        textoSinPermiso,
        status: 404,
      );
      await abrirDetalle(tester);
      expect(find.text(textoSinPermiso), findsOneWidget);
      await tester.tap(find.text('Volver'));
      await tester.pumpAndSettle();
      expect(find.text('lista social'), findsOneWidget);
    });
  });

  group('Cuadrante', () {
    Future<void> abrirCuadrante(WidgetTester tester) async {
      final router = await montarSocial(
        tester,
        const Text('lista social'),
        overrides: base(),
        extra: {
          '/social/amigos/:id/cuadrante': (s) =>
              FriendScheduleScreen(userId: s.pathParameters['id']!),
        },
      );
      unawaited(router.push('/social/amigos/$ana/cuadrante'));
      await tester.pumpAndSettle();
    }

    testWidgets('visibles con título, ocupados grises y marca sin duración', (
      tester,
    ) async {
      repo.elementos = [
        _visible('v1', '09:00', 60),
        _ocupado('o1', '11:00', 90),
        _ocupado('o2', '13:15', null),
      ];
      await abrirCuadrante(tester);

      expect(repo.llamadas, ['schedule:$ana:2026-12-16']);
      expect(find.text('Cuadrante'), findsOneWidget);
      expect(find.byKey(const Key('cuadrante-amigo-nombre')), findsOneWidget);
      expect(find.text('Horario local de Ana'), findsOneWidget);
      expect(find.text('Miércoles, 16 de diciembre'), findsOneWidget);
      expect(
        find.byKey(const Key('cuadrante-amigo-bloque-v1')),
        findsOneWidget,
      );
      expect(find.text('Gimnasio'), findsOneWidget);
      expect(
        find.byKey(const Key('cuadrante-amigo-bloque-o1')),
        findsOneWidget,
      );
      expect(find.text('OCUPADO'), findsOneWidget);
      expect(find.byKey(const Key('cuadrante-amigo-marca-o2')), findsOneWidget);
      expect(find.text('13:15 · OCUPADO'), findsOneWidget);
    });

    testWidgets('solo lectura: ni toques ni arrastres en el día', (
      tester,
    ) async {
      repo.elementos = [_visible('v1', '09:00', 60)];
      await abrirCuadrante(tester);
      final dia = find.byKey(const Key('cuadrante-amigo-dia-scroll'));
      for (final tipo in [
        InkWell,
        GestureDetector,
        Draggable,
        LongPressDraggable,
      ]) {
        expect(
          find.descendant(of: dia, matching: find.byType(tipo)),
          findsNothing,
          reason: '$tipo',
        );
      }
    });

    testWidgets('día anterior y siguiente', (tester) async {
      await abrirCuadrante(tester);
      await tester.tap(find.byKey(const Key('cuadrante-amigo-anterior')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('cuadrante-amigo-siguiente')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('cuadrante-amigo-siguiente')));
      await tester.pumpAndSettle();
      expect(repo.llamadas.take(2), [
        'schedule:$ana:2026-12-16',
        'schedule:$ana:2026-12-15',
      ]);
      expect(repo.llamadas.last, 'schedule:$ana:2026-12-17');
      expect(find.text('Jueves, 17 de diciembre'), findsOneWidget);
      expect(find.byKey(const Key('cuadrante-amigo-vacio')), findsOneWidget);
    });

    testWidgets('404: "No puedes ver esta información." y Volver', (
      tester,
    ) async {
      repo.errorCuadrante = const SocialException(
        'not_found',
        textoSinPermiso,
        status: 404,
      );
      await abrirCuadrante(tester);
      expect(
        find.byKey(const Key('cuadrante-amigo-sin-permiso')),
        findsOneWidget,
      );
      await tester.tap(find.text('Volver'));
      await tester.pumpAndSettle();
      expect(find.text('lista social'), findsOneWidget);
    });

    testWidgets('sin red: aviso y Actualizar vuelve a pedirlo', (tester) async {
      repo.errorCuadrante = const SocialException(
        'network',
        'Necesitas conexión para esto.',
      );
      await abrirCuadrante(tester);
      expect(find.byKey(const Key('cuadrante-amigo-error')), findsOneWidget);
      expect(find.text('Necesitas conexión para esto.'), findsOneWidget);

      repo
        ..errorCuadrante = null
        ..elementos = [_visible('v1', '09:00', 60)];
      await tester.tap(find.byKey(const Key('cuadrante-amigo-actualizar')));
      await tester.pumpAndSettle();
      expect(find.text('Gimnasio'), findsOneWidget);
    });
  });

  // Guardia (CI del PR #22): el nombre del amigo no se mete en la barra
  // superior, que lo encogía a una línea (FittedBox) hasta unos 8 dp de alto con
  // un nombre largo, 360 dp y la letra al 130 % (contraste 2,88:1 en Linux). La
  // barra lleva un título corto y el nombre va entero en el cuerpo.
  group('nombre largo a 360 dp con la letra al 130 %', () {
    const largo =
        'María Fernández de la Fuente Rodríguez, de Castilla y León, '
        'ingeniera de caminos, canales y puertos.';

    Future<void> abrir(WidgetTester tester, String ruta) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final router = await montarSocial(
        tester,
        const Text('lista social'),
        tamano: const Size(360, 800),
        overrides: base(lista: [amigo(ana, largo, comparte: true)]),
        extra: {
          '/social/amigos/:id': (s) =>
              FriendDetailScreen(userId: s.pathParameters['id']!),
          '/social/amigos/:id/cuadrante': (s) =>
              FriendScheduleScreen(userId: s.pathParameters['id']!),
        },
      );
      unawaited(router.push(ruta));
      await tester.pumpAndSettle();
    }

    void nombreEnElCuerpo(WidgetTester tester, String titulo, Key clave) {
      final barra = find.byType(AppBar);
      expect(
        find.descendant(of: barra, matching: find.text(titulo)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: barra, matching: find.textContaining('María')),
        findsNothing,
      );
      expect(
        find.descendant(of: barra, matching: find.byType(FittedBox)),
        findsOneWidget,
        reason: 'la barra conserva su FittedBox de seguridad',
      );
      final nombre = tester.widget<Text>(find.byKey(clave));
      expect(nombre.data, largo);
      expect(nombre.maxLines, isNull, reason: 'el nombre no se recorta');
      // Pasa de línea a su tamaño: varias líneas, no una encogida.
      expect(tester.getSize(find.byKey(clave)).height, greaterThan(40));
    }

    testWidgets('detalle: barra «Amigo» y el nombre entero en el cuerpo', (
      tester,
    ) async {
      await abrir(tester, '/social/amigos/$ana');
      nombreEnElCuerpo(tester, 'Amigo', const Key('detalle-nombre'));
    });

    testWidgets(
      'cuadrante: barra «Cuadrante» y el nombre entero en el cuerpo',
      (tester) async {
        await abrir(tester, '/social/amigos/$ana/cuadrante');
        nombreEnElCuerpo(
          tester,
          'Cuadrante',
          const Key('cuadrante-amigo-nombre'),
        );
      },
    );
  });

  group('adaptador friendBlockOf', () {
    test('visible, ocupado y una hora que cruza la medianoche', () {
      final v = friendBlockOf(
        FriendScheduleItem.fromJson(_visible('v', '23:30', 60)),
      )!;
      expect(v.busy, isFalse);
      expect(v.title, 'Gimnasio');
      expect(v.occurrence.startTime, 23 * 60 + 30);
      expect(v.occurrence.durationMinutes, 60);

      final o = friendBlockOf(
        FriendScheduleItem.fromJson(_ocupado('o', '07:05', null)),
      )!;
      expect(o.busy, isTrue);
      expect(o.title, isNull);
      expect(o.colorHex, isNull);
      expect(o.occurrence.startTime, 7 * 60 + 5);
      expect(o.occurrence.durationMinutes, isNull);
    });
  });
}
