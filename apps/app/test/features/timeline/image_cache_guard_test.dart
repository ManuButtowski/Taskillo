// La caché de imágenes se vacía al cambiar de cuenta y al salir de la sesión (spec 009, T016; research
// R9; FR-013): una cuenta no ve en memoria las fotos de otra. Con el provider real y la caché real del
// motor de pruebas.
// cableado: imageCacheSessionGuardProvider
import 'dart:async';

import 'package:flutter/painting.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taskillo/data/generated/exports.dart';
import 'package:taskillo/features/auth/auth_providers.dart';
import 'package:taskillo/features/timeline/image_cache_guard.dart';
import 'package:taskillo/features/timeline/image_caches.dart';

import '../../support/fake_adapter.dart';

class _Sesion extends SessionController {
  @override
  SessionState build() => SessionActive(_usuario('u1'));

  void poner(SessionState s) => state = s;
}

User _usuario(String id) => User.fromJson({...userJson(), 'id': id});

/// Mete en la caché una imagen pendiente con [clave].
Object cachear(String clave) {
  final key = 'foto-$clave';
  PaintingBinding.instance.imageCache.putIfAbsent(
    key,
    () => OneFrameImageStreamCompleter(Completer<ImageInfo>().future),
  );
  return key;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final cache = PaintingBinding.instance.imageCache;
  tearDown(cache.clear);

  test('clearImageCaches vacía la caché', () {
    final k = cachear('a');
    expect(cache.containsKey(k), isTrue);
    clearImageCaches();
    expect(cache.containsKey(k), isFalse);
  });

  group('al cambiar la cuenta de la sesión', () {
    late ProviderContainer c;
    setUp(() {
      c = ProviderContainer(
        overrides: [sessionProvider.overrideWith(_Sesion.new)],
      );
      addTearDown(c.dispose);
      c.read(imageCacheSessionGuardProvider);
    });
    _Sesion sesion() => c.read(sessionProvider.notifier) as _Sesion;

    test('a otra cuenta: se vacía', () {
      final k = cachear('u1');
      sesion().poner(SessionActive(_usuario('u2')));
      expect(cache.containsKey(k), isFalse);
    });

    test('al salir: se vacía', () {
      final k = cachear('u1');
      sesion().poner(const SessionAnonymous());
      expect(cache.containsKey(k), isFalse);
    });

    test(
      'la misma cuenta con otro perfil (cambiar el nombre): no se vacía',
      () {
        final k = cachear('u1');
        sesion().poner(
          SessionActive(
            User.fromJson({...userJson(), 'id': 'u1', 'displayName': 'Otro'}),
          ),
        );
        expect(cache.containsKey(k), isTrue);
      },
    );
  });
}
