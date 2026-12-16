// Datos y montaje comunes de los tests de las pantallas sociales (spec 008, T022 a T025).
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/data/generated/exports.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/social/social_providers.dart';
import 'package:taskillo/features/tasks/tasks_providers.dart';
import 'package:taskillo/sync/sync_status.dart';

const yo = '00000000-0000-4000-8000-000000000001';
const ana = '00000000-0000-4000-8000-0000000000a1';
const beto = '00000000-0000-4000-8000-0000000000b2';
const carla = '00000000-0000-4000-8000-0000000000c3';

Friend amigo(
  String id,
  String nombre, {
  String? usuario,
  bool comparte = false,
}) => Friend.fromJson({
  'userId': id,
  'username': usuario ?? nombre.toLowerCase(),
  'displayName': nombre,
  'sharesSchedule': comparte,
});

IncomingRequest recibida(String id, String nombre) => IncomingRequest.fromJson({
  'userId': id,
  'username': nombre.toLowerCase(),
  'displayName': nombre,
  'sentAt': '2026-12-15T09:00:00.000Z',
});

/// Las enviadas solo traen el nombre de usuario (no su nombre visible).
OutgoingRequest enviada(String id, String nombre) => OutgoingRequest(
  userId: id,
  username: nombre.toLowerCase(),
  sentAt: DateTime.utc(2026, 12, 15, 9),
);

FriendsResponse amigos({
  List<Friend> friends = const [],
  List<IncomingRequest> incoming = const [],
  List<OutgoingRequest> outgoing = const [],
}) => FriendsResponse(friends: friends, incoming: incoming, outgoing: outgoing);

RankingEntry fila(
  String id,
  String nombre,
  int posicion,
  int copas, {
  bool esYo = false,
  int racha = 0,
}) => RankingEntry.fromJson({
  'userId': id,
  'username': nombre.toLowerCase(),
  'displayName': nombre,
  'isMe': esYo,
  'position': posicion,
  'cups': copas,
  'currentStreak': racha,
});

FriendRanking ranking(
  List<RankingEntry> filas, {
  RankingPeriod period = RankingPeriod.week,
  String from = '2026-12-14',
  String to = '2026-12-20',
}) => FriendRanking.fromJson({
  'period': period.toJson(),
  'from': from,
  'to': to,
  'lateDays': 7,
  'entries': [for (final f in filas) f.toJson()],
});

final guardadoEl = DateTime(2026, 12, 16, 10, 5);

/// Montaje con un router de pruebas: `/social` es [pantalla] y las demás rutas
/// sociales son marcadores con su nombre.
Future<GoRouter> montarSocial(
  WidgetTester tester,
  Widget pantalla, {
  List<Override> overrides = const [],
  Size tamano = const Size(400, 900),
  String inicio = '/social',
  Map<String, Widget Function(GoRouterState)> extra = const {},
}) async {
  tester.view.physicalSize = tamano;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  Widget marca(String t) => Scaffold(body: Text('ruta:$t'));
  final router = GoRouter(
    initialLocation: inicio,
    routes: [
      GoRoute(path: '/social', builder: (_, _) => pantalla),
      for (final e in extra.entries)
        GoRoute(path: e.key, builder: (_, s) => e.value(s)),
      GoRoute(path: '/social/anadir', builder: (_, _) => marca('anadir')),
      GoRoute(
        path: '/social/solicitudes',
        builder: (_, _) => marca('solicitudes'),
      ),
      GoRoute(
        path: '/social/amigos/:id',
        builder: (_, s) => marca('amigo/${s.pathParameters['id']}'),
      ),
      GoRoute(
        path: '/perfil/privacidad',
        builder: (_, _) => marca('privacidad'),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        syncStatusProvider.overrideWith(SincronizadoFijo.new),
        ...overrides,
      ],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
  return router;
}

/// Sesión social sin red ni base: [enabled] dice si lo social está encendido.
Override sesionSocial({bool enabled = true}) =>
    socialSessionProvider.overrideWithValue((userId: yo, enabled: enabled));

class SincronizadoFijo extends SyncStatusNotifier {
  @override
  SyncStatus build() => const SyncStatus(SyncKind.synced, pending: 0);
}

/// Hoy fijo (miércoles 16 de diciembre de 2026), sin el temporizador del cambio de día.
class HoyFijo extends CurrentDay {
  @override
  LocalDate build() => LocalDate(2026, 12, 16);
}
