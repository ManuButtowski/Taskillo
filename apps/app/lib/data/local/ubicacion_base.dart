import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Ruta de `taskillo.sqlite` para `driftDatabase`. Solo Windows cambia de
/// sitio (Documentos suele sincronizarla OneDrive, que bloquea SQLite con WAL);
/// el resto de plataformas conserva la ubicación por defecto de drift.
Future<String> rutaBaseLocal() async {
  final docs = await getApplicationDocumentsDirectory();
  if (!Platform.isWindows) return p.join(docs.path, 'taskillo.sqlite');
  final soporte = await getApplicationSupportDirectory();
  return migrarBaseLocal(nombre: 'taskillo', antiguo: docs, nuevo: soporte);
}

/// El principal va el último: su presencia en el destino marca la migración
/// como terminada.
const _sufijos = ['-wal', '-shm', ''];

Future<void> _copiarFichero(File origen, String destino) async {
  await origen.copy(destino);
}

Future<void> _borrarFichero(File f) => f.delete();

/// Mueve la base local de [antiguo] (Documentos) a [nuevo] (soporte de la app)
/// una sola vez y devuelve la ruta del fichero que hay que abrir.
///
/// - Si ya existe la base nueva con datos, no se toca nada (nunca se pisa); si
///   pesa 0 bytes (y no hay `-wal` con contenido) se trata como inexistente.
/// - Si no hay base antigua, se usa la ruta nueva.
/// - Se copian `-wal`, `-shm` y el principal con nombre temporal y se renombran
///   con el principal el último. Si algo falla se borran los temporales y lo
///   renombrado, el origen queda intacto y se abre la ruta antigua (se
///   reintenta en el siguiente arranque).
/// - El origen se borra solo tras completar la copia; un fallo al borrarlo no
///   invalida la migración (el destino ya existe y no se vuelve a copiar).
Future<String> migrarBaseLocal({
  required String nombre,
  required Directory antiguo,
  required Directory nuevo,
  Future<void> Function(File origen, String destino)? copiar,
  Future<void> Function(File)? borrar,
}) async {
  final rutaNueva = p.join(nuevo.path, '$nombre.sqlite');
  final rutaAntigua = p.join(antiguo.path, '$nombre.sqlite');
  final copia = copiar ?? _copiarFichero;
  final borra = borrar ?? _borrarFichero;

  if (File(rutaNueva).existsSync()) {
    if (!_destinoVacio(rutaNueva)) return rutaNueva;
    if (!File(rutaAntigua).existsSync()) return rutaNueva;
    // Destino de 0 bytes (sin -wal con datos): un arranque anterior lo creó
    // vacío. No hay nada que perder; se trata como inexistente.
    try {
      for (final s in _sufijos) {
        final d = File('$rutaNueva$s');
        if (d.existsSync()) d.deleteSync();
      }
    } catch (_) {
      return rutaAntigua;
    }
  }
  if (!File(rutaAntigua).existsSync()) return rutaNueva;

  final pendientes = <String>[]; // destinos con temporal o ya renombrados
  try {
    await nuevo.create(recursive: true);
    final destinos = <String>[];
    for (final s in _sufijos) {
      final origen = File('$rutaAntigua$s');
      if (!origen.existsSync()) continue;
      final destino = '$rutaNueva$s';
      pendientes.add(destino);
      await copia(origen, '$destino.migrando');
      destinos.add(destino);
    }
    for (final destino in destinos) {
      await File('$destino.migrando').rename(destino);
    }
  } catch (_) {
    for (final destino in pendientes) {
      for (final ruta in ['$destino.migrando', destino]) {
        try {
          final fichero = File(ruta);
          if (fichero.existsSync()) fichero.deleteSync();
        } catch (_) {}
      }
    }
    return rutaAntigua;
  }

  for (final s in _sufijos) {
    final origen = File('$rutaAntigua$s');
    try {
      if (origen.existsSync()) await borra(origen);
    } catch (_) {}
  }
  return rutaNueva;
}

/// El principal pesa 0 bytes y no hay `-wal` con contenido (en modo WAL los
/// datos confirmados pueden estar solo en el `-wal`).
bool _destinoVacio(String rutaNueva) {
  if (File(rutaNueva).lengthSync() != 0) return false;
  final wal = File('$rutaNueva-wal');
  return !wal.existsSync() || wal.lengthSync() == 0;
}
