// Textos de las pantallas sociales (spec 008, T022 a T024).
import 'package:taskillo/data/generated/exports.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/stats/stats_format.dart';

/// Nombre del periodo en la interfaz.
String nombreDePeriodo(RankingPeriod p) => switch (p) {
  RankingPeriod.week => 'Semana',
  RankingPeriod.month => 'Mes',
  RankingPeriod.year => 'Año',
};

/// Rango de un periodo: "14–20 dic", "Diciembre de 2026" o "2026".
String textoDeRango(RankingPeriod p, String from, String to) {
  final LocalDate desde;
  final LocalDate hasta;
  try {
    desde = LocalDate.parse(from);
    hasta = LocalDate.parse(to);
  } on FormatException {
    return '';
  }
  return switch (p) {
    RankingPeriod.week => textoDeSemana((from: desde, to: hasta)),
    RankingPeriod.month => mesYAnio(desde.year, desde.month),
    RankingPeriod.year => '${desde.year}',
  };
}

/// "Sin conexión · actualizado el 16 de diciembre a las 10:05".
String textoDeCaducado(DateTime savedAt) {
  final l = savedAt.toLocal();
  final dia = diaYMes(LocalDate(l.year, l.month, l.day));
  final hora =
      '${l.hour.toString().padLeft(2, '0')}:'
      '${l.minute.toString().padLeft(2, '0')}';
  return 'Sin conexión · actualizado el $dia a las $hora';
}

/// Texto de la racha: "3 días seguidos".
String textoDeRacha(int n) => n == 1 ? '1 día seguido' : '$n días seguidos';
