import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/alarms/time_zones.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/features/auth/auth_providers.dart';
import 'package:taskillo/core/theme.dart';
import 'package:taskillo/shared/ui/app_icons.dart';
import 'package:taskillo/shared/ui/app_notice.dart';
import 'package:taskillo/shared/ui/initials_avatar.dart';
import 'package:taskillo/shared/widgets.dart';

import '../../support/app_harness.dart';
import '../../support/fake_adapter.dart';
import '../../support/fakes.dart';

Map<String, Object> _sesion(String id, String nombre,
        {bool actual = false, String plataforma = 'windows'}) =>
    {
      'deviceId': id,
      'platform': plataforma,
      'name': nombre,
      'lastSeenAt': '2026-11-20T10:00:00.000Z',
      'createdAt': '2026-11-01T10:00:00.000Z',
      'current': actual,
    };

List<Map<String, Object>> _dispositivos() => [
      _sesion('d-1', 'PC de Ana', actual: true),
      _sesion('d-2', 'Móvil de Ana', plataforma: 'android'),
    ];

Map<String, Object> _lista(List<Map<String, Object>> s) => {'sessions': s};

/// Abre la app con sesión y entra en el perfil.
Future<AppDePrueba> _perfil(
  WidgetTester tester,
  Map<String, Handler> extra, {
  List<Map<String, Object>>? dispositivos,
}) async {
  final app = await montarApp(tester,
      usuario: usuarioEjemplo(),
      handler: rutas({
        'GET /me/sessions': (o) async =>
            json(200, _lista(dispositivos ?? _dispositivos())),
        'POST /auth/logout': (o) async => ResponseBody.fromString('', 204),
        ...extra,
      }));
  // Con la tarjeta "Tus copas" la lista es más larga: pantalla más alta para que
  // se construyan todas las secciones (la lista es perezosa).
  tester.view.physicalSize = const Size(1000, 2400);
  await tester.pumpAndSettle();
  await irAPestana(tester, 'Perfil');
  return app;
}

Map _cuerpo(RequestOptions o) {
  final d = o.data;
  return (d is String ? jsonDecode(d) : d) as Map;
}

void main() {
  zonaHoraria();
  testWidgets('desde la principal se abre el perfil con los datos de la cuenta',
      (tester) async {
    await _perfil(tester, {});
    expect(find.text('Perfil'), findsWidgets);
    expect(find.text('ana@ejemplo.com'), findsNWidgets(2));
    expect(find.text('@ana'), findsNWidgets(2));
    expect(find.byKey(const Key('perfil-nombre')), findsOneWidget);
  });

  testWidgets('lista los dispositivos y marca "Este dispositivo"',
      (tester) async {
    await _perfil(tester, {});
    expect(find.text('PC de Ana'), findsOneWidget);
    expect(find.text('Móvil de Ana'), findsOneWidget);
    expect(find.text('Este dispositivo'), findsOneWidget);
    // Solo el otro dispositivo tiene botón propio de cierre.
    expect(find.byKey(const Key('cerrar-d-2')), findsOneWidget);
    expect(find.byKey(const Key('cerrar-d-1')), findsNothing);
  });

  testWidgets('la lista muestra estado de carga y error con reintento',
      (tester) async {
    var falla = true;
    await _perfil(tester, {
      'GET /me/sessions': (o) async {
        if (falla) {
          throw DioException.connectionError(
              requestOptions: o, reason: 'sin red');
        }
        return json(200, _lista(_dispositivos()));
      },
    });
    expect(find.textContaining('No hay conexión a internet'), findsOneWidget);
    falla = false;
    await tocar(tester, find.text('Reintentar'));
    expect(find.text('Móvil de Ana'), findsOneWidget);
  });

  testWidgets('cambiar el nombre visible lo actualiza en la cuenta',
      (tester) async {
    final app = await _perfil(tester, {
      'PATCH /me': (o) async => json(200, {
            'user': {...userJson(), 'displayName': 'Ana María'}
          }),
    });
    await escribir(tester, 'perfil-nombre', 'Ana María');
    await tocar(tester, find.byKey(const Key('perfil-guardar-nombre')));
    expect(find.text('Nombre actualizado.'), findsOneWidget);
    expect(_cuerpo(app.adapter.to('/me').single)['displayName'], 'Ana María');
    expect(app.cache.user!.displayName, 'Ana María');
    final s = app.container.read(sessionProvider) as SessionActive;
    expect(s.user.displayName, 'Ana María');
  });

  testWidgets('el nombre visible vacío no se envía', (tester) async {
    final app = await _perfil(tester, {});
    await escribir(tester, 'perfil-nombre', '  ');
    await tocar(tester, find.byKey(const Key('perfil-guardar-nombre')));
    expect(find.text('Escribe tu nombre visible.'), findsOneWidget);
    expect(app.adapter.to('/me'), isEmpty);
  });

  testWidgets('cambiar la contraseña: éxito, avisa y limpia los campos',
      (tester) async {
    final app = await _perfil(tester, {
      'POST /me/password': (o) async => ResponseBody.fromString('', 204),
    });
    await escribir(tester, 'clave-actual', 'la-clave-vieja-1');
    await escribir(tester, 'clave-nueva', 'la-clave-nueva-22');
    await tocar(tester, find.byKey(const Key('clave-guardar')));
    expect(find.textContaining('Contraseña cambiada'), findsOneWidget);
    final m = _cuerpo(app.adapter.to('/me/password').single);
    expect(m['currentPassword'], 'la-clave-vieja-1');
    expect(m['newPassword'], 'la-clave-nueva-22');
    // La sesión de este dispositivo sigue abierta.
    expect(app.container.read(sessionProvider), isA<SessionActive>());
    expect(find.text('la-clave-vieja-1'), findsNothing);
  });

  testWidgets('contraseña actual errónea (403): se marca en su campo y no '
      'cierra la sesión', (tester) async {
    final app = await _perfil(tester, {
      'POST /me/password': (o) async =>
          json(403, errorJson('invalid_credentials')),
    });
    await escribir(tester, 'clave-actual', 'no-es-esta-1234');
    await escribir(tester, 'clave-nueva', 'la-clave-nueva-22');
    await tocar(tester, find.byKey(const Key('clave-guardar')));
    expect(find.text('La contraseña actual no es correcta.'), findsOneWidget);
    expect(app.container.read(sessionProvider), isA<SessionActive>());
    expect(app.storage.value, isNotNull);
  });

  testWidgets('contraseña nueva débil según el servidor (422)',
      (tester) async {
    await _perfil(tester, {
      'POST /me/password': (o) async => json(422, errorJson('weak_password')),
    });
    await escribir(tester, 'clave-actual', 'la-clave-vieja-1');
    await escribir(tester, 'clave-nueva', 'passwordpassword');
    await tocar(tester, find.byKey(const Key('clave-guardar')));
    expect(find.textContaining('demasiado común'), findsOneWidget);
  });

  testWidgets('validación local de la contraseña', (tester) async {
    final app = await _perfil(tester, {});
    await tocar(tester, find.byKey(const Key('clave-guardar')));
    expect(find.text('Escribe tu contraseña actual.'), findsOneWidget);
    expect(find.text('Escribe una contraseña.'), findsOneWidget);
    await escribir(tester, 'clave-actual', 'la-clave-vieja-1');
    await escribir(tester, 'clave-nueva', 'corta');
    await tocar(tester, find.byKey(const Key('clave-guardar')));
    expect(find.text('La contraseña debe tener al menos 10 caracteres.'),
        findsOneWidget);
    expect(app.adapter.to('/me/password'), isEmpty);
  });

  testWidgets('cerrar sesión en otro dispositivo lo quita de la lista',
      (tester) async {
    var borrado = false;
    final app = await _perfil(tester, {
      'GET /me/sessions': (o) async => json(
          200,
          _lista(borrado
              ? [_sesion('d-1', 'PC de Ana', actual: true)]
              : _dispositivos())),
      'DELETE /me/sessions/d-2': (o) async {
        borrado = true;
        return ResponseBody.fromString('', 204);
      },
    });
    await tocar(tester, find.byKey(const Key('cerrar-d-2')));
    expect(app.adapter.to('/me/sessions/d-2'), hasLength(1));
    expect(find.text('Móvil de Ana'), findsNothing);
    expect(find.text('PC de Ana'), findsOneWidget);
  });

  testWidgets('cerrar sesión en todos pide confirmación y vuelve al login',
      (tester) async {
    final app = await _perfil(tester, {
      'POST /auth/logout-all': (o) async => ResponseBody.fromString('', 204),
    });
    await tocar(tester, find.byKey(const Key('cerrar-todos')));
    // Lámina 5 (T023): título, explicación y la acción en rojo.
    expect(find.byKey(const Key('dialogo-cerrar-todos')), findsOneWidget);
    expect(
      find.text(
          'Tendrás que iniciar sesión de nuevo en cada uno, también en este.'),
      findsOneWidget,
    );
    final confirmar = tester.widget<TextButton>(
        find.byKey(const Key('confirmar-cerrar-todos')));
    expect(
      confirmar.style!.foregroundColor!.resolve(const <WidgetState>{}),
      Theme.of(tester.element(find.byKey(const Key('dialogo-cerrar-todos'))))
          .colorScheme
          .error,
    );
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    // Cancelar no hace nada.
    await tocar(tester, find.text('Cancelar'));
    expect(app.adapter.to('/auth/logout-all'), isEmpty);
    await tocar(tester, find.byKey(const Key('cerrar-todos')));
    await tocar(tester, find.byKey(const Key('confirmar-cerrar-todos')));
    expect(app.adapter.to('/auth/logout-all'), hasLength(1));
    expect(find.byKey(const Key('login-correo')), findsOneWidget);
    expect(app.storage.value, isNull);
    expect(app.cache.user, isNull);
  });

  testWidgets('cerrar sesión en todos sin red: avisa y no cierra la sesión',
      (tester) async {
    final app = await _perfil(tester, {
      'POST /auth/logout-all': (o) async => throw DioException.connectionError(
          requestOptions: o, reason: 'sin red'),
    });
    await tocar(tester, find.byKey(const Key('cerrar-todos')));
    await tocar(tester, find.byKey(const Key('confirmar-cerrar-todos')));
    expect(find.textContaining('No hay conexión a internet'), findsOneWidget);
    expect(app.container.read(sessionProvider), isA<SessionActive>());
  });

  testWidgets('cerrar sesión en este dispositivo borra lo local y va al login',
      (tester) async {
    final app = await _perfil(tester, {});
    await tocar(tester, find.byKey(const Key('cerrar-local')));
    expect(app.adapter.to('/auth/logout'), hasLength(1));
    expect(find.byKey(const Key('login-correo')), findsOneWidget);
    expect(app.storage.value, isNull);
    expect(app.cache.user, isNull);
  });

  testWidgets('cerrar sesión local funciona aunque no haya red',
      (tester) async {
    final app = await _perfil(tester, {
      'POST /auth/logout': (o) async => throw DioException.connectionError(
          requestOptions: o, reason: 'sin red'),
    });
    await tocar(tester, find.byKey(const Key('cerrar-local')));
    expect(find.byKey(const Key('login-correo')), findsOneWidget);
    expect(app.storage.value, isNull);
  });

  testWidgets('cerrar un dispositivo que ya no existe (404) refresca la lista',
      (tester) async {
    var gone = false;
    final app = await _perfil(tester, {
      'GET /me/sessions': (o) async => json(
          200,
          _lista(gone
              ? [_sesion('d-1', 'PC de Ana', actual: true)]
              : _dispositivos())),
      'DELETE /me/sessions/d-2': (o) async {
        gone = true;
        return json(404, errorJson('not_found'));
      },
    });
    await tocar(tester, find.byKey(const Key('cerrar-d-2')));
    expect(app.adapter.to('/me/sessions/d-2'), hasLength(1));
    expect(app.adapter.to('/me/sessions'), hasLength(2));
    expect(find.text('Móvil de Ana'), findsNothing);
    expect(find.byType(AvisoDeError), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('error genérico al cerrar otro dispositivo: aviso y lista intacta',
      (tester) async {
    await _perfil(tester, {
      'DELETE /me/sessions/d-2': (o) async =>
          json(500, errorJson('internal_error')),
    });
    await tocar(tester, find.byKey(const Key('cerrar-d-2')));
    expect(find.textContaining('El servidor tiene un problema'),
        findsOneWidget);
    expect(find.text('Móvil de Ana'), findsOneWidget);
  });

  group('cambios sin sincronizar al cerrar sesión', () {
    Future<void> encolar(AppDePrueba app, int n) async {
      for (var i = 0; i < n; i++) {
        await app.db.into(app.db.syncOutbox).insert(
            SyncOutboxCompanion.insert(
                changeId: 'c-$i',
                entity: 'taskGroup',
                rowId: 'g-$i',
                op: 'delete',
                baseVersion: const Value(1),
                createdAt: 1));
      }
    }

    testWidgets('con cola pendiente avisa con el número y cancelar no cierra',
        (tester) async {
      final app = await _perfil(tester, {});
      await encolar(app, 3);
      await tocar(tester, find.byKey(const Key('cerrar-local')));
      expect(
          find.text('Tienes 3 cambios sin sincronizar; si cierras sesión se '
              'perderán.'),
          findsOneWidget);
      await tocar(tester, find.text('Cancelar'));
      expect(app.container.read(sessionProvider), isA<SessionActive>());
      expect(app.adapter.to('/auth/logout'), isEmpty);
      expect(await app.db.select(app.db.syncOutbox).get(), hasLength(3));
      expect(find.byKey(const Key('perfil-nombre')), findsOneWidget);
      // Tras cancelar se puede volver a intentar.
      expect(
          tester
              .widget<OutlinedButton>(find.byKey(const Key('cerrar-local')))
              .onPressed,
          isNotNull);
    });

    testWidgets('con un solo cambio el texto va en singular', (tester) async {
      final app = await _perfil(tester, {});
      await encolar(app, 1);
      await tocar(tester, find.byKey(const Key('cerrar-local')));
      expect(
          find.text('Tienes 1 cambio sin sincronizar; si cierras sesión se '
              'perderá.'),
          findsOneWidget);
    });

    testWidgets('confirmar cierra la sesión y borra la base local',
        (tester) async {
      final app = await _perfil(tester, {});
      await encolar(app, 2);
      await tocar(tester, find.byKey(const Key('cerrar-local')));
      await tocar(tester, find.byKey(const Key('confirmar-cerrar-con-cola')));
      expect(app.adapter.to('/auth/logout'), hasLength(1));
      expect(find.byKey(const Key('login-correo')), findsOneWidget);
      expect(await app.db.select(app.db.syncOutbox).get(), isEmpty);
      expect(app.programador.enMarcha, isFalse);
    });

    testWidgets('sin cola no hay aviso y se cierra directamente',
        (tester) async {
      await _perfil(tester, {});
      await tocar(tester, find.byKey(const Key('cerrar-local')));
      expect(find.textContaining('sin sincronizar'), findsNothing);
      expect(find.byKey(const Key('login-correo')), findsOneWidget);
    });

    testWidgets('cerrar en todos: tras confirmar, avisa de la cola y cancelar '
        'no llama al servidor', (tester) async {
      final app = await _perfil(tester, {
        'POST /auth/logout-all': (o) async => ResponseBody.fromString('', 204),
      });
      await encolar(app, 2);
      await tocar(tester, find.byKey(const Key('cerrar-todos')));
      await tocar(tester, find.byKey(const Key('confirmar-cerrar-todos')));
      expect(find.textContaining('Tienes 2 cambios sin sincronizar'),
          findsOneWidget);
      await tocar(tester, find.text('Cancelar'));
      expect(app.adapter.to('/auth/logout-all'), isEmpty);
      expect(app.container.read(sessionProvider), isA<SessionActive>());
      expect(await app.db.select(app.db.syncOutbox).get(), hasLength(2));
    });

    testWidgets('cerrar en todos con cola y confirmación: cierra y borra',
        (tester) async {
      final app = await _perfil(tester, {
        'POST /auth/logout-all': (o) async => ResponseBody.fromString('', 204),
      });
      await encolar(app, 2);
      await tocar(tester, find.byKey(const Key('cerrar-todos')));
      await tocar(tester, find.byKey(const Key('confirmar-cerrar-todos')));
      await tocar(tester, find.byKey(const Key('confirmar-cerrar-con-cola')));
      expect(app.adapter.to('/auth/logout-all'), hasLength(1));
      expect(find.byKey(const Key('login-correo')), findsOneWidget);
      expect(await app.db.select(app.db.syncOutbox).get(), isEmpty);
    });
  });
}

/// Perfil con la zona del dispositivo simulada (sin plugin nativo).
Future<AppDePrueba> _perfilConZona(
  WidgetTester tester,
  String zonaDispositivo,
  Map<String, Handler> extra,
) async {
  final app = await montarApp(tester,
      usuario: usuarioEjemplo(),
      handler: rutas({
        'GET /me/sessions': (o) async => json(200, _lista(_dispositivos())),
        ...extra,
      }),
      overrides: [
        deviceTimeZoneProvider.overrideWith((ref) async => zonaDispositivo),
      ]);
  // Con la tarjeta "Tus copas" la lista es más larga: pantalla más alta para que
  // se construyan todas las secciones (la lista es perezosa).
  tester.view.physicalSize = const Size(1000, 2400);
  await tester.pumpAndSettle();
  await irAPestana(tester, 'Perfil');
  return app;
}

void zonaHoraria() {
  group('zona horaria (T021)', () {
    testWidgets('muestra la zona y no ofrece el botón si coinciden',
        (tester) async {
      await _perfilConZona(tester, 'Europe/Madrid', {});
      expect(find.text('Europe/Madrid'), findsOneWidget);
      expect(find.byKey(const Key('perfil-usar-zona')), findsNothing);
    });

    testWidgets('el botón aparece solo si la del dispositivo es distinta',
        (tester) async {
      await _perfilConZona(tester, 'America/Mexico_City', {});
      expect(find.text('Europe/Madrid'), findsOneWidget);
      expect(find.text('Usar la de este dispositivo (America/Mexico_City)'),
          findsOneWidget);
    });

    testWidgets('éxito: guarda en la API, en la sesión y en la caché',
        (tester) async {
      final app = await _perfilConZona(tester, 'America/Mexico_City', {
        'PATCH /me': (o) async => json(200, {
              'user': {...userJson(), 'timezone': 'America/Mexico_City'}
            }),
      });
      await tocar(tester, find.byKey(const Key('perfil-usar-zona')));
      expect(_cuerpo(app.adapter.to('/me').single),
          {'timezone': 'America/Mexico_City'});
      expect(find.text('Zona horaria actualizada.'), findsOneWidget);
      expect(find.text('America/Mexico_City'), findsOneWidget);
      expect(app.cache.user!.timezone, 'America/Mexico_City');
      final s = app.container.read(sessionProvider) as SessionActive;
      expect(s.user.timezone, 'America/Mexico_City');
      // La zona que vigila el reprogramador de alarmas ha cambiado.
      expect(app.container.read(userTimeZoneProvider), 'America/Mexico_City');
      // Ya coinciden: el botón desaparece.
      expect(find.byKey(const Key('perfil-usar-zona')), findsNothing);
    });

    testWidgets('sin red: error claro y no cambia nada', (tester) async {
      final app = await _perfilConZona(tester, 'America/Mexico_City', {
        'PATCH /me': (o) async => throw DioException.connectionError(
            requestOptions: o, reason: 'sin red'),
      });
      await tocar(tester, find.byKey(const Key('perfil-usar-zona')));
      expect(find.textContaining('No hay conexión a internet'), findsOneWidget);
      expect(find.text('Europe/Madrid'), findsOneWidget);
      expect(app.cache.user!.timezone, 'Europe/Madrid');
      final s = app.container.read(sessionProvider) as SessionActive;
      expect(s.user.timezone, 'Europe/Madrid');
      expect(app.container.read(userTimeZoneProvider), 'Europe/Madrid');
    });
  });

  group('diseño de las láminas 5 y 15 (T027)', () {
    testWidgets('con la misma zona dice "la misma que este dispositivo"',
        (tester) async {
      await _perfilConZona(tester, 'Europe/Madrid', {});
      expect(find.byKey(const Key('perfil-zona-igual')), findsOneWidget);
      expect(find.text(' · la misma que este dispositivo'), findsOneWidget);
      expect(find.textContaining('Este dispositivo está en'), findsNothing);
    });

    testWidgets('con otra zona dice dónde está el dispositivo y no "la misma"',
        (tester) async {
      await _perfilConZona(tester, 'Atlantic/Canary', {});
      expect(find.text('Este dispositivo está en Atlantic/Canary'),
          findsOneWidget);
      expect(find.byKey(const Key('perfil-zona-igual')), findsNothing);
      expect(find.byKey(const Key('perfil-usar-zona')), findsOneWidget);
    });

    testWidgets('cabecera con iniciales, nombre, @usuario y correo; '
        'cuenta en compacto', (tester) async {
      await _perfil(tester, {});
      final cabecera = find.byKey(const Key('perfil-cabecera'));
      expect(find.descendant(of: cabecera, matching: find.byType(InitialsAvatar)),
          findsOneWidget);
      expect(find.descendant(of: cabecera, matching: find.text('@ana')),
          findsOneWidget);
      expect(
          find.descendant(of: cabecera, matching: find.text('ana@ejemplo.com')),
          findsOneWidget);
      expect(find.text('Correo, no se puede cambiar'), findsOneWidget);
      expect(find.text('Nombre de usuario'), findsOneWidget);
    });

    testWidgets('dispositivos con su icono y "Este dispositivo" en verde',
        (tester) async {
      await _perfil(tester, {});
      expect(
          tester.widget<Icon>(find.byKey(const Key('icono-dispositivo-d-1'))).icon,
          AppIcons.computer);
      expect(
          tester.widget<Icon>(find.byKey(const Key('icono-dispositivo-d-2'))).icon,
          AppIcons.phone);
      final ctx = tester.element(find.text('Este dispositivo'));
      expect(tester.widget<Text>(find.text('Este dispositivo')).style?.color,
          ctx.tokens.success);
      expect(find.textContaining('Última actividad: '), findsNWidgets(2));
    });

    testWidgets('el cambio de contraseña se confirma con un aviso verde',
        (tester) async {
      await _perfil(tester, {
        'POST /me/password': (o) async => ResponseBody.fromString('', 204),
      });
      await escribir(tester, 'clave-actual', 'la-clave-vieja-1');
      await escribir(tester, 'clave-nueva', 'la-clave-nueva-22');
      await tocar(tester, find.byKey(const Key('clave-guardar')));
      final aviso = tester.widget<AppNotice>(find.ancestor(
          of: find.textContaining('Contraseña cambiada'),
          matching: find.byType(AppNotice)));
      expect(aviso.kind, NoticeKind.success);
    });

    testWidgets('hasta 1099 dp una columna; a 1280 dp, dos (cuenta, nombre, '
        'zona y contraseña | dispositivos)', (tester) async {
      await _perfil(tester, {});
      expect(find.byKey(const Key('perfil-una-columna')), findsOneWidget);
      expect(find.byKey(const Key('perfil-dos-columnas')), findsNothing);

      tester.view.physicalSize = const Size(1280, 900);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('perfil-una-columna')), findsNothing);
      expect(find.byKey(const Key('perfil-dos-columnas')), findsOneWidget);
      final derecha = find.byKey(const Key('perfil-columna-dispositivos'));
      expect(find.descendant(of: derecha, matching: find.text('PC de Ana')),
          findsOneWidget);
      expect(
          find.descendant(
              of: derecha, matching: find.byKey(const Key('cerrar-todos'))),
          findsOneWidget);
      expect(
          tester.getTopLeft(derecha).dx,
          greaterThan(
              tester.getTopRight(find.byKey(const Key('perfil-nombre'))).dx));
      expect(find.text('Cerrar sesión aquí'), findsOneWidget);
      // En amplio la cabecera ya da el correo: sin sección "Cuenta".
      expect(find.text('Correo, no se puede cambiar'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('nombre y contraseña no son editables mientras se guardan',
      (tester) async {
    final nombre = Completer<ResponseBody>();
    final clave = Completer<ResponseBody>();
    await _perfil(tester, {
      'PATCH /me': (o) => nombre.future,
      'POST /me/password': (o) => clave.future,
    });
    bool soloLectura(String k) => tester
        .widget<TextField>(find.descendant(
            of: find.byKey(Key(k)), matching: find.byType(TextField)))
        .readOnly;
    expect(soloLectura('perfil-nombre'), isFalse);
    await escribir(tester, 'perfil-nombre', 'Ana María');
    await tester.ensureVisible(find.byKey(const Key('perfil-guardar-nombre')));
    await tester.tap(find.byKey(const Key('perfil-guardar-nombre')));
    await tester.pump();
    expect(soloLectura('perfil-nombre'), isTrue);
    nombre.complete(json(200, {
      'user': {...userJson(), 'displayName': 'Ana María'}
    }));
    await tester.pumpAndSettle();
    expect(soloLectura('perfil-nombre'), isFalse);

    await escribir(tester, 'clave-actual', 'la-clave-vieja-1');
    await escribir(tester, 'clave-nueva', 'la-clave-nueva-22');
    await tester.ensureVisible(find.byKey(const Key('clave-guardar')));
    await tester.tap(find.byKey(const Key('clave-guardar')));
    await tester.pump();
    expect(soloLectura('clave-actual'), isTrue);
    expect(soloLectura('clave-nueva'), isTrue);
    clave.complete(ResponseBody.fromString('', 204));
    await tester.pumpAndSettle();
    expect(soloLectura('clave-nueva'), isFalse);
  });
}
