/// Aritmética de fechas `YYYY-MM-DD` sin reloj: todo parte de la fecha de hoy
/// que recibe el parser. Usa `DateTime.utc` solo como calendario.
library;

final RegExp _ymd = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');

DateTime? parseYmd(String s) {
  final m = _ymd.firstMatch(s);
  if (m == null) return null;
  final y = int.parse(m.group(1)!);
  final mo = int.parse(m.group(2)!);
  final d = int.parse(m.group(3)!);
  final dt = DateTime.utc(y, mo, d);
  return dt.year == y && dt.month == mo && dt.day == d ? dt : null;
}

String formatYmd(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime addDays(DateTime d, int n) => DateTime.utc(d.year, d.month, d.day + n);

int daysInMonth(int year, int month) => DateTime.utc(year, month + 1, 0).day;

/// Día más alto que admite el mes en algún año (febrero, 29).
int maxDaysInMonth(int month) =>
    const [31, 29, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31][month - 1];

bool isValidDate(int y, int m, int d) {
  if (m < 1 || m > 12 || d < 1) return false;
  return d <= daysInMonth(y, m);
}

/// Primer día `d` de mes desde [today] incluido; los meses sin ese día se
/// saltan («el 31»).
DateTime? nextDayOfMonth(DateTime today, int d) {
  if (d < 1 || d > 31) return null;
  for (var k = 0; k < 24; k++) {
    final first = DateTime.utc(today.year, today.month + k, 1);
    if (d > daysInMonth(first.year, first.month)) continue;
    final cand = DateTime.utc(first.year, first.month, d);
    if (!cand.isBefore(today)) return cand;
  }
  return null;
}

/// Primer `d/m` desde [today] incluido (la próxima vez que cae). `null` si
/// esa fecha no existe en ningún año (31 de febrero).
DateTime? nextDayMonth(DateTime today, int d, int m) {
  if (m < 1 || m > 12 || d < 1 || d > maxDaysInMonth(m)) return null;
  for (var y = today.year; y <= today.year + 8; y++) {
    if (!isValidDate(y, m, d)) continue;
    final cand = DateTime.utc(y, m, d);
    if (!cand.isBefore(today)) return cand;
  }
  return null;
}

/// Lunes (1) a domingo (7).
int weekdayOf(DateTime d) => d.weekday;

/// [d] más [n] meses, el mismo día; si el mes no lo tiene, su último día
/// (31 de enero + 1 mes = 28 de febrero).
DateTime addMonths(DateTime d, int n) {
  final first = DateTime.utc(d.year, d.month + n, 1);
  final last = daysInMonth(first.year, first.month);
  return DateTime.utc(first.year, first.month, d.day > last ? last : d.day);
}
