import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:taskillo/core/api_client.dart';
import 'package:taskillo/core/fallo_de_red.dart';
import 'package:taskillo/core/token_store.dart';
import 'package:taskillo/data/generated/exports.dart';
import 'package:uuid/uuid.dart';
import 'package:taskillo/push/push_store.dart';

import 'device_info.dart';
import 'profile_cache.dart';

/// Error de la API o de red, listo para mostrar. La interfaz decide por
/// [code], nunca por [message].
class AuthException implements Exception {
  const AuthException(this.code, this.message, {this.status});

  /// Código de la API (`invalid_code`, `username_taken`...), `network` o
  /// `unknown`.
  final String code;
  final String message;
  final int? status;

  @override
  String toString() => 'AuthException($code)';
}

class AuthRepository {
  AuthRepository({
    required this.dio,
    required this.tokens,
    required this.cache,
    required this.device,
    required this.push,
    String Function()? newDeviceId,
    this._hayRed,
    this.pendingRevocation,
    this.clearGamification,
    this.clearSocial,
  }) : _newDeviceId = newDeviceId ?? (() => const Uuid().v7());

  final Dio dio;
  final TokenStore tokens;
  final ProfileCache cache;
  final DeviceInfoProvider device;

  /// El registro de avisos sigue a la sesión: el dispositivo de cada inicio y
  /// su olvido al terminar (spec 006, research R12).
  final PushStore push;
  final String Function() _newDeviceId;

  /// Comprobación de la red del dispositivo para distinguir "sin red" de
  /// "el servidor no responde". Sin ella, todo fallo sin respuesta es `network`.
  final Future<bool> Function()? _hayRed;

  /// Refresh token de un cierre de sesión que no llegó al servidor, hasta que
  /// [revocarPendiente] lo cierra allí. Sin él (tests, otros motores), no se
  /// guarda nada.
  final RefreshTokenStorage? pendingRevocation;

  /// Borra la copia local de los ajustes de gamificación (spec 007), con el
  /// perfil al terminar la sesión. Sin ella (tests, otros motores), no se toca.
  final Future<void> Function()? clearGamification;

  /// Borra la copia social (spec 008, research R6), con el perfil al terminar
  /// la sesión. Sin ella (tests, otros motores), no se toca.
  final Future<void> Function()? clearSocial;

  Future<void>? _revocando;

  static final _publica = Options(extra: {extraPublica: true});

  /// Pide el correo de recuperación de contraseña (la respuesta es siempre la
  /// misma, exista o no la cuenta).
  Future<void> requestPasswordReset(String email) => _llamar(() async {
        await dio.post<Object?>(
          '/auth/forgot-password',
          data: ForgotPasswordRequest(email: email).toJson(),
          options: _publica,
        );
      });

  /// Paso 1 del registro: pide el código por correo.
  Future<void> requestRegistrationCode(String email) => _llamar(() async {
        await dio.post<Object?>(
          '/auth/register',
          data: RegisterRequest(email: email).toJson(),
          options: _publica,
        );
      });

  /// Paso 2: completa el registro con el código e inicia la sesión.
  Future<User> completeRegistration({
    required String email,
    required String code,
    required String username,
    required String displayName,
    required String password,
  }) async {
    final d = await device.describe();
    return _conReintentoDeDispositivo('/auth/register/complete', (id) {
      return RegisterCompleteRequest(
        email: email,
        code: code,
        username: username,
        displayName: displayName,
        password: password,
        timezone: d.timezone,
        device: Device(id: id, platform: d.platform, name: d.name),
      ).toJson();
    });
  }

  Future<User> login({required String email, required String password}) async {
    final d = await device.describe();
    return _conReintentoDeDispositivo('/auth/login', (id) {
      return LoginRequest(
        email: email,
        password: password,
        device: Device(id: id, platform: d.platform, name: d.name),
      ).toJson();
    });
  }

  /// Sube cada vez que se borra lo local ([clearLocal]): una respuesta que
  /// llega después (un PATCH /me en vuelo al cerrar o perder la sesión) no
  /// vuelve a escribir el perfil en disco (QA de cierre de la 008, hallazgo 6).
  int _localEpoch = 0;

  /// Escribe la copia del perfil si no se ha borrado lo local desde [epoch].
  Future<void> _guardarPerfil(User user, int epoch) async {
    if (epoch == _localEpoch) await cache.write(user);
  }

  /// Cambia el nombre visible y actualiza la copia local del perfil.
  Future<User> updateDisplayName(String displayName) => _llamar(() async {
        final epoch = _localEpoch;
        final r = await dio.patch<Map<String, Object?>>(
          '/me',
          data: UpdateMeRequest(displayName: displayName).toJson(),
        );
        final user = UserResponse.fromJson(r.data!).user;
        await _guardarPerfil(user, epoch);
        return user;
      });

  /// Cambia la zona horaria y actualiza la copia local del perfil, que es la
  /// que lee la renovación de alarmas en segundo plano (research R10).
  Future<User> updateTimezone(String timezone) => _llamar(() async {
        final epoch = _localEpoch;
        final r = await dio.patch<Map<String, Object?>>(
          '/me',
          data: UpdateMeRequest(timezone: timezone).toJson(),
        );
        final user = UserResponse.fromJson(r.data!).user;
        await _guardarPerfil(user, epoch);
        return user;
      });

  /// Cambia lo social y compartir el cuadrante (spec 008, research R12). La
  /// copia del perfil solo cambia con la respuesta del servidor; si lo social
  /// queda apagado, se borra también la copia social.
  Future<User> updateSocialSettings({
    bool? socialEnabled,
    bool? shareSchedule,
  }) => _llamar(() async {
    final epoch = _localEpoch;
    final r = await dio.patch<Map<String, Object?>>(
      '/me',
      data: UpdateMeRequest(
        socialEnabled: socialEnabled,
        shareSchedule: shareSchedule,
      ).toJson(),
    );
    final user = UserResponse.fromJson(r.data!).user;
    await _guardarPerfil(user, epoch);
    if (!user.socialEnabled) await clearSocial?.call();
    return user;
  });

  /// `GET /me`: el perfil del servidor (un cambio hecho en otro dispositivo).
  /// No escribe nada: quien llama comprueba que sigue siendo la misma sesión.
  Future<User> fetchMe() => _llamar(() async {
    final r = await dio.get<Map<String, Object?>>('/me');
    return UserResponse.fromJson(r.data!).user;
  });

  /// Cambia la contraseña. El servidor cierra las demás sesiones; la de este
  /// dispositivo sigue abierta.
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) =>
      _llamar(() async {
        await dio.post<Object?>(
          '/me/password',
          data: ChangePasswordRequest(
            currentPassword: currentPassword,
            newPassword: newPassword,
          ).toJson(),
        );
      });

  /// Dispositivos con sesión abierta (el actual viene marcado por la API).
  Future<List<Session>> listSessions() => _llamar(() async {
        final r = await dio.get<Map<String, Object?>>('/me/sessions');
        return SessionList.fromJson(r.data!).sessions;
      });

  /// Cierra la sesión de otro dispositivo.
  Future<void> closeDeviceSession(String deviceId) => _llamar(() async {
        await dio.delete<Object?>('/me/sessions/${Uri.encodeComponent(deviceId)}');
      });

  /// Cierra todas las sesiones. A diferencia de [logout], si no hay red falla:
  /// no se puede asegurar que las demás sesiones se hayan cerrado.
  Future<void> logoutAll() async {
    await _llamar(() async {
      await dio.post<Object?>('/auth/logout-all');
    });
    await clearLocal();
  }

  /// Arranque: devuelve el usuario de la sesión guardada sin tocar la red.
  Future<User?> restore() async {
    final refresh = await tokens.refreshToken();
    if (refresh == null) return null;
    final user = await cache.read();
    if (user == null) {
      // Sesión a medias (sin perfil que mostrar): se descarta.
      await clearLocal();
      return null;
    }
    return user;
  }

  /// Cierra la sesión: avisa al servidor si hay red y borra siempre los datos
  /// locales.
  ///
  /// Si el servidor no se enteró (sin red, tiempo agotado, 5xx o 429), la sesión
  /// sigue viva allí y su dispositivo seguiría recibiendo avisos: se guarda el
  /// refresh token solo para cerrarla en el siguiente arranque con red
  /// ([revocarPendiente]).
  Future<void> logout() async {
    try {
      await dio.post<Object?>('/auth/logout');
    } on DioException catch (e) {
      // Sin red o sesión ya inválida: lo local se borra igualmente.
      if (_sinLlegarAlServidor(e)) await _anotarRevocacion();
    } finally {
      await clearLocal();
    }
  }

  bool _sinLlegarAlServidor(DioException e) {
    final status = e.response?.statusCode;
    return status == null || status >= 500 || status == 429 || status == 408;
  }

  /// Separador de los refresh tokens apuntados (un token nunca lleva saltos de
  /// línea). Con un solo apunte el valor es el propio token.
  static const _separador = '\n';

  Future<List<String>> _leerApuntes(RefreshTokenStorage almacen) async {
    final crudo = await almacen.read();
    if (crudo == null) return [];
    return crudo.split(_separador).where((t) => t.isNotEmpty).toList();
  }

  Future<void> _guardarApuntes(
    RefreshTokenStorage almacen,
    List<String> apuntes,
  ) async {
    if (apuntes.isEmpty) {
      await almacen.delete();
    } else {
      await almacen.write(apuntes.join(_separador));
    }
  }

  /// Apunta el refresh token vigente (el de antes de borrar lo local; la
  /// petición pudo rotarlo) **sin perder los anteriores**: dos cierres sin red
  /// seguidos dejan dos sesiones por cerrar.
  Future<void> _anotarRevocacion() async {
    final almacen = pendingRevocation;
    if (almacen == null) return;
    try {
      final refresh = await tokens.refreshToken();
      if (refresh == null) return;
      final apuntes = await _leerApuntes(almacen);
      if (!apuntes.contains(refresh)) apuntes.add(refresh);
      await _guardarApuntes(almacen, apuntes);
    } catch (_) {
      // Sin almacén usable no hay nada que reintentar; lo local se borra igual.
    }
  }

  /// Cierra en el servidor las sesiones de cierres anteriores que no llegaron:
  /// para cada una renueva con el refresh token apuntado y llama a
  /// `POST /auth/logout`. Una pasada a la vez; nunca lanza ni toca la sesión de
  /// este dispositivo. Se borra el apunte cuando el servidor ya no tiene esa
  /// sesión o la ha cerrado; sin red se conserva (con el token ya rotado, si lo
  /// hubo) para el siguiente intento: arranque, inicio de sesión o vuelta de la
  /// red.
  Future<void> revocarPendiente() => _revocando ??= _revocarTodas().whenComplete(() {
        _revocando = null;
      });

  Future<void> _revocarTodas() async {
    final almacen = pendingRevocation;
    if (almacen == null) return;
    try {
      final apuntes = await _leerApuntes(almacen);
      for (final original in apuntes) {
        String? restante = original;
        var vigente = original;
        try {
          restante = await _revocar(original, (nuevo) async {
            // El token rotado sustituye al original sin tocar los demás apuntes.
            final actuales = await _leerApuntes(almacen);
            final i = actuales.indexOf(vigente);
            if (i >= 0) actuales[i] = nuevo;
            vigente = nuevo;
            await _guardarApuntes(almacen, actuales);
          });
        } catch (e) {
          // Una respuesta rara no debe impedir cerrar las demás.
          debugPrint('sesión: no se pudo cerrar una sesión pendiente (${e.runtimeType})');
        }
        // `restante` es el token que sigue pendiente (null si se cerró).
        final actuales = await _leerApuntes(almacen);
        actuales.removeWhere((t) => t == original || t == vigente);
        if (restante != null) actuales.add(restante);
        await _guardarApuntes(almacen, actuales);
      }
    } catch (e) {
      debugPrint('sesión: no se pudo cerrar la sesión pendiente (${e.runtimeType})');
    }
  }

  /// Cierra una sesión apuntada. Devuelve el token que sigue pendiente, o null
  /// si ya no hay nada que cerrar.
  Future<String?> _revocar(
    String original,
    Future<void> Function(String nuevo) alRotar,
  ) async {
    var refresh = original;
    final String acceso;
    try {
      final r = await dio.post<Map<String, Object?>>(
        '/auth/refresh',
        data: RefreshRequest(refreshToken: refresh).toJson(),
        options: _publica,
      );
      final nuevos = RefreshResponse.fromJson(r.data!).tokens;
      // Rotado: el anterior ya no vale; si lo siguiente falla, se sigue con este.
      refresh = nuevos.refreshToken;
      acceso = nuevos.accessToken;
      await alRotar(refresh);
    } on DioException catch (e) {
      // 401: la sesión ya no existe (caducó o se cerró por otra vía).
      return e.response?.statusCode == 401 ? null : refresh;
    }
    try {
      await dio.post<Object?>(
        '/auth/logout',
        options: Options(
          extra: {extraPublica: true},
          headers: {'Authorization': 'Bearer $acceso'},
        ),
      );
      return null;
    } on DioException catch (e) {
      return e.response?.statusCode == 401 ? null : refresh;
    }
  }

  /// Borra tokens, perfil cacheado, registro de avisos y copias de
  /// gamificación y social (sin avisar al servidor).
  Future<void> clearLocal() async {
    _localEpoch++;
    await tokens.clear();
    await cache.clear();
    await push.clear();
    await clearGamification?.call();
    await clearSocial?.call();
  }

  /// Envía la petición con un UUIDv7 de dispositivo nuevo; ante
  /// `device_id_conflict` genera otro y reintenta una sola vez.
  Future<User> _conReintentoDeDispositivo(
    String path,
    Map<String, Object?> Function(String deviceId) cuerpo,
  ) async {
    var deviceId = '';
    Future<AuthResponse> intento() => _llamar(() async {
          final r = await dio.post<Map<String, Object?>>(
            path,
            data: cuerpo(deviceId = _newDeviceId()),
            options: _publica,
          );
          return AuthResponse.fromJson(r.data!);
        });

    AuthResponse resp;
    try {
      resp = await intento();
    } on AuthException catch (e) {
      if (e.code != 'device_id_conflict') rethrow;
      resp = await intento();
    }
    await tokens.save(resp.tokens);
    await cache.write(resp.user);
    await push.setDeviceId(deviceId);
    return resp.user;
  }

  /// Ejecuta una llamada traduciendo los errores de dio a [AuthException].
  Future<T> _llamar<T>(Future<T> Function() f) async {
    try {
      return await f();
    } on DioException catch (e) {
      throw await _traducir(e);
    }
  }

  Future<AuthException> _traducir(DioException e) => apiExceptionOf(e, _hayRed);
}

/// Traduce un error de dio de una llamada a la API a [AuthException] (lo
/// comparten las llamadas de cuenta y las de gamificación). [hayRed] distingue
/// "sin red" de "el servidor no responde"; sin ella, todo fallo sin respuesta
/// es `network`.
Future<AuthException> apiExceptionOf(
  DioException e,
  Future<bool> Function()? hayRed,
) async {
  final resp = e.response;
  if (resp == null) {
    final hayRedAhora = hayRed == null ? false : await hayRed();
    return switch (clasificarFallo(e, hayRed: hayRedAhora)) {
      FalloDeRed.sinRespuesta => const AuthException(
          'unreachable', 'No se puede contactar con el servidor.'),
      _ => const AuthException('network', 'No hay conexión a internet.'),
    };
  }
  final data = resp.data;
  if (data is Map && data['error'] is Map) {
    final err = data['error'] as Map;
    return AuthException(
      '${err['code'] ?? 'unknown'}',
      '${err['message'] ?? 'Ha ocurrido un error.'}',
      status: resp.statusCode,
    );
  }
  return AuthException('unknown', 'Ha ocurrido un error.',
      status: resp.statusCode);
}
