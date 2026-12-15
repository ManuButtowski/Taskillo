// Avisos de cambios de otros dispositivos, en la app abierta (spec 006).
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/cross_isolate_lease.dart';
import '../data/local/database.dart';
import '../features/auth/auth_providers.dart';
import '../features/auth/stored_session.dart';
import '../sync/sync_scheduler.dart';
import 'push_channel.dart';
import 'push_registration.dart';

/// Solo Android. Los tests lo sustituyen.
final pushChannelProvider = Provider<PushChannel>(
  (ref) => !kIsWeb && defaultTargetPlatform == TargetPlatform.android
      ? const MethodPushChannel()
      : PushChannel.noop,
);

final pushRegistrationProvider = Provider<PushRegistration>(
  (ref) => PushRegistration(
    dio: ref.watch(dioProvider),
    store: ref.watch(pushStoreProvider),
    lease: ref.watch(crossIsolateLeaseProvider),
    sessionActive: () async =>
        ref.read(sessionProvider) is SessionActive &&
        await storedSessionUser(
              ref.read(appDatabaseProvider),
              ref.read(profileCacheProvider),
            ) !=
            null,
  ),
);

/// Atiende los avisos con la app delante y registra el token al abrirse la
/// sesión (al arrancar o al iniciarla). Lo vigila `TaskilloApp`.
final pushProvider = Provider<void>((ref) {
  final canal = ref.watch(pushChannelProvider);
  if (identical(canal, PushChannel.noop)) return;
  canal.onSyncRequested(() {
    // Sin sesión no hay nada que bajar; al iniciarla ya se sincroniza.
    if (ref.read(sessionProvider) is! SessionActive) return;
    ref.read(syncSchedulerProvider).requestSync();
  });
  ref.onDispose(() => canal.onSyncRequested(null));
  ref.listen(sessionProvider, (antes, sesion) {
    if (sesion is! SessionActive || antes is SessionActive) return;
    unawaited(ref.read(pushRegistrationProvider).register(canal.getToken));
  }, fireImmediately: true);
});
