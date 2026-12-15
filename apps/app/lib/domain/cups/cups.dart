// Copas en la app (spec 007, research R1, R2 y R5). Dart puro: sin Flutter ni base de datos.
//
// El servidor decide las copas; esto solo **estima** las de los completados que aún no ha visto
// (copa provisional) con la misma regla que `cups_recompute_day`, y fija el día de copas
// provisional. Nunca se sube: el `push` y el `pull` lo sustituyen por los valores del servidor.
// Los casos compartidos `packages/contrato/casos/copas.json` lo vigilan (principio VIII).
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../occurrences/local_date.dart';

/// Un completado para el reparto: id, instante y si está desmarcado.
class CupRow {
  const CupRow({
    required this.id,
    required this.completedAtMs,
    this.deleted = false,
  });

  final String id;

  /// `completedAt` en ms desde epoch UTC.
  final int completedAtMs;

  /// Desmarcado (borrado lógico): nunca vale copa.
  final bool deleted;
}

/// Reparte las copas de **un** día de copas (R1): los [cap] primeros
/// completados vivos por `(completedAt, id)` valen 1 y el resto 0; los
/// borrados valen 0. El desempate por id compara el texto en minúsculas, que
/// es el orden de `uuid` de PostgreSQL. No depende del orden de [rows].
Map<String, int> allocateCups(Iterable<CupRow> rows, int cap) {
  if (cap < 0) throw ArgumentError.value(cap, 'cap', 'no puede ser negativo');
  final vivos = rows.where((r) => !r.deleted).toList()
    ..sort((a, b) {
      final porHora = a.completedAtMs.compareTo(b.completedAtMs);
      return porHora != 0
          ? porHora
          : a.id.toLowerCase().compareTo(b.id.toLowerCase());
    });
  final conCopa = {for (final r in vivos.take(cap)) r.id};
  return {for (final r in rows) r.id: conCopa.contains(r.id) ? 1 : 0};
}

/// Día de copas (R2): la fecha de [instant] en la zona IANA [timeZone]. Un día
/// de 23 o 25 horas sigue siendo una sola fecha. Lanza si la zona no existe
/// (la app la filtra antes con `knownTimeZone`). Carga, si nadie lo ha hecho,
/// la base completa de zonas, con los enlaces, como `initTimeZones`.
LocalDate localCupDate(DateTime instant, String timeZone) {
  if (!tz.timeZoneDatabase.isInitialized) tzdata.initializeTimeZones();
  final t = tz.TZDateTime.from(instant, tz.getLocation(timeZone));
  return LocalDate(t.year, t.month, t.day);
}
