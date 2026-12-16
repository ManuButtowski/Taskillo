// Vista previa de una invitación (spec 008, T020; contracts/api.md §5 y §8): diálogo con
// `POST /invites/preview` y, al aceptar, `POST /invites/accept`. Cada relación y cada error con su
// texto.
import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/data/generated/exports.dart';
import 'package:taskillo/features/social/invite_preview_dialog.dart';
import 'package:taskillo/features/social/social_providers.dart';
import 'package:taskillo/features/social/social_repository.dart';

const _t = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJ012-_xy';

class _Repo extends SocialRepository {
  _Repo() : super(dio: Dio());

  Future<InvitePreviewResponse> Function(String token) alVer = (_) async =>
      throw UnimplementedError();
  Future<Friend> Function(String token) alAceptar = (_) async =>
      throw UnimplementedError();
  final vistas = <String>[];
  final aceptadas = <String>[];

  @override
  Future<InvitePreviewResponse> previewInvite(String token) {
    vistas.add(token);
    return alVer(token);
  }

  @override
  Future<Friend> acceptInvite(String token) {
    aceptadas.add(token);
    return alAceptar(token);
  }
}

InvitePreviewResponse _vista(String relation) =>
    InvitePreviewResponse.fromJson({
      'inviter': {'username': 'bea', 'displayName': 'Bea Ruiz'},
      'relation': relation,
    });

final _bea = Friend.fromJson({
  'userId': '00000000-0000-4000-8000-000000000002',
  'username': 'bea',
  'displayName': 'Bea Ruiz',
  'sharesSchedule': false,
});

void main() {
  late _Repo repo;
  late Future<Friend?> resultado;

  setUp(() => repo = _Repo());

  Future<void> abrir(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [socialRepositoryProvider.overrideWithValue(repo)],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => resultado = showInvitePreview(context, _t),
                child: const Text('abrir'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pump();
  }

  Finder boton(String texto) =>
      find.descendant(of: find.byType(AlertDialog), matching: find.text(texto));

  testWidgets(
    'mientras carga se ve el progreso; luego quién invita y Aceptar',
    (tester) async {
      final vista = Completer<InvitePreviewResponse>();
      repo.alVer = (_) => vista.future;
      await abrir(tester);

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(boton('Aceptar'), findsNothing);

      vista.complete(_vista('none'));
      await tester.pumpAndSettle();

      expect(repo.vistas, [_t]);
      expect(find.text('Bea Ruiz te invita a ser su amigo.'), findsOneWidget);
      expect(find.text('@bea'), findsOneWidget);
      expect(boton('Aceptar'), findsOneWidget);
      expect(boton('Cancelar'), findsOneWidget);
    },
  );

  testWidgets(
    'Aceptar llama a accept con el token, cierra y devuelve el amigo',
    (tester) async {
      repo.alVer = (_) async => _vista('none');
      repo.alAceptar = (_) async => _bea;
      await abrir(tester);
      await tester.pumpAndSettle();

      await tester.tap(boton('Aceptar'));
      await tester.pumpAndSettle();

      expect(repo.aceptadas, [_t]);
      expect(find.byType(AlertDialog), findsNothing);
      expect((await resultado)!.username, 'bea');
      expect(find.text('Ahora sois amigos.'), findsOneWidget);
    },
  );

  testWidgets('Cancelar cierra sin aceptar', (tester) async {
    repo.alVer = (_) async => _vista('incoming');
    await abrir(tester);
    await tester.pumpAndSettle();

    await tester.tap(boton('Cancelar'));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsNothing);
    expect(repo.aceptadas, isEmpty);
    expect(await resultado, isNull);
  });

  for (final (relacion, texto) in [
    ('friend', 'Ya sois amigos.'),
    (
      'blocked_by_you',
      'Has bloqueado a esta persona. Desbloquéala para continuar.',
    ),
  ]) {
    testWidgets('relación $relacion: lo explica y no deja aceptar', (
      tester,
    ) async {
      repo.alVer = (_) async => _vista(relacion);
      await abrir(tester);
      await tester.pumpAndSettle();

      expect(find.text(texto), findsOneWidget);
      expect(boton('Aceptar'), findsNothing);
      expect(boton('Cerrar'), findsOneWidget);
    });
  }

  for (final (code, texto) in [
    ('not_found', 'La invitación no es válida o ha caducado.'),
    ('self', 'Ese eres tú.'),
    ('network', 'Necesitas conexión para esto.'),
  ]) {
    testWidgets('vista previa con error $code: su texto y Cerrar', (
      tester,
    ) async {
      repo.alVer = (_) async => throw SocialException(code, texto);
      await abrir(tester);
      await tester.pumpAndSettle();

      expect(find.text(texto), findsOneWidget);
      expect(boton('Aceptar'), findsNothing);
      await tester.tap(boton('Cerrar'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
    });
  }

  testWidgets(
    'un error al aceptar se enseña en el diálogo y no deja reintentar',
    (tester) async {
      repo.alVer = (_) async => _vista('none');
      repo.alAceptar = (_) async => throw const SocialException(
        'blocked_by_you',
        'Has bloqueado a esta persona. Desbloquéala para continuar.',
      );
      await abrir(tester);
      await tester.pumpAndSettle();

      await tester.tap(boton('Aceptar'));
      await tester.pumpAndSettle();

      expect(
        find.text('Has bloqueado a esta persona. Desbloquéala para continuar.'),
        findsOneWidget,
      );
      expect(boton('Aceptar'), findsNothing);
      expect(boton('Cerrar'), findsOneWidget);
    },
  );

  // QA del bloque 4, hallazgo 2: dos toques en el mismo fotograma (antes de
  // reconstruir con el botón deshabilitado) llegan los dos a `_aceptar`.
  testWidgets('dos toques seguidos en el mismo fotograma aceptan una sola vez', (
    tester,
  ) async {
    final aceptar = Completer<Friend>();
    repo.alVer = (_) async => _vista('none');
    repo.alAceptar = (_) => aceptar.future;
    await abrir(tester);
    await tester.pumpAndSettle();

    await tester.tap(boton('Aceptar'));
    await tester.tap(boton('Aceptar'));
    await tester.pump();

    expect(repo.aceptadas, hasLength(1));
    aceptar.complete(_bea);
    await tester.pumpAndSettle();
  });

  testWidgets('mientras acepta, los botones no responden (sin doble envío)', (
    tester,
  ) async {
    final aceptar = Completer<Friend>();
    repo.alVer = (_) async => _vista('none');
    repo.alAceptar = (_) => aceptar.future;
    await abrir(tester);
    await tester.pumpAndSettle();

    await tester.tap(boton('Aceptar'));
    await tester.pump();
    await tester.tap(boton('Aceptar'), warnIfMissed: false);
    await tester.pump();

    expect(repo.aceptadas, hasLength(1));
    aceptar.complete(_bea);
    await tester.pumpAndSettle();
  });
}
