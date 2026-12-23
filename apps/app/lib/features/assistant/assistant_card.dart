import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:task_parser/task_parser.dart' show ParseIssue;

import '../../data/local/database.dart';
import '../../domain/clock_time.dart';
import '../../domain/occurrences/local_date.dart';
import '../../shared/ui/app_icons.dart';
import '../../shared/ui/app_notice.dart';
import '../../shared/ui/group_chip.dart';
import '../tasks/pending_deletions.dart';
import '../tasks/rule_text.dart';
import '../tasks/task_form.dart' show opcionesDuracion;
import '../tasks/task_overlap.dart';
import 'assistant_providers.dart';

/// "30 min", "1 h", "1 h 30 min".
String describeDuration(int minutos) {
  if (minutos < 60) return '$minutos min';
  final h = minutos ~/ 60, m = minutos % 60;
  return m == 0 ? '$h h' : '$h h $m min';
}

/// "A la hora de inicio", "10 minutos antes", "1 hora antes", "1 día antes".
String describeAlarm(int minutos) => switch (minutos) {
  0 => 'A la hora de inicio',
  60 => '1 hora antes',
  120 => '2 horas antes',
  1440 => '1 día antes',
  _ => '$minutos minutos antes',
};

/// Texto de cada aviso del parser (`contracts/gramatica.md`, "Avisos").
String issueText(ParseIssue i) => switch (i) {
  ParseIssue.ambiguousHour => 'No has dicho si es de mañana o de tarde.',
  ParseIssue.nonexistentDate =>
    'Esa fecha no existe en el calendario. No la he usado y se queda en el '
        'título.',
  ParseIssue.weekdayMismatch =>
    'El día de la semana no coincide con el número. He usado el número.',
  ParseIssue.unsupportedRecurrence =>
    'Taskillo no repite así (por ejemplo, cada 2 semanas). Se crea una sola '
        'vez y lo que dijiste queda en el título.',
  ParseIssue.alarmNeedsTime =>
    'La alarma necesita una hora de inicio, así que no se ha puesto. Añade '
        'una hora y vuelve a decirla.',
};

String _capital(String s) =>
    s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';

/// Tarjeta con lo que ha entendido el asistente (FR-002) y que se corrige a
/// mano (FR-009): título, fecha, hora, duración, grupo, repetición y alarma. La
/// repetición y la alarma solo se quitan aquí; para cambiarlas, «Más
/// opciones». Un dato tocado manda sobre lo que se interprete después.
class AssistantCard extends ConsumerWidget {
  const AssistantCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(assistantDraftProvider);
    final n = ref.read(assistantInputProvider.notifier);
    final visibles =
        ref.watch(visibleGroupsProvider).value ?? const <LocalTaskGroup>[];
    final porId = {for (final g in visibles) g.id: g};
    final tema = Theme.of(context);
    final hoy = d.today;
    final grupo = d.groupId == null ? null : porId[d.groupId];

    return Card(
      key: const Key('asistente-tarjeta'),
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Fila(
              key: const Key('asistente-titulo'),
              icono: AppIcons.edit,
              etiqueta: 'Título',
              texto: d.title.trim().isEmpty ? 'Sin título' : d.title.trim(),
              fuerte: true,
              apagado: d.title.trim().isEmpty,
              onTap: () async {
                final t = await _pedirTitulo(context, d.title);
                if (t != null) n.setTitle(t);
              },
              onQuitar: d.title.trim().isEmpty ? null : n.removeTitle,
              quitarEtiqueta: 'Quitar el título',
            ),
            if (d.recurrence case final r?)
              _Fila(
                key: const Key('asistente-repeticion'),
                icono: AppIcons.repeats,
                etiqueta: 'Repetición',
                texto:
                    '${describeRuleOf(r.type, r.days)}, desde '
                    '${describeNext(r.start, hoy)}'
                    '${r.end == null ? '' : ' hasta ${describeNext(r.end!, hoy)}'}',
                onQuitar: () => n.removeRecurrence(r.start),
                quitarEtiqueta: 'Quitar la repetición',
              )
            else if (d.date case final f?)
              _Fila(
                key: const Key('asistente-fecha'),
                icono: AppIcons.calendar,
                etiqueta: 'Fecha',
                texto: _capital(describeNext(f, hoy)),
                onTap: () async {
                  final r = await _pedirFecha(context, f);
                  if (r != null) n.setDate(r);
                },
                onQuitar: n.removeDate,
                quitarEtiqueta: 'Quitar la fecha',
              )
            else ...[
              _Fila(
                key: const Key('asistente-sin-fecha'),
                icono: AppIcons.calendar,
                etiqueta: 'Fecha',
                texto: 'Sin fecha',
                apagado: true,
                onTap: () async {
                  final r = await _pedirFecha(context, hoy);
                  if (r != null) n.setDate(r);
                },
              ),
              Padding(
                padding: const EdgeInsetsDirectional.only(start: 48, bottom: 4),
                child: Wrap(
                  spacing: 8,
                  children: [
                    OutlinedButton(
                      key: const Key('asistente-atajo-hoy'),
                      onPressed: () => n.setDate(hoy),
                      child: const Text('Hoy'),
                    ),
                    OutlinedButton(
                      key: const Key('asistente-atajo-manana'),
                      onPressed: () => n.setDate(hoy.addDays(1)),
                      child: const Text('Mañana'),
                    ),
                  ],
                ),
              ),
            ],
            if (d.startTime case final h?) ...[
              _Fila(
                key: const Key('asistente-hora'),
                icono: AppIcons.time,
                etiqueta: 'Hora',
                texto: formatClockTime(h),
                onTap: () async {
                  final r = await _pedirHora(context, h);
                  if (r != null) n.setStartTime(r);
                },
                onQuitar: n.removeStartTime,
                quitarEtiqueta: 'Quitar la hora',
              ),
              if (d.durationMinutes case final m?)
                _Fila(
                  key: const Key('asistente-duracion'),
                  icono: AppIcons.duration,
                  etiqueta: 'Duración',
                  texto: describeDuration(m),
                  onTap: () async {
                    final r = await _pedirDuracion(context, m);
                    if (r != null) n.setDuration(r);
                  },
                  onQuitar: n.removeDuration,
                  quitarEtiqueta: 'Quitar la duración',
                )
              else
                _Fila(
                  key: const Key('asistente-sin-duracion'),
                  icono: AppIcons.duration,
                  etiqueta: 'Duración',
                  texto: 'Sin duración',
                  apagado: true,
                  onTap: () async {
                    final r = await _pedirDuracion(context, null);
                    if (r != null) n.setDuration(r);
                  },
                ),
            ] else if (d.hasWhen)
              _Fila(
                key: const Key('asistente-sin-hora'),
                icono: AppIcons.time,
                etiqueta: 'Hora',
                texto: 'Sin hora',
                apagado: true,
                onTap: () async {
                  final r = await _pedirHora(context, 9 * 60);
                  if (r != null) n.setStartTime(r);
                },
              ),
            if (grupo != null)
              _Fila(
                key: const Key('asistente-grupo'),
                icono: AppIcons.group,
                etiqueta: 'Grupo',
                texto: grupo.name,
                contenido: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: GroupChip.ofGroup(grupo, brightness: tema.brightness),
                ),
                onTap: () async {
                  final r = await _pedirGrupo(context, visibles, grupo.id);
                  if (r != null) n.setGroup(r);
                },
                onQuitar: n.removeGroup,
                quitarEtiqueta: 'Quitar el grupo',
              )
            else if (visibles.isNotEmpty)
              _Fila(
                key: const Key('asistente-sin-grupo'),
                icono: AppIcons.group,
                etiqueta: 'Grupo',
                texto: 'Sin grupo',
                apagado: true,
                onTap: () async {
                  final r = await _pedirGrupo(context, visibles, null);
                  if (r != null) n.setGroup(r);
                },
              ),
            if (d.alarmOffsetMinutes case final a?)
              _Fila(
                key: const Key('asistente-alarma'),
                icono: AppIcons.alarm,
                etiqueta: 'Alarma',
                texto: describeAlarm(a),
                onQuitar: n.removeAlarm,
                quitarEtiqueta: 'Quitar la alarma',
              ),
          ],
        ),
      ),
    );
  }
}

/// Avisos del borrador (US2): los del parser, ya pasada y solape. Cada uno se
/// anuncia al lector de pantalla (`AppNotice` es una región viva).
class AssistantNotices extends ConsumerWidget {
  const AssistantNotices({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(assistantDraftProvider);
    final n = ref.read(assistantInputProvider.notifier);
    final solapes = ref.watch(assistantOverlapsProvider).value ?? const [];
    final alternativa = d.alternativeStartTime;
    final avisos = <Widget>[
      if (d.issues.contains(ParseIssue.ambiguousHour) && alternativa != null)
        AppNotice(
          key: const Key('asistente-aviso-hora'),
          kind: NoticeKind.info,
          message:
              '${issueText(ParseIssue.ambiguousHour)} He puesto las '
              '${formatClockTime(d.startTime!)}.',
          actionLabel: 'Cambiar a ${formatClockTime(alternativa)}',
          onAction: () => n.setStartTime(alternativa),
        ),
      for (final i in ParseIssue.values)
        if (i != ParseIssue.ambiguousHour && d.issues.contains(i))
          AppNotice(
            key: Key('asistente-aviso-${i.code}'),
            kind: i == ParseIssue.alarmNeedsTime
                ? NoticeKind.info
                : NoticeKind.warning,
            message: issueText(i),
          ),
      if (d.isPast)
        const AppNotice(
          key: Key('asistente-aviso-pasada'),
          kind: NoticeKind.warning,
          message: 'Esa fecha y hora ya han pasado. Puedes crearla igualmente.',
        ),
      if (solapes.isNotEmpty)
        AppNotice(
          key: const Key('asistente-aviso-solape'),
          kind: NoticeKind.warning,
          message: overlapText(solapes),
        ),
    ];
    if (avisos.isEmpty) return const SizedBox.shrink();
    return Column(
      children: [
        for (final a in avisos)
          Padding(padding: const EdgeInsets.only(top: 12), child: a),
      ],
    );
  }
}

// ---- Diálogos --------------------------------------------------------------

Future<String?> _pedirTitulo(BuildContext context, String actual) =>
    showDialog<String>(
      context: context,
      builder: (context) => _TituloDialog(actual: actual),
    );

class _TituloDialog extends StatefulWidget {
  const _TituloDialog({required this.actual});

  final String actual;

  @override
  State<_TituloDialog> createState() => _TituloDialogState();
}

class _TituloDialogState extends State<_TituloDialog> {
  late final _c = TextEditingController(text: widget.actual);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Título'),
    content: TextField(
      key: const Key('asistente-titulo-campo'),
      controller: _c,
      autofocus: true,
      maxLength: 200,
      textInputAction: TextInputAction.done,
      textCapitalization: TextCapitalization.sentences,
      onSubmitted: (v) => Navigator.of(context).pop(v),
      decoration: const InputDecoration(border: OutlineInputBorder()),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancelar'),
      ),
      TextButton(
        key: const Key('asistente-titulo-guardar'),
        onPressed: () => Navigator.of(context).pop(_c.text),
        child: const Text('Aceptar'),
      ),
    ],
  );
}

Future<LocalDate?> _pedirFecha(BuildContext context, LocalDate inicial) async {
  final r = await showDatePicker(
    context: context,
    initialDate: DateTime(inicial.year, inicial.month, inicial.day),
    firstDate: DateTime(2000),
    lastDate: DateTime(2100),
  );
  return r == null ? null : LocalDate(r.year, r.month, r.day);
}

Future<int?> _pedirHora(BuildContext context, int minutos) async {
  final r = await showTimePicker(
    context: context,
    initialTime: TimeOfDay(hour: minutos ~/ 60, minute: minutos % 60),
  );
  return r == null ? null : r.hour * 60 + r.minute;
}

Future<int?> _pedirDuracion(BuildContext context, int? actual) {
  final opciones = {...opcionesDuracion, ?actual}.toList()..sort();
  return showDialog<int>(
    context: context,
    builder: (context) => SimpleDialog(
      title: const Text('Duración'),
      children: [
        for (final m in opciones)
          SimpleDialogOption(
            onPressed: () => Navigator.of(context).pop(m),
            child: Text(describeDuration(m)),
          ),
      ],
    ),
  );
}

Future<String?> _pedirGrupo(
  BuildContext context,
  List<LocalTaskGroup> grupos,
  String? actual,
) => showDialog<String>(
  context: context,
  builder: (context) => SimpleDialog(
    title: const Text('Grupo'),
    children: [
      for (final g in grupos)
        SimpleDialogOption(
          onPressed: () => Navigator.of(context).pop(g.id),
          child: Text(g.name),
        ),
    ],
  ),
);

/// Una fila de la tarjeta: icono, texto (o [contenido]) y, si se puede, tocar
/// para cambiar y una cruz para quitar. Las zonas táctiles miden 48 dp.
class _Fila extends StatelessWidget {
  const _Fila({
    super.key,
    required this.icono,
    required this.etiqueta,
    required this.texto,
    this.contenido,
    this.fuerte = false,
    this.apagado = false,
    this.onTap,
    this.onQuitar,
    this.quitarEtiqueta,
  });

  final IconData icono;
  final String etiqueta;
  final String texto;

  /// Lo que se ve en lugar del texto (la etiqueta del grupo); [texto] sigue
  /// siendo lo que lee el lector de pantalla.
  final Widget? contenido;
  final bool fuerte;
  final bool apagado;
  final VoidCallback? onTap;
  final VoidCallback? onQuitar;
  final String? quitarEtiqueta;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final estilo =
        (fuerte ? tema.textTheme.titleMedium : tema.textTheme.bodyLarge)!
            .copyWith(
              color: apagado ? tema.colorScheme.onSurfaceVariant : null,
            );
    final cuerpo = Row(
      children: [
        const SizedBox(width: 12),
        Icon(icono, size: 20, color: tema.colorScheme.onSurfaceVariant),
        const SizedBox(width: 16),
        Expanded(child: contenido ?? Text(texto, style: estilo)),
      ],
    );
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              container: true,
              button: onTap != null,
              label: '$etiqueta: $texto',
              onTap: onTap,
              excludeSemantics: true,
              child: InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(8),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: cuerpo,
                ),
              ),
            ),
          ),
          if (onQuitar != null)
            IconButton(
              tooltip: quitarEtiqueta,
              icon: const Icon(AppIcons.close, size: 20),
              onPressed: onQuitar,
            )
          else
            const SizedBox(width: 12),
        ],
      ),
    );
  }
}
