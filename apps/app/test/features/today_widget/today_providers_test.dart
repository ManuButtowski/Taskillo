import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskillo/data/generated/exports.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/auth/auth_providers.dart';
import 'package:taskillo/features/tasks/pending_deletions.dart';
import 'package:taskillo/features/tasks/tasks_providers.dart';
import 'package:taskillo/features/tasks/tasks_repository.dart';
import 'package:taskillo/features/today_widget/today_providers.dart';
import 'package:taskillo/features/today_widget/today_surface.dart';

import '../../support/app_harness.dart';
import '../../support/fake_adapter.dart';
import '../../support/fake_today_surface.dart';

const _ana = User(
  id: 'u1',
  email: 'ana@ejemplo.com',
  username: 'ana',
  displayName: 'Ana',
  timezone: 'Europe/Madrid',
);

/// Reloj que el test puede adelantar.
var _ahora = DateTime.utc(2026, 12, 14, 9);

Future<AppDePrueba> _montar(
  WidgetTester tester,
  FakeTodaySurface superficie, {
  User? usuario = _ana,
}) => montarApp(
  tester,
  usuario: usuario,
  superficie: superficie,
  handler: (o) async => json(200, {}),
  overrides: [clockProvider.overrideWithValue(() => _ahora)],
);

/// Deja pasar el rebote de la publicación.
Future<void> _rebote(WidgetTester tester) async {
  await tester.pump(kTodayDebounce);
  await tester.pumpAndSettle();
}

Future<LocalTask> _crear(
  AppDePrueba app,
  String titulo, {
  String fecha = '2026-12-14',
}) => app.container
    .read(tasksRepositoryProvider)
    .create(TaskValues(title: titulo, scheduledDate: LocalDate.parse(fecha)));

void main() {
  setUp(() => _ahora = DateTime.utc(2026, 12, 14, 9));

  testWidgets('un cambio local publica, con rebote', (tester) async {
    final superficie = FakeTodaySurface();
    final app = await _montar(tester, superficie);
    await _rebote(tester);
    final antes = superficie.publicadas.length;

    await _crear(app, 'Gimnasio');
    await _crear(app, 'Comprar pan');
    await tester.pump(const Duration(milliseconds: 100));
    expect(superficie.publicadas.length, antes, reason: 'aún en el rebote');
    await _rebote(tester);

    expect(superficie.publicadas.length, antes + 1);
    expect(titulosDe(superficie.ultima), ['Gimnasio', 'Comprar pan']);
  });

  testWidgets('completar y cambiar un grupo también publican', (tester) async {
    final superficie = FakeTodaySurface();
    final app = await _montar(tester, superficie);
    await app.db
        .into(app.db.taskGroups)
        .insert(
          TaskGroupsCompanion.insert(
            id: 'g',
            name: 'Casa',
            colorHex: '#22C55E',
            sortOrder: 0,
          ),
        );
    final tarea = await _crear(app, 'Regar');
    await (app.db.update(app.db.tasks)).write(
      const TasksCompanion(groupId: Value('g')),
    );
    await _rebote(tester);
    expect(titulosDe(superficie.ultima), ['Regar']);

    await (app.db.update(app.db.taskGroups)).write(
      const TaskGroupsCompanion(isVisibleInWidget: Value(false)),
    );
    await _rebote(tester);
    expect(titulosDe(superficie.ultima), isEmpty);

    await (app.db.update(app.db.taskGroups)).write(
      const TaskGroupsCompanion(isVisibleInWidget: Value(true)),
    );
    await _rebote(tester);
    expect(titulosDe(superficie.ultima), ['Regar']);

    await app.container.read(tasksRepositoryProvider).complete(tarea.id);
    await _rebote(tester);
    expect(titulosDe(superficie.ultima), isEmpty);
  });

  testWidgets('una tarea con borrado pendiente desaparece y vuelve al deshacer',
      (tester) async {
    final superficie = FakeTodaySurface();
    final app = await _montar(tester, superficie);
    final tarea = await _crear(app, 'Regar');
    await _rebote(tester);
    final borrados = app.container.read(pendingDeletionsProvider.notifier);

    final token = await borrados.programar(
      tareas: {tarea.id},
      escribir: () async {},
    );
    await _rebote(tester);
    expect(titulosDe(superficie.ultima), isEmpty);

    borrados.deshacer(token);
    await _rebote(tester);
    expect(titulosDe(superficie.ultima), ['Regar']);
  });

  testWidgets('al cambiar de día publica con el nuevo hoy', (tester) async {
    final superficie = FakeTodaySurface();
    final app = await _montar(tester, superficie);
    await _crear(app, 'Mañana', fecha: '2026-12-15');
    await _rebote(tester);
    expect((superficie.ultima['days']! as Map).keys.first, '2026-12-14');

    _ahora = DateTime.utc(2026, 12, 15, 9);
    await tester.pump(intervaloCambioDeDia);
    await _rebote(tester);

    expect((superficie.ultima['days']! as Map).keys.first, '2026-12-15');
  });

  testWidgets('sin sesión publica signedOut al arrancar', (tester) async {
    final superficie = FakeTodaySurface();

    await _montar(tester, superficie, usuario: null);

    expect(superficie.ultima['state'], 'signedOut');
  });

  for (final (nombre, cerrar)
      in <(String, Future<void> Function(SessionController))>[
        ('cerrar sesión', (s) => s.cerrarSesion()),
        ('cerrar en todos los dispositivos', (s) => s.cerrarSesionEnTodos()),
      ]) {
    testWidgets('$nombre publica signedOut antes de vaciar la base', (
      tester,
    ) async {
      final superficie = FakeTodaySurface();
      final app = await _montar(tester, superficie);
      await _crear(app, 'Privada');
      await _rebote(tester);
      final antes = superficie.publicadas.length;
      final tareasAlPublicar = <int>[];
      superficie.alPublicar = (i) async {
        tareasAlPublicar.add((await app.db.select(app.db.tasks).get()).length);
      };

      final cierre = cerrar(app.container.read(sessionProvider.notifier));
      await tester.pumpAndSettle();
      await cierre;
      await _rebote(tester);

      final despues = superficie.publicadas.sublist(antes);
      expect(despues, isNotEmpty);
      expect(despues.map((i) => i['state']), everyElement('signedOut'));
      expect(despues.expand(titulosDe), isEmpty);
      expect(tareasAlPublicar.first, 1, reason: 'aún sin vaciar');
      expect(await app.db.select(app.db.tasks).get(), isEmpty);
    });
  }

  testWidgets('la sesión caducada publica signedOut y conserva la base', (
    tester,
  ) async {
    final superficie = FakeTodaySurface();
    final app = await _montar(tester, superficie);
    await _crear(app, 'Privada');
    await _rebote(tester);

    final caducada = app.container
        .read(sessionProvider.notifier)
        .sesionCaducada();
    await tester.pumpAndSettle();
    await caducada;
    await _rebote(tester);

    expect(superficie.ultima['state'], 'signedOut');
    expect(titulosDe(superficie.ultima), isEmpty);
    expect(await app.db.select(app.db.tasks).get(), hasLength(1));
  });

  group('plataforma', () {
    const canal = MethodChannel('home_widget');
    late List<MethodCall> llamadas;

    setUp(() {
      TestWidgetsFlutterBinding.ensureInitialized();
      llamadas = [];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(canal, (llamada) async {
            llamadas.add(llamada);
            return true;
          });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(canal, null);
        debugDefaultTargetPlatformOverride = null;
      });
    });

    test('Windows no llama a la superficie', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final c = ProviderContainer(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
      );
      addTearDown(c.dispose);

      expect(c.read(todaySurfaceProvider), same(TodaySurface.noop));
      c.listen(todayPublishingProvider, (_, _) {});
      await c.read(todayPublisherProvider).publish();
      await c.read(todayPublisherProvider).publishSignedOut();

      expect(llamadas, isEmpty);
    });

    test('Android guarda la instantánea y repinta el widget', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      final c = ProviderContainer();
      addTearDown(c.dispose);

      await c.read(todaySurfaceProvider).publish('{"v":1}');

      expect(llamadas.map((l) => l.method), [
        'saveWidgetData',
        'updateWidget',
      ]);
      expect(llamadas.first.arguments, {
        'id': 'today_snapshot',
        'data': '{"v":1}',
      });
      expect(
        (llamadas.last.arguments as Map)['qualifiedAndroidName'],
        'dev.devkomp.taskillo.today.TodayWidgetProvider',
      );
    });
  });
}
