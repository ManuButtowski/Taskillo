// Textos de las estadísticas (spec 007, research R12): copas, rangos de semana y nombres de mes
// en español. Sin lógica de datos.
import '../../domain/occurrences/local_date.dart';
import '../schedule/day_screen.dart' show nombresDeMes;
import 'stats_queries.dart';

/// "1 copa", "4 copas".
String textoDeCopas(int n) => n == 1 ? '1 copa' : '$n copas';

/// "1 completada", "5 completadas".
String textoDeCompletadas(int n) => n == 1 ? '1 completada' : '$n completadas';

/// "1 día", "12 días".
String textoDeDias(int n) => n == 1 ? '1 día' : '$n días';

const _mesesCortos = [
  'ene',
  'feb',
  'mar',
  'abr',
  'may',
  'jun',
  'jul',
  'ago',
  'sep',
  'oct',
  'nov',
  'dic',
];

/// Mes abreviado a tres letras (1 a 12).
String mesCorto(int month) => _mesesCortos[month - 1];

/// "diciembre" (1 a 12).
String nombreDeMes(int month) => nombresDeMes[month - 1];

/// "Diciembre de 2026".
String mesYAnio(int year, int month) {
  final m = nombreDeMes(month);
  return '${m[0].toUpperCase()}${m.substring(1)} de $year';
}

/// "15 de diciembre".
String diaYMes(LocalDate d) => '${d.day} de ${nombreDeMes(d.month)}';

/// Rango de una semana en la vista mensual: "1–6 dic", o "28 dic – 3 ene" si
/// cruza de mes (no ocurre en la vista mensual, que recorta al mes).
String textoDeSemana(DateRange r) {
  if (r.from == r.to) return '${r.from.day} ${mesCorto(r.from.month)}';
  if (r.from.month == r.to.month) {
    return '${r.from.day}–${r.to.day} ${mesCorto(r.to.month)}';
  }
  return '${r.from.day} ${mesCorto(r.from.month)} – '
      '${r.to.day} ${mesCorto(r.to.month)}';
}
