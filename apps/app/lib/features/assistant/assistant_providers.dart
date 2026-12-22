import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:task_parser/task_parser.dart';

import '../../alarms/time_zones.dart';
import '../../domain/occurrences/local_date.dart';
import '../groups/groups_providers.dart';
import '../tasks/pending_deletions.dart';
import '../tasks/task_overlap.dart';
import '../tasks/tasks_providers.dart';
import 'assistant_draft.dart';

/// Máximo de caracteres del campo del asistente (FR-002).
const maxAssistantText = 500;

/// Lo que la persona ha puesto: el texto, el día por defecto del widget y los
/// cambios a mano. Vive mientras esté abierto el asistente (`autoDispose`).
class AssistantInput {
  const AssistantInput({
    this.text = '',
    this.defaultDate,
    this.overrides = const AssistantOverrides(),
  });

  final String text;
  final LocalDate? defaultDate;
  final AssistantOverrides overrides;

  AssistantInput copyWith({String? text, AssistantOverrides? overrides}) =>
      AssistantInput(
        text: text ?? this.text,
        defaultDate: defaultDate,
        overrides: overrides ?? this.overrides,
      );
}

final assistantInputProvider =
    NotifierProvider.autoDispose<AssistantInputNotifier, AssistantInput>(
      AssistantInputNotifier.new,
    );

class AssistantInputNotifier extends Notifier<AssistantInput> {
  @override
  AssistantInput build() => const AssistantInput();

  /// Día por defecto (solo desde el widget): se aplica si no hay fecha, hora ni
  /// repetición.
  void setDefaultDate(LocalDate? d) => state = AssistantInput(
    text: state.text,
    defaultDate: d,
    overrides: state.overrides,
  );

  /// Texto nuevo. Los cambios a mano sobreviven al texto (FR-010); vaciar el
  /// texto los borra.
  void setText(String text) {
    final t = text.length > maxAssistantText
        ? text.substring(0, maxAssistantText)
        : text;
    state = AssistantInput(
      text: t,
      defaultDate: state.defaultDate,
      overrides: t.trim().isEmpty
          ? const AssistantOverrides()
          : state.overrides,
    );
  }

  void _over(AssistantOverrides o) => state = state.copyWith(overrides: o);

  AssistantOverrides get _o => state.overrides;

  void setTitle(String t) => _over(_o.copyWith(title: Edit.set(t)));
  void removeTitle() => _over(_o.copyWith(title: const Edit.removed()));

  /// Poner fecha quita la repetición.
  void setDate(LocalDate d) =>
      _over(_o.copyWith(date: Edit.set(d), recurrence: const Edit.removed()));

  /// Quitar la fecha quita también la repetición, la hora, la duración y la
  /// alarma (como el formulario).
  void removeDate() => _over(
    _o.copyWith(
      date: const Edit.removed(),
      recurrence: const Edit.removed(),
      startTime: const Edit.removed(),
      duration: const Edit.removed(),
      alarm: const Edit.removed(),
    ),
  );

  void setStartTime(int minutes) =>
      _over(_o.copyWith(startTime: Edit.set(minutes)));

  /// Quitar la hora quita la duración y la alarma.
  void removeStartTime() => _over(
    _o.copyWith(
      startTime: const Edit.removed(),
      duration: const Edit.removed(),
      alarm: const Edit.removed(),
    ),
  );

  void setDuration(int minutes) =>
      _over(_o.copyWith(duration: Edit.set(minutes)));
  void removeDuration() => _over(_o.copyWith(duration: const Edit.removed()));

  void setGroup(String id) => _over(_o.copyWith(group: Edit.set(id)));
  void removeGroup() => _over(_o.copyWith(group: const Edit.removed()));

  void removeAlarm() => _over(_o.copyWith(alarm: const Edit.removed()));

  /// Quitar la repetición deja una tarea de un día: su primera fecha. [first]
  /// es esa fecha.
  void removeRecurrence(LocalDate first) => _over(
    _o.copyWith(recurrence: const Edit.removed(), date: Edit.set(first)),
  );
}

/// El borrador: lo escrito, interpretado con la fecha y la hora de la zona del
/// perfil (`todayProvider`, `clockProvider` y `userTimeZoneProvider`) y los
/// grupos de ahora. Se recalcula al cambiar el texto, los grupos o el día.
final assistantDraftProvider = Provider.autoDispose<AssistantDraft>((ref) {
  final input = ref.watch(assistantInputProvider);
  final grupos = ref.watch(groupsProvider).value ?? const [];
  final hoy = ref.watch(todayProvider)();
  final zona = ref.watch(userTimeZoneProvider);
  final ahora = ref.watch(clockProvider)();
  final minutos = localMinuteIn(zona, ahora);
  return AssistantDraft(
    text: input.text,
    parsed: parseTask(
      input.text,
      today: hoy.toString(),
      nowMinutes: minutos,
      groups: [for (final g in grupos) ParserGroup(id: g.id, name: g.name)],
    ),
    today: hoy,
    nowMinutes: minutos,
    defaultDate: input.defaultDate,
    overrides: input.overrides,
    knownGroupIds: {for (final g in grupos) g.id},
  );
});

/// Títulos de las tareas con las que se solapa el borrador (asíncrono). Cada
/// cambio del borrador lanza otra consulta y Riverpod descarta el resultado de
/// la anterior, así que nunca se muestra uno viejo.
final assistantOverlapsProvider = FutureProvider.autoDispose<List<String>>((
  ref,
) async {
  final cuando = ref.watch(
    assistantDraftProvider.select(
      (d) => (d.firstDate, d.startTime, d.durationMinutes),
    ),
  );
  final repo = ref.watch(tasksRepositoryProvider);
  final ocultas = ref.watch(pendingDeletionsProvider.select((s) => s.tareas));
  return overlappingTitles(
    repo,
    day: cuando.$1,
    start: cuando.$2,
    duration: cuando.$3,
    hiddenTaskIds: ocultas,
  );
});
