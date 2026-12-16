// Copia social en la app (spec 008, research R6; data-model.md "Copia social").
//
// Solo la lista de amigos y el ranking del periodo **actual** de cada tipo, para verlos sin
// conexión marcados como caducados. Una sola clave de `SharedPreferences` (`social_cache`) con
// el dueño y la fecha de cada parte. Nunca un cuadrante ni un desglose: esta clase no tiene forma
// de guardarlos.
//
// - Cada parte se sustituye entera con cada respuesta correcta.
// - Una parte con más de 7 días se descarta al leer.
// - Toda la copia se borra si el dueño no es el de la sesión, si no se puede leer y con [clear]
//   (cerrar sesión, perderla, apagar lo social).
import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show immutable;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taskillo/data/generated/exports.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';

/// Clave de la copia en `SharedPreferences`.
const kSocialCacheKey = 'social_cache';

/// Versión del formato de la copia; otra se descarta.
const kSocialCacheVersion = 1;

/// Edad máxima de una parte de la copia.
const kSocialCacheMaxAge = Duration(days: 7);

/// Una parte de la copia con la fecha en que se guardó.
@immutable
class Cached<T> {
  const Cached(this.data, this.savedAt);

  final T data;
  final DateTime savedAt;
}

class SocialCache {
  SocialCache(this._prefs, {required this._now});

  final SharedPreferences _prefs;
  final DateTime Function() _now;

  var _epoch = 0;

  /// Sube con cada [clear]. Quien empieza una petición la apunta y la pasa al
  /// guardar: si mientras tanto se borró la copia (se cerró la sesión o se
  /// apagó lo social), la respuesta ya no se escribe.
  int get epoch => _epoch;

  final _cleared = StreamController<void>.broadcast(sync: true);

  /// Avisa cada vez que se borra la copia.
  Stream<void> get cleared => _cleared.stream;

  void dispose() => unawaited(_cleared.close());

  /// La lista de amigos de [ownerUserId], o `null` si no hay, es de otro
  /// dueño (se borra todo) o tiene más de 7 días (se borra esa parte).
  Cached<FriendsResponse>? readFriends(String ownerUserId) {
    final doc = _read(ownerUserId);
    if (doc == null) return null;
    final parte = doc['friends'];
    if (parte == null) return null;
    final Cached<FriendsResponse>? leida;
    try {
      leida = _part(parte, FriendsResponse.fromJson);
    } on _Unreadable {
      unawaited(_prefs.remove(kSocialCacheKey));
      return null;
    }
    if (leida == null) unawaited(_dropPart(doc, ['friends']));
    return leida;
  }

  /// El ranking de [period] si es el periodo que contiene [today]; si no
  /// (cambió el periodo) o tiene más de 7 días, `null` y se borra esa parte.
  Cached<FriendRanking>? readRanking(
    String ownerUserId,
    RankingPeriod period, {
    required LocalDate today,
  }) {
    final doc = _read(ownerUserId);
    if (doc == null) return null;
    final rankings = doc['rankings'];
    if (rankings is! Map<String, Object?>) return null;
    final parte = rankings[period.value];
    if (parte == null) return null;
    final Cached<FriendRanking>? leida;
    try {
      leida = _part(parte, FriendRanking.fromJson);
    } on _Unreadable {
      unawaited(_prefs.remove(kSocialCacheKey));
      return null;
    }
    if (leida == null ||
        leida.data.period != period ||
        !_contains(leida.data, today)) {
      unawaited(_dropPart(doc, ['rankings', period.value]));
      return null;
    }
    return leida;
  }

  /// Sustituye la lista de amigos. No escribe si [epoch] ya no es el vigente.
  Future<void> saveFriends(
    String ownerUserId,
    FriendsResponse data, {
    required int epoch,
  }) async {
    if (epoch != _epoch) return;
    final doc = _docFor(ownerUserId);
    doc['friends'] = _wrap(data.toJson());
    await _write(doc);
  }

  /// Sustituye el ranking de su periodo, solo si es el periodo actual (el que
  /// contiene [today]). No escribe si [epoch] ya no es el vigente.
  Future<void> saveRanking(
    String ownerUserId,
    FriendRanking data, {
    required LocalDate today,
    required int epoch,
  }) async {
    if (epoch != _epoch || !_contains(data, today)) return;
    final doc = _docFor(ownerUserId);
    final rankings = switch (doc['rankings']) {
      final Map<String, Object?> m => m,
      _ => <String, Object?>{},
    };
    rankings[data.period.value] = _wrap(data.toJson());
    doc['rankings'] = rankings;
    await _write(doc);
  }

  /// Borra toda la copia y lo avisa por [cleared].
  Future<void> clear() async {
    _epoch++;
    await _prefs.remove(kSocialCacheKey);
    _cleared.add(null);
  }

  bool _contains(FriendRanking r, LocalDate today) {
    try {
      return LocalDate.parse(r.from).compareTo(today) <= 0 &&
          LocalDate.parse(r.to).compareTo(today) >= 0;
    } on FormatException {
      return false;
    }
  }

  Map<String, Object?> _wrap(Map<String, Object?> data) => {
    'savedAt': _now().toUtc().toIso8601String(),
    'data': data,
  };

  /// La parte leída, o `null` si ha caducado. Lanza [_Unreadable] si no se
  /// puede leer (la copia entera se descarta).
  Cached<T>? _part<T>(
    Object? parte,
    T Function(Map<String, Object?>) fromJson,
  ) {
    final DateTime savedAt;
    final T data;
    try {
      final p = parte! as Map<String, Object?>;
      savedAt = DateTime.parse(p['savedAt']! as String);
      data = fromJson(p['data']! as Map<String, Object?>);
    } on Object {
      throw const _Unreadable();
    }
    if (_now().difference(savedAt) > kSocialCacheMaxAge) return null;
    return Cached(data, savedAt);
  }

  /// El documento de [ownerUserId]; con otro dueño, de otra versión o
  /// ilegible se borra entero.
  Map<String, Object?>? _read(String ownerUserId) {
    final texto = _prefs.getString(kSocialCacheKey);
    if (texto == null) return null;
    try {
      final doc = jsonDecode(texto) as Map<String, Object?>;
      if (doc['version'] == kSocialCacheVersion &&
          doc['ownerUserId'] == ownerUserId) {
        return doc;
      }
    } on Object {
      // Ilegible: se borra como la de otro dueño.
    }
    unawaited(_prefs.remove(kSocialCacheKey));
    return null;
  }

  /// El documento donde guardar: el de [ownerUserId] o uno nuevo, sin nada de
  /// otro dueño.
  Map<String, Object?> _docFor(String ownerUserId) =>
      _read(ownerUserId) ??
      {'version': kSocialCacheVersion, 'ownerUserId': ownerUserId};

  Future<void> _dropPart(Map<String, Object?> doc, List<String> path) async {
    if (path.length == 1) {
      doc.remove(path.single);
    } else {
      (doc[path.first] as Map<String, Object?>?)?.remove(path.last);
    }
    await _write(doc);
  }

  Future<void> _write(Map<String, Object?> doc) =>
      _prefs.setString(kSocialCacheKey, jsonEncode(doc));
}

/// Una parte de la copia que no se puede leer.
class _Unreadable implements Exception {
  const _Unreadable();
}
