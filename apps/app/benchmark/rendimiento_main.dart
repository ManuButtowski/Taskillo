// Banco de rendimiento de la 004 (T015). No forma parte de la app: es un punto de entrada
// aparte que monta las pantallas reales con una base temporal en un fichero (abierta en
// segundo plano como la de la app; nunca toca la base de verdad), las llena de datos y
// cronometra. Se ejecuta en perfil, en Windows o en un emulador o móvil Android:
//
//   flutter run -d windows --profile -t benchmark/rendimiento_main.dart
//
// Escribe líneas `BENCH|...` en la salida y termina el proceso. No usa la red.
import 'dart:async';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:task_parser/task_parser.dart';
import 'package:taskillo/alarms/time_zones.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/domain/occurrences/engine.dart' show RecurrenceType;
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/groups/groups_providers.dart';
import 'package:taskillo/features/groups/groups_screen.dart';
import 'package:taskillo/features/schedule/calendar_grid.dart';
import 'package:taskillo/features/schedule/calendar_screen.dart';
import 'package:taskillo/features/schedule/day_screen.dart';
import 'package:taskillo/features/schedule/schedule_providers.dart';
import 'package:taskillo/features/tasks/task_detail.dart';
import 'package:taskillo/features/tasks/tasks_providers.dart';
import 'package:taskillo/features/tasks/tasks_repository.dart';

final _tiempos = <FrameTiming>[];
int _fotogramas = 0;
late ProviderContainer _contenedor;

// ignore: avoid_print
void _p(String linea) => print('BENCH|$linea');

Future<void> _fotograma() => WidgetsBinding.instance.endOfFrame;

final _pantalla = ValueNotifier<Widget>(const SizedBox.shrink());

/// Raíz con un `ProviderScope` de verdad, como la app: el contenedor creado a mano y
/// pasado a `UncontrolledProviderScope` no recibe el `vsync` de Riverpod y retrasa las
/// notificaciones de los proveedores hasta varios segundos.
class _Raiz extends StatelessWidget {
  const _Raiz(this.overrides);

  final List<Override> overrides;

  @override
  Widget build(BuildContext context) => ProviderScope(
    overrides: overrides,
    child: Builder(
      builder: (contexto) {
        _contenedor = ProviderScope.containerOf(contexto);
        return ValueListenableBuilder<Widget>(
          valueListenable: _pantalla,
          builder: (_, pantalla, _) =>
              MaterialApp(key: UniqueKey(), home: pantalla),
        );
      },
    ),
  );
}

/// Monta [pantalla] desde cero (descarta lo anterior).
Future<void> _montar(Widget pantalla) async {
  _pantalla.value = const SizedBox.shrink();
  await _fotograma();
  _pantalla.value = pantalla;
}

bool _hay(bool Function(Widget) prueba) {
  var encontrado = false;
  void visita(Element e) {
    if (encontrado) return;
    if (prueba(e.widget)) {
      encontrado = true;
      return;
    }
    e.visitChildren(visita);
  }

  WidgetsBinding.instance.rootElement?.visitChildren(visita);
  return encontrado;
}

bool _claveEmpieza(Widget w, String prefijo) {
  final k = w.key;
  return k is ValueKey && '${k.value}'.startsWith(prefijo);
}

/// Espera, fotograma a fotograma, a que se cumpla [prueba]; devuelve los ms.
Future<double> _hasta(bool Function() prueba, Stopwatch reloj) async {
  while (!prueba()) {
    await _fotograma();
    if (reloj.elapsed > const Duration(seconds: 20)) {
      throw StateError('Tiempo agotado esperando la pantalla.');
    }
  }
  return reloj.elapsedMicroseconds / 1000;
}

double _percentil(List<double> ordenada, double p) {
  if (ordenada.isEmpty) return double.nan;
  final i = ((ordenada.length - 1) * p).round();
  return ordenada[i];
}

String _f(double v) => v.toStringAsFixed(1);

void _resumenDeTiempos(String nombre, List<FrameTiming> t) {
  if (t.isEmpty) {
    _p('$nombre|fotogramas=0');
    return;
  }
  List<double> ms(Duration Function(FrameTiming) f) =>
      [for (final x in t) f(x).inMicroseconds / 1000]..sort();
  final total = ms((x) => x.totalSpan);
  final build = ms((x) => x.buildDuration);
  final raster = ms((x) => x.rasterDuration);
  // Espera desde el vsync hasta empezar el fotograma: el hilo de interfaz
  // ocupado con trabajo fuera de build (consultas, motor).
  final espera = ms((x) => x.vsyncOverhead);
  int sobre(List<double> l) => l.where((v) => v > 16.7).length;
  _p(
    '$nombre|fotogramas=${t.length}'
    '|total p50=${_f(_percentil(total, .5))} p90=${_f(_percentil(total, .9))} '
    'p99=${_f(_percentil(total, .99))} max=${_f(total.last)} ms'
    '|build p50=${_f(_percentil(build, .5))} max=${_f(build.last)} ms'
    '|raster p50=${_f(_percentil(raster, .5))} max=${_f(raster.last)} ms'
    '|espera p50=${_f(_percentil(espera, .5))} max=${_f(espera.last)} ms'
    '|>16,7 ms: total=${sobre(total)} build=${sobre(build)} raster=${sobre(raster)}',
  );
}

void _resumenDeMedidas(String nombre, List<double> m) {
  final o = [...m]..sort();
  _p(
    '$nombre|n=${m.length}|valores=${m.map(_f).join(' ')} ms'
    '|mediana=${_f(_percentil(o, .5))} max=${_f(o.last)}',
  );
}

Future<List<FrameTiming>> _recogerTiempos(
  Future<void> Function() cuerpo,
) async {
  await Future<void>.delayed(const Duration(milliseconds: 400));
  _tiempos.clear();
  await cuerpo();
  // Los tiempos de motor llegan por lotes.
  await Future<void>.delayed(const Duration(milliseconds: 600));
  return [..._tiempos];
}

Future<void> _sembrar(TasksRepository repo, LocalDate hoy) async {
  final grupos = _contenedor.read(groupsRepositoryProvider);
  const colores = ['#2F6FEB', '#E8590C', '#2B8A3E', '#9C36B5', '#C2255C'];
  final ids = <String>[];
  for (var i = 0; i < colores.length; i++) {
    ids.add((await grupos.create(name: 'Grupo $i', colorHex: colores[i])).id);
  }
  final desde = hoy.addDays(-60);
  // 50 recurrentes: 20 diarias, 20 semanales y 10 mensuales, con hora y duración
  // repartidas a lo largo del día (el cuadrante de hoy tiene solapes).
  for (var i = 0; i < 50; i++) {
    final tipo = i < 20
        ? RecurrenceType.daily
        : i < 40
        ? RecurrenceType.weekly
        : RecurrenceType.monthly;
    await repo.create(
      TaskValues(
        title: 'Recurrente $i',
        groupId: ids[i % ids.length],
        startTime: (7 * 60) + (i * 17) % (14 * 60),
        durationMinutes: [30, 45, 60, 90][i % 4],
        recurrenceType: tipo,
        recurrenceDays: switch (tipo) {
          RecurrenceType.daily => null,
          RecurrenceType.weekly => [1 + i % 7, 1 + (i + 3) % 7],
          RecurrenceType.monthly => [1 + i % 28],
        },
        recurrenceStartDate: desde,
      ),
    );
  }
  // 15 puntuales de hoy (la mitad sin hora) y 5 sin fecha.
  for (var i = 0; i < 15; i++) {
    await repo.create(
      TaskValues(
        title: 'Hoy $i',
        groupId: ids[i % ids.length],
        scheduledDate: hoy,
        startTime: i.isEven ? 8 * 60 + i * 40 : null,
        durationMinutes: i.isEven ? 60 : null,
      ),
    );
  }
  for (var i = 0; i < 5; i++) {
    await repo.create(TaskValues(title: 'Sin fecha $i'));
  }
}

Element? _primero(
  bool Function(Widget) prueba, [
  bool Function(Widget)? salta,
]) {
  Element? r;
  void visita(Element e) {
    if (r != null) return;
    if (prueba(e.widget) && (salta == null || !salta(e.widget))) {
      r = e;
      return;
    }
    e.visitChildren(visita);
  }

  WidgetsBinding.instance.rootElement?.visitChildren(visita);
  return r;
}

int _marcadas() {
  var n = 0;
  void visita(Element e) {
    final w = e.widget;
    if (w is Checkbox && w.value == true) n++;
    e.visitChildren(visita);
  }

  WidgetsBinding.instance.rootElement?.visitChildren(visita);
  return n;
}

Future<void> main() async {
  final arranque = Stopwatch()..start();
  WidgetsFlutterBinding.ensureInitialized();
  initTimeZones();
  SchedulerBinding.instance.addTimingsCallback(_tiempos.addAll);
  SchedulerBinding.instance.addPersistentFrameCallback((_) => _fotogramas++);
  final carpeta = Directory.systemTemp.createTempSync('taskillo_bench_');
  final db = AppDatabase(
    NativeDatabase.createInBackground(File('${carpeta.path}/bench.sqlite')),
  );
  runApp(
    _Raiz([
      appDatabaseProvider.overrideWithValue(db),
      onLocalChangeProvider.overrideWithValue(() {}),
      userTimeZoneProvider.overrideWithValue('Europe/Madrid'),
    ]),
  );
  await _fotograma();
  final hoy = _contenedor.read(todayProvider)();
  // Arranque: de main() al primer fotograma (base abierta en segundo plano,
  // zonas horarias y ProviderScope, como la app).
  final primerFotograma = arranque.elapsedMicroseconds / 1000;
  try {
    _p(
      'modo|perfil=${const bool.fromEnvironment('dart.vm.profile')} '
      'release=${const bool.fromEnvironment('dart.vm.product')}|so=${Platform.operatingSystemVersion}',
    );
    _p('arranque-primer-fotograma|${_f(primerFotograma)} ms');
    final sw = Stopwatch()..start();
    await _sembrar(_contenedor.read(tasksRepositoryProvider), hoy);
    _p(
      'siembra|50 recurrentes, 15 de hoy, 5 sin fecha, 5 grupos|${sw.elapsedMilliseconds} ms',
    );

    // A. Tiempo hasta ver la lista del día.
    final lista = <double>[];
    for (var i = 0; i < 5; i++) {
      _pantalla.value = const SizedBox.shrink();
      await _fotograma();
      await Future<void>.delayed(const Duration(milliseconds: 300));
      final reloj = Stopwatch()..start();
      _pantalla.value = const CalendarScreen();
      lista.add(
        await _hasta(
          () => _hay((w) => _claveEmpieza(w, 'fila-') && w is! Container),
          reloj,
        ),
      );
    }
    _resumenDeMedidas(
      'A-lista-de-hoy (montar hasta fotograma con filas)',
      lista,
    );

    // B. Completar: del cambio de la casilla (el mismo manejador que el toque) a
    // la casilla marcada en pantalla, sin forzar fotogramas.
    final completar = <double>[];
    final hastaProveedor = <double>[];
    final fotogramasB = <int>[];
    for (var i = 0; i < 5; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 400));
      final antes = _marcadas();
      final casilla = _primero((w) => w is Checkbox && w.value == false)!;
      final reloj = Stopwatch()..start();
      double? tProveedor;
      final sub = _contenedor.listen(dayOccurrencesProvider(hoy), (_, n) {
        if (tProveedor == null &&
            (n.value?.where((o) => o.occurrence.done).length ?? 0) > antes) {
          tProveedor = reloj.elapsedMicroseconds / 1000;
        }
      });
      final f0 = _fotogramas;
      (casilla.widget as Checkbox).onChanged!(true);
      while (_marcadas() == antes &&
          reloj.elapsed < const Duration(seconds: 8)) {
        await Future<void>.delayed(const Duration(milliseconds: 1));
      }
      completar.add(reloj.elapsedMicroseconds / 1000);
      hastaProveedor.add(tProveedor ?? double.nan);
      fotogramasB.add(_fotogramas - f0);
      sub.close();
    }
    _resumenDeMedidas(
      'B-completar (cambio de casilla hasta casilla marcada en pantalla)',
      completar,
    );
    _resumenDeMedidas(
      'B-completar-hasta-proveedor (la lista ya tiene el dato)',
      hastaProveedor,
    );
    _p('B-fotogramas-por-completar|${fotogramasB.join(' ')}');

    // C. Mes con 50 recurrentes.
    await _montar(const CalendarScreen());
    var reloj = Stopwatch()..start();
    final primeraCarga = await _hasta(
      () => _hay((w) => _claveEmpieza(w, 'punto-')),
      reloj,
    );
    _p('C-mes-primera-carga|${_f(primeraCarga)} ms');
    final cambios = <double>[];
    var mesTiempos = await _recogerTiempos(() async {
      var ancla = hoy;
      for (var i = 0; i < 24; i++) {
        ancla = addMonths(ancla, 1);
        reloj = Stopwatch()..start();
        _contenedor.read(calendarAnchorProvider.notifier).set(ancla);
        cambios.add(
          await _hasta(
            () =>
                _contenedor.read(calendarDataProvider).hasValue &&
                _hay((w) => _claveEmpieza(w, 'punto-')),
            reloj,
          ),
        );
        await _fotograma();
      }
    });
    _resumenDeMedidas('C-mes-cambio-de-mes (24 saltos)', cambios);
    _resumenDeTiempos('C-mes-fotogramas-durante-los-saltos', mesTiempos);
    final modos = <double>[];
    mesTiempos = await _recogerTiempos(() async {
      for (var i = 0; i < 10; i++) {
        reloj = Stopwatch()..start();
        _contenedor
            .read(calendarModeProvider.notifier)
            .set(i.isEven ? CalendarMode.week : CalendarMode.month);
        await _fotograma();
        modos.add(
          await _hasta(
            () => _contenedor.read(calendarDataProvider).hasValue,
            reloj,
          ),
        );
        await _fotograma();
      }
    });
    _resumenDeMedidas('C-mes-semana-cambio-de-modo (10)', modos);
    _resumenDeTiempos('C-mes-semana-fotogramas', mesTiempos);
    _contenedor.read(calendarModeProvider.notifier).set(CalendarMode.month);
    _contenedor.read(calendarAnchorProvider.notifier).set(null);

    // D. Desplazamiento del cuadrante.
    await _montar(const DayScreen());
    reloj = Stopwatch()..start();
    final cuadrante = await _hasta(
      () => _hay((w) => _claveEmpieza(w, 'bloque-')),
      reloj,
    );
    _p('D-cuadrante-primera-carga|${_f(cuadrante)} ms');
    final bloques = <String>{};
    void cuenta(Element e) {
      if (_claveEmpieza(e.widget, 'bloque-')) bloques.add('${e.widget.key}');
      e.visitChildren(cuenta);
    }

    WidgetsBinding.instance.rootElement?.visitChildren(cuenta);
    _p('D-cuadrante-bloques-construidos|${bloques.length}');
    final scroll = _primero(
      (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
    );
    final posicion = (scroll as StatefulElement).state as ScrollableState;
    final tiemposCuadrante = await _recogerTiempos(() async {
      for (var i = 0; i < 3; i++) {
        await posicion.position.animateTo(
          posicion.position.maxScrollExtent,
          duration: const Duration(seconds: 3),
          curve: Curves.linear,
        );
        await posicion.position.animateTo(
          0,
          duration: const Duration(seconds: 3),
          curve: Curves.linear,
        );
      }
    });
    _resumenDeTiempos(
      'D-cuadrante-desplazamiento (6 pasadas de 3 s)',
      tiemposCuadrante,
    );

    // F. Cuadrante en Semana con 50 recurrentes (T032 de la 005): primera
    // carga, cambio de semana (las flechas) y de modo Día/Semana, con los
    // fotogramas de cada serie.
    _contenedor.read(scheduleModeProvider.notifier).set(ScheduleMode.week);
    await _montar(const DayScreen());
    reloj = Stopwatch()..start();
    final semana = await _hasta(
      () => _hay(
        (w) => _claveEmpieza(w, 'bloque-') && '${w.key}'.contains('-$hoy'),
      ),
      reloj,
    );
    _p('F-semana-primera-carga|${_f(semana)} ms');
    final saltos = <double>[];
    final tiemposSemana = await _recogerTiempos(() async {
      var dia = hoy;
      for (var i = 0; i < 12; i++) {
        dia = dia.addDays(i < 6 ? 7 : -7);
        reloj = Stopwatch()..start();
        _contenedor.read(selectedDayProvider.notifier).select(dia);
        await _fotograma();
        saltos.add(
          await _hasta(
            () => _hay(
              (w) =>
                  _claveEmpieza(w, 'bloque-') && '${w.key}'.contains('-$dia'),
            ),
            reloj,
          ),
        );
        await _fotograma();
      }
    });
    _resumenDeMedidas('F-semana-cambio-de-semana (12 saltos)', saltos);
    _resumenDeTiempos('F-semana-fotogramas-de-los-saltos', tiemposSemana);
    _contenedor.read(selectedDayProvider.notifier).select(null);
    final modosCuadrante = <double>[];
    final tiemposModos = await _recogerTiempos(() async {
      for (var i = 0; i < 10; i++) {
        reloj = Stopwatch()..start();
        _contenedor
            .read(scheduleModeProvider.notifier)
            .set(i.isEven ? ScheduleMode.day : ScheduleMode.week);
        await _fotograma();
        modosCuadrante.add(
          await _hasta(() => _hay((w) => _claveEmpieza(w, 'bloque-')), reloj),
        );
        await _fotograma();
      }
    });
    _resumenDeMedidas('F-cuadrante-cambio-de-modo (10)', modosCuadrante);
    _resumenDeTiempos('F-cuadrante-fotogramas-de-los-modos', tiemposModos);
    _contenedor.read(scheduleModeProvider.notifier).set(ScheduleMode.day);

    // G. Abrir el detalle desde el Calendario (lo mismo que tocar una fila):
    // de elegir la ocurrencia al fotograma con el detalle.
    await _montar(const CalendarScreen());
    await _hasta(
      () => _hay((w) => _claveEmpieza(w, 'fila-') && w is! Container),
      Stopwatch()..start(),
    );
    final ocurrencias = _contenedor.read(dayOccurrencesProvider(hoy)).value!;
    final detalle = <double>[];
    final tiemposDetalle = await _recogerTiempos(() async {
      for (var i = 0; i < 5; i++) {
        final elegida = _contenedor.read(
          selectedOccurrenceProvider(DetailDestination.calendar).notifier,
        );
        reloj = Stopwatch()..start();
        elegida.select(occurrenceKeyOf(ocurrencias[i % ocurrencias.length]));
        detalle.add(
          await _hasta(
            () => _hay((w) => _claveEmpieza(w, 'detalle-tarea')),
            reloj,
          ),
        );
        elegida.select(null);
        await _fotograma();
        await _fotograma();
      }
    });
    _resumenDeMedidas(
      'G-abrir-detalle (elegir hasta fotograma con él)',
      detalle,
    );
    _resumenDeTiempos('G-detalle-fotogramas', tiemposDetalle);
    // E. SC-004 de la 002: crear un grupo hasta el primer fotograma con él.
    await _montar(const GroupsScreen());
    await _hasta(
      () => _hay((w) => w is Text && (w.data ?? '').startsWith('Grupo 0')),
      Stopwatch()..start(),
    );
    final grupo = <double>[];
    for (var i = 0; i < 5; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 300));
      final nombre = 'Prueba de rendimiento $i';
      reloj = Stopwatch()..start();
      await _contenedor
          .read(groupsRepositoryProvider)
          .create(name: nombre, colorHex: '#2F6FEB');
      grupo.add(
        await _hasta(() => _hay((w) => w is Text && w.data == nombre), reloj),
      );
    }
    _resumenDeMedidas(
      'E-crear-grupo (escritura hasta fotograma con el grupo)',
      grupo,
    );

    // H. Parser del asistente (spec 010, SC-003): interpretar 500 caracteres
    // debe tardar menos de 16 ms en un móvil de gama media. Se mide la primera
    // llamada (la más lenta: nada está caliente) y el régimen. Sin pantalla.
    final grupos = [
      for (var i = 0; i < 20; i++)
        ParserGroup(id: 'g$i', name: 'Grupo número $i'),
    ];
    final frase =
        'los lunes y jueves de 9 a 9:30 pesas en Gimnasio con alarma 10 min antes ';
    final corta = 'mañana a las 18:00 llamar a Ana en Casa';
    final larga = (frase * 8).substring(0, 500);
    String? huella;
    double medir(String texto) {
      final r = Stopwatch()..start();
      final t = parseTask(
        texto,
        today: '2026-12-22',
        nowMinutes: 600,
        groups: grupos,
      );
      huella = t.title; // Que el resultado se use.
      return r.elapsedMicroseconds / 1000;
    }

    _p('H-parser-primera-llamada-500-caracteres|${_f(medir(larga))} ms');
    _p('H-parser-primera-llamada-frase-corta|${_f(medir(corta))} ms');
    final largas = [for (var i = 0; i < 50; i++) medir(larga)];
    final cortas = [for (var i = 0; i < 50; i++) medir(corta)];
    _resumenDeMedidas('H-parser-500-caracteres (50 llamadas)', largas);
    _resumenDeMedidas('H-parser-frase-corta (50 llamadas)', cortas);
    _p('H-parser-comprobacion|${huella?.length ?? 0}');
    _p('fin|ok');
  } on Object catch (e, s) {
    _p('error|$e|$s');
  }
  await Future<void>.delayed(const Duration(milliseconds: 500));
  await db.close();
  try {
    carpeta.deleteSync(recursive: true);
  } on Object {
    // Fichero temporal: si no se puede borrar, lo limpia el sistema.
  }
  exit(0);
}
