import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/domain/occurrences/engine.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/groups/groups_providers.dart';
import 'package:taskillo/features/tasks/edit_scope_dialog.dart';
import 'package:taskillo/features/tasks/task_form.dart';
import 'package:taskillo/features/tasks/tasks_providers.dart';
import 'package:taskillo/features/tasks/tasks_repository.dart';

// "Hoy" fijo: miércoles 10 de marzo de 2027.
final hoy = LocalDate(2027, 3, 10);

/// Lunes, miércoles y viernes a las 10:00, 60 min, aviso 15 min antes.
const _tarea = LocalTask(
  id: 't1',
  title: 'Gimnasio',
  groupId: 'g1',
  notes: 'Llevar toalla',
  startTime: 10 * 60,
  durationMinutes: 60,
  alarmOffsetMinutes: 15,
  recurrenceType: 'WEEKLY',
  recurrenceDays: '[1,3,5]',
  recurrenceStartDate: '2027-03-01',
);

Occurrence _ocurrencia(
  LocalDate d, {
  int? hora = 10 * 60,
  int? duracion = 60,
}) => Occurrence(
  taskId: 't1',
  occurrenceDate: d,
  date: d,
  startTime: hora,
  durationMinutes: duracion,
  endDate: d,
  endTime: hora == null ? null : hora + (duracion ?? 0),
  moved: false,
  done: false,
  groupId: 'g1',
);

class _Repo implements TasksRepository {
  final movidos = <Map<String, Object?>>[];
  final divididos = <Map<String, Object?>>[];
  final actualizados = <String>[];

  /// El formulario consulta el día para avisar de solapamientos (FR-009).
  @override
  Stream<List<TaskOccurrence>> watchOccurrences(
    DateRange range, {
    RangeMode mode = RangeMode.belongs,
  }) => Stream.value(const []);

  @override
  Future<void> update(String id, TaskValues values) async {
    actualizados.add(id);
  }

  @override
  Future<void> moveOnly(
    String taskId,
    LocalDate occurrenceDate, {
    required LocalDate date,
    required int? startTime,
    required int? durationMinutes,
  }) async {
    movidos.add({
      'taskId': taskId,
      'occurrenceDate': occurrenceDate,
      'date': date,
      'startTime': startTime,
      'durationMinutes': durationMinutes,
    });
  }

  @override
  Future<String> splitFrom(
    LocalTask task,
    LocalDate d,
    TaskValues values, {
    bool carryFutureExceptions = false,
  }) async {
    divididos.add({
      'task': task.id,
      'd': d,
      'values': values,
      'carry': carryFutureExceptions,
    });
    return 'nueva';
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final _grupos = [
  const LocalTaskGroup(
    isVisibleToFriends: false,
    privateScheduleMode: 'BUSY',
    id: 'g1',
    name: 'Casa',
    colorHex: '#16A34A',
    icon: null,
    sortOrder: 0,
    isVisibleInWidget: true,
  ),
];

Finder _k(String clave) => find.byKey(Key(clave));
Finder get _guardar => find.widgetWithText(FilledButton, 'Guardar');

bool _guardarActivo(WidgetTester tester) =>
    tester.widget<FilledButton>(_guardar).onPressed != null;

void _pantalla(WidgetTester tester) {
  tester.view.physicalSize = const Size(1000, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// Abre el diálogo de alcance y devuelve el resultado al cerrarse.
Future<Future<TaskEditRequest?> Function()> _abrirDialogo(
  WidgetTester tester,
  LocalDate fecha, {
  String? avisoSiguientes,
}) async {
  _pantalla(tester);
  Future<TaskEditRequest?>? resultado;
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => resultado = pedirAlcanceDeEdicion(
            context,
            tarea: _tarea,
            ocurrencia: _ocurrencia(fecha),
            hoy: hoy,
            avisoSiguientes: avisoSiguientes,
          ),
          child: const Text('abrir'),
        ),
      ),
    ),
  );
  return () => resultado!;
}

Future<_Repo> _abrirFormulario(
  WidgetTester tester,
  EditScope alcance, {
  LocalTask tarea = _tarea,
  Occurrence? ocurrencia,
}) async {
  _pantalla(tester);
  final repo = _Repo();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        tasksRepositoryProvider.overrideWithValue(repo),
        todayProvider.overrideWithValue(() => hoy),
        groupsProvider.overrideWith((_) => Stream.value(_grupos)),
      ],
      child: MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => TaskFormScreen(
                    tarea: tarea,
                    ocurrencia: ocurrencia ?? _ocurrencia(hoy),
                    alcance: alcance,
                  ),
                ),
              ),
              child: const Text('abrir'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('abrir'));
  await tester.pumpAndSettle();
  return repo;
}

Future<void> _escribir(WidgetTester tester, String clave, String texto) async {
  await tester.ensureVisible(_k(clave));
  await tester.enterText(_k(clave), texto);
  await tester.pump();
}

Future<void> _elegir(WidgetTester tester, String clave, String opcion) async {
  await tester.ensureVisible(_k(clave));
  await tester.tap(_k(clave));
  await tester.pumpAndSettle();
  await tester.tap(find.text(opcion).last);
  await tester.pumpAndSettle();
}

void _prueba(String d, Future<void> Function(WidgetTester) cuerpo) {
  testWidgets(d, (tester) async {
    await cuerpo(tester);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}

void main() {
  group('diálogo de alcance', () {
    _prueba('ofrece "Solo esta" y "Esta y las siguientes", nunca "todas"', (
      tester,
    ) async {
      await _abrirDialogo(tester, hoy);
      await tester.pump();
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
      expect(find.text('¿Qué quieres editar?'), findsOneWidget);
      expect(find.text('Solo esta'), findsOneWidget);
      expect(find.text('Esta y las siguientes'), findsOneWidget);
      expect(find.textContaining('odas'), findsNothing);
      expect(find.text('Cancelar'), findsOneWidget);
    });

    _prueba('lámina 11: la regla en palabras y dos tarjetas de 48 dp o más con '
        'su explicación (T023)', (tester) async {
      await _abrirDialogo(tester, hoy);
      await tester.pump();
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
      expect(
        find.text('«Gimnasio» se repite lunes, miércoles y viernes.'),
        findsOneWidget,
      );
      expect(
        find.text('Cambia la fecha, la hora o la duración de esta ocurrencia.'),
        findsOneWidget,
      );
      expect(
        find.text('Cambia la tarea desde esta ocurrencia en adelante.'),
        findsOneWidget,
      );
      for (final k in ['alcance-solo-esta', 'alcance-siguientes']) {
        expect(tester.getSize(_k(k)).height, greaterThanOrEqualTo(48));
      }
      // La de "Solo esta" va encima de "Esta y las siguientes".
      expect(
        tester.getTopLeft(_k('alcance-solo-esta')).dy,
        lessThan(tester.getTopLeft(_k('alcance-siguientes')).dy),
      );
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
    });

    test('textoDeRepeticion con las reglas habituales', () {
      LocalTask t(String tipo, [String? dias]) => LocalTask(
        id: 'x',
        title: 'X',
        recurrenceType: tipo,
        recurrenceDays: dias,
        recurrenceStartDate: '2027-01-01',
      );
      expect(textoDeRepeticion(t('DAILY')), '«X» se repite cada día.');
      expect(
        textoDeRepeticion(t('WEEKLY', '[1,2,3,4,5]')),
        '«X» se repite de lunes a viernes.',
      );
      expect(
        textoDeRepeticion(t('WEEKLY', '[6,7]')),
        '«X» se repite los fines de semana.',
      );
      expect(
        textoDeRepeticion(t('MONTHLY', '[31]')),
        '«X» se repite cada mes, el día 31.',
      );
    });

    _prueba('en una ocurrencia pasada no hay "esta y las siguientes"', (
      tester,
    ) async {
      await _abrirDialogo(tester, LocalDate(2027, 3, 8));
      await tester.pump();
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
      expect(find.text('Solo esta'), findsOneWidget);
      expect(find.text('Esta y las siguientes'), findsNothing);
      expect(_k('alcance-pasada'), findsOneWidget);
    });

    _prueba('hoy sí ofrece "esta y las siguientes" y devuelve el alcance', (
      tester,
    ) async {
      final resultado = await _abrirDialogo(tester, hoy);
      await tester.pump();
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
      await tester.tap(_k('alcance-siguientes'));
      await tester.pumpAndSettle();
      final r = await resultado();
      expect(r!.alcance, EditScope.estaYSiguientes);
      expect(r.tarea.id, 't1');
      expect(r.ocurrencia.occurrenceDate, hoy);
    });

    _prueba('"Solo esta" devuelve ese alcance y Cancelar, nada', (
      tester,
    ) async {
      final resultado = await _abrirDialogo(tester, hoy);
      await tester.pump();
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
      await tester.tap(_k('alcance-solo-esta'));
      await tester.pumpAndSettle();
      expect((await resultado())!.alcance, EditScope.soloEsta);

      final cancelado = await _abrirDialogo(tester, hoy);
      await tester.pump();
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
      await tester.tap(_k('alcance-cancelar'));
      await tester.pumpAndSettle();
      expect(await cancelado(), isNull);
    });
  });

  // Spec 009, T033: partir con publicaciones avisa antes de "Esta y las
  // siguientes"; "Solo esta" nunca lo enseña.
  group('aviso al partir con publicaciones (T033)', () {
    final aviso = find.byKey(const Key('alcance-aviso-publicaciones'));

    testWidgets(
      'con aviso: "Esta y las siguientes" lo enseña y pide continuar',
      (tester) async {
        final r = await _abrirDialogo(
          tester,
          hoy,
          avisoSiguientes: kSplitSocialWarning,
        );
        await tester.tap(find.text('abrir'));
        await tester.pumpAndSettle();
        expect(aviso, findsNothing);
        await tester.tap(find.byKey(const Key('alcance-siguientes')));
        await tester.pumpAndSettle();
        expect(aviso, findsOneWidget);
        expect(find.text(kSplitSocialWarning), findsOneWidget);
        await tester.tap(find.byKey(const Key('alcance-continuar')));
        await tester.pumpAndSettle();
        expect((await r())!.alcance, EditScope.estaYSiguientes);
      },
    );

    testWidgets('con aviso: cancelar en el aviso no elige nada', (
      tester,
    ) async {
      final r = await _abrirDialogo(
        tester,
        hoy,
        avisoSiguientes: kSplitSocialWarning,
      );
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('alcance-siguientes')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('alcance-cancelar')));
      await tester.pumpAndSettle();
      expect(await r(), isNull);
    });

    testWidgets('con aviso: "Solo esta" no lo enseña', (tester) async {
      final r = await _abrirDialogo(
        tester,
        hoy,
        avisoSiguientes: kSplitSocialWarning,
      );
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('alcance-solo-esta')));
      await tester.pump();
      expect(aviso, findsNothing);
      await tester.pumpAndSettle();
      expect((await r())!.alcance, EditScope.soloEsta);
    });

    testWidgets('sin aviso: "Esta y las siguientes" elige directamente', (
      tester,
    ) async {
      final r = await _abrirDialogo(tester, hoy);
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('alcance-siguientes')));
      await tester.pump();
      expect(aviso, findsNothing);
      await tester.pumpAndSettle();
      expect((await r())!.alcance, EditScope.estaYSiguientes);
    });
  });

  group('"Solo esta"', () {
    _prueba('guarda con moveOnly (fecha, hora y duración) y no con update', (
      tester,
    ) async {
      final repo = await _abrirFormulario(tester, EditScope.soloEsta);
      expect(find.text('Editar esta ocurrencia'), findsOneWidget);
      // Mañana (11-3-2027) con el atajo de la lámina 7.
      await tester.ensureVisible(_k('tarea-form-manana'));
      await tester.tap(_k('tarea-form-manana'));
      await tester.pump();
      await _escribir(tester, 'tarea-form-hora', '12:30');
      await _elegir(tester, 'tarea-form-duracion', '2 horas');
      await tester.tap(_guardar);
      await tester.pumpAndSettle();

      expect(repo.actualizados, isEmpty);
      expect(repo.divididos, isEmpty);
      expect(repo.movidos, hasLength(1));
      final m = repo.movidos.single;
      expect(m['taskId'], 't1');
      expect(m['occurrenceDate'], hoy);
      expect(m['date'], LocalDate(2027, 3, 11));
      expect(m['startTime'], 12 * 60 + 30);
      expect(m['durationMinutes'], 120);
    });

    _prueba('el resto de campos queda desactivado con la explicación', (
      tester,
    ) async {
      await _abrirFormulario(tester, EditScope.soloEsta);
      expect(_k('tarea-form-solo-esta-aviso'), findsOneWidget);
      // La explicación sale una sola vez (arriba), no en cada campo.
      expect(
        find.textContaining('edita esta y las siguientes'),
        findsOneWidget,
      );
      expect(tester.widget<TextField>(_k('tarea-form-titulo')).enabled, false);
      expect(tester.widget<TextField>(_k('tarea-form-notas')).enabled, false);
      expect(tester.widget<TextField>(_k('tarea-form-fin')).enabled, false);
      expect(
        tester
            .widget<DropdownButtonFormField<String?>>(_k('tarea-form-grupo'))
            .onChanged,
        isNull,
      );
      expect(
        tester
            .widget<DropdownButtonFormField<dynamic>>(
              _k('tarea-form-repeticion'),
            )
            .onChanged,
        isNull,
      );
      expect(
        tester.widget<DayCircle>(_k('tarea-form-dia-2')).onChanged,
        isNull,
      );
      expect(
        tester
            .widget<DropdownButtonFormField<int?>>(_k('tarea-form-aviso'))
            .onChanged,
        isNull,
      );
      // Lo editable sí lo está.
      expect(
        tester.widget<ChoiceChip>(_k('tarea-form-otro-dia')).onSelected,
        isNotNull,
      );
      expect(_k('tarea-form-sin-fecha'), findsNothing);
      expect(tester.widget<TextField>(_k('tarea-form-hora')).enabled, true);
      // La plantilla tiene hora: el interruptor no deja quitarla.
      expect(
        tester.widget<SwitchListTile>(_k('tarea-form-con-hora')).onChanged,
        isNull,
      );
      expect(_guardarActivo(tester), isTrue);
    });

    _prueba('no deja quitar la hora de la plantilla: se explica', (
      tester,
    ) async {
      final repo = await _abrirFormulario(tester, EditScope.soloEsta);
      await _escribir(tester, 'tarea-form-hora', '');
      expect(
        find.text(
          'La hora de la tarea no se puede quitar solo en esta ocurrencia',
        ),
        findsOneWidget,
      );
      expect(_guardarActivo(tester), isFalse);
      expect(repo.movidos, isEmpty);
    });

    _prueba('no ofrece quitar la duración de la plantilla', (tester) async {
      await _abrirFormulario(tester, EditScope.soloEsta);
      await tester.ensureVisible(_k('tarea-form-duracion'));
      await tester.tap(_k('tarea-form-duracion'));
      await tester.pumpAndSettle();
      expect(find.text('Sin duración'), findsNothing);
      expect(find.text('1 hora'), findsWidgets);
      expect(
        find.text(
          'La duración de la tarea no se puede quitar solo en esta '
          'ocurrencia',
        ),
        findsOneWidget,
      );
    });

    _prueba('una plantilla sin hora ni duración sí admite ponerlas', (
      tester,
    ) async {
      final repo = await _abrirFormulario(
        tester,
        EditScope.soloEsta,
        tarea: const LocalTask(
          id: 't1',
          title: 'Regar',
          recurrenceType: 'DAILY',
          recurrenceStartDate: '2027-03-01',
        ),
        ocurrencia: _ocurrencia(hoy, hora: null, duracion: null),
      );
      await tester.ensureVisible(_k('tarea-form-con-hora'));
      await tester.tap(_k('tarea-form-con-hora'));
      await tester.pump();
      await _escribir(tester, 'tarea-form-hora', '08:00');
      await _elegir(tester, 'tarea-form-duracion', '30 minutos');
      await tester.tap(_guardar);
      await tester.pumpAndSettle();
      expect(repo.movidos.single['startTime'], 8 * 60);
      expect(repo.movidos.single['durationMinutes'], 30);
    });
  });

  group('"Esta y las siguientes"', () {
    _prueba('guarda con splitFrom desde la ocurrencia y no con update', (
      tester,
    ) async {
      final repo = await _abrirFormulario(tester, EditScope.estaYSiguientes);
      expect(find.text('Editar esta y las siguientes'), findsOneWidget);
      await _escribir(tester, 'tarea-form-titulo', 'Gimnasio y piscina');
      await _escribir(tester, 'tarea-form-hora', '19:00');
      await tester.tap(_guardar);
      await tester.pumpAndSettle();

      expect(repo.actualizados, isEmpty);
      expect(repo.movidos, isEmpty);
      expect(repo.divididos, hasLength(1));
      final s = repo.divididos.single;
      expect(s['task'], 't1');
      expect(s['d'], hoy);
      final v = s['values']! as TaskValues;
      expect(v.title, 'Gimnasio y piscina');
      expect(v.startTime, 19 * 60);
      expect(v.recurrenceStartDate, hoy);
      expect(v.recurrenceType, RecurrenceType.weekly);
    });

    _prueba('hereda la alarma, prellenada y editable', (tester) async {
      final repo = await _abrirFormulario(tester, EditScope.estaYSiguientes);
      expect(find.text('15 minutos antes (09:45)'), findsOneWidget);
      await _elegir(tester, 'tarea-form-aviso', '1 hora antes (09:00)');
      await tester.tap(_guardar);
      await tester.pumpAndSettle();
      final v = repo.divididos.single['values']! as TaskValues;
      expect(v.alarmOffsetMinutes, 60);
    });

    _prueba('un cambio de patrón va por splitFrom, nunca por update', (
      tester,
    ) async {
      final repo = await _abrirFormulario(tester, EditScope.estaYSiguientes);
      await tester.ensureVisible(_k('tarea-form-dia-2'));
      await tester.tap(_k('tarea-form-dia-2'));
      await tester.tap(_k('tarea-form-dia-1'));
      await tester.pump();
      await tester.tap(_guardar);
      await tester.pumpAndSettle();
      expect(repo.actualizados, isEmpty);
      final v = repo.divididos.single['values']! as TaskValues;
      expect(v.recurrenceDays, [2, 3, 5]);
    });

    _prueba('no ofrece conservar las excepciones: carryFutureExceptions es '
        'false', (tester) async {
      final repo = await _abrirFormulario(tester, EditScope.estaYSiguientes);
      expect(find.textContaining('excepcion'), findsNothing);
      expect(find.textContaining('conservar'), findsNothing);
      await _elegir(tester, 'tarea-form-repeticion', 'Cada día');
      await tester.tap(_guardar);
      await tester.pumpAndSettle();
      expect(repo.divididos.single['carry'], false);
    });

    _prueba('la fecha de inicio es la de la ocurrencia y no se cambia', (
      tester,
    ) async {
      await _abrirFormulario(tester, EditScope.estaYSiguientes);
      expect(find.text('10/03/2027'), findsOneWidget);
      expect(tester.widget<TextField>(_k('tarea-form-fecha')).enabled, false);
      expect(_k('tarea-form-hoy'), findsNothing);
    });

    _prueba('no ofrece dejar de repetirse', (tester) async {
      await _abrirFormulario(tester, EditScope.estaYSiguientes);
      await tester.ensureVisible(_k('tarea-form-repeticion'));
      await tester.tap(_k('tarea-form-repeticion'));
      await tester.pumpAndSettle();
      expect(find.text('No se repite'), findsNothing);
    });
  });

  _prueba('una recurrente sin alcance no se abre', (tester) async {
    final repo = _Repo();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          tasksRepositoryProvider.overrideWithValue(repo),
          todayProvider.overrideWithValue(() => hoy),
          groupsProvider.overrideWith((_) => Stream.value(_grupos)),
        ],
        child: const MaterialApp(home: TaskFormScreen(tarea: _tarea)),
      ),
    );
    expect(tester.takeException(), isA<AssertionError>());
    expect(repo.actualizados, isEmpty);
  });
}
