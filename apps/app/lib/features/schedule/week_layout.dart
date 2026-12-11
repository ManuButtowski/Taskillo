// Lógica pura del Cuadrante semanal (data-model.md "week_layout.dart", research R11).
// Reparte por día con las funciones de `day_layout.dart` (sin cambiar su API) y no
// tiene lógica de recurrencia propia: trabaja sobre las ocurrencias del motor (FR-026).
// No importa Flutter: se prueba sin widgets.
import '../../domain/occurrences/engine.dart';
import '../../domain/occurrences/local_date.dart';
import 'calendar_grid.dart' show weekDays;
import 'day_layout.dart';

/// Los siete días (lunes a domingo) de la semana de [dia].
List<LocalDate> weekOf(LocalDate dia) => weekDays(dia);

/// Lunes y domingo de la semana de [dia]: el único rango que se pide al motor (en
/// modo `touches`, así lo que empezó el domingo anterior y sigue el lunes cuenta).
(LocalDate, LocalDate) weekRange(LocalDate dia) {
  final s = weekOf(dia);
  return (s.first, s.last);
}

/// Lo que se dibuja de un día de la semana: sus tramos con hora (bloques y marcas) y
/// el reparto en columnas de los bloques.
class DayLayout {
  const DayLayout({required this.slices, required this.layout});

  final List<DaySlice> slices;
  final LayoutResult layout;

  /// Tramos sin duración (se dibujan como línea con hora).
  Iterable<DaySlice> get marks => slices.where((s) => s.isMark);
}

/// Reparte [occ] en cada uno de [dias] con `sliceForDay` y `layoutColumns`: lo que
/// cruza la medianoche sale en los dos días si los dos están en [dias]; lo que cae
/// fuera se ignora. Devuelve una entrada por día, en el orden de [dias].
Map<LocalDate, DayLayout> layoutWeek(
  List<Occurrence> occ,
  List<LocalDate> dias, {
  int maxColumns = 2,
}) {
  return {
    for (final d in dias)
      d: () {
        final tramos = <DaySlice>[
          for (final o in occ) ?sliceForDay(o, d),
        ];
        return DayLayout(
          slices: tramos,
          layout: layoutColumns(tramos, maxColumns: maxColumns),
        );
      }(),
  };
}

/// Día (0 = lunes, 6 = domingo) de una posición horizontal [dx] medida desde el
/// borde izquierdo de la primera columna, con columnas de [anchoColumna]. Acotado a
/// 0-6: soltar a la izquierda del lunes es el lunes y más allá del domingo, domingo.
int dayFromDx(double dx, double anchoColumna) {
  if (dx.isNaN || anchoColumna <= 0 || anchoColumna.isNaN) return 0;
  if (dx.isInfinite) return dx > 0 ? 6 : 0;
  final i = (dx / anchoColumna).floor();
  return i < 0 ? 0 : (i > 6 ? 6 : i);
}
