import 'dart:async';

import 'package:dio/dio.dart';
import 'package:taskillo/data/generated/exports.dart';

import 'config.dart';
import 'cross_isolate_lease.dart';
import 'token_store.dart';

/// Marca una petición como pública (sin Bearer y sin renovación en 401).
const extraPublica = 'publica';

const _extraReintentada = 'reintentada';

/// Sesión del `TokenStore` con la que salió la petición.
const _extraSesion = 'sesion';

/// Crea el cliente HTTP de la API con renovación transparente de sesión.
///
/// [lease] ordena las renovaciones entre motores de Flutter que comparten el
/// almacén del refresh token (spec 006, research R4). Es obligatorio para que
/// ninguna composición se quede sin él por olvido; los tests que no comparten
/// base pasan [CrossIsolateLease.none].
Dio crearApiClient({
  required String baseUrl,
  required TokenStore tokens,
  required void Function() onSesionCaducada,
  void Function(bool renovando)? onRenovando,
  HttpClientAdapter? adapter,
  required CrossIsolateLease lease,
}) {
  final opciones = BaseOptions(
    baseUrl: '$baseUrl$apiPrefix',
    connectTimeout: const Duration(seconds: 10),
    receiveTimeout: const Duration(seconds: 20),
    contentType: Headers.jsonContentType,
  );
  final dio = Dio(opciones);
  // El cliente de renovación no lleva el interceptor: así no puede recursar.
  final dioRenovar = Dio(opciones);
  if (adapter != null) {
    dio.httpClientAdapter = adapter;
    dioRenovar.httpClientAdapter = adapter;
  }
  dio.interceptors.add(_AuthInterceptor(
    dio: dio,
    dioRenovar: dioRenovar,
    tokens: tokens,
    onSesionCaducada: onSesionCaducada,
    onRenovando: onRenovando,
    lease: lease,
  ));
  return dio;
}

/// Resultado de un intento de renovación.
enum _Renovacion { ok, caducada, fallo }

class _AuthInterceptor extends Interceptor {
  _AuthInterceptor({
    required this.dio,
    required this.dioRenovar,
    required this.tokens,
    required this.onSesionCaducada,
    required this.lease,
    this.onRenovando,
  });

  final Dio dio;
  final Dio dioRenovar;
  final TokenStore tokens;
  final void Function() onSesionCaducada;
  final void Function(bool renovando)? onRenovando;
  final CrossIsolateLease lease;

  /// Cerrojo dentro del aislado: una sola renovación a la vez; el resto de
  /// peticiones la esperan. Entre aislados ordena [lease].
  Future<_Renovacion>? _renovando;
  DioException? _ultimoFalloRed;

  bool _esPublica(RequestOptions o) => o.extra[extraPublica] == true;

  bool _esDeOtraSesion(RequestOptions o) {
    final sesion = o.extra[_extraSesion];
    return sesion != null && sesion != tokens.sesion;
  }

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final access = tokens.accessToken;
    if (!_esPublica(options) && access != null) {
      options.headers['Authorization'] = 'Bearer $access';
      options.extra[_extraSesion] ??= tokens.sesion;
      // Al cerrar la sesión, lo que siga en vuelo se cancela.
      options.cancelToken ??= tokens.cancelToken;
    }
    handler.next(options);
  }

  @override
  Future<void> onError(
      DioException err, ErrorInterceptorHandler handler) async {
    final o = err.requestOptions;
    if (err.response?.statusCode != 401 ||
        _esPublica(o) ||
        o.extra[_extraReintentada] == true) {
      return handler.next(err);
    }

    // La petición salió con la sesión de otra cuenta (se cerró y entró otra
    // mientras volaba): ni se renueva ni se reintenta con el token vigente.
    if (_esDeOtraSesion(o)) return handler.next(err);

    final usado = o.headers['Authorization'];
    final actual = tokens.accessToken;
    // Si otra petición ya renovó mientras esta volaba, basta con reintentar.
    if (actual != null && usado != 'Bearer $actual') {
      return _reintentar(o, err, handler);
    }

    final resultado = await (_renovando ??= _renovar(o).whenComplete(() {
      _renovando = null;
      onRenovando?.call(false);
    }));
    switch (resultado) {
      case _Renovacion.ok:
        if (_esDeOtraSesion(o)) return handler.next(err);
        return _reintentar(o, err, handler);
      case _Renovacion.caducada:
        return handler.next(err);
      case _Renovacion.fallo:
        // Sin red o error del servidor: la sesión sigue; se informa del fallo.
        return handler.next(_ultimoFalloRed ?? err);
    }
  }

  Future<void> _reintentar(RequestOptions o, DioException original,
      ErrorInterceptorHandler handler) async {
    final nuevo = o.copyWith(
      headers: {...o.headers, 'Authorization': 'Bearer ${tokens.accessToken}'},
      extra: {...o.extra, _extraReintentada: true},
    );
    try {
      handler.resolve(await dio.fetch<Object?>(nuevo));
    } on DioException catch (e) {
      handler.next(e);
    }
  }

  Future<_Renovacion> _renovar(RequestOptions o) async {
    onRenovando?.call(true);
    _ultimoFalloRed = null;
    try {
      // Otro motor puede estar renovando con el mismo refresh token: presentar
      // uno ya rotado revoca la familia en el servidor y cierra la sesión.
      return await lease.run('refresh', _renovarConArrendamiento);
    } on LeaseTimeoutException catch (e) {
      // Como un fallo de red: la sesión sigue y se reintenta más tarde.
      _ultimoFalloRed = DioException(requestOptions: o, error: e);
      return _Renovacion.fallo;
    }
  }

  Future<_Renovacion> _renovarConArrendamiento() async {
    // Se lee dentro del arrendamiento: si otro motor ya rotó, este es el nuevo.
    final refresh = await tokens.refreshToken();
    if (refresh == null) {
      await tokens.clear();
      onSesionCaducada();
      return _Renovacion.caducada;
    }
    try {
      final r = await dioRenovar.post<Map<String, Object?>>(
        '/auth/refresh',
        data: RefreshRequest(refreshToken: refresh).toJson(),
      );
      final nuevos = RefreshResponse.fromJson(r.data!).tokens;
      // Comprobación y escritura juntas (serializadas en el almacén): si entró
      // otra sesión mientras el refresh estaba en vuelo, estos tokens se descartan.
      if (!await tokens.saveIfRefresh(refresh, nuevos)) {
        return _Renovacion.caducada;
      }
      return _Renovacion.ok;
    } on DioException catch (e) {
      final data = e.response?.data;
      final codigo = data is Map && data['error'] is Map
          ? (data['error'] as Map)['code']
          : null;
      if (e.response?.statusCode == 401 && codigo == 'invalid_refresh_token') {
        // El refresh pudo tardar: si mientras tanto entró otra sesión (login
        // o registro), el token guardado ya no es el usado y no se toca.
        if (!await tokens.clearIfRefresh(refresh)) return _Renovacion.caducada;
        onSesionCaducada();
        return _Renovacion.caducada;
      }
      _ultimoFalloRed = e;
      return _Renovacion.fallo;
    }
  }
}
