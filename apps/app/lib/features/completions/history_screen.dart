// Historial de completados (spec 009, T018; research R9): `/perfil/historial`, con entrada desde el
// Perfil. Del más reciente al más antiguo, por días (en la zona del perfil), de 50 en 50, sin red.
// Cada fila lleva sus iconos de copa, publicado, foto y comentario; al tocarla se abre la hoja del
// completado. Una tarea borrada sale como "Tarea borrada", sin acciones.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/alarms/time_zones.dart';
import 'package:taskillo/core/breakpoints.dart';
import 'package:taskillo/core/theme.dart';
import 'package:taskillo/domain/clock_time.dart';
import 'package:taskillo/features/tasks/task_detail.dart'
    show textoDeFechaCompleta;
import 'package:taskillo/shared/ui/app_icons.dart';
import 'package:taskillo/shared/ui/empty_state.dart';
import 'package:taskillo/shared/ui/section_header.dart';
import 'package:taskillo/shared/ui/top_bar.dart';
import 'package:taskillo/sync/offline_notice.dart';
import 'package:taskillo/sync/sync_indicator.dart';

import 'completion_marks.dart';
import 'completion_sheet.dart';
import 'history.dart';

class HistoryScreen extends ConsumerWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pagina = ref.watch(historyProvider);
    final zona = ref.watch(userTimeZoneProvider);
    final p = pagina.value;
    Widget cuerpo;
    if (p == null) {
      cuerpo = const Center(child: CircularProgressIndicator());
    } else if (p.entries.isEmpty) {
      cuerpo = const Center(
        child: SingleChildScrollView(
          padding: EdgeInsets.all(16),
          child: EmptyState(
            key: Key('historial-vacio'),
            icon: AppIcons.history,
            title: 'Todavía no has completado nada',
            message:
                'Aquí verás lo que completes, con su comentario, su foto y si '
                'está publicado.',
          ),
        ),
      );
    } else {
      final filas = <Widget>[];
      String? diaAnterior;
      for (final e in p.entries) {
        final instante = DateTime.fromMillisecondsSinceEpoch(
          e.completion.completedAt,
          isUtc: true,
        );
        final dia = localDateIn(zona, instante);
        if (dia.toString() != diaAnterior) {
          diaAnterior = dia.toString();
          filas.add(SectionHeader(textoDeFechaCompleta(dia)));
        }
        filas.add(
          _Fila(
            entrada: e,
            hora: formatClockTime(localMinuteIn(zona, instante)),
          ),
        );
      }
      if (p.hasMore) {
        filas.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Center(
              child: OutlinedButton(
                key: const Key('historial-mas'),
                onPressed: () => ref.read(historyLimitProvider.notifier).more(),
                child: const Text('Ver más'),
              ),
            ),
          ),
        );
      }
      cuerpo = Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: anchoMaximoDeLista),
          child: ListView(
            key: const Key('historial-lista'),
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: filas,
          ),
        ),
      );
    }
    return Scaffold(
      key: const Key('pantalla-historial'),
      appBar: const TopBar(
        title: 'Historial de completados',
        leading: BackButton(),
        sync: SyncIndicator(),
      ),
      body: OfflineNoticeArea(child: SafeArea(child: cuerpo)),
    );
  }
}

class _Fila extends StatelessWidget {
  const _Fila({required this.entrada, required this.hora});

  final HistoryEntry entrada;
  final String hora;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final esquema = tema.colorScheme;
    final c = entrada.completion;
    final borrada = entrada.task == null;
    final estado = publishStateOf(c);
    final atenuado = esquema.onSurfaceVariant;
    final comentario = c.comment;
    Icon icono(
      IconData i,
      String etiqueta, {
      Color? color,
      bool relleno = false,
    }) => Icon(
      i,
      size: 18,
      color: color ?? atenuado,
      fill: relleno ? 1 : null,
      semanticLabel: etiqueta,
    );
    final iconos = <Widget>[
      if (c.pointsAwarded == 1)
        icono(
          AppIcons.trophy,
          'Copa',
          color: context.tokens.warning,
          relleno: true,
        ),
      if (estado == PublishState.published)
        icono(AppIcons.published, 'Publicado', color: esquema.primary),
      if (estado == PublishState.pending)
        icono(AppIcons.publishPending, 'Publicación pendiente'),
      if (entrada.hasPhoto) icono(AppIcons.photo, 'Con foto'),
      if (comentario != null && comentario.isNotEmpty)
        icono(AppIcons.comment, 'Con comentario'),
    ];
    return ListTile(
      key: Key('historial-${c.id}'),
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      title: Text(
        entrada.task?.title ?? textoTareaBorrada,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: borrada
            ? tema.textTheme.bodyLarge!.copyWith(
                color: atenuado,
                fontStyle: FontStyle.italic,
              )
            : null,
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(hora),
          if (comentario != null && comentario.isNotEmpty)
            Text(comentario, maxLines: 2, overflow: TextOverflow.ellipsis),
        ],
      ),
      trailing: iconos.isEmpty ? null : Wrap(spacing: 4, children: iconos),
      onTap: borrada ? null : () => showCompletionSheet(context, c.id),
    );
  }
}
