// Avisos de cambios de otros dispositivos, en la app abierta (spec 006).
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/auth/auth_providers.dart';
import '../sync/sync_scheduler.dart';
import 'push_channel.dart';

/// Solo Android. Los tests lo sustituyen.
final pushChannelProvider = Provider<PushChannel>(
  (ref) => !kIsWeb && defaultTargetPlatform == TargetPlatform.android
      ? const MethodPushChannel()
      : PushChannel.noop,
);

/// Atiende los avisos con la app delante. Lo vigila `TaskilloApp`.
final pushProvider = Provider<void>((ref) {
  final canal = ref.watch(pushChannelProvider);
  if (identical(canal, PushChannel.noop)) return;
  canal.onSyncRequested(() {
    // Sin sesión no hay nada que bajar; al iniciarla ya se sincroniza.
    if (ref.read(sessionProvider) is! SessionActive) return;
    ref.read(syncSchedulerProvider).requestSync();
  });
  ref.onDispose(() => canal.onSyncRequested(null));
});
