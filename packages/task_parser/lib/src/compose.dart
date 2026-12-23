import 'dart:math';

import 'calendar.dart';
import 'dates.dart';
import 'duration.dart';
import 'hours.dart';
import 'models.dart';
import 'recurrence.dart';
import 'text.dart';

/// Cuándo es la tarea: fecha, hora, duración y repetición resueltas juntas
/// (G1 a G4), con los tramos de texto que han acabado en un campo.
class When {
  const When({
    this.date,
    this.startMinute,
    this.alternativeStartMinute,
    this.durationMinutes,
    this.recurrence,
    this.used = const [],
    this.issues = const {},
  });

  final String? date;
  final int? startMinute;
  final int? alternativeStartMinute;
  final int? durationMinutes;
  final ParsedRecurrence? recurrence;
  final List<Span> used;
  final Set<ParseIssue> issues;
}

final RegExp _delDia = RegExp(
  r'\s+del\s+(?:dia\s+)?(\d{1,2})(?![\d/:.-]|[a-z0-9]|\s+al\s)',
);

/// «antes del viernes»: la fecha es el viernes, pero «antes» no cabe en ningún
/// campo y el texto se queda entero.
final RegExp _plazoAntes = RegExp(r'(?:antes|despues)\s+del?\s+$');
final RegExp _cifra = RegExp(r'\d');
final RegExp _cadaFranja = RegExp(
  r'^(?:cada|todas\s+las)\s+(?:manana|tarde|noche|madrugada)s?$',
);

bool _cumple(ParsedRecurrenceType tipo, List<int> dias, DateTime d) =>
    switch (tipo) {
      ParsedRecurrenceType.daily => true,
      ParsedRecurrenceType.weekly => dias.contains(weekdayOf(d)),
      // 29 a 31: el último día en los meses cortos, como el motor.
      ParsedRecurrenceType.monthly =>
        d.day == min(dias.single, daysInMonth(d.year, d.month)),
    };

/// La regla corrida un día («los viernes a las 12 de la noche» son los sábados
/// a las 00:00). `null` si no se puede escribir como regla del motor: el día
/// después del 28, 29 o 30 cambia según el mes.
List<int>? _diaSiguiente(ParsedRecurrenceType tipo, List<int> dias) =>
    switch (tipo) {
      ParsedRecurrenceType.daily => dias,
      ParsedRecurrenceType.weekly =>
        dias.map((d) => d % 7 + 1).toList()..sort(),
      ParsedRecurrenceType.monthly =>
        dias.single == 31
            ? const [1]
            : (dias.single <= 27 ? [dias.single + 1] : null),
    };

DateTime _primera(ParsedRecurrenceType tipo, List<int> dias, DateTime desde) {
  var d = desde;
  while (!_cumple(tipo, dias, d)) {
    d = addDays(d, 1);
  }
  return d;
}

When resolveWhen(
  String norm, {
  required String today,
  required int nowMinutes,
  List<Span> ocupados = const [],
}) {
  final hoy = parseYmd(today);
  if (hoy == null) return const When();
  final fechas = findDates(norm, today);
  final scan = findRecurrence(norm, hoy);
  final hora = findHour(
    norm,
    nowMinutes,
    ocupados: [
      ...ocupados,
      for (final f in fechas)
        if (f.withMonth) f.span,
    ],
  );

  final rep = scan.match;
  if (rep != null) {
    final r = _repetida(norm, hoy, nowMinutes, fechas, rep, hora, ocupados);
    if (r != null) return r;
  }

  // Sin repetición (o no admitida): una sola fecha.
  final avisos = <ParseIssue>{};
  final usados = <Span>[];
  final intocables = [for (final u in scan.unsupported) u.span];
  DateTime? dicha;
  var inexistente = false;
  if (rep != null) {
    // No se puede escribir como regla del motor (mensual 28 a 30 de noche,
    // «cada mes el lunes»): solo la primera fecha.
    avisos.add(ParseIssue.unsupportedRecurrence);
    if (rep.days != null) dicha = _primera(rep.type, rep.days!, hoy);
    intocables.addAll(rep.spans);
  }
  if (scan.unsupported.isNotEmpty) {
    avisos.add(ParseIssue.unsupportedRecurrence);
  }
  final conHoraRelativa = hora != null && hora.relative;
  if (dicha == null && !conHoraRelativa) {
    for (final u in scan.unsupported) {
      dicha ??= u.date;
    }
    if (dicha == null) {
      for (final f in fechas) {
        if (f.bound == DateBound.until || f.monthly) continue;
        avisos.addAll(f.issues);
        inexistente = f.date == null;
        if (f.date != null) {
          dicha = parseYmd(f.date!);
          final antes = norm.substring(max(0, f.span.start - 16), f.span.start);
          if (!f.keepText &&
              !_plazoAntes.hasMatch(antes) &&
              !intocables.any(f.span.overlaps)) {
            usados.add(f.span);
          }
        }
        break;
      }
    }
    // «a las 9 del 27»
    if (dicha == null && !inexistente && hora != null) {
      final fin = hora.spans.first.end;
      final m = _delDia.matchAsPrefix(norm, fin);
      dicha = m == null ? null : nextDayOfMonth(hoy, int.parse(m.group(1)!));
      if (dicha != null) usados.add(Span(fin, m!.end));
    }
  }

  // Con una fecha que no existe, la hora no puede inventar otra: se queda en
  // el título.
  if (hora == null || inexistente) {
    return When(
      date: dicha == null ? null : formatYmd(dicha),
      used: usados,
      issues: avisos,
    );
  }
  DateTime fecha;
  if (conHoraRelativa) {
    fecha = addDays(hoy, hora.dayShift);
  } else if (dicha != null) {
    fecha = addDays(dicha, hora.dayShift);
  } else if (hora.saysToday && hora.dayShift == 0) {
    fecha = hoy;
  } else {
    fecha = hora.minute >= nowMinutes ? hoy : addDays(hoy, 1);
  }
  usados.addAll(hora.spans);
  if (hora.ambiguous) avisos.add(ParseIssue.ambiguousHour);
  final duracion = _duracion(norm, hora, [
    ...ocupados,
    ...usados,
    ...intocables,
  ]);
  return When(
    date: formatYmd(fecha),
    startMinute: hora.minute,
    alternativeStartMinute: hora.alternativeMinute,
    durationMinutes: duracion?.minutes,
    used: [...usados, ?duracion?.span],
    issues: avisos,
  );
}

/// Duración: la del tramo (sin texto propio) o la dicha aparte.
({int minutes, Span? span})? _duracion(
  String norm,
  HourResult hora,
  List<Span> ocupados,
) {
  if (hora.durationMinutes != null) {
    return (minutes: hora.durationMinutes!, span: null);
  }
  final d = findDuration(norm, ocupados);
  return d == null ? null : (minutes: d.minutes, span: d.span);
}

/// La repetición con su inicio y su fin; `null` si la hora la corre a un día
/// que el motor no sabe repetir.
When? _repetida(
  String norm,
  DateTime hoy,
  int nowMinutes,
  List<DateMatch> fechas,
  RecurrenceMatch rep,
  HourResult? hora,
  List<Span> ocupados,
) {
  final avisos = <ParseIssue>{};
  final usados = <Span>[
    for (final s in rep.spans)
      // «cada noche» sin hora: la franja no cabe en ningún campo.
      if (hora != null || !_cadaFranja.hasMatch(norm.substring(s.start, s.end)))
        s,
  ];
  bool libre(Span s) => !rep.spans.any(s.overlaps);

  DateMatch? desde, hasta, dicha;
  for (final f in fechas) {
    if (!libre(f.span) || f.monthly || f.keepText) continue;
    switch (f.bound) {
      case DateBound.from:
        desde ??= f;
      case DateBound.until:
        hasta ??= f;
      case DateBound.none:
        dicha ??= f;
    }
  }

  var limite = hoy;
  void noAntesDe(DateMatch? f) {
    if (f == null) return;
    avisos.addAll(f.issues);
    if (f.date == null) return;
    usados.add(f.span);
    final d = parseYmd(f.date!)!;
    if (d.isAfter(limite)) limite = d;
  }

  var dias = rep.days;
  noAntesDe(desde);
  if (dias == null) {
    // «cada mes el lunes» no es «cada mes el 28».
    if (rep.type == ParsedRecurrenceType.monthly &&
        dicha?.weekday != null &&
        !norm.substring(dicha!.span.start, dicha.span.end).contains(_cifra)) {
      return null;
    }
    noAntesDe(dicha);
    final base = parseYmd(dicha?.date ?? desde?.date ?? formatYmd(hoy))!;
    dias = [
      rep.type == ParsedRecurrenceType.weekly ? weekdayOf(base) : base.day,
    ];
  }

  // La noche cae en el día siguiente al dicho; «en 2 horas» ya es exacta.
  final corre = hora != null && !hora.relative ? hora.dayShift : 0;
  if (corre > 0) {
    final corridos = _diaSiguiente(rep.type, dias);
    if (corridos == null) return null;
    dias = corridos;
    if (limite.isAfter(hoy)) limite = addDays(limite, corre);
  }
  if (hora != null && limite == hoy && hora.minute < nowMinutes) {
    limite = addDays(hoy, 1);
  }
  final inicio = _primera(rep.type, dias, limite);

  String? fin;
  if (hasta != null) {
    avisos.addAll(hasta.issues);
    if (hasta.date != null) {
      final d = addDays(parseYmd(hasta.date!)!, corre);
      // Un final anterior al inicio no deja ninguna vez: se queda en el título.
      if (!d.isBefore(inicio)) {
        fin = formatYmd(d);
        usados.add(hasta.span);
      }
    }
  }

  ({int minutes, Span? span})? duracion;
  if (hora != null) {
    usados.addAll(hora.spans);
    if (hora.ambiguous) avisos.add(ParseIssue.ambiguousHour);
    duracion = _duracion(norm, hora, [...ocupados, ...usados]);
  }
  return When(
    startMinute: hora?.minute,
    alternativeStartMinute: hora?.alternativeMinute,
    durationMinutes: duracion?.minutes,
    recurrence: ParsedRecurrence(
      type: rep.type,
      days: dias,
      start: formatYmd(inicio),
      end: fin,
    ),
    used: [...usados, ?duracion?.span],
    issues: avisos,
  );
}
