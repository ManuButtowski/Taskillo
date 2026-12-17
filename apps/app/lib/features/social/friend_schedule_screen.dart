// Cuadrante de un amigo (spec 008, T024; research R9; US3): `/social/amigos/:userId/cuadrante`.
//
// Un día con anterior y siguiente, en la hora local del amigo. Solo lectura: no se arrastra ni se
// pulsa nada. Lo visible con su título y su color; lo privado como bloques grises "OCUPADO" (una
// marca si no tiene duración). Nunca se guarda. 404 → "No puedes ver esta información." y atrás.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/data/generated/exports.dart';
import 'package:taskillo/domain/occurrences/engine.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/groups/catalogo.dart';
import 'package:taskillo/features/schedule/day_layout.dart';
import 'package:taskillo/features/schedule/day_screen.dart' show nombresDeMes;
import 'package:taskillo/features/social/friend_detail_screen.dart';
import 'package:taskillo/features/social/social_providers.dart';
import 'package:taskillo/features/social/social_repository.dart';
import 'package:taskillo/features/tasks/tasks_providers.dart';
import 'package:taskillo/shared/ui/app_icons.dart';
import 'package:taskillo/shared/ui/app_notice.dart';
import 'package:taskillo/shared/ui/empty_state.dart';
import 'package:taskillo/shared/ui/top_bar.dart';

/// Elemento del cuadrante de un amigo, ya clasificado.
class FriendBlock {
  const FriendBlock({
    required this.id,
    required this.occurrence,
    required this.busy,
    this.title,
    this.groupName,
    this.colorHex,
  });

  final String id;
  final Occurrence occurrence;

  /// Privado: "OCUPADO", sin título ni color.
  final bool busy;
  final String? title;
  final String? groupName;
  final String? colorHex;
}

int? _minutos(String hhmm) {
  final m = RegExp(r'^(\d{2}):(\d{2})$').firstMatch(hhmm);
  if (m == null) return null;
  return int.parse(m[1]!) * 60 + int.parse(m[2]!);
}

/// Adaptador de [FriendScheduleItem] al motor del cuadrante (`day_layout.dart`).
/// Devuelve `null` si el elemento no se entiende (no se pinta).
FriendBlock? friendBlockOf(FriendScheduleItem item) {
  Occurrence occ(String id, String date, String start, int? duration) =>
      Occurrence(
        taskId: id,
        occurrenceDate: LocalDate.parse(date),
        date: LocalDate.parse(date),
        startTime: _minutos(start),
        durationMinutes: duration,
        endDate: null,
        endTime: null,
        moved: false,
        done: false,
        groupId: null,
      );
  try {
    final b = item.asFriendScheduleBusy;
    if (b != null) {
      return FriendBlock(
        id: b.id,
        occurrence: occ(b.id, b.date, b.startTime, b.durationMinutes),
        busy: true,
      );
    }
    final v = item.asFriendScheduleVisible;
    if (v != null) {
      return FriendBlock(
        id: v.id,
        occurrence: occ(v.id, v.date, v.startTime, v.durationMinutes),
        busy: false,
        title: v.title,
        groupName: v.groupName,
        colorHex: v.colorHex,
      );
    }
  } on FormatException {
    return null;
  }
  return null;
}

/// "Miércoles, 16 de diciembre".
String textoDelDia(LocalDate d) {
  const dias = [
    'Lunes',
    'Martes',
    'Miércoles',
    'Jueves',
    'Viernes',
    'Sábado',
    'Domingo',
  ];
  return '${dias[d.isoWeekday - 1]}, ${d.day} de ${nombresDeMes[d.month - 1]}';
}

class FriendScheduleScreen extends ConsumerStatefulWidget {
  const FriendScheduleScreen({super.key, required this.userId});

  final String userId;

  @override
  ConsumerState<FriendScheduleScreen> createState() =>
      _FriendScheduleScreenState();
}

class _FriendScheduleScreenState extends ConsumerState<FriendScheduleScreen> {
  LocalDate? _dia;

  void _volver() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/social');
    }
  }

  @override
  Widget build(BuildContext context) {
    final LocalDate dia = _dia ?? ref.watch(currentDayProvider);
    String? nombre;
    for (final f
        in ref.watch(friendsListProvider).value?.data.friends ??
            const <Friend>[]) {
      if (f.userId == widget.userId) nombre = f.displayName;
    }
    final consulta = (userId: widget.userId, date: dia);
    final datos = ref.watch(friendScheduleProvider(consulta));
    final tema = Theme.of(context);
    return Scaffold(
      key: const Key('pantalla-cuadrante-amigo'),
      appBar: TopBar(
        // Título corto: el nombre va entero debajo (CI del PR #22).
        title: 'Cuadrante',
        leading: const BackButton(),
        actions: [
          IconButton(
            key: const Key('cuadrante-amigo-actualizar'),
            tooltip: 'Actualizar',
            icon: const Icon(AppIcons.refresh),
            onPressed: () => ref.invalidate(friendScheduleSourceProvider),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Semantics(
                header: true,
                child: Text(
                  nombre ?? 'Tu amigo',
                  key: const Key('cuadrante-amigo-nombre'),
                  textAlign: TextAlign.center,
                  style: tema.textTheme.titleMedium,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
              child: Row(
                children: [
                  IconButton(
                    key: const Key('cuadrante-amigo-anterior'),
                    tooltip: 'Día anterior',
                    icon: const Icon(AppIcons.previous),
                    onPressed: () => setState(() => _dia = dia.addDays(-1)),
                  ),
                  Expanded(
                    child: Text(
                      textoDelDia(dia),
                      key: const Key('cuadrante-amigo-dia'),
                      textAlign: TextAlign.center,
                      style: tema.textTheme.titleMedium,
                    ),
                  ),
                  IconButton(
                    key: const Key('cuadrante-amigo-siguiente'),
                    tooltip: 'Día siguiente',
                    icon: const Icon(AppIcons.next),
                    onPressed: () => setState(() => _dia = dia.addDays(1)),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                'Horario local de ${nombre ?? 'tu amigo'}',
                key: const Key('cuadrante-amigo-zona'),
                textAlign: TextAlign.center,
                style: tema.textTheme.bodySmall?.copyWith(
                  color: tema.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: switch (datos) {
                AsyncValue(value: final r?) => _Dia(dia: dia, respuesta: r),
                AsyncError(:final error)
                    when error is SocialException &&
                        error.code == 'not_found' =>
                  Center(
                    child: EmptyState(
                      key: const Key('cuadrante-amigo-sin-permiso'),
                      title: textoSinPermiso,
                      message:
                          'Puede que ya no seáis amigos o que haya dejado de '
                          'compartir su cuadrante.',
                      icon: AppIcons.hidden,
                      action: FilledButton(
                        onPressed: _volver,
                        child: const Text('Volver'),
                      ),
                    ),
                  ),
                AsyncError(:final error) => Padding(
                  padding: const EdgeInsets.all(16),
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: AppNotice(
                      key: const Key('cuadrante-amigo-error'),
                      kind: NoticeKind.error,
                      message: error is SocialException
                          ? error.message
                          : 'Ha ocurrido un error inesperado. Inténtalo de '
                                'nuevo.',
                      actionLabel: 'Actualizar',
                      onAction: () =>
                          ref.invalidate(friendScheduleSourceProvider),
                    ),
                  ),
                ),
                _ => const Center(child: CircularProgressIndicator()),
              },
            ),
          ],
        ),
      ),
    );
  }
}

const _altoHora = 56.0;
const _anchoHoras = 52.0;

class _Dia extends StatefulWidget {
  const _Dia({required this.dia, required this.respuesta});

  final LocalDate dia;
  final FriendScheduleResponse respuesta;

  @override
  State<_Dia> createState() => _DiaState();
}

class _DiaState extends State<_Dia> {
  final bloques = <String, FriendBlock>{};
  final tramos = <DaySlice>[];
  late final ScrollController _scroll;

  @override
  void initState() {
    super.initState();
    _repartir();
    // Empieza una hora antes del primer elemento.
    final primera = tramos.isEmpty
        ? 8 * 60
        : tramos.map((s) => s.startMinute).reduce((a, b) => a < b ? a : b);
    _scroll = ScrollController(
      initialScrollOffset: ((primera ~/ 60) - 1).clamp(0, 23) * _altoHora,
    );
  }

  @override
  void didUpdateWidget(_Dia old) {
    super.didUpdateWidget(old);
    if (old.respuesta != widget.respuesta || old.dia != widget.dia) {
      _repartir();
    }
  }

  void _repartir() {
    bloques.clear();
    tramos.clear();
    for (final item in widget.respuesta.items) {
      final b = friendBlockOf(item);
      if (b == null) continue;
      final s = sliceForDay(b.occurrence, widget.dia);
      if (s == null) continue;
      bloques[b.id] = b;
      tramos.add(s);
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (tramos.isEmpty) {
      return const Center(
        child: EmptyState(
          key: Key('cuadrante-amigo-vacio'),
          title: 'Nada que ver este día',
          message: 'No tiene tareas con hora que puedas ver.',
          icon: AppIcons.navSchedule,
        ),
      );
    }
    final reparto = layoutColumns(tramos);
    final marcas = [
      for (final s in tramos)
        if (s.isMark) s,
    ];
    final tema = Theme.of(context);
    return LayoutBuilder(
      builder: (context, caja) {
        final ancho = caja.maxWidth - _anchoHoras - 8;
        return SingleChildScrollView(
          key: const Key('cuadrante-amigo-dia-scroll'),
          controller: _scroll,
          child: SizedBox(
            height: _altoHora * 24,
            child: Stack(
              children: [
                for (var h = 0; h < 24; h++)
                  Positioned(
                    top: h * _altoHora,
                    left: 0,
                    right: 0,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: _anchoHoras,
                          child: Padding(
                            // Sin tocar los bloques: el contraste se mide en su caja.
                            padding: const EdgeInsets.fromLTRB(8, 2, 8, 0),
                            child: Text(
                              '${h.toString().padLeft(2, '0')}:00',
                              style: tema.textTheme.labelSmall?.copyWith(
                                color: tema.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ),
                        Expanded(
                          child: Divider(
                            height: 1,
                            color: tema.colorScheme.outlineVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                for (final p in reparto.placed)
                  if (!p.hidden)
                    Positioned(
                      top: p.slice.startMinute / 60 * _altoHora,
                      height:
                          ((p.slice.endMinute! - p.slice.startMinute) /
                                  60 *
                                  _altoHora)
                              .clamp(20.0, double.infinity),
                      left: _anchoHoras + p.column * ancho / p.columns,
                      width: ancho / p.columns - 2,
                      child: _Bloque(
                        bloque: bloques[p.slice.occurrence.taskId]!,
                        slice: p.slice,
                      ),
                    ),
                for (final g in reparto.overflowGroups)
                  Positioned(
                    top: g.startMinute / 60 * _altoHora,
                    right: 4,
                    child: Chip(
                      label: Text('+${g.slices.length}'),
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
                for (final m in marcas)
                  Positioned(
                    top: m.startMinute / 60 * _altoHora - 10,
                    left: _anchoHoras,
                    right: 4,
                    child: _Marca(
                      bloque: bloques[m.occurrence.taskId]!,
                      slice: m,
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

String _hora(int minutos) =>
    '${(minutos ~/ 60).toString().padLeft(2, '0')}:'
    '${(minutos % 60).toString().padLeft(2, '0')}';

class _Bloque extends StatelessWidget {
  const _Bloque({required this.bloque, required this.slice});

  final FriendBlock bloque;
  final DaySlice slice;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final oscuro = tema.brightness == Brightness.dark;
    final Color fondo;
    final Color texto;
    final Color borde;
    if (bloque.busy) {
      fondo = tema.colorScheme.surfaceContainerHighest;
      texto = tema.colorScheme.onSurfaceVariant;
      borde = tema.colorScheme.outline;
    } else {
      final c = colorDeHex(bloque.colorHex);
      borde = c;
      fondo = Color.alphaBlend(
        c.withValues(alpha: oscuro ? 0.32 : 0.16),
        tema.colorScheme.surface,
      );
      texto = tema.colorScheme.onSurface;
    }
    final titulo = bloque.busy ? 'OCUPADO' : bloque.title ?? '';
    final horas = '${_hora(slice.startMinute)}–${_hora(slice.endMinute!)}';
    return Semantics(
      label: bloque.busy
          ? 'Ocupado, $horas'
          : '$titulo, $horas, ${bloque.groupName ?? ''}',
      excludeSemantics: true,
      child: DecoratedBox(
        key: Key('cuadrante-amigo-bloque-${bloque.id}'),
        decoration: BoxDecoration(
          color: fondo,
          borderRadius: BorderRadius.circular(6),
          border: Border(left: BorderSide(color: borde, width: 3)),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(6, 2, 4, 2),
          child: Text(
            titulo,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: tema.textTheme.labelMedium?.copyWith(
              color: texto,
              fontWeight: bloque.busy ? FontWeight.w600 : null,
              letterSpacing: bloque.busy ? 0.6 : null,
            ),
          ),
        ),
      ),
    );
  }
}

/// Hora sin duración: punto y título en una línea.
class _Marca extends StatelessWidget {
  const _Marca({required this.bloque, required this.slice});

  final FriendBlock bloque;
  final DaySlice slice;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final color = bloque.busy
        ? tema.colorScheme.outline
        : colorDeHex(bloque.colorHex);
    final titulo = bloque.busy ? 'OCUPADO' : bloque.title ?? '';
    return Semantics(
      label: '$titulo, ${_hora(slice.startMinute)}',
      excludeSemantics: true,
      child: Row(
        key: Key('cuadrante-amigo-marca-${bloque.id}'),
        children: [
          Icon(AppIcons.groupDot, fill: 1, size: 12, color: color),
          const SizedBox(width: 6),
          Flexible(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                color: tema.colorScheme.surface,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                '${_hora(slice.startMinute)} · $titulo',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: tema.textTheme.labelMedium,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
