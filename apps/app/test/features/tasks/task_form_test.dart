import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/domain/occurrences/engine.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/groups/groups_providers.dart';
import 'package:taskillo/features/tasks/pending_deletions.dart';
import 'package:taskillo/features/tasks/task_form.dart';
import 'package:taskillo/features/tasks/tasks_providers.dart';
import 'package:taskillo/features/tasks/tasks_repository.dart';
import 'package:taskillo/shared/ui/app_icons.dart';

// "Hoy" fijo: miércoles 10 de marzo de 2027.
final hoy = LocalDate(2027, 3, 10);

/// Repositorio simulado: registra las escrituras sin tocar drift (la
/// validación real se prueba en `tasks_repository_test.dart`).
class _Repo implements TasksRepository {
  final creados = <TaskValues>[];
  final editados = <(String, TaskValues)>[];
  TaskValidationException? fallo;

  /// Lo que ya hay ese día (para el aviso de solapamiento).
  final ocurrencias = <TaskOccurrence>[];

  @override
  Stream<List<TaskOccurrence>> watchOccurrences(
    DateRange range, {
    RangeMode mode = RangeMode.belongs,
  }) => Stream.value([
    for (final o in ocurrencias)
      if (o.occurrence.occurrenceDate.compareTo(range.from) >= 0 &&
          o.occurrence.occurrenceDate.compareTo(range.to) <= 0)
        o,
  ]);

  @override
  Future<LocalTask> create(TaskValues values) async {
    if (fallo != null) throw fallo!;
    creados.add(values);
    return LocalTask(id: 'nueva', title: values.title);
  }

  @override
  Future<void> update(String id, TaskValues values) async {
    editados.add((id, values));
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

Future<_Repo> _abrir(WidgetTester tester, {LocalTask? tarea}) async {
  tester.view.physicalSize = const Size(1000, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final repo = _Repo();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        tasksRepositoryProvider.overrideWithValue(repo),
        todayProvider.overrideWithValue(() => hoy),
        groupsProvider.overrideWith((_) => Stream.value(_grupos)),
      ],
      // Como la app real: Material en español (semana desde el lunes, "Aceptar").
      child: MaterialApp(
        locale: const Locale('es'),
        supportedLocales: const [Locale('es')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => TaskFormScreen(tarea: tarea),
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

Finder _k(String clave) => find.byKey(Key(clave));
Finder get _guardar => find.widgetWithText(FilledButton, 'Guardar');

bool _guardarActivo(WidgetTester tester) =>
    tester.widget<FilledButton>(_guardar).onPressed != null;

Future<void> _escribir(WidgetTester tester, String clave, String texto) async {
  await tester.ensureVisible(_k(clave));
  await tester.enterText(_k(clave), texto);
  await tester.pump();
}

/// Abre un desplegable y elige la opción con ese texto.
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

bool _diaMarcado(WidgetTester tester, int d) =>
    tester.widget<DayCircle>(_k('tarea-form-dia-$d')).selected;

/// Toca un atajo de fecha ("hoy", "manana", "otro-dia", "sin-fecha").
Future<void> _atajo(WidgetTester tester, String clave) async {
  await tester.ensureVisible(_k('tarea-form-$clave'));
  await tester.tap(_k('tarea-form-$clave'));
  await tester.pumpAndSettle();
}

bool _atajoElegido(WidgetTester tester, String clave) =>
    tester.widget<ChoiceChip>(_k('tarea-form-$clave')).selected;

/// Enciende el interruptor "Hora de inicio" (propone las 09:00).
Future<void> _activarHora(WidgetTester tester) async {
  await tester.ensureVisible(_k('tarea-form-con-hora'));
  await tester.tap(_k('tarea-form-con-hora'));
  await tester.pump();
}

/// Elige el día [dia] del mes que muestra el selector de fecha y acepta.
Future<void> _elegirEnSelector(WidgetTester tester, int dia) async {
  await tester.tap(find.text('$dia'));
  await tester.pump();
  await tester.tap(find.text('Aceptar'));
  await tester.pumpAndSettle();
}

void main() {
  _prueba('textos en español, contador de 200 y Guardar desactivado', (
    tester,
  ) async {
    await _abrir(tester);
    expect(find.text('Nueva tarea'), findsOneWidget);
    expect(find.text('Título'), findsOneWidget);
    expect(find.text('0/200'), findsOneWidget);
    expect(find.text('Cancelar'), findsOneWidget);
    expect(find.text('Notas (opcional)'), findsOneWidget);
    expect(_guardarActivo(tester), isFalse);
    await tester.enterText(_k('tarea-form-titulo'), 'a' * 201);
    await tester.pump();
    expect(find.text('Máximo 200 caracteres'), findsOneWidget);
    expect(_guardarActivo(tester), isFalse);
    await tester.enterText(_k('tarea-form-titulo'), 'a' * 200);
    await tester.pump();
    expect(_guardarActivo(tester), isTrue);
  });

  _prueba('solo título: guarda una tarea sin fecha y cierra', (tester) async {
    final repo = await _abrir(tester);
    await tester.enterText(_k('tarea-form-titulo'), '  Comprar pan ');
    await tester.pump();
    await tester.tap(_guardar);
    await tester.pumpAndSettle();
    expect(repo.creados, hasLength(1));
    final v = repo.creados.single;
    expect(v.title.trim(), 'Comprar pan');
    expect(v.groupId, isNull);
    expect(v.scheduledDate, isNull);
    expect(v.startTime, isNull);
    expect(v.durationMinutes, isNull);
    expect(v.alarmOffsetMinutes, isNull);
    expect(v.alarmTime, isNull);
    expect(v.recurrenceType, isNull);
    expect(v.notes, isNull);
    expect(find.text('Nueva tarea'), findsNothing);
  });

  _prueba('Intro en el título guarda', (tester) async {
    final repo = await _abrir(tester);
    await tester.enterText(_k('tarea-form-titulo'), 'Llamar');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(repo.creados, hasLength(1));
  });

  _prueba('Esc sin cambios cierra sin preguntar', (tester) async {
    final repo = await _abrir(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Nueva tarea'), findsNothing);
    expect(find.text('¿Descartar los cambios?'), findsNothing);
    expect(repo.creados, isEmpty);
  });

  _prueba('Esc con cambios pregunta; "Seguir editando" conserva lo escrito', (
    tester,
  ) async {
    final repo = await _abrir(tester);
    await tester.enterText(_k('tarea-form-titulo'), 'Algo');
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('¿Descartar los cambios?'), findsOneWidget);

    await tester.tap(find.text('Seguir editando'));
    await tester.pumpAndSettle();
    expect(find.text('¿Descartar los cambios?'), findsNothing);
    expect(find.text('Nueva tarea'), findsOneWidget);
    expect(find.text('Algo'), findsOneWidget);
    expect(repo.creados, isEmpty);
  });

  _prueba('Esc con cambios y "Descartar" cierra sin guardar', (tester) async {
    final repo = await _abrir(tester);
    await tester.enterText(_k('tarea-form-titulo'), 'Algo');
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Descartar'));
    await tester.pumpAndSettle();
    expect(find.text('Nueva tarea'), findsNothing);
    expect(repo.creados, isEmpty);
  });

  _prueba('Atrás del sistema con cambios también pregunta', (tester) async {
    await _abrir(tester);
    await tester.enterText(_k('tarea-form-titulo'), 'Algo');
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('¿Descartar los cambios?'), findsOneWidget);
  });

  _prueba('guardar cierra sin preguntar', (tester) async {
    final repo = await _abrir(tester);
    await tester.enterText(_k('tarea-form-titulo'), 'Algo');
    await tester.pump();
    await tester.tap(_guardar);
    await tester.pumpAndSettle();
    expect(find.text('¿Descartar los cambios?'), findsNothing);
    expect(find.text('Nueva tarea'), findsNothing);
    expect(repo.creados, hasLength(1));
  });

  _prueba('tarea completa: grupo, fecha, hora, duración, aviso y notas', (
    tester,
  ) async {
    final repo = await _abrir(tester);
    await tester.enterText(_k('tarea-form-titulo'), 'Dentista');
    await _elegir(tester, 'tarea-form-grupo', 'Casa');
    await _atajo(tester, 'manana');
    await _activarHora(tester);
    await _escribir(tester, 'tarea-form-hora', '9:30');
    await _elegir(tester, 'tarea-form-duracion', '1 hora');
    await _elegir(tester, 'tarea-form-aviso', '10 minutos antes (09:20)');
    await _escribir(tester, 'tarea-form-notas', 'Llevar la tarjeta');
    await tester.ensureVisible(_guardar);
    await tester.tap(_guardar);
    await tester.pumpAndSettle();
    final v = repo.creados.single;
    expect(v.title, 'Dentista');
    expect(v.groupId, 'g1');
    expect(v.scheduledDate, LocalDate(2027, 3, 11));
    expect(v.startTime, 9 * 60 + 30);
    expect(v.durationMinutes, 60);
    expect(v.alarmOffsetMinutes, 10);
    expect(v.alarmTime, isNull);
    expect(v.notes, 'Llevar la tarjeta');
    expect(v.recurrenceType, isNull);
  });

  _prueba('repetición semanal con inicio por defecto hoy, días y fin', (
    tester,
  ) async {
    final repo = await _abrir(tester);
    await tester.enterText(_k('tarea-form-titulo'), 'Gimnasio');
    await _elegir(tester, 'tarea-form-repeticion', 'Días de la semana');
    // Inicio por defecto: hoy; el día de hoy (miércoles) viene marcado.
    expect(find.text('Desde'), findsOneWidget);
    expect(find.text('10/03/2027'), findsOneWidget);
    expect(_diaMarcado(tester, 3), isTrue);
    await tester.tap(_k('tarea-form-lv'));
    await tester.pump();
    await _escribir(tester, 'tarea-form-fin', '30/06/2027');
    await tester.ensureVisible(_guardar);
    await tester.tap(_guardar);
    await tester.pumpAndSettle();
    final v = repo.creados.single;
    expect(v.recurrenceType, RecurrenceType.weekly);
    expect(v.recurrenceDays, [1, 2, 3, 4, 5]);
    expect(v.recurrenceStartDate, hoy);
    expect(v.recurrenceEndDate, LocalDate(2027, 6, 30));
    expect(v.scheduledDate, isNull);
  });

  _prueba('mensual lleva el día del inicio', (tester) async {
    final repo = await _abrir(tester);
    await tester.enterText(_k('tarea-form-titulo'), 'Alquiler');
    await _atajo(tester, 'otro-dia');
    await _elegirEnSelector(tester, 15);
    await _elegir(tester, 'tarea-form-repeticion', 'Cada mes');
    await tester.ensureVisible(_guardar);
    await tester.tap(_guardar);
    await tester.pumpAndSettle();
    final v = repo.creados.single;
    expect(v.recurrenceType, RecurrenceType.monthly);
    expect(v.recurrenceDays, [15]);
    expect(v.recurrenceStartDate, LocalDate(2027, 3, 15));
  });

  _prueba('sin hora no hay duración ni "minutos antes" (US1-5)', (
    tester,
  ) async {
    await _abrir(tester);
    // Sin fecha ni repetición: el interruptor de hora no se puede encender y
    // la alarma se explica.
    expect(
      tester.widget<SwitchListTile>(_k('tarea-form-con-hora')).onChanged,
      isNull,
    );
    expect(
      find.text('Elige una fecha o una repetición para poner hora'),
      findsOneWidget,
    );
    expect(_k('tarea-form-hora'), findsNothing);
    expect(_k('tarea-form-alarma-desactivada'), findsOneWidget);
    expect(_k('tarea-form-duracion'), findsNothing);
    expect(_k('tarea-form-aviso'), findsNothing);

    // Con fecha pero sin hora: alarma a una hora fija, sin "minutos antes".
    await _atajo(tester, 'hoy');
    expect(_k('tarea-form-duracion'), findsNothing);
    expect(_k('tarea-form-aviso'), findsNothing);
    expect(find.textContaining('minutos antes'), findsNothing);
    expect(_k('tarea-form-alarma-fija'), findsOneWidget);
    expect(_k('tarea-form-alarma-desactivada'), findsNothing);

    // Con hora aparecen "Empieza", duración y "minutos antes".
    await _activarHora(tester);
    await _escribir(tester, 'tarea-form-hora', '08:00');
    expect(_k('tarea-form-duracion'), findsOneWidget);
    expect(_k('tarea-form-aviso'), findsOneWidget);
    expect(_k('tarea-form-alarma-fija'), findsNothing);
  });

  _prueba('alarma a una hora fija en una tarea sin hora', (tester) async {
    final repo = await _abrir(tester);
    await tester.enterText(_k('tarea-form-titulo'), 'Pagar');
    await _atajo(tester, 'hoy');
    await tester.ensureVisible(_k('tarea-form-alarma-fija'));
    await tester.tap(_k('tarea-form-alarma-fija'));
    await tester.pump();
    // Hora de la alarma sin escribir: no se puede guardar.
    expect(_guardarActivo(tester), isFalse);
    await _escribir(tester, 'tarea-form-hora-alarma', '18:15');
    await tester.ensureVisible(_guardar);
    await tester.tap(_guardar);
    await tester.pumpAndSettle();
    final v = repo.creados.single;
    expect(v.startTime, isNull);
    expect(v.alarmOffsetMinutes, isNull);
    expect(v.alarmTime, 18 * 60 + 15);
  });

  _prueba(
    '23:00 + 120 min avisa de que termina a las 01:00 del día siguiente',
    (tester) async {
      await _abrir(tester);
      await _atajo(tester, 'hoy');
      await _activarHora(tester);
      await _escribir(tester, 'tarea-form-hora', '23:00');
      expect(find.text('Sin duración, es un aviso a esa hora'), findsOneWidget);
      await _elegir(tester, 'tarea-form-duracion', '2 horas');
      expect(
        find.text('Termina a las 01:00 del día siguiente'),
        findsOneWidget,
      );
      // Con 30 minutos acaba el mismo día.
      await _elegir(tester, 'tarea-form-duracion', '30 minutos');
      expect(find.text('Termina a las 23:30'), findsOneWidget);
    },
  );

  _prueba(
    'los cuatro atajos de fecha con la fecha completa debajo (lámina 7)',
    (tester) async {
      await _abrir(tester);
      // Sin fecha por defecto.
      expect(_atajoElegido(tester, 'sin-fecha'), isTrue);
      expect(
        find.text('Sin fecha: la tarea queda en «Sin fecha»'),
        findsOneWidget,
      );

      await _atajo(tester, 'hoy');
      expect(_atajoElegido(tester, 'hoy'), isTrue);
      expect(_atajoElegido(tester, 'sin-fecha'), isFalse);
      expect(find.text('Miércoles, 10 de marzo de 2027'), findsOneWidget);

      await _atajo(tester, 'manana');
      expect(_atajoElegido(tester, 'manana'), isTrue);
      expect(find.text('Jueves, 11 de marzo de 2027'), findsOneWidget);

      await _atajo(tester, 'otro-dia');
      expect(find.byType(DatePickerDialog), findsOneWidget);
      await _elegirEnSelector(tester, 22);
      expect(_atajoElegido(tester, 'otro-dia'), isTrue);
      expect(find.text('Lunes, 22 de marzo de 2027'), findsOneWidget);

      // Cancelar el selector no cambia la fecha.
      await _atajo(tester, 'otro-dia');
      await tester.tap(find.text('Cancelar').last);
      await tester.pumpAndSettle();
      expect(find.text('Lunes, 22 de marzo de 2027'), findsOneWidget);

      await _atajo(tester, 'sin-fecha');
      expect(_atajoElegido(tester, 'sin-fecha'), isTrue);
      expect(
        find.text('Sin fecha: la tarea queda en «Sin fecha»'),
        findsOneWidget,
      );
    },
  );

  _prueba('con hora y duración dice a qué hora termina; sin duración, que es '
      'un aviso (lámina 7)', (tester) async {
    final repo = await _abrir(tester);
    await tester.enterText(_k('tarea-form-titulo'), 'Revisar API del backend');
    await _atajo(tester, 'hoy');
    await _activarHora(tester);
    // Al encender el interruptor propone las 09:00, sin duración.
    expect(find.text('09:00'), findsOneWidget);
    expect(find.text('Sin duración, es un aviso a esa hora'), findsOneWidget);
    await _elegir(tester, 'tarea-form-duracion', '2 horas');
    expect(find.text('Termina a las 11:00'), findsOneWidget);
    await tester.tap(_k('tarea-form-guardar-arriba'));
    await tester.pumpAndSettle();
    final v = repo.creados.single;
    expect(v.scheduledDate, hoy);
    expect(v.startTime, 9 * 60);
    expect(v.durationMinutes, 120);
  });

  _prueba('apagar "Hora de inicio" guarda la tarea sin hora', (tester) async {
    final repo = await _abrir(tester);
    await tester.enterText(_k('tarea-form-titulo'), 'x');
    await _atajo(tester, 'hoy');
    await _activarHora(tester);
    await _elegir(tester, 'tarea-form-duracion', '1 hora');
    await _activarHora(tester); // la apaga
    expect(_k('tarea-form-hora'), findsNothing);
    expect(_k('tarea-form-duracion'), findsNothing);
    await tester.ensureVisible(_guardar);
    await tester.tap(_guardar);
    await tester.pumpAndSettle();
    final v = repo.creados.single;
    expect(v.startTime, isNull);
    expect(v.durationMinutes, isNull);
  });

  _prueba('con la hora encendida y vacía no se puede guardar', (tester) async {
    await _abrir(tester);
    await tester.enterText(_k('tarea-form-titulo'), 'x');
    await _atajo(tester, 'hoy');
    await _activarHora(tester);
    await _escribir(tester, 'tarea-form-hora', '');
    expect(find.text('Escribe la hora como HH:MM'), findsOneWidget);
    expect(_guardarActivo(tester), isFalse);
  });

  _prueba('barra superior: X cierra y Guardar arriba guarda (lámina 7)', (
    tester,
  ) async {
    final repo = await _abrir(tester);
    expect(find.byTooltip('Cerrar'), findsOneWidget);
    final arriba = tester.widget<TextButton>(_k('tarea-form-guardar-arriba'));
    expect(arriba.onPressed, isNull);
    await tester.enterText(_k('tarea-form-titulo'), 'Algo');
    await tester.pump();
    await tester.tap(_k('tarea-form-guardar-arriba'));
    await tester.pumpAndSettle();
    expect(repo.creados, hasLength(1));

    await _abrir(tester);
    await tester.tap(find.byTooltip('Cerrar'));
    await tester.pumpAndSettle();
    expect(find.text('Nueva tarea'), findsNothing);
  });

  _prueba('el título tiene el foco al abrir', (tester) async {
    await _abrir(tester);
    final campo = tester.widget<EditableText>(
      find.descendant(
        of: _k('tarea-form-titulo'),
        matching: find.byType(EditableText),
      ),
    );
    expect(campo.focusNode.hasFocus, isTrue);
  });

  _prueba('el grupo se elige con su icono y su color', (tester) async {
    await _abrir(tester);
    await tester.tap(_k('tarea-form-grupo'));
    await tester.pumpAndSettle();
    expect(find.text('Sin grupo'), findsWidgets);
    expect(find.text('Casa'), findsWidgets);
    expect(find.byIcon(AppIcons.noGroup), findsWidgets);
  });

  _prueba('atajos L–V y S–D marcan los días', (tester) async {
    await _abrir(tester);
    await _elegir(tester, 'tarea-form-repeticion', 'Días de la semana');
    await tester.tap(_k('tarea-form-lv'));
    await tester.pump();
    expect(
      [for (var d = 1; d <= 7; d++) _diaMarcado(tester, d)],
      [true, true, true, true, true, false, false],
    );
    await tester.tap(_k('tarea-form-sd'));
    await tester.pump();
    expect(
      [for (var d = 1; d <= 7; d++) _diaMarcado(tester, d)],
      [false, false, false, false, false, true, true],
    );
    // Sin ningún día no se puede guardar.
    await tester.enterText(_k('tarea-form-titulo'), 'x');
    await tester.tap(_k('tarea-form-dia-6'));
    await tester.tap(_k('tarea-form-dia-7'));
    await tester.pump();
    expect(find.text('Elige al menos un día'), findsOneWidget);
    expect(_guardarActivo(tester), isFalse);
  });

  _prueba('una fecha mal escrita desactiva Guardar y lo explica', (
    tester,
  ) async {
    await _abrir(tester);
    await tester.enterText(_k('tarea-form-titulo'), 'x');
    // Se escribe en "Desde" (los atajos de arriba no admiten fechas imposibles).
    await _elegir(tester, 'tarea-form-repeticion', 'Cada día');
    await _escribir(tester, 'tarea-form-fecha', '31/02/2027');
    expect(find.text('Escribe la fecha como dd/mm/aaaa'), findsOneWidget);
    expect(_guardarActivo(tester), isFalse);
  });

  _prueba('una fecha fuera de 2000-2100 desactiva Guardar y lo explica', (
    tester,
  ) async {
    await _abrir(tester);
    await tester.enterText(_k('tarea-form-titulo'), 'x');
    await _elegir(tester, 'tarea-form-repeticion', 'Cada día');
    const aviso = 'La fecha debe estar entre 2000 y 2100';
    for (final f in ['15/03/1990', '01/01/2101']) {
      await _escribir(tester, 'tarea-form-fecha', f);
      expect(find.text(aviso), findsOneWidget);
      expect(_guardarActivo(tester), isFalse);
    }
    for (final f in ['01/01/2000', '31/12/2100']) {
      await _escribir(tester, 'tarea-form-fecha', f);
      expect(find.text(aviso), findsNothing);
      expect(_guardarActivo(tester), isTrue);
    }
  });

  _prueba('el fin de la repetición fuera de 2000-2100 también se rechaza', (
    tester,
  ) async {
    await _abrir(tester);
    await tester.enterText(_k('tarea-form-titulo'), 'x');
    await _elegir(tester, 'tarea-form-repeticion', 'Días de la semana');
    await tester.tap(_k('tarea-form-lv'));
    await tester.pump();
    await _escribir(tester, 'tarea-form-fin', '01/01/2150');
    expect(find.text('La fecha debe estar entre 2000 y 2100'), findsOneWidget);
    expect(_guardarActivo(tester), isFalse);
  });

  _prueba('el mensaje del repositorio se muestra y no se cierra', (
    tester,
  ) async {
    final repo = await _abrir(tester);
    repo.fallo = TaskValidationException('title', 'Título rechazado');
    await tester.enterText(_k('tarea-form-titulo'), 'x');
    await tester.pump();
    await tester.tap(_guardar);
    await tester.pumpAndSettle();
    expect(find.text('Título rechazado'), findsOneWidget);
    expect(find.text('Nueva tarea'), findsOneWidget);
  });

  _prueba('el error de guardar sale junto a Guardar, no solo bajo el título', (
    tester,
  ) async {
    final repo = await _abrir(tester);
    repo.fallo = TaskValidationException('title', 'Título rechazado');
    await tester.enterText(_k('tarea-form-titulo'), 'x');
    await tester.pump();
    await tester.tap(_guardar);
    await tester.pumpAndSettle();
    final error = find.byKey(const Key('tarea-form-error'));
    expect(error, findsOneWidget);
    expect(
      tester.getTopLeft(error).dy,
      lessThan(tester.getTopLeft(_guardar).dy),
    );
    expect(
      tester.getTopLeft(find.byKey(const Key('tarea-form-notas'))).dy,
      lessThan(tester.getTopLeft(error).dy),
    );
  });

  _prueba(
    '"Otro día" abre el selector en español y lo aceptado queda elegido',
    (tester) async {
      await _abrir(tester);
      await _atajo(tester, 'otro-dia');
      expect(find.byType(DatePickerDialog), findsOneWidget);
      // Parte de hoy (10/03/2027); se acepta tal cual.
      await tester.tap(find.text('Aceptar'));
      await tester.pumpAndSettle();
      expect(find.text('Miércoles, 10 de marzo de 2027'), findsOneWidget);
      expect(_atajoElegido(tester, 'hoy'), isTrue);
    },
  );

  _prueba('el selector de hora rellena el campo con HH:MM en 24 horas', (
    tester,
  ) async {
    await _abrir(tester);
    await _atajo(tester, 'hoy');
    await _activarHora(tester);
    await tester.tap(find.byTooltip('Elegir la hora de inicio'));
    await tester.pumpAndSettle();
    expect(find.byType(TimePickerDialog), findsOneWidget);
    await tester.tap(find.text('Aceptar'));
    await tester.pumpAndSettle();
    expect(find.text('09:00'), findsOneWidget);
  });

  _prueba('editar: prellena los valores y guarda con update', (tester) async {
    final repo = await _abrir(
      tester,
      tarea: LocalTask(
        id: 't1',
        title: 'Reunión',
        groupId: 'g1',
        scheduledDate: '2027-03-12',
        startTime: 10 * 60,
        durationMinutes: 60,
        alarmOffsetMinutes: 15,
        notes: 'Sala 2',
      ),
    );
    expect(find.text('Editar tarea'), findsOneWidget);
    expect(find.text('Reunión'), findsOneWidget);
    expect(find.text('Viernes, 12 de marzo de 2027'), findsOneWidget);
    expect(_atajoElegido(tester, 'otro-dia'), isTrue);
    expect(
      tester.widget<SwitchListTile>(_k('tarea-form-con-hora')).value,
      isTrue,
    );
    expect(find.text('10:00'), findsOneWidget);
    expect(find.text('15 minutos antes (09:45)'), findsOneWidget);
    expect(find.text('Sala 2'), findsOneWidget);
    await tester.enterText(_k('tarea-form-titulo'), 'Reunión con Ana');
    await tester.ensureVisible(_guardar);
    await tester.tap(_guardar);
    await tester.pumpAndSettle();
    final (id, v) = repo.editados.single;
    expect(id, 't1');
    expect(v.title, 'Reunión con Ana');
    expect(v.scheduledDate, LocalDate(2027, 3, 12));
    expect(v.startTime, 600);
    expect(v.durationMinutes, 60);
    expect(v.alarmOffsetMinutes, 15);
    expect(v.groupId, 'g1');
    expect(repo.creados, isEmpty);
  });

  group('parte inferior y selectores (lámina 7, T021)', () {
    _prueba('escenario independiente de US4: Revisar API del backend, hoy a '
        'las 09:00, 2 h, de lunes a viernes, aviso 15 minutos antes', (
      tester,
    ) async {
      final repo = await _abrir(tester);
      await tester.enterText(
        _k('tarea-form-titulo'),
        'Revisar API del backend',
      );
      await _atajo(tester, 'hoy');
      await _activarHora(tester); // propone las 09:00
      await _elegir(tester, 'tarea-form-duracion', '2 horas');
      expect(find.text('Termina a las 11:00'), findsOneWidget);
      await _elegir(tester, 'tarea-form-repeticion', 'Días de la semana');
      // Hoy (miércoles) viene marcado; se marcan los demás de lunes a viernes.
      for (final d in [1, 2, 4, 5]) {
        await tester.ensureVisible(_k('tarea-form-dia-$d'));
        await tester.tap(_k('tarea-form-dia-$d'));
        await tester.pump();
      }
      expect(find.text('De lunes a viernes'), findsOneWidget);
      expect(find.text('09/03/2027'), findsNothing);
      expect(find.text('10/03/2027'), findsOneWidget); // "Desde"
      expect(find.text('Sin fin'), findsOneWidget); // "Hasta (opcional)"
      await _elegir(tester, 'tarea-form-aviso', '15 minutos antes (08:45)');
      expect(find.text('15 minutos antes (08:45)'), findsOneWidget);
      await _escribir(
        tester,
        'tarea-form-notas',
        'Revisar los endpoints de sesiones y los errores 401.',
      );
      await tester.ensureVisible(_guardar);
      await tester.tap(_guardar);
      await tester.pumpAndSettle();
      final v = repo.creados.single;
      expect(v.title, 'Revisar API del backend');
      expect(v.startTime, 9 * 60);
      expect(v.durationMinutes, 120);
      expect(v.recurrenceType, RecurrenceType.weekly);
      expect(v.recurrenceDays, [1, 2, 3, 4, 5]);
      expect(v.recurrenceStartDate, hoy);
      expect(v.recurrenceEndDate, isNull);
      expect(v.scheduledDate, isNull);
      expect(v.alarmOffsetMinutes, 15);
      expect(v.notes, 'Revisar los endpoints de sesiones y los errores 401.');
    });

    _prueba(
      'los círculos dicen su día completo al lector y el resumen cambia',
      (tester) async {
        await _abrir(tester);
        await _elegir(tester, 'tarea-form-repeticion', 'Días de la semana');
        expect(find.bySemanticsLabel('Miércoles'), findsOneWidget);
        expect(find.text('Cada miércoles'), findsOneWidget);
        await tester.tap(_k('tarea-form-dia-1'));
        await tester.tap(_k('tarea-form-dia-5'));
        await tester.pump();
        expect(find.text('Lunes, miércoles y viernes'), findsOneWidget);
        expect(tester.getSize(_k('tarea-form-dia-1')), const Size(48, 48));
      },
    );

    _prueba('mensual del día 31 avisa de los meses cortos', (tester) async {
      await _abrir(tester);
      await _elegir(tester, 'tarea-form-repeticion', 'Cada mes');
      expect(find.text('Cada mes, el día 10'), findsOneWidget);
      await _elegir(tester, 'tarea-form-dia-mes', 'Día 31');
      expect(
        find.text('Cada mes, el día 31. En meses más cortos, el último día'),
        findsOneWidget,
      );
    });

    _prueba('la alarma dice la hora a la que suena, también si es el día '
        'anterior', (tester) async {
      await _abrir(tester);
      await _atajo(tester, 'hoy');
      await _activarHora(tester);
      await _escribir(tester, 'tarea-form-hora', '00:10');
      await _elegir(
        tester,
        'tarea-form-aviso',
        '15 minutos antes (23:55 del día anterior)',
      );
      expect(
        find.text('15 minutos antes (23:55 del día anterior)'),
        findsOneWidget,
      );
      await _elegir(tester, 'tarea-form-aviso', '1 día antes (00:10)');
      expect(find.text('1 día antes (00:10)'), findsOneWidget);
    });

    _prueba('Cancelar y Guardar abajo, del mismo ancho', (tester) async {
      await _abrir(tester);
      final cancelar = _k('tarea-form-cancelar');
      await tester.ensureVisible(cancelar);
      expect(
        tester.getSize(cancelar).width,
        moreOrLessEquals(tester.getSize(_guardar).width),
      );
      expect(tester.getSize(cancelar).height, greaterThanOrEqualTo(48));
      expect(
        tester.getTopLeft(cancelar).dy,
        moreOrLessEquals(tester.getTopLeft(_guardar).dy),
      );
    });

    _prueba('el selector de fecha está en español y la semana empieza en '
        'lunes (FR-012)', (tester) async {
      await _abrir(tester);
      await _atajo(tester, 'otro-dia');
      final dialogo = find.byType(DatePickerDialog);
      expect(find.text('Elige la fecha'), findsOneWidget);
      expect(find.text('Aceptar'), findsOneWidget);
      double x(String letra) => tester
          .getTopLeft(find.descendant(of: dialogo, matching: find.text(letra)))
          .dx;
      // Cabecera L M X J V S D: la "L" es la primera columna y la "D", la última.
      final columnas = ['L', 'M', 'X', 'J', 'V', 'S', 'D'].map(x).toList();
      expect(columnas, [...columnas]..sort());
      // El 1 de marzo de 2027 es lunes: cae en la primera columna.
      final uno = tester
          .getCenter(find.descendant(of: dialogo, matching: find.text('1')))
          .dx;
      final l = tester
          .getCenter(find.descendant(of: dialogo, matching: find.text('L')))
          .dx;
      expect(uno, moreOrLessEquals(l, epsilon: 1));
    });

    _prueba('el selector de hora es un reloj de 24 h sin AM/PM (FR-012)', (
      tester,
    ) async {
      await _abrir(tester);
      await _atajo(tester, 'hoy');
      await _activarHora(tester);
      await tester.tap(find.byTooltip('Elegir la hora de inicio'));
      await tester.pumpAndSettle();
      expect(find.byType(TimePickerDialog), findsOneWidget);
      expect(find.text('Elige la hora de inicio'), findsOneWidget);
      for (final t in ['AM', 'PM', 'a. m.', 'p. m.']) {
        expect(find.text(t), findsNothing);
      }
      // La esfera (dibujada, sin textos) es la de 24 h.
      expect(
        MediaQuery.of(tester.element(find.byType(TimePickerDialog)))
            .alwaysUse24HourFormat,
        isTrue,
      );
      await tester.tap(find.text('Cancelar').last);
      await tester.pumpAndSettle();
    });
  });

  group('aviso de solapamiento (FR-009)', () {
    /// Ocurrencia del 10-3-2027 con 'id', título, hora y duración.
    TaskOccurrence otra(
      String id,
      String titulo,
      int hora, {
      int? duracion,
      LocalDate? dia,
    }) {
      final d = dia ?? hoy;
      final fin = duracion == null ? null : hora + duracion;
      return TaskOccurrence(
        LocalTask(id: id, title: titulo),
        Occurrence(
          taskId: id,
          occurrenceDate: d,
          date: d,
          startTime: hora,
          durationMinutes: duracion,
          endDate: fin == null ? null : d,
          endTime: fin,
          moved: false,
          done: false,
          groupId: null,
        ),
      );
    }

    Future<_Repo> rellenarYGuardar(
      WidgetTester tester, {
      required void Function(_Repo) preparar,
      String hora = '10:30',
      bool conDuracion = true,
      String duracion = '30 minutos',
    }) async {
      final repo = await _abrir(tester);
      preparar(repo);
      await tester.enterText(_k('tarea-form-titulo'), 'Nueva');
      await _atajo(tester, 'hoy');
      await _activarHora(tester);
      await _escribir(tester, 'tarea-form-hora', hora);
      if (conDuracion) {
        await _elegir(tester, 'tarea-form-duracion', duracion);
      }
      await tester.ensureVisible(_guardar);
      await tester.tap(_guardar);
      await tester.pumpAndSettle();
      return repo;
    }

    _prueba('se solapa con otra con duración: avisa y guarda igual', (
      tester,
    ) async {
      final repo = await rellenarYGuardar(
        tester,
        preparar: (r) =>
            r.ocurrencias.add(otra('a', 'Reunión', 600, duracion: 60)),
      );
      expect(find.text('Se solapa con «Reunión»'), findsOneWidget);
      expect(repo.creados, hasLength(1));
      expect(find.text('Nueva tarea'), findsNothing); // el formulario se cerró
    });

    _prueba('una marca sin duración no cuenta', (tester) async {
      final repo = await rellenarYGuardar(
        tester,
        preparar: (r) => r.ocurrencias.add(otra('m', 'Llamar', 10 * 60 + 15)),
      );
      expect(find.textContaining('Se solapa'), findsNothing);
      expect(repo.creados, hasLength(1));
    });

    _prueba('una tarea sin duración no avisa', (tester) async {
      final repo = await rellenarYGuardar(
        tester,
        conDuracion: false,
        preparar: (r) =>
            r.ocurrencias.add(otra('a', 'Reunión', 600, duracion: 60)),
      );
      expect(find.textContaining('Se solapa'), findsNothing);
      expect(repo.creados, hasLength(1));
    });

    _prueba('bloques consecutivos no se solapan', (tester) async {
      await rellenarYGuardar(
        tester,
        hora: '11:00',
        preparar: (r) =>
            r.ocurrencias.add(otra('a', 'Reunión', 600, duracion: 60)),
      );
      expect(find.textContaining('Se solapa'), findsNothing);
    });

    _prueba('varias: las nombra', (tester) async {
      await rellenarYGuardar(
        tester,
        preparar: (r) => r.ocurrencias
          ..add(otra('a', 'Reunión', 600, duracion: 60))
          ..add(otra('b', 'Llamada', 10 * 60 + 15, duracion: 30)),
      );
      expect(find.text('Se solapa con «Reunión» y «Llamada»'), findsOneWidget);
    });

    _prueba('una tarea que cruza la medianoche avisa de lo que hay a primera '
        'hora del día siguiente (PU-27)', (tester) async {
      final repo = await rellenarYGuardar(
        tester,
        hora: '23:00',
        duracion: '2 horas',
        preparar: (r) => r.ocurrencias.add(
          otra('a', 'Madrugador', 30, duracion: 30, dia: hoy.addDays(1)),
        ),
      );
      expect(find.text('Se solapa con «Madrugador»'), findsOneWidget);
      expect(repo.creados, hasLength(1));
    });

    _prueba('lo del día siguiente fuera del tramo que cruza no avisa', (
      tester,
    ) async {
      await rellenarYGuardar(
        tester,
        hora: '23:00',
        duracion: '2 horas', // acaba a las 01:00
        preparar: (r) => r.ocurrencias.add(
          otra('a', 'Tarde', 60, duracion: 30, dia: hoy.addDays(1)),
        ),
      );
      expect(find.textContaining('Se solapa'), findsNothing);
    });

    _prueba('una tarea con borrado pendiente ("Deshacer") no cuenta (PU-27)', (
      tester,
    ) async {
      final repo = await _abrir(tester);
      repo.ocurrencias.add(otra('a', 'Reunión', 600, duracion: 60));
      final borrados = ProviderScope.containerOf(
        tester.element(find.byType(TaskFormScreen)),
      ).read(pendingDeletionsProvider.notifier);
      await borrados.programar(tareas: {'a'}, escribir: () async {});
      await tester.enterText(_k('tarea-form-titulo'), 'Nueva');
      await _atajo(tester, 'hoy');
      await _activarHora(tester);
      await _escribir(tester, 'tarea-form-hora', '10:30');
      await _elegir(tester, 'tarea-form-duracion', '30 minutos');
      await tester.ensureVisible(_guardar);
      await tester.tap(_guardar);
      await tester.pumpAndSettle();
      expect(find.textContaining('Se solapa'), findsNothing);
      expect(repo.creados, hasLength(1));
      await borrados.confirmar();
    });

    _prueba('al editar, la propia tarea no cuenta', (tester) async {
      final repo = await _abrir(
        tester,
        tarea: const LocalTask(
          id: 't1',
          title: 'Reunión',
          scheduledDate: '2027-03-10',
          startTime: 600,
          durationMinutes: 60,
        ),
      );
      repo.ocurrencias.add(otra('t1', 'Reunión', 600, duracion: 60));
      await tester.ensureVisible(_guardar);
      await tester.tap(_guardar);
      await tester.pumpAndSettle();
      expect(repo.editados, hasLength(1));
      expect(find.textContaining('Se solapa'), findsNothing);
    });
  });
}
