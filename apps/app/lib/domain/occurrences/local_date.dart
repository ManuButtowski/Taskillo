// Fecha de reloj sin zona horaria (data-model.md "Motor de ocurrencias"): año, mes y día, con la
// aritmética sobre días desde 1970-01-01 calculados en UTC, que no tiene cambios de hora.

/// Fecha de calendario sin hora ni zona. Se escribe y se lee como `YYYY-MM-DD`.
class LocalDate implements Comparable<LocalDate> {
  LocalDate(this.year, this.month, this.day) {
    if (month < 1 || month > 12 || day < 1 || day > daysInMonth(year, month)) {
      throw ArgumentError('Fecha inexistente: $year-$month-$day');
    }
  }

  /// Fecha desde `YYYY-MM-DD`; [FormatException] si el formato o la fecha no son válidos.
  factory LocalDate.parse(String s) {
    final m = _iso.firstMatch(s);
    if (m == null) throw FormatException('Fecha no válida (YYYY-MM-DD): $s');
    final y = int.parse(m[1]!), mo = int.parse(m[2]!), d = int.parse(m[3]!);
    if (mo < 1 || mo > 12 || d < 1 || d > daysInMonth(y, mo)) {
      throw FormatException('Fecha inexistente: $s');
    }
    return LocalDate(y, mo, d);
  }

  /// Fecha a [days] días de 1970-01-01.
  factory LocalDate.fromEpochDay(int days) {
    final dt = DateTime.fromMillisecondsSinceEpoch(
      days * _msPerDay,
      isUtc: true,
    );
    return LocalDate(dt.year, dt.month, dt.day);
  }

  static final _iso = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');
  static const _msPerDay = 86400000;

  final int year;
  final int month;
  final int day;

  static bool isLeapYear(int year) =>
      year % 4 == 0 && (year % 100 != 0 || year % 400 == 0);

  static int daysInMonth(int year, int month) => switch (month) {
    2 => isLeapYear(year) ? 29 : 28,
    4 || 6 || 9 || 11 => 30,
    _ => 31,
  };

  /// Días desde 1970-01-01 (negativo antes).
  int get epochDay =>
      DateTime.utc(year, month, day).millisecondsSinceEpoch ~/ _msPerDay;

  LocalDate addDays(int days) => LocalDate.fromEpochDay(epochDay + days);

  /// Día ISO de la semana: lunes = 1 … domingo = 7.
  int get isoWeekday => DateTime.utc(year, month, day).weekday;

  int get lastDayOfMonth => daysInMonth(year, month);

  @override
  int compareTo(LocalDate other) => epochDay - other.epochDay;

  @override
  bool operator ==(Object other) =>
      other is LocalDate &&
      other.year == year &&
      other.month == month &&
      other.day == day;

  @override
  int get hashCode => Object.hash(year, month, day);

  @override
  String toString() =>
      '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}-'
      '${day.toString().padLeft(2, '0')}';
}
