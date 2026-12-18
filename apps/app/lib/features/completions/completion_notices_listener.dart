// Avisos del completado social (spec 009, T018; §6): foto descartada y "no se publicó". Los deja
// `completionSyncWatcherProvider` en `completionNoticesProvider` (con su dueño, T031); aquí se
// enseñan uno a uno en un `SnackBar` y se quitan de la lista.
import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'completion_providers.dart';

class CompletionNoticesListener extends ConsumerStatefulWidget {
  const CompletionNoticesListener({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<CompletionNoticesListener> createState() =>
      _CompletionNoticesListenerState();
}

class _CompletionNoticesListenerState
    extends ConsumerState<CompletionNoticesListener> {
  var _ensenando = false;

  void _siguiente() {
    if (_ensenando || !mounted) return;
    final avisos = ref.read(completionNoticesProvider);
    if (avisos.isEmpty) return;
    _ensenando = true;
    final texto = avisos.first;
    ref.read(completionNoticesProvider.notifier).dismissFirst();
    ScaffoldMessenger.of(context)
        .showSnackBar(
          SnackBar(
            key: const Key('aviso-completado'),
            content: Text(texto),
            persist: false,
          ),
        )
        .closed
        .then((_) {
          _ensenando = false;
          _siguiente();
        });
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(completionNoticesProvider, (_, avisos) {
      if (avisos.isNotEmpty) {
        SchedulerBinding.instance.addPostFrameCallback((_) => _siguiente());
      }
    });
    return widget.child;
  }
}
