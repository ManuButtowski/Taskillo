// Privacidad en la app (spec 008, T021; research R9, R12): interruptores, resumen "Qué ven tus
// amigos de ti", Bloqueados y la sección "Amigos" del editor de grupo. Sin red: aviso y nada
// cambia.
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/data/generated/exports.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/domain/social/classify.dart';
import 'package:taskillo/features/auth/auth_providers.dart';
import 'package:taskillo/features/auth/auth_repository.dart';
import 'package:taskillo/features/groups/group_friends_section.dart';
import 'package:taskillo/features/groups/groups_providers.dart';
import 'package:taskillo/features/profile/privacy_screen.dart';
import 'package:taskillo/features/social/group_privacy.dart';
import 'package:taskillo/features/social/social_providers.dart';
import 'package:taskillo/features/social/social_repository.dart';

import '../../support/fake_adapter.dart';

class _Sesion extends SessionController {
  _Sesion(this.inicial, {this.falla = false});

  final User inicial;
  final bool falla;
  final llamadas = <(bool?, bool?)>[];

  @override
  SessionState build() => SessionActive(inicial);

  @override
  Future<void> cambiarAjustesSociales({
    bool? socialEnabled,
    bool? shareSchedule,
  }) async {
    llamadas.add((socialEnabled, shareSchedule));
    if (falla) {
      throw const AuthException('network', 'No hay conexión a internet.');
    }
    final u = (state as SessionActive).user;
    state = SessionActive(
      User.fromJson({
        ...u.toJson(),
        'socialEnabled': ?socialEnabled,
        'shareSchedule': ?shareSchedule,
      }),
    );
  }
}

User _usuario({bool social = true, bool comparte = false}) => User.fromJson({
  ...userJson(),
  'socialEnabled': social,
  'shareSchedule': comparte,
});

LocalTaskGroup _grupo(
  String id,
  String nombre, {
  bool visible = false,
  String modo = 'BUSY',
}) => LocalTaskGroup(
  id: id,
  name: nombre,
  colorHex: '#22C55E',
  sortOrder: 0,
  isVisibleInWidget: true,
  isVisibleToFriends: visible,
  privateScheduleMode: modo,
  version: 1,
);

class _Repo extends SocialRepository {
  _Repo() : super(dio: Dio());
  var bloqueados = <BlockedUser>[
    BlockedUser.fromJson({
      'userId': '00000000-0000-4000-8000-000000000009',
      'username': 'dani',
    }),
  ];
  final desbloqueados = <String>[];

  @override
  Future<List<BlockedUser>> blocks() async => bloqueados;

  @override
  Future<void> unblock(String userId) async {
    desbloqueados.add(userId);
    bloqueados = [];
  }
}

class _Privacidad implements GroupPrivacyRepository {
  _Privacidad({this.error});
  final SocialException? error;
  final llamadas = <(String, bool?, PrivateScheduleMode?)>[];

  @override
  Future<LocalTaskGroup> update(
    String groupId, {
    bool? isVisibleToFriends,
    PrivateScheduleMode? privateScheduleMode,
  }) async {
    llamadas.add((groupId, isVisibleToFriends, privateScheduleMode));
    if (error != null) throw error!;
    return _grupo(groupId, 'X');
  }
}

void main() {
  late _Sesion sesion;
  late _Repo repo;

  Future<void> montar(
    WidgetTester tester,
    Widget pantalla, {
    User? usuario,
    bool falla = false,
    List<LocalTaskGroup> grupos = const [],
    GroupPrivacyRepository? privacidad,
  }) async {
    sesion = _Sesion(usuario ?? _usuario(), falla: falla);
    repo = _Repo();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionProvider.overrideWith(() => sesion),
          groupsProvider.overrideWith((ref) => Stream.value(grupos)),
          socialRepositoryProvider.overrideWithValue(repo),
          if (privacidad != null)
            groupPrivacyRepositoryProvider.overrideWithValue(privacidad),
        ],
        child: MaterialApp(home: Scaffold(body: pantalla)),
      ),
    );
    await tester.pumpAndSettle();
  }

  bool interruptor(WidgetTester tester, String clave) =>
      tester.widget<SwitchListTile>(find.byKey(Key(clave))).value;

  bool activo(WidgetTester tester, String clave) =>
      tester.widget<SwitchListTile>(find.byKey(Key(clave))).onChanged != null;

  group('Privacidad', () {
    testWidgets('lo social apagado: explicación y compartir desactivado', (
      tester,
    ) async {
      await montar(
        tester,
        const PrivacyScreen(),
        usuario: _usuario(social: false),
      );

      expect(interruptor(tester, 'privacidad-social'), isFalse);
      expect(
        find.text(
          'Apagado, nadie puede encontrarte ni verte; tus amigos se conservan.',
        ),
        findsOneWidget,
      );
      expect(activo(tester, 'privacidad-cuadrante'), isFalse);
      expect(
        find.text('Activa lo social para compartir tu cuadrante.'),
        findsOneWidget,
      );
    });

    testWidgets('encender lo social y compartir el cuadrante', (tester) async {
      await montar(
        tester,
        const PrivacyScreen(),
        usuario: _usuario(social: false),
      );

      await tester.tap(find.byKey(const Key('privacidad-social')));
      await tester.pumpAndSettle();
      expect(interruptor(tester, 'privacidad-social'), isTrue);
      expect(activo(tester, 'privacidad-cuadrante'), isTrue);

      await tester.tap(find.byKey(const Key('privacidad-cuadrante')));
      await tester.pumpAndSettle();

      expect(sesion.llamadas, [(true, null), (null, true)]);
      expect(interruptor(tester, 'privacidad-cuadrante'), isTrue);
    });

    testWidgets('sin red: aviso y el interruptor no cambia', (tester) async {
      await montar(tester, const PrivacyScreen(), falla: true);

      await tester.tap(find.byKey(const Key('privacidad-social')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('privacidad-error')), findsOneWidget);
      expect(find.text('No hay conexión a internet.'), findsOneWidget);
      expect(interruptor(tester, 'privacidad-social'), isTrue);
    });

    testWidgets('Qué ven tus amigos de ti: cada grupo y las tareas sin grupo', (
      tester,
    ) async {
      await montar(
        tester,
        const PrivacyScreen(),
        usuario: _usuario(comparte: true),
        grupos: [
          _grupo('a', 'Deporte', visible: true),
          _grupo('b', 'Médico'),
          _grupo('c', 'Secreto', modo: 'HIDDEN'),
        ],
      );

      String valor(String clave) => tester
          .widgetList<Text>(
            find.descendant(
              of: find.byKey(Key(clave)),
              matching: find.byType(Text),
            ),
          )
          .last
          .data!;
      expect(valor('privacidad-grupo-a'), 'Título y hora');
      expect(valor('privacidad-grupo-b'), 'Ocupado');
      expect(valor('privacidad-grupo-c'), 'Oculto');
      expect(valor('privacidad-sin-grupo'), 'Ocupado');
      expect(find.textContaining('Ahora no compartes'), findsNothing);
    });

    testWidgets('sin compartir el cuadrante lo dice encima del resumen', (
      tester,
    ) async {
      await montar(tester, const PrivacyScreen());
      expect(
        find.textContaining('Ahora no compartes tu cuadrante'),
        findsOneWidget,
      );
    });
  });

  group('Bloqueados', () {
    testWidgets('lista con Desbloquear y vacío al terminar', (tester) async {
      await montar(tester, const BlockedUsersScreen());
      expect(find.text('@dani'), findsOneWidget);

      await tester.tap(find.text('Desbloquear'));
      await tester.pumpAndSettle();

      expect(repo.desbloqueados, ['00000000-0000-4000-8000-000000000009']);
      expect(find.text('No has bloqueado a nadie'), findsOneWidget);
    });
  });

  group('editor de grupo: sección Amigos', () {
    testWidgets('visible: interruptor encendido y sin modo', (tester) async {
      final p = _Privacidad();
      await montar(
        tester,
        const SingleChildScrollView(child: GroupFriendsSection(groupId: 'a')),
        grupos: [_grupo('a', 'Deporte', visible: true)],
        privacidad: p,
      );
      expect(interruptor(tester, 'grupo-visible-amigos'), isTrue);
      expect(find.byKey(const Key('grupo-modo-privado')), findsNothing);

      await tester.tap(find.byKey(const Key('grupo-visible-amigos')));
      await tester.pumpAndSettle();
      expect(p.llamadas, [('a', false, null)]);
    });

    testWidgets('no visible: elegir Ocultas llama con el modo', (tester) async {
      final p = _Privacidad();
      await montar(
        tester,
        const SingleChildScrollView(child: GroupFriendsSection(groupId: 'a')),
        grupos: [_grupo('a', 'Deporte')],
        privacidad: p,
      );
      expect(find.text('Cómo se ven tus tareas'), findsOneWidget);
      expect(find.text('Necesita conexión'), findsNothing);
      expect(
        find.text('Se aplica al momento y necesita conexión.'),
        findsOneWidget,
      );

      await tester.tap(find.text('Ocultas'));
      await tester.pumpAndSettle();
      expect(p.llamadas, [('a', null, PrivateScheduleMode.hidden)]);
    });

    testWidgets('sin red o sin subir: aviso con su texto', (tester) async {
      final p = _Privacidad(
        error: const SocialException('not_synced', textoGrupoSinSincronizar),
      );
      await montar(
        tester,
        const SingleChildScrollView(child: GroupFriendsSection(groupId: 'a')),
        grupos: [_grupo('a', 'Deporte')],
        privacidad: p,
      );

      await tester.tap(find.byKey(const Key('grupo-visible-amigos')));
      await tester.pumpAndSettle();

      expect(find.text(textoGrupoSinSincronizar), findsOneWidget);
      expect(interruptor(tester, 'grupo-visible-amigos'), isFalse);
    });
  });
}
