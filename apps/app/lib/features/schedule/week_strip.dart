import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';

import 'calendar_grid.dart';
import 'day_screen.dart' show nombresDeDia, nombresDeMes;
import 'schedule_providers.dart';

const _iniciales = ['L', 'M', 'X', 'J', 'V', 'S', 'D'];

/// Días que dibuja la tira: los 7 de la semana del ancla o las semanas del mes
/// (sin las filas que quedan enteras fuera del mes).
List<LocalDate> stripDays(CalendarMode modo, LocalDate ancla) {
  if (modo == CalendarMode.week) return weekDays(ancla);
  final dias = monthGrid(ancla);
  final filas = <List<LocalDate>>[
    for (var f = 0; f < 6; f++) dias.sublist(f * 7, f * 7 + 7),
  ];
  return [
    for (final fila in filas)
      if (fila.any((d) => d.month == ancla.month)) ...fila,
  ];
}

/// Tira del Calendario (lámina 6): semana o mes de lunes a domingo, con un punto
/// bajo los días con tareas, hoy con anillo y el día elegido relleno. Es un solo
/// grupo de foco (PU-25 de la 004): el tabulador entra una vez y las flechas
/// mueven el día elegido (izquierda y derecha un día, arriba y abajo una semana);
/// las celdas no son paradas de tabulación.
class WeekStrip extends StatefulWidget {
  const WeekStrip({
    super.key,
    required this.mode,
    required this.anchor,
    required this.today,
    required this.selected,
    required this.dots,
    required this.groups,
    required this.onSelect,
  });

  final CalendarMode mode;
  final LocalDate anchor;
  final LocalDate today;
  final LocalDate selected;
  final Map<LocalDate, DayDots> dots;
  final Map<String, LocalTaskGroup> groups;
  final ValueChanged<LocalDate> onSelect;

  @override
  State<WeekStrip> createState() => _WeekStripState();
}

class _WeekStripState extends State<WeekStrip> {
  bool _conFoco = false;

  KeyEventResult _tecla(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    final paso = switch (k) {
      LogicalKeyboardKey.arrowLeft => -1,
      LogicalKeyboardKey.arrowRight => 1,
      LogicalKeyboardKey.arrowUp => -7,
      LogicalKeyboardKey.arrowDown => 7,
      _ => null,
    };
    if (paso == null) return KeyEventResult.ignored;
    widget.onSelect(widget.selected.addDays(paso));
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final dias = stripDays(widget.mode, widget.anchor);
    return Focus(
      key: const Key('tira-foco'),
      onKeyEvent: _tecla,
      onFocusChange: (v) => setState(() => _conFoco = v),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Column(
          children: [
            ExcludeSemantics(
              child: Row(
                children: [
                  for (final i in _iniciales)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Text(
                          i,
                          textAlign: TextAlign.center,
                          style: tema.textTheme.labelMedium?.copyWith(
                            color: tema.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            for (var f = 0; f < dias.length ~/ 7; f++)
              Row(
                children: [
                  for (final d in dias.sublist(f * 7, f * 7 + 7))
                    Expanded(
                      child: _Dia(
                        dia: d,
                        delPeriodo:
                            widget.mode == CalendarMode.week ||
                            d.month == widget.anchor.month,
                        esHoy: d == widget.today,
                        elegido: d == widget.selected,
                        conFoco: _conFoco && d == widget.selected,
                        puntos: widget.dots[d],
                        grupos: widget.groups,
                        onTap: () => widget.onSelect(d),
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _Dia extends StatelessWidget {
  const _Dia({
    required this.dia,
    required this.delPeriodo,
    required this.esHoy,
    required this.elegido,
    required this.conFoco,
    required this.puntos,
    required this.grupos,
    required this.onTap,
  });

  final LocalDate dia;
  final bool delPeriodo;
  final bool esHoy;
  final bool elegido;
  final bool conFoco;
  final DayDots? puntos;
  final Map<String, LocalTaskGroup> grupos;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final c = tema.colorScheme;
    final resumen = puntos == null ? null : resumenDeDia(puntos!, grupos);
    final etiqueta =
        '${nombresDeDia[dia.isoWeekday - 1]} ${dia.day} de '
        '${nombresDeMes[dia.month - 1]}, ${resumen ?? 'sin tareas'}'
        '${esHoy ? ', hoy' : ''}';
    final colorNumero = elegido
        ? c.onPrimary
        : esHoy
        ? c.primary
        : delPeriodo
        ? c.onSurface
        : c.onSurfaceVariant;
    final circulo = Container(
      key: Key(
        elegido
            ? 'elegido-$dia'
            : esHoy
            ? 'hoy-$dia'
            : 'num-$dia',
      ),
      width: 40,
      height: 40,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: elegido ? c.primary : null,
        border: conFoco
            ? Border.all(color: c.onSurface, width: 2)
            : (esHoy && !elegido)
            ? Border.all(color: c.primary, width: 2)
            : null,
      ),
      // Con la letra al 200 % no cabe en el círculo: se reduce, no se recorta.
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          '${dia.day}',
          softWrap: false,
          style: tema.textTheme.titleMedium?.copyWith(
            color: colorNumero,
            fontWeight: (elegido || esHoy) ? FontWeight.w700 : null,
          ),
        ),
      ),
    );
    return Semantics(
      label: etiqueta,
      button: true,
      selected: elegido,
      excludeSemantics: true,
      child: InkWell(
        key: Key('dia-$dia'),
        onTap: onTap,
        // La tira es un solo grupo de foco: la celda no es parada de tabulación.
        canRequestFocus: false,
        customBorder: const StadiumBorder(),
        child: SizedBox(
          height: 56,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              circulo,
              const SizedBox(height: 4),
              Container(
                key: puntos == null ? null : Key('punto-$dia'),
                width: 5,
                height: 5,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: puntos == null
                      ? null
                      : elegido
                      ? c.primary
                      : c.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
