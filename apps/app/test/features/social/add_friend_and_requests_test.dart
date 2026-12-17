// Añadir amigo y Solicitudes (spec 008, T023; research R9; US1, SC-004).
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/data/generated/exports.dart';
import 'package:taskillo/features/social/add_friend_screen.dart';
import 'package:taskillo/features/social/friends_view.dart';
import 'package:taskillo/features/social/requests_screen.dart';
import 'package:taskillo/features/social/social_providers.dart';
import 'package:taskillo/features/social/social_repository.dart';

import 'social_fixtures.dart';

const _token = 'AbCdEfGhIjKlMnOpQrStUvWxYz0123456789-_abcde';

class _Repo extends SocialRepository {
  _Repo() : super(dio: Dio());

  final llamadas = <String>[];
  SocialUser? encontrado;
  SocialException? errorBusqueda;
  FriendRequestOutcome? resultado;
  SocialException? errorInvitacion;
  var activas = <ActiveInvite>[];
  SocialException? errorAccion;

  @override
  Future<SocialUser> lookup(String username) async {
    llamadas.add('lookup:$username');
    if (errorBusqueda != null) throw errorBusqueda!;
    return encontrado!;
  }

  @override
  Future<FriendRequestOutcome> sendRequest(String username) async {
    llamadas.add('send:$username');
    return resultado!;
  }

  @override
  Future<CreatedInvite> createInvite() async {
    llamadas.add('createInvite');
    if (errorInvitacion != null) throw errorInvitacion!;
    final c = CreatedInvite(
      id: 'inv1',
      url: 'https://taskillo.test/invitacion#$_token',
      token: _token,
      expiresAt: DateTime(2026, 12, 23, 12),
    );
    activas = [
      ActiveInvite(
        id: 'inv1',
        createdAt: DateTime(2026, 12, 16, 12),
        expiresAt: c.expiresAt,
      ),
    ];
    return c;
  }

  @override
  Future<List<ActiveInvite>> invites() async => activas;

  @override
  Future<void> revokeInvite(String inviteId) async {
    llamadas.add('revoke:$inviteId');
    activas = [];
  }

  @override
  Future<InvitePreviewResponse> previewInvite(String token) async {
    llamadas.add('preview');
    return InvitePreviewResponse.fromJson({
      'inviter': {'username': 'ana', 'displayName': 'Ana'},
      'relation': 'none',
    });
  }

  @override
  Future<Friend> acceptRequest(String userId) async {
    llamadas.add('accept:$userId');
    if (errorAccion != null) throw errorAccion!;
    return amigo(userId, 'Carla');
  }

  @override
  Future<void> declineRequest(String userId) async =>
      llamadas.add('decline:$userId');

  @override
  Future<void> block(String userId) async => llamadas.add('block:$userId');

  @override
  Future<void> removeFriend(String userId) async =>
      llamadas.add('remove:$userId');
}

void main() {
  late _Repo repo;
  var refrescos = 0;
  setUp(() {
    repo = _Repo();
    refrescos = 0;
  });

  List<Override> base({FriendsResponse? lista, bool sinRed = false}) => [
    sesionSocial(),
    socialRepositoryProvider.overrideWithValue(repo),
    socialRefresherProvider.overrideWithValue(() => refrescos++),
    inviteOriginProvider.overrideWithValue(Uri.parse('https://taskillo.test')),
    friendsListSourceProvider.overrideWith((ref, _) async {
      final l = lista ?? amigos();
      return sinRed
          ? SocialSnapshot.stale(l, guardadoEl)
          : SocialSnapshot.fresh(l);
    }),
  ];

  Future<void> buscar(WidgetTester tester, String nombre) async {
    await tester.enterText(find.byKey(const Key('anadir-usuario')), nombre);
    await tester.tap(find.byKey(const Key('anadir-buscar')));
    await tester.pumpAndSettle();
  }

  group('Añadir amigo', () {
    testWidgets('buscar y enviar la solicitud', (tester) async {
      repo
        ..encontrado = SocialUser(
          username: 'ana',
          displayName: 'Ana',
          relation: SocialUserRelation.none,
        )
        ..resultado = FriendRequestSent(enviada(ana, 'Ana'));
      await montarSocial(tester, const AddFriendScreen(), overrides: base());

      await buscar(tester, '  ana ');
      expect(repo.llamadas, ['lookup:ana']);
      expect(find.text('@ana'), findsOneWidget);

      await tester.tap(find.byKey(const Key('anadir-enviar')));
      await tester.pumpAndSettle();
      expect(repo.llamadas.last, 'send:ana');
      expect(find.text('Solicitud enviada'), findsOneWidget);
      expect(find.text('Solicitud enviada.'), findsOneWidget);
      expect(refrescos, 1);
    });

    testWidgets('si ella ya me la había mandado, ahora sois amigos', (
      tester,
    ) async {
      repo
        ..encontrado = SocialUser(
          username: 'ana',
          displayName: 'Ana',
          relation: SocialUserRelation.none,
        )
        ..resultado = FriendRequestAccepted(amigo(ana, 'Ana'));
      await montarSocial(tester, const AddFriendScreen(), overrides: base());
      await buscar(tester, 'ana');
      await tester.tap(find.byKey(const Key('anadir-enviar')));
      await tester.pumpAndSettle();
      expect(find.text('Ya sois amigos'), findsOneWidget);
      expect(find.text('Ahora sois amigos.'), findsOneWidget);
    });

    for (final (relacion, texto) in [
      (SocialUserRelation.friend, 'Ya sois amigos'),
      (SocialUserRelation.outgoing, 'Solicitud enviada'),
      (SocialUserRelation.incoming, 'Te ha enviado una solicitud'),
      (SocialUserRelation.blockedByYou, 'La has bloqueado'),
    ]) {
      testWidgets('estado de la relación: $texto', (tester) async {
        repo.encontrado = SocialUser(
          username: 'ana',
          displayName: 'Ana',
          relation: relacion,
        );
        await montarSocial(tester, const AddFriendScreen(), overrides: base());
        await buscar(tester, 'ana');
        expect(find.text(texto), findsOneWidget);
        expect(find.byKey(const Key('anadir-enviar')), findsNothing);
      });
    }

    testWidgets('nadie con ese nombre: texto uniforme de §8', (tester) async {
      repo.errorBusqueda = const SocialException(
        'not_found',
        'No hay nadie con ese nombre de usuario.',
        status: 404,
      );
      await montarSocial(tester, const AddFriendScreen(), overrides: base());
      await buscar(tester, 'nadie');
      expect(
        find.text('No hay nadie con ese nombre de usuario.'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('anadir-resultado')), findsNothing);
    });

    testWidgets('crear enlace, copiarlo y revocarlo', (tester) async {
      String? copiado;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copiado = (call.arguments as Map)['text'] as String?;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await montarSocial(tester, const AddFriendScreen(), overrides: base());

      await tester.tap(find.byKey(const Key('invitacion-crear')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('invitacion-creada')), findsOneWidget);
      expect(find.text('1 enlace activo'), findsOneWidget);
      expect(find.text('Caduca el 23 de diciembre'), findsOneWidget);
      // El token no se pinta: solo se copia.
      expect(find.textContaining(_token), findsNothing);

      await tester.tap(find.text('Copiar enlace'));
      await tester.pumpAndSettle();
      expect(copiado, 'https://taskillo.test/invitacion#$_token');
      expect(find.text('Enlace copiado.'), findsOneWidget);

      await tester.ensureVisible(find.text('Revocar'));
      await tester.tap(find.text('Revocar'));
      await tester.pumpAndSettle();
      expect(repo.llamadas, contains('revoke:inv1'));
      expect(find.byKey(const Key('invitacion-creada')), findsNothing);
      expect(find.text('1 enlace activo'), findsNothing);
    });

    testWidgets('demasiadas invitaciones: aviso', (tester) async {
      repo.errorInvitacion = const SocialException(
        'too_many_invites',
        'Ya tienes 5 invitaciones activas. Revoca alguna para crear otra.',
      );
      await montarSocial(tester, const AddFriendScreen(), overrides: base());
      await tester.tap(find.byKey(const Key('invitacion-crear')));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Ya tienes 5 invitaciones activas. Revoca alguna para crear otra.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('pegar una invitación: otro texto avisa; la buena abre la '
        'vista previa', (tester) async {
      await montarSocial(tester, const AddFriendScreen(), overrides: base());
      final campo = find.byKey(const Key('invitacion-pegar'));
      final abrir = find.byKey(const Key('invitacion-abrir'));

      await tester.ensureVisible(campo);
      await tester.enterText(campo, 'https://otro.test/invitacion#$_token');
      await tester.tap(abrir);
      await tester.pumpAndSettle();
      expect(find.text(textoInvitacionNoValida), findsOneWidget);
      expect(repo.llamadas, isNot(contains('preview')));

      await tester.enterText(campo, 'https://taskillo.test/invitacion#$_token');
      await tester.tap(abrir);
      await tester.pumpAndSettle();
      expect(repo.llamadas, contains('preview'));
      expect(find.text('Ana te invita a ser su amigo.'), findsOneWidget);
    });
  });

  group('Solicitudes', () {
    final lista = amigos(
      incoming: [recibida(carla, 'Carla')],
      outgoing: [enviada(beto, 'Beto')],
    );

    testWidgets('recibidas y enviadas con sus acciones', (tester) async {
      await montarSocial(
        tester,
        const RequestsScreen(),
        overrides: base(lista: lista),
      );
      expect(find.text('RECIBIDAS (1)'), findsOneWidget);
      expect(find.text('ENVIADAS (1)'), findsOneWidget);
      expect(find.text('@beto'), findsOneWidget);
      expect(find.text('Sin respuesta'), findsOneWidget);

      await tester.tap(find.byKey(const Key('aceptar-$carla')));
      await tester.pumpAndSettle();
      expect(repo.llamadas, ['accept:$carla']);
      expect(find.text('Ahora sois amigos.'), findsOneWidget);

      await tester.tap(find.byKey(const Key('rechazar-$carla')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('cancelar-$beto')));
      await tester.pumpAndSettle();
      expect(repo.llamadas, [
        'accept:$carla',
        'decline:$carla',
        'remove:$beto',
      ]);
      expect(refrescos, 3);
    });

    testWidgets('bloquear pide confirmación', (tester) async {
      await montarSocial(
        tester,
        const RequestsScreen(),
        overrides: base(lista: lista),
      );
      await tester.tap(find.byKey(const Key('bloquear-$carla')));
      await tester.pumpAndSettle();
      expect(find.text('¿Bloquear a Carla?'), findsOneWidget);
      await tester.tap(find.text('Cancelar').last);
      await tester.pumpAndSettle();
      expect(repo.llamadas, isEmpty);

      await tester.tap(find.byKey(const Key('bloquear-$carla')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirmar-bloquear')));
      await tester.pumpAndSettle();
      expect(repo.llamadas, ['block:$carla']);
    });

    testWidgets('error al responder: aviso con su texto', (tester) async {
      repo.errorAccion = const SocialException(
        'network',
        'Necesitas conexión para esto.',
      );
      await montarSocial(
        tester,
        const RequestsScreen(),
        overrides: base(lista: lista),
      );
      await tester.tap(find.byKey(const Key('aceptar-$carla')));
      await tester.pumpAndSettle();
      expect(find.text('Necesitas conexión para esto.'), findsOneWidget);
      expect(refrescos, 0);
    });

    testWidgets('sin red: acciones desactivadas', (tester) async {
      await montarSocial(
        tester,
        const RequestsScreen(),
        overrides: base(lista: lista, sinRed: true),
      );
      expect(find.byKey(const Key('solicitudes-sin-red')), findsOneWidget);
      expect(
        tester
            .widget<ButtonStyleButton>(find.byKey(Key('aceptar-$carla')))
            .onPressed,
        isNull,
      );
    });

    testWidgets('vacío', (tester) async {
      await montarSocial(tester, const RequestsScreen(), overrides: base());
      expect(find.byKey(const Key('solicitudes-vacio')), findsOneWidget);
    });
  });

  // SC-004: enviar una solicitud desde la lista de amigos en menos de 30 s.
  // Se cuentan los gestos: abrir Añadir, escribir, buscar y enviar.
  testWidgets('SC-004: de la lista de amigos a la solicitud enviada en 4 '
      'gestos', (tester) async {
    repo
      ..encontrado = SocialUser(
        username: 'ana',
        displayName: 'Ana',
        relation: SocialUserRelation.none,
      )
      ..resultado = FriendRequestSent(enviada(ana, 'Ana'));
    var gestos = 0;
    await montarSocial(
      tester,
      const Scaffold(body: FriendsView()),
      overrides: base(),
      extra: {'/social/anadir': (_) => const AddFriendScreen()},
    );

    await tester.tap(find.byKey(const Key('amigos-anadir')));
    gestos++;
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('anadir-usuario')), 'ana');
    gestos++;
    await tester.tap(find.byKey(const Key('anadir-buscar')));
    gestos++;
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('anadir-enviar')));
    gestos++;
    await tester.pumpAndSettle();

    expect(repo.llamadas, ['lookup:ana', 'send:ana']);
    expect(find.text('Solicitud enviada'), findsOneWidget);
    expect(gestos, lessThanOrEqualTo(4));
  });
}
