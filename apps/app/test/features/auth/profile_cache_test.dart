// Copia local del perfil (spec 008, T004): el `User` del contrato gana
// `socialEnabled` y `shareSchedule`. Una copia guardada por una versión
// anterior de la app no los lleva y no debe descartarse (se perdería el perfil
// sin red y las tareas de segundo plano creerían que no hay sesión): se lee con
// los dos ajustes apagados, el valor más privado, hasta el siguiente GET /me.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taskillo/data/generated/exports.dart';
import 'package:taskillo/features/auth/profile_cache.dart';

void main() {
  const clave = 'perfil_usuario';

  test('una copia anterior a la spec 008 se lee con lo social y compartir apagados', () async {
    SharedPreferences.setMockInitialValues({
      clave: jsonEncode({
        'id': 'u1',
        'email': 'ana@ejemplo.com',
        'username': 'ana',
        'displayName': 'Ana',
        'timezone': 'Pacific/Pago_Pago',
      }),
    });
    final cache = SharedPreferencesProfileCache(await SharedPreferences.getInstance());
    final user = await cache.read();
    expect(user, isNotNull);
    expect(user!.id, 'u1');
    expect(user.timezone, 'Pacific/Pago_Pago');
    expect(user.socialEnabled, isFalse);
    expect(user.shareSchedule, isFalse);
  });

  test('una copia anterior a la spec 009 se lee con photosEnabled apagado', () async {
    SharedPreferences.setMockInitialValues({
      clave: jsonEncode({
        'id': 'u1',
        'email': 'ana@ejemplo.com',
        'username': 'ana',
        'displayName': 'Ana',
        'timezone': 'Europe/Madrid',
        'socialEnabled': true,
        'shareSchedule': true,
      }),
    });
    final cache = SharedPreferencesProfileCache(await SharedPreferences.getInstance());
    final user = await cache.read();
    expect(user, isNotNull);
    expect(user!.socialEnabled, isTrue);
    expect(user.photosEnabled, isFalse);
  });

  test('los valores guardados mandan sobre los de por defecto (ida y vuelta)', () async {
    SharedPreferences.setMockInitialValues({});
    final cache = SharedPreferencesProfileCache(await SharedPreferences.getInstance());
    await cache.write(User.fromJson({
      'id': 'u1',
      'email': 'ana@ejemplo.com',
      'username': 'ana',
      'displayName': 'Ana',
      'timezone': 'Europe/Madrid',
      'socialEnabled': true,
      'shareSchedule': true,
      'photosEnabled': false,
    }));
    final user = await cache.read();
    expect(user!.socialEnabled, isTrue);
    expect(user.shareSchedule, isTrue);
  });

  test('una copia corrupta se sigue descartando', () async {
    SharedPreferences.setMockInitialValues({clave: '{"id": 1}'});
    final prefs = await SharedPreferences.getInstance();
    final cache = SharedPreferencesProfileCache(prefs);
    expect(await cache.read(), isNull);
    expect(prefs.getString(clave), isNull);
  });
}
