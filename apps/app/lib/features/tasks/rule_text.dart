// Textos de la regla de repetición y de la próxima ocurrencia (research R12, data-model.md).
// Puro: sin Flutter. Lo usan el detalle de tarea, Plantillas y el formulario.
import '../../data/local/database.dart';
import '../../domain/occurrences/engine.dart';
import '../../domain/occurrences/local_date.dart';
import 'engine_rows.dart';

const _dias = [
  'lunes',
  'martes',
  'miércoles',
  'jueves',
  'viernes',
  'sábado',
  'domingo',
];

const _meses = [
  'enero',
  'febrero',
  'marzo',
  'abril',
  'mayo',
  'junio',
  'julio',
  'agosto',
  'septiembre',
  'octubre',
  'noviembre',
  'diciembre',
];

String _mayuscula(String s) =>
    s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';

/// "Cada día", "De lunes a viernes", "Lunes, miércoles y viernes", "Cada sábado",
/// "Fines de semana", "Cada mes, el día 15". Cadena vacía si la tarea no se repite.
String describeRule(LocalTask t) {
  final tipo = parseRecurrenceType(t.recurrenceType);
  final dias = parseRecurrenceDays(t.recurrenceDays) ?? const <int>[];
  switch (tipo) {
    case null:
      return '';
    case RecurrenceType.daily:
      return 'Cada día';
    case RecurrenceType.monthly:
      return dias.isEmpty ? 'Cada mes' : 'Cada mes, el día ${dias.first}';
    case RecurrenceType.weekly:
      final orden = {...dias}.toList()..sort();
      if (orden.length == 7) return 'Cada día';
      if (_iguales(orden, const [1, 2, 3, 4, 5])) return 'De lunes a viernes';
      if (_iguales(orden, const [6, 7])) return 'Fines de semana';
      if (orden.isEmpty) return 'Cada semana';
      if (orden.length == 1) return 'Cada ${_dias[orden.first - 1]}';
      final nombres = [for (final d in orden) _dias[d - 1]];
      final inicio = nombres.sublist(0, nombres.length - 1).join(', ');
      return _mayuscula('$inicio y ${nombres.last}');
  }
}

bool _iguales(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// Nota de las mensuales del día 29, 30 o 31 (el motor usa el último día en meses cortos).
String? shortMonthNote(LocalTask t) {
  if (parseRecurrenceType(t.recurrenceType) != RecurrenceType.monthly) {
    return null;
  }
  final dias = parseRecurrenceDays(t.recurrenceDays) ?? const <int>[];
  if (dias.isEmpty || dias.first < 29) return null;
  return 'En meses más cortos, el último día';
}

/// Fecha efectiva de la próxima ocurrencia **pendiente** desde [hoy] (incluido), con el
/// motor existente, las [exceptions] de la tarea (`SKIP` la quita, `MOVE` la lleva a su
/// fecha nueva) y sus [completions]: las ya completadas se saltan (decisión del Director
/// del 2026-12-10: con la de hoy hecha, la próxima es la siguiente).
/// `null` si no hay ninguna en [horizon] días (regla terminada o puntual pasada, hecha o
/// sin fecha).
LocalDate? nextOccurrence(
  LocalTask t,
  LocalDate hoy, {
  List<LocalTaskException> exceptions = const [],
  List<LocalTaskCompletion> completions = const [],
  int horizon = 400,
}) => nextPendingOccurrence(
  engineTaskOf(t),
  hoy,
  exceptions: [for (final e in exceptions) engineExceptionOf(e)],
  completions: [for (final c in completions) engineCompletionOf(c)],
  horizon: horizon,
)?.date;

/// Como [nextOccurrence], pero con las entradas del motor y devolviendo la ocurrencia
/// entera: Plantillas (T022) usa `date` para "Próxima" y `occurrenceDate` (la fecha
/// original, distinta si se movió) para anclar la edición de "esta y las siguientes".
/// Las excepciones y completados de otras tareas se ignoran.
Occurrence? nextPendingOccurrence(
  EngineTask t,
  LocalDate hoy, {
  List<EngineException> exceptions = const [],
  List<EngineCompletion> completions = const [],
  int horizon = 400,
}) {
  final lista = occurrences(
    EngineInput(
      tasks: [t],
      exceptions: [
        for (final e in exceptions)
          if (e.taskId == t.id) e,
      ],
      completions: [
        for (final c in completions)
          if (c.taskId == t.id) c,
      ],
    ),
    DateRange(hoy, hoy.addDays(horizon)),
    RangeMode.belongs,
  );
  for (final o in lista) {
    if (!o.done) return o;
  }
  return null;
}

/// "hoy", "mañana, jueves 10", "sábado 12", en otro mes "lunes 4 de enero" y, a 12 meses
/// o más, con año ("miércoles 8 de diciembre de 2027"), para no confundirla con este mes.
String describeNext(LocalDate fecha, LocalDate hoy) {
  if (fecha == hoy) return 'hoy';
  final meses = (fecha.year - hoy.year) * 12 + fecha.month - hoy.month;
  final mes = meses == 0 ? '' : ' de ${_meses[fecha.month - 1]}';
  final anio = meses >= 12 ? ' de ${fecha.year}' : '';
  final dia = '${_dias[fecha.isoWeekday - 1]} ${fecha.day}$mes$anio';
  return fecha == hoy.addDays(1) ? 'mañana, $dia' : dia;
}
