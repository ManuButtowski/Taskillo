import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:taskillo/data/local/ubicacion_base.dart';

void main() {
  late Directory raiz;
  late Directory antiguo;
  late Directory nuevo;

  setUp(() {
    raiz = Directory.systemTemp.createTempSync('ubicacion_base_');
    antiguo = Directory(p.join(raiz.path, 'Documents'))..createSync();
    nuevo = Directory(p.join(raiz.path, 'Soporte', 'taskillo'));
  });
  tearDown(() => raiz.deleteSync(recursive: true));

  File f(Directory d, String sufijo) =>
      File(p.join(d.path, 'taskillo.sqlite$sufijo'));

  void escribir(Directory d, String sufijo, String texto) {
    d.createSync(recursive: true);
    f(d, sufijo).writeAsStringSync(texto);
  }

  test('hay base antigua: mueve fichero, -wal y -shm y borra el origen', () async {
    escribir(antiguo, '', 'main');
    escribir(antiguo, '-wal', 'wal');
    escribir(antiguo, '-shm', 'shm');

    final ruta = await migrarBaseLocal(
      nombre: 'taskillo',
      antiguo: antiguo,
      nuevo: nuevo,
    );

    expect(ruta, f(nuevo, '').path);
    expect(f(nuevo, '').readAsStringSync(), 'main');
    expect(f(nuevo, '-wal').readAsStringSync(), 'wal');
    expect(f(nuevo, '-shm').readAsStringSync(), 'shm');
    expect(f(antiguo, '').existsSync(), isFalse);
    expect(f(antiguo, '-wal').existsSync(), isFalse);
    expect(f(antiguo, '-shm').existsSync(), isFalse);
  });

  test('hay base antigua sin -wal ni -shm: mueve solo el fichero', () async {
    escribir(antiguo, '', 'main');

    final ruta = await migrarBaseLocal(
      nombre: 'taskillo',
      antiguo: antiguo,
      nuevo: nuevo,
    );

    expect(ruta, f(nuevo, '').path);
    expect(f(nuevo, '').readAsStringSync(), 'main');
    expect(f(nuevo, '-wal').existsSync(), isFalse);
    expect(f(antiguo, '').existsSync(), isFalse);
  });

  test('no hay base antigua: devuelve la ruta nueva sin crear nada', () async {
    final ruta = await migrarBaseLocal(
      nombre: 'taskillo',
      antiguo: antiguo,
      nuevo: nuevo,
    );

    expect(ruta, f(nuevo, '').path);
    expect(f(nuevo, '').existsSync(), isFalse);
  });

  test('ya hay base nueva: no la pisa y deja el origen intacto', () async {
    escribir(antiguo, '', 'vieja');
    escribir(nuevo, '', 'nueva');

    final ruta = await migrarBaseLocal(
      nombre: 'taskillo',
      antiguo: antiguo,
      nuevo: nuevo,
    );

    expect(ruta, f(nuevo, '').path);
    expect(f(nuevo, '').readAsStringSync(), 'nueva');
    expect(f(antiguo, '').readAsStringSync(), 'vieja');
  });

  test('la copia falla a medias: conserva el origen, limpia el destino y '
      'sigue usando la ruta antigua', () async {
    escribir(antiguo, '', 'main');
    escribir(antiguo, '-wal', 'wal');
    var llamadas = 0;

    final ruta = await migrarBaseLocal(
      nombre: 'taskillo',
      antiguo: antiguo,
      nuevo: nuevo,
      copiar: (origen, destino) async {
        llamadas++;
        if (llamadas == 2) throw const FileSystemException('disco lleno');
        await origen.copy(destino);
      },
    );

    expect(ruta, f(antiguo, '').path);
    expect(f(antiguo, '').readAsStringSync(), 'main');
    expect(f(antiguo, '-wal').readAsStringSync(), 'wal');
    expect(f(nuevo, '').existsSync(), isFalse);
    expect(
      nuevo.existsSync() ? nuevo.listSync() : <FileSystemEntity>[],
      isEmpty,
    );
  });

  test('si no se puede borrar el origen, la migración vale igualmente', () async {
    escribir(antiguo, '', 'main');

    final ruta = await migrarBaseLocal(
      nombre: 'taskillo',
      antiguo: antiguo,
      nuevo: nuevo,
      borrar: (_) async => throw const FileSystemException('bloqueado'),
    );

    expect(ruta, f(nuevo, '').path);
    expect(f(nuevo, '').readAsStringSync(), 'main');
  });

  test('destino de 0 bytes y hay origen: se trata como inexistente y migra', () async {
    escribir(antiguo, '', 'main');
    escribir(nuevo, '', '');

    final ruta = await migrarBaseLocal(
      nombre: 'taskillo',
      antiguo: antiguo,
      nuevo: nuevo,
    );

    expect(ruta, f(nuevo, '').path);
    expect(f(nuevo, '').readAsStringSync(), 'main');
    expect(f(antiguo, '').existsSync(), isFalse);
  });

  test('destino de 0 bytes sin origen: no toca nada', () async {
    escribir(nuevo, '', '');

    final ruta = await migrarBaseLocal(
      nombre: 'taskillo',
      antiguo: antiguo,
      nuevo: nuevo,
    );

    expect(ruta, f(nuevo, '').path);
    expect(f(nuevo, '').existsSync(), isTrue);
  });

  test('destino de 0 bytes pero con -wal con datos: no se pisa', () async {
    escribir(antiguo, '', 'vieja');
    escribir(nuevo, '', '');
    escribir(nuevo, '-wal', 'datos');

    final ruta = await migrarBaseLocal(
      nombre: 'taskillo',
      antiguo: antiguo,
      nuevo: nuevo,
    );

    expect(ruta, f(nuevo, '').path);
    expect(f(nuevo, '-wal').readAsStringSync(), 'datos');
    expect(f(antiguo, '').readAsStringSync(), 'vieja');
  });
}
