// Privacidad de un grupo para los amigos (spec 008, research R5; contracts/api.md §2).
//
// Los dos campos (`isVisibleToFriends`, `privateScheduleMode`) solo los escribe el servidor: el
// push del grupo no los lleva. Cambiarlos exige conexión: se sincroniza primero (el grupo debe
// existir en el servidor), se llama a `PATCH /groups/{id}/privacy` y la `TaskGroupRow` devuelta se
// escribe en drift. Sin confirmación del servidor no cambia nada en local.
import 'package:dio/dio.dart';
import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:taskillo/core/errores.dart';
import 'package:taskillo/core/fallo_de_red.dart';
import 'package:taskillo/data/generated/exports.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/domain/social/classify.dart';
import 'package:taskillo/features/auth/auth_providers.dart';
import 'package:taskillo/features/auth/auth_repository.dart';
import 'package:taskillo/features/social/social_providers.dart';
import 'package:taskillo/features/social/social_repository.dart';
import 'package:taskillo/sync/outbox.dart';
import 'package:taskillo/sync/sync_engine.dart';
import 'package:taskillo/sync/sync_entities.dart';

/// El grupo no está (aún) en el servidor.
const textoGrupoSinSincronizar = 'Sincroniza el grupo antes de compartirlo.';

class GroupPrivacyRepository {
  GroupPrivacyRepository({
    required this._dio,
    required this._db,
    required this._outbox,
    required this._sync,
    required this._ownerUserId,
    this._hayRed,
  });

  final Dio _dio;
  final AppDatabase _db;
  final Outbox _outbox;

  /// Un ciclo de sincronización (sube el grupo si aún no estaba).
  final Future<void> Function() _sync;

  /// Usuario de la sesión actual; la base local debe seguir siendo suya.
  final String? Function() _ownerUserId;
  final Future<bool> Function()? _hayRed;

  /// Cambia la privacidad de [groupId]. Lanza [SocialException] con el texto
  /// para la interfaz si no se puede; entonces nada cambia en local.
  Future<LocalTaskGroup> update(
    String groupId, {
    bool? isVisibleToFriends,
    PrivateScheduleMode? privateScheduleMode,
  }) async {
    final owner = _ownerUserId();
    try {
      await _sync();
    } catch (e) {
      // Sin red o con el servidor caído el PATCH fallará con su texto; un
      // grupo ya subido se puede cambiar aunque este ciclo falle.
      debugPrint('privacidad: no se pudo sincronizar antes (${e.runtimeType})');
    }
    final local = await _group(groupId);
    if (local == null || local.version == null) {
      throw const SocialException('not_synced', textoGrupoSinSincronizar);
    }

    final Response<Map<String, Object?>> r;
    try {
      r = await _dio.patch<Map<String, Object?>>(
        '/groups/${Uri.encodeComponent(groupId)}/privacy',
        data: GroupPrivacyRequest(
          isVisibleToFriends: isVisibleToFriends,
          privateScheduleMode: privateScheduleMode == null
              ? null
              : GroupPrivacyRequestPrivateScheduleMode.fromJson(
                  privateScheduleMode.value,
                ),
        ).toJson(),
      );
    } on DioException catch (e) {
      final api = await apiExceptionOf(e, _hayRed);
      if (api.code == 'not_found') {
        throw SocialException(
          'not_synced',
          textoGrupoSinSincronizar,
          status: 404,
        );
      }
      throw SocialException(
        api.code,
        socialErrorText(api, NotFoundContext.other),
        status: api.status,
      );
    }

    final TaskGroupRow row;
    try {
      row = GroupPrivacyResponse.fromJson(r.data!).taskGroup!;
      if (row.id != groupId) throw const FormatException('otro grupo');
    } on Object catch (e) {
      debugPrint('privacidad: respuesta ilegible (${e.runtimeType})');
      throw SocialException(
        'unknown',
        textoDeError(const AuthException('unknown', '')),
      );
    }

    final escrito = await _db.transaction(() async {
      // La sesión o la base cambiaron de dueño mientras tanto: la fila no es
      // de esta base.
      final estado = await _db.select(_db.syncState).getSingleOrNull();
      if (owner == null ||
          estado?.ownerUserId != owner ||
          _ownerUserId() != owner) {
        return false;
      }
      if (await _outbox.hasPending(SyncEntity.taskGroup, groupId)) {
        // Un cambio local sin subir manda sobre el resto de la fila: solo se
        // escriben los dos campos que decide el servidor.
        await (_db.update(
          _db.taskGroups,
        )..where((g) => g.id.equals(groupId))).write(
          TaskGroupsCompanion(
            isVisibleToFriends: Value(row.isVisibleToFriends),
            privateScheduleMode: Value(row.privateScheduleMode.toJson()),
          ),
        );
      } else {
        await const TaskGroupAdapter().upsertLocal(_db, row);
      }
      return true;
    });
    if (!escrito) {
      throw const SocialException(
        'unauthorized',
        'Tu sesión ha caducado. Inicia sesión de nuevo.',
        status: 401,
      );
    }
    return (await _group(groupId))!;
  }

  Future<LocalTaskGroup?> _group(String id) => (_db.select(
    _db.taskGroups,
  )..where((g) => g.id.equals(id))).getSingleOrNull();
}

final groupPrivacyRepositoryProvider = Provider<GroupPrivacyRepository>(
  (ref) => GroupPrivacyRepository(
    dio: ref.watch(dioProvider),
    db: ref.watch(appDatabaseProvider),
    outbox: ref.watch(outboxProvider),
    sync: () => ref.read(syncEngineProvider).sync(),
    ownerUserId: () => ref.read(socialSessionProvider)?.userId,
    hayRed: ref.watch(hayRedProvider),
  ),
);
