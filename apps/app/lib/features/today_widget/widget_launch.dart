// Los enlaces con los que el widget y la notificación abren la app
// (contracts/widget-snapshot.md §4, research R7 de la spec 006). Kotlin lanza
// `MainActivity` con la URI y `home_widget` la entrega aquí.
import 'dart:async';

import 'package:drift/drift.dart' show BooleanExpressionOperators;
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_widget/home_widget.dart';

import '../../core/router.dart';
import '../../data/local/database.dart';
import '../../domain/occurrences/engine.dart';
import '../../domain/occurrences/local_date.dart';
import '../../shared/confirmar_salida.dart';
import '../auth/auth_providers.dart';
import '../schedule/schedule_providers.dart';
import '../tasks/engine_rows.dart';
import '../tasks/task_detail.dart';
import '../tasks/tasks_providers.dart';
import '../tasks/tasks_repository.dart';

/// Lo que pide abrir un enlace.
sealed class LaunchTarget {
  const LaunchTarget();
}

/// El Calendario en hoy.
class TodayTarget extends LaunchTarget {
  const TodayTarget();
}

/// El detalle de una ocurrencia.
class OccurrenceTarget extends LaunchTarget {
  const OccurrenceTarget(this.taskId, this.occurrenceDate);

  final String taskId;

  /// Fecha **original**; si se movió, se ve otro día.
  final LocalDate occurrenceDate;
}

/// El formulario de nueva tarea con [date].
class NewTaskTarget extends LaunchTarget {
  const NewTaskTarget(this.date);

  final LocalDate date;
}

final _uuid = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
  caseSensitive: false,
);

/// `null` para cualquier URI que no sea una de las tres del contrato o que
/// traiga un id o una fecha mal formados.
LaunchTarget? parseLaunchUri(Uri uri) {
  if (uri.scheme != 'taskillo' || uri.path.isNotEmpty) return null;
  try {
    final parametros = uri.queryParameters;
    LocalDate? fecha() {
      final f = parametros['date'];
      return f == null ? null : LocalDate.parse(f);
    }

    switch (uri.host) {
      case 'today':
        return const TodayTarget();
      case 'occurrence':
        final id = parametros['task'];
        final dia = fecha();
        if (id == null || !_uuid.hasMatch(id) || dia == null) return null;
        return OccurrenceTarget(id, dia);
      case 'new-task':
        final dia = fecha();
        return dia == null ? null : NewTaskTarget(dia);
    }
  } on FormatException {
    // Fecha o codificación de la consulta no válidas.
  }
  return null;
}

/// De dónde llegan los enlaces.
abstract interface class WidgetLaunchSource {
  /// La URI con la que se abrió la app, o `null`.
  Future<Uri?> initial();

  /// Los toques con la app viva.
  Stream<Uri?> get clicks;

  /// Plataformas sin widget.
  static const WidgetLaunchSource noop = _NoopWidgetLaunchSource();
}

class _NoopWidgetLaunchSource implements WidgetLaunchSource {
  const _NoopWidgetLaunchSource();

  @override
  Future<Uri?> initial() async => null;

  @override
  Stream<Uri?> get clicks => const Stream.empty();
}

/// Android, con `home_widget`.
class HomeWidgetLaunchSource implements WidgetLaunchSource {
  const HomeWidgetLaunchSource();

  @override
  Future<Uri?> initial() => HomeWidget.initiallyLaunchedFromHomeWidget();

  @override
  Stream<Uri?> get clicks => HomeWidget.widgetClicked;
}

final widgetLaunchSourceProvider = Provider<WidgetLaunchSource>(
  (ref) => !kIsWeb && defaultTargetPlatform == TargetPlatform.android
      ? const HomeWidgetLaunchSource()
      : WidgetLaunchSource.noop,
);

/// Navega con los enlaces del widget. Lo vigila `TaskilloApp`. Mientras carga la
/// sesión, el enlace espera; sin sesión, se descarta.
final widgetLaunchProvider = Provider<void>((ref) {
  final origen = ref.watch(widgetLaunchSourceProvider);
  if (identical(origen, WidgetLaunchSource.noop)) return;

  LaunchTarget? pendiente;
  var vivo = true;

  Future<void> atender() async {
    if (ref.read(sessionProvider) is SessionLoading) return;
    // El router redirige en su propio aviso de la sesión: primero él.
    await Future<void>.value();
    final destino = pendiente;
    pendiente = null;
    if (!vivo || destino == null) return;
    if (ref.read(sessionProvider) is! SessionActive) return;
    try {
      await _abrir(ref, destino);
    } on Object catch (e) {
      // Solo el tipo: nunca datos de tareas.
      debugPrint('widget: no se pudo abrir el enlace (${e.runtimeType})');
    }
  }

  void recibir(Uri? uri) {
    final destino = uri == null ? null : parseLaunchUri(uri);
    if (destino == null) return;
    pendiente = destino;
    unawaited(atender());
  }

  void fallo(Object e) =>
      debugPrint('widget: no se pudo leer el enlace (${e.runtimeType})');

  ref.listen(sessionProvider, (_, _) => unawaited(atender()));
  final toques = origen.clicks.listen(recibir, onError: fallo);
  unawaited(origen.initial().then(recibir, onError: fallo));
  ref.onDispose(() {
    vivo = false;
    unawaited(toques.cancel());
  });
});

Future<void> _abrir(Ref ref, LaunchTarget destino) async {
  final router = ref.read(routerProvider);
  switch (destino) {
    // `go` sustituye las pantallas abiertas sin pasar por `pop`: con un
    // formulario a medias, antes se pregunta como al salir de él.
    case TodayTarget():
      if (!await confirmarSalidaPendiente()) return;
      _mostrarDia(ref, null, null);
      router.go('/');
    case OccurrenceTarget():
      if (!await confirmarSalidaPendiente()) return;
      final (dia, clave) = await _buscar(ref, destino);
      _mostrarDia(ref, dia, clave);
      router.go('/');
    case NewTaskTarget(:final date):
      // Encima de lo que haya: no se pierde un formulario a medias y "atrás"
      // vuelve. En el arranque, lo que hay debajo es el Calendario.
      if (router.routerDelegate.currentConfiguration.uri.path == '/cargando') {
        router.go('/');
      }
      unawaited(
        router.push(
          '/tareas/nueva',
          extra: TaskValues(title: '', scheduledDate: date),
        ),
      );
  }
}

/// El Calendario en [dia] (`null` = hoy) con el detalle [detalle] o ninguno.
void _mostrarDia(Ref ref, LocalDate? dia, OccurrenceKey? detalle) {
  final otro = dia == ref.read(todayProvider)() ? null : dia;
  ref.read(calendarSelectedDayProvider.notifier).select(otro);
  ref.read(calendarAnchorProvider.notifier).set(otro);
  ref
      .read(selectedOccurrenceProvider(DetailDestination.calendar).notifier)
      .select(detalle);
}

/// El día en que se ve la ocurrencia y su clave; sin clave si ya no existe.
Future<(LocalDate, OccurrenceKey?)> _buscar(
  Ref ref,
  OccurrenceTarget destino,
) async {
  final db = ref.read(appDatabaseProvider);
  final movida =
      await (db.select(db.taskExceptions)..where(
            (e) =>
                e.taskId.equals(destino.taskId) &
                e.occurrenceDate.equals('${destino.occurrenceDate}') &
                e.newDate.isNotNull(),
          ))
          .get();
  final dia =
      parseLocalDate(movida.firstOrNull?.newDate) ?? destino.occurrenceDate;
  final delDia = await ref
      .read(tasksRepositoryProvider)
      .watchOccurrences(DateRange(dia, dia), mode: RangeMode.touches)
      .first;
  for (final o in delDia) {
    if (o.task.id == destino.taskId &&
        o.occurrence.occurrenceDate == destino.occurrenceDate) {
      return (dia, occurrenceKeyOf(o));
    }
  }
  return (dia, null);
}
