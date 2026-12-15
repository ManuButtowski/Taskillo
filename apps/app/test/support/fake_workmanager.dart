import 'package:workmanager/workmanager.dart';

/// `workmanager` falso: solo apunta lo que se encola.
class FakeWorkmanager implements Workmanager {
  final encoladas =
      <
        ({
          String uniqueName,
          String task,
          NetworkType? red,
          ExistingWorkPolicy? politica,
          bool expedited,
        })
      >[];

  @override
  Future<void> registerOneOffTask(
    String uniqueName,
    String taskName, {
    Map<String, dynamic>? inputData,
    Duration? initialDelay,
    Constraints? constraints,
    ExistingWorkPolicy? existingWorkPolicy,
    BackoffPolicy? backoffPolicy,
    Duration? backoffPolicyDelay,
    String? tag,
    OutOfQuotaPolicy? outOfQuotaPolicy,
    ForegroundServiceConfig? foregroundServiceConfig,
    bool expedited = false,
  }) async {
    encoladas.add((
      uniqueName: uniqueName,
      task: taskName,
      red: constraints?.networkType,
      politica: existingWorkPolicy,
      expedited: expedited,
    ));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw StateError('Llamada no prevista: ${invocation.memberName}');
}
