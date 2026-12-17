// Enlace de invitación (spec 008, T020; research R7; data-model.md "Token de invitación
// pendiente"): `parseInviteToken` acepta el enlace completo de este servidor con el token en el
// fragmento o el token suelto (`^[A-Za-z0-9_-]{43}$`) y devuelve `null` con cualquier otra cosa.
import 'package:flutter_test/flutter_test.dart';
import 'package:taskillo/features/social/invite_link.dart';

const _t = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJ012-_xy'; // 43

void main() {
  final origen = Uri.parse('https://taskillo.test');

  String? parse(String s) => parseInviteToken(s, origin: origen);

  test('el token de ejemplo tiene 43 caracteres', () => expect(_t.length, 43));

  group('acepta', () {
    for (final (nombre, texto) in [
      ('token suelto', _t),
      ('enlace completo', 'https://taskillo.test/invitacion#$_t'),
      (
        'con espacios y saltos alrededor',
        '  \n https://taskillo.test/invitacion#$_t \t',
      ),
      ('token suelto con espacios', '  $_t  '),
      ('barra final en la ruta', 'https://taskillo.test/invitacion/#$_t'),
      ('host en mayúsculas', 'https://TASKILLO.test/invitacion#$_t'),
    ]) {
      test(nombre, () => expect(parse(texto), _t));
    }

    test('el puerto y el esquema del origen (desarrollo)', () {
      expect(
        parseInviteToken(
          'http://localhost:3000/invitacion#$_t',
          origin: Uri.parse('http://localhost:3000'),
        ),
        _t,
      );
    });
  });

  group('rechaza', () {
    for (final (nombre, texto) in [
      ('vacío', ''),
      ('token corto', _t.substring(1)),
      ('token largo', '${_t}a'),
      ('carácter no válido', '${_t.substring(1)}='),
      ('carácter no válido (+)', '${_t.substring(1)}+'),
      ('espacio dentro', '${_t.substring(0, 20)} ${_t.substring(21)}'),
      ('enlace de otro host', 'https://malo.test/invitacion#$_t'),
      ('subdominio del host', 'https://x.taskillo.test/invitacion#$_t'),
      ('otro esquema', 'http://taskillo.test/invitacion#$_t'),
      // QA del bloque 4, hallazgo 1: mismo puerto (443) y otro esquema; solo
      // lo rechaza la comprobación del esquema.
      ('otro esquema con el mismo puerto', 'http://taskillo.test:443/invitacion#$_t'),
      ('otro puerto', 'https://taskillo.test:8443/invitacion#$_t'),
      ('otra ruta', 'https://taskillo.test/otra#$_t'),
      ('token en la ruta', 'https://taskillo.test/invitacion/$_t'),
      ('token en la consulta', 'https://taskillo.test/invitacion?token=$_t'),
      // QA de cierre, hallazgo 5: con fragmento válido, solo lo rechaza la
      // comprobación de la consulta.
      ('consulta y fragmento a la vez', 'https://taskillo.test/invitacion?x=1#$_t'),
      ('sin token', 'https://taskillo.test/invitacion#'),
      ('fragmento con más cosas', 'https://taskillo.test/invitacion#$_t&x=1'),
      ('con usuario en la URL', 'https://ana@taskillo.test/invitacion#$_t'),
      ('esquema propio', 'taskillo://invitacion#$_t'),
      ('texto cualquiera', 'hola, únete a Taskillo'),
    ]) {
      test(nombre, () => expect(parse(texto), isNull));
    }
  });

  group('invitación pendiente (en memoria)', () {
    test('se guarda, avisa y se consume una sola vez', () async {
      final p = PendingInvite();
      addTearDown(p.dispose);
      var avisos = 0;
      p.addListener(() => avisos++);

      p.hold(_t);
      expect(p.hasToken, isTrue);
      await Future<void>.delayed(Duration.zero);
      expect(avisos, 1);

      expect(p.take(), _t);
      expect(p.take(), isNull);
      expect(p.hasToken, isFalse);
    });
  });
}
