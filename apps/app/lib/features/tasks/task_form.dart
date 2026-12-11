import 'dart:convert' show jsonEncode;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/domain/clock_time.dart';
import 'package:taskillo/domain/occurrences/engine.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/groups/catalogo.dart';
import 'package:taskillo/features/schedule/day_layout.dart';
import 'package:taskillo/features/schedule/day_screen.dart'
    show nombresDeDia, nombresDeMes;
import 'package:taskillo/shared/confirmar_salida.dart';
import 'package:taskillo/shared/ui/app_icons.dart';

import 'edit_scope_dialog.dart';
import 'pending_deletions.dart';
import 'rule_text.dart';
import 'tasks_providers.dart';
import 'tasks_repository.dart';

/// Minutos de aviso que ofrece la interfaz (research R12).
const opcionesAvisoMinutos = [0, 5, 10, 15, 30, 60, 120, 1440];

/// Duraciones que ofrece la interfaz, en minutos.
const opcionesDuracion = [15, 30, 45, 60, 90, 120, 180, 240, 480];

const _nombresDias = [
  'Lunes',
  'Martes',
  'Miércoles',
  'Jueves',
  'Viernes',
  'Sábado',
  'Domingo',
];
const _letrasDias = ['L', 'M', 'X', 'J', 'V', 'S', 'D'];

enum _Repeticion { no, diaria, semanal, mensual }

const _ayudaBloqueado = 'Para cambiar esto, edita esta y las siguientes';

String _etiquetaAviso(int m) => switch (m) {
  0 => 'A la hora de inicio',
  60 => '1 hora antes',
  120 => '2 horas antes',
  1440 => '1 día antes',
  _ => '$m minutos antes',
};

String _etiquetaDuracion(int m) {
  if (m < 60) return '$m minutos';
  final h = m ~/ 60, r = m % 60;
  final horas = h == 1 ? '1 hora' : '$h horas';
  return r == 0 ? horas : '$horas $r min';
}

/// "Miércoles, 9 de diciembre de 2026" (lámina 7, debajo de los atajos de fecha).
String fechaCompleta(LocalDate d) {
  final dia = nombresDeDia[d.isoWeekday - 1];
  return '${dia[0].toUpperCase()}${dia.substring(1)}, ${d.day} de '
      '${nombresDeMes[d.month - 1]} de ${d.year}';
}

/// Hora de inicio que se propone al activar "Hora de inicio" sin hora escrita.
const _horaPorDefecto = 9 * 60;

String _dmy(LocalDate d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/'
    '${d.year.toString().padLeft(4, '0')}';

/// `dd/mm/aaaa` (también `d/m/aaaa`); `null` si no es una fecha real.
LocalDate? _leerFecha(String s) {
  final m = RegExp(r'^(\d{1,2})/(\d{1,2})/(\d{4})$').firstMatch(s.trim());
  if (m == null) return null;
  try {
    return LocalDate(int.parse(m[3]!), int.parse(m[2]!), int.parse(m[1]!));
  } on ArgumentError {
    return null;
  }
}

/// `HH:MM` (también `H:MM`); `null` si no es una hora.
int? _leerHora(String s) {
  final m = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(s.trim());
  if (m == null) return null;
  try {
    return parseClockTime('${m[1]!.padLeft(2, '0')}:${m[2]}');
  } on FormatException {
    return null;
  }
}

/// Formulario de crear (sin [tarea]) y editar una tarea. Guarda en la base
/// local y cierra sin esperar a la red. En escritorio, Intro en el título
/// guarda y Esc cancela.
///
/// Las reglas de validación son las del repositorio (research R12): el
/// formulario solo impide combinaciones que no puede construir y muestra el
/// mensaje del repositorio si este rechaza algo.
class TaskFormScreen extends ConsumerStatefulWidget {
  const TaskFormScreen({
    super.key,
    this.tarea,
    this.inicial,
    this.ocurrencia,
    this.alcance,
  });

  /// Tarea que se edita; `null` para crear.
  final LocalTask? tarea;

  /// Ocurrencia que se edita de una recurrente (con [alcance]).
  final Occurrence? ocurrencia;

  /// Alcance de la edición de una recurrente (research R6).
  final EditScope? alcance;

  /// Valores de partida al crear (p. ej. el título del alta rápida).
  final TaskValues? inicial;

  @override
  ConsumerState<TaskFormScreen> createState() => _TaskFormScreenState();
}

class _TaskFormScreenState extends ConsumerState<TaskFormScreen> {
  late final TextEditingController _titulo;
  late final TextEditingController _fecha;
  late final TextEditingController _fin;
  late final TextEditingController _hora;
  late final TextEditingController _horaAlarma;
  late final TextEditingController _notas;
  String? _grupoId;
  _Repeticion _rep = _Repeticion.no;
  final Set<int> _dias = {};
  int _diaMes = 1;
  int? _duracion;
  int? _aviso;
  bool _alarmaFija = false;

  /// Interruptor "Hora de inicio" (lámina 7).
  bool _conHora = false;
  String? _error;
  bool _guardando = false;

  /// Foto de lo que hay en el formulario al abrirlo: salir pregunta solo si
  /// ahora es distinto (cambiar y devolverlo al valor original no cuenta).
  late final String _huellaInicial;

  String _huella() => [
    _titulo.text.trim(),
    _notas.text.trim(),
    _grupoId,
    _rep.name,
    ([..._dias]..sort()).join(','),
    _diaMes,
    _fecha.text.trim(),
    _fin.text.trim(),
    _conHora,
    _hora.text.trim(),
    _duracion,
    _aviso,
    _alarmaFija,
    _horaAlarma.text.trim(),
  ].join('|');

  bool get _hayCambios => _huella() != _huellaInicial;

  LocalDate get _hoy => ref.read(todayProvider)();
  bool get _editando => widget.tarea != null;

  /// "Solo esta": solo fecha, hora y duración; el resto, desactivado.
  bool get _soloEsta => widget.alcance == EditScope.soloEsta;

  /// "Esta y las siguientes": formulario completo desde la ocurrencia.
  bool get _siguientes => widget.alcance == EditScope.estaYSiguientes;

  @override
  void initState() {
    super.initState();
    assert(
      widget.tarea == null ||
          widget.tarea!.recurrenceType == null ||
          (widget.ocurrencia != null && widget.alcance != null),
      'Una recurrente se edita con un alcance (solo esta / esta y las siguientes)',
    );
    final t = widget.tarea;
    final v = t != null ? TaskValues.fromLocal(t) : widget.inicial;
    _titulo = TextEditingController(text: v?.title ?? '');
    _notas = TextEditingController(text: v?.notes ?? '');
    _grupoId = v?.groupId;
    final tipo = v?.recurrenceType;
    _rep = switch (tipo) {
      null => _Repeticion.no,
      RecurrenceType.daily => _Repeticion.diaria,
      RecurrenceType.weekly => _Repeticion.semanal,
      RecurrenceType.monthly => _Repeticion.mensual,
    };
    final o = widget.ocurrencia;
    final fecha = _soloEsta && o != null
        ? o.date
        : _siguientes && o != null
        ? o.occurrenceDate
        : tipo == null
        ? v?.scheduledDate
        : v?.recurrenceStartDate;
    _fecha = TextEditingController(text: fecha == null ? '' : _dmy(fecha));
    final fin = v?.recurrenceEndDate;
    _fin = TextEditingController(text: fin == null ? '' : _dmy(fin));
    final dias = v?.recurrenceDays;
    if (dias != null) {
      if (_rep == _Repeticion.semanal) _dias.addAll(dias);
      if (_rep == _Repeticion.mensual && dias.isNotEmpty) _diaMes = dias.first;
    }
    final hora = _soloEsta && o != null ? o.startTime : v?.startTime;
    _conHora = hora != null;
    _hora = TextEditingController(
      text: hora == null ? '' : formatClockTime(hora),
    );
    _duracion = _soloEsta && o != null ? o.durationMinutes : v?.durationMinutes;
    _aviso = v?.alarmOffsetMinutes;
    final fija = v?.alarmTime;
    _alarmaFija = fija != null;
    _horaAlarma = TextEditingController(
      text: fija == null ? '' : formatClockTime(fija),
    );
    _huellaInicial = _huella();
  }

  @override
  void dispose() {
    for (final c in [_titulo, _fecha, _fin, _hora, _horaAlarma, _notas]) {
      c.dispose();
    }
    super.dispose();
  }

  // --- Lectura del estado --------------------------------------------------

  int get _largoTitulo => _titulo.text.trim().length;
  bool get _repite => _rep != _Repeticion.no;

  String? _errorFecha(TextEditingController c) {
    if (c.text.trim().isEmpty) return null;
    final f = _leerFecha(c.text);
    if (f == null) return 'Escribe la fecha como dd/mm/aaaa';
    if (f.year < 2000 || f.year > 2100) {
      return 'La fecha debe estar entre 2000 y 2100';
    }
    return null;
  }

  String? _errorHora(TextEditingController c) =>
      c.text.trim().isNotEmpty && _leerHora(c.text) == null
      ? 'Escribe la hora como HH:MM'
      : null;

  /// Fecha de la tarea o, si se repite, de su inicio (hoy si no hay).
  LocalDate? get _fechaElegida => _leerFecha(_fecha.text);

  /// Hay una fecha o una repetición: hora y alarma tienen sentido.
  bool get _hayCuando => _repite || _fechaElegida != null;

  int? get _horaInicio => _hayCuando && _conHora ? _leerHora(_hora.text) : null;

  /// Error del campo "Empieza": con el interruptor encendido la hora es obligatoria.
  String? get _errorHoraInicio {
    if (!_conHora || !_hayCuando) return null;
    if (_hora.text.trim().isEmpty) return 'Escribe la hora como HH:MM';
    return _errorHora(_hora);
  }

  bool get _valido {
    if (_largoTitulo < 1 || _largoTitulo > maxTituloTarea) return false;
    if (_notas.text.length > maxNotasTarea) return false;
    if (_errorFecha(_fecha) != null || _errorFecha(_fin) != null) return false;
    if (_errorHoraInicio != null) return false;
    if (_horaInicio == null && _alarmaFija && _hayCuando) {
      if (_leerHora(_horaAlarma.text) == null) return false;
    }
    if (_rep == _Repeticion.semanal && _dias.isEmpty) return false;
    if (_soloEsta && (_fechaElegida == null || _errorSoloEsta != null)) {
      return false;
    }
    return true;
  }

  /// "Solo esta" no puede quitar la hora de la plantilla (una excepción con
  /// `NULL` conserva la de la tarea; research R6).
  String? get _errorSoloEsta {
    if (!_soloEsta) return null;
    final plantilla = widget.tarea!.startTime;
    if (plantilla != null && _horaInicio == null) {
      return 'La hora de la tarea no se puede quitar solo en esta ocurrencia';
    }
    return null;
  }

  /// Texto bajo la hora (lámina 7): "Termina a las 11:00", "Termina a las 01:00
  /// del día siguiente" o "Sin duración, es un aviso a esa hora"; `null` sin hora.
  String? get _textoFin {
    final inicio = _horaInicio, dur = _duracion;
    if (inicio == null) return null;
    if (dur == null) return 'Sin duración, es un aviso a esa hora';
    final fin = inicio + dur;
    if (fin < 1440) return 'Termina a las ${formatClockTime(fin)}';
    return 'Termina a las ${formatClockTime(fin - 1440)} del día siguiente';
  }

  TaskValues _valores() {
    final hora = _horaInicio;
    final fecha = _fechaElegida;
    final inicio = _repite ? (fecha ?? _hoy) : null;
    final tipo = switch (_rep) {
      _Repeticion.no => null,
      _Repeticion.diaria => RecurrenceType.daily,
      _Repeticion.semanal => RecurrenceType.weekly,
      _Repeticion.mensual => RecurrenceType.monthly,
    };
    final notas = _notas.text;
    return TaskValues(
      title: _titulo.text,
      groupId: _grupoId,
      notes: notas.trim().isEmpty ? null : notas,
      scheduledDate: _repite ? null : fecha,
      startTime: hora,
      durationMinutes: hora == null ? null : _duracion,
      alarmOffsetMinutes: hora == null ? null : _aviso,
      alarmTime: hora == null && _hayCuando && _alarmaFija
          ? _leerHora(_horaAlarma.text)
          : null,
      recurrenceType: tipo,
      recurrenceDays: switch (_rep) {
        _Repeticion.semanal => (_dias.toList()..sort()),
        _Repeticion.mensual => [_diaMes],
        _ => null,
      },
      recurrenceStartDate: inicio,
      recurrenceEndDate: _repite ? _leerFecha(_fin.text) : null,
    );
  }

  // --- Acciones ------------------------------------------------------------

  void _cancelar() => Navigator.of(context).maybePop();

  /// Títulos de las tareas con las que se solaparía la que se guarda (FR-009, research R8):
  /// solo con fecha, hora y duración; las marcas, la propia tarea y las que tienen un
  /// borrado pendiente ("Deshacer") no cuentan. Si la tarea cruza la medianoche, se compara
  /// también su cola con lo que empieza el día siguiente. Es informativo: un fallo al
  /// consultar nunca impide guardar.
  Future<List<String>> _solapadas(TasksRepository repo) async {
    final dia = _soloEsta ? _fechaElegida : _valores().scheduledDate;
    final hora = _horaInicio, duracion = _duracion;
    if (dia == null || hora == null || duracion == null) return const [];
    final ocultas = ref.read(pendingDeletionsProvider).tareas;
    try {
      final titulos = <String, String>{};
      Future<void> comparar(LocalDate d, int desde, int largo) async {
        final delDia = await repo
            .watchOccurrences(DateRange(d, d), mode: RangeMode.touches)
            .first;
        final porTramo = <DaySlice, String>{};
        final ids = <DaySlice, String>{};
        for (final o in delDia) {
          if (o.task.id == widget.tarea?.id || ocultas.contains(o.task.id)) {
            continue;
          }
          final tramo = sliceForDay(o.occurrence, d);
          if (tramo == null) continue;
          porTramo[tramo] = o.task.title;
          ids[tramo] = o.task.id;
        }
        for (final s in overlapsWith(porTramo.keys.toList(), desde, largo)) {
          titulos[ids[s]!] = porTramo[s]!;
        }
      }

      await comparar(dia, hora, duracion);
      final pasaDeMedianoche = hora + duracion - 1440;
      if (pasaDeMedianoche > 0) {
        await comparar(dia.addDays(1), 0, pasaDeMedianoche);
      }
      return titulos.values.toList();
    } on Exception {
      return const [];
    }
  }

  /// "Se solapa con «A»", "«A» y «B»" o "«A», «B» y «C»".
  String _textoDeSolape(List<String> titulos) {
    final q = [for (final t in titulos) '«$t»'];
    if (q.length == 1) return 'Se solapa con ${q.single}';
    return 'Se solapa con ${q.take(q.length - 1).join(', ')} y ${q.last}';
  }

  Future<void> _guardar() async {
    if (!_valido || _guardando) return;
    setState(() {
      _guardando = true;
      _error = null;
    });
    final repo = ref.read(tasksRepositoryProvider);
    final navigator = Navigator.of(context);
    final mensajes = ScaffoldMessenger.of(context);
    try {
      final solapadas = await _solapadas(repo);
      final t = widget.tarea;
      final o = widget.ocurrencia;
      if (t == null) {
        await repo.create(_valores());
      } else if (t.recurrenceType != null && o != null) {
        // Una recurrente nunca pasa por `update`: reescribiría su patrón y
        // las ocurrencias pasadas.
        if (_soloEsta) {
          final hora = _horaInicio;
          await repo.moveOnly(
            t.id,
            o.occurrenceDate,
            date: _fechaElegida!,
            startTime: hora,
            durationMinutes: hora == null ? null : _duracion,
          );
        } else {
          await repo.splitFrom(t, o.occurrenceDate, _valores());
        }
      } else {
        await repo.update(t.id, _valores());
      }
      if (solapadas.isNotEmpty) {
        mensajes
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(_textoDeSolape(solapadas))));
      }
      if (mounted) navigator.pop();
    } on TaskValidationException catch (e) {
      if (!mounted) return;
      setState(() {
        _guardando = false;
        _error = e.message;
      });
    } on ArgumentError {
      if (!mounted) return;
      setState(() {
        _guardando = false;
        _error = 'Esa ocurrencia ya no existe como era.';
      });
    } on StateError {
      if (!mounted) return;
      setState(() {
        _guardando = false;
        _error = 'Esa tarea ya no existe.';
      });
    }
  }

  void _cambio(VoidCallback f) => setState(() {
    f();
    _error = null;
  });

  void _elegirRepeticion(_Repeticion r) => _cambio(() {
    _rep = r;
    if (r == _Repeticion.no) return;
    if (_fecha.text.trim().isEmpty) _fecha.text = _dmy(_hoy);
    final inicio = _fechaElegida ?? _hoy;
    if (r == _Repeticion.semanal && _dias.isEmpty) {
      _dias.add(inicio.isoWeekday);
    }
    if (r == _Repeticion.mensual) _diaMes = inicio.day;
  });

  /// Selector de fecha del sistema (en español); escribe el resultado en [c].
  Future<void> _elegirFecha(TextEditingController c) async {
    final actual = _leerFecha(c.text) ?? _hoy;
    final r = await showDatePicker(
      context: context,
      initialDate: DateTime(actual.year, actual.month, actual.day),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      helpText: 'Elige la fecha',
      cancelText: 'Cancelar',
      confirmText: 'Aceptar',
    );
    if (r == null || !mounted) return;
    _cambio(() => c.text = _dmy(LocalDate(r.year, r.month, r.day)));
  }

  /// Selector de hora del sistema, en 24 horas; escribe `HH:MM` en [c].
  Future<void> _elegirHora(TextEditingController c, String titulo) async {
    final actual = _leerHora(c.text) ?? _horaPorDefecto;
    final r = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: actual ~/ 60, minute: actual % 60),
      initialEntryMode: TimePickerEntryMode.dial,
      helpText: titulo,
      cancelText: 'Cancelar',
      confirmText: 'Aceptar',
      builder: (context, hijo) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: hijo!,
      ),
    );
    if (r == null || !mounted) return;
    _cambio(() => c.text = formatClockTime(r.hour * 60 + r.minute));
  }

  // --- Construcción --------------------------------------------------------

  Widget _campoTexto({
    required Key clave,
    required TextEditingController controlador,
    required String etiqueta,
    String? ayuda,
    String? error,
    bool habilitado = true,
    TextInputType? teclado,
    List<TextInputFormatter>? formateadores,
    VoidCallback? alElegir,
    String? ayudaElegir,
    String? pista,
    IconData iconoElegir = AppIcons.calendar,
    bool iconoDelante = false,
  }) {
    final boton = alElegir == null
        ? null
        : IconButton(
            tooltip: ayudaElegir,
            icon: Icon(iconoElegir),
            onPressed: habilitado ? alElegir : null,
          );
    return TextField(
      key: clave,
      controller: controlador,
      enabled: habilitado,
      keyboardType: teclado,
      inputFormatters: formateadores,
      onChanged: (_) => _cambio(() {}),
      decoration: InputDecoration(
        labelText: etiqueta,
        hintText: pista,
        // Con pista ("Sin fin"), la etiqueta va arriba para que se lean las dos.
        floatingLabelBehavior: pista == null
            ? null
            : FloatingLabelBehavior.always,
        helperText: ayuda,
        helperMaxLines: 3,
        errorText: error,
        errorMaxLines: 3,
        border: const OutlineInputBorder(),
        prefixIcon: iconoDelante ? boton : null,
        suffixIcon: iconoDelante ? null : boton,
      ),
    );
  }

  static final _soloFechaHora = [
    FilteringTextInputFormatter.allow(RegExp(r'[0-9/:]')),
  ];

  Widget _seccion(String texto) => Padding(
    padding: const EdgeInsets.only(top: 24, bottom: 8),
    child: Semantics(
      header: true,
      child: Text(texto, style: Theme.of(context).textTheme.titleSmall),
    ),
  );

  /// "15 minutos antes (08:45)" (lámina 7): el aviso con la hora a la que sonará.
  String _etiquetaAvisoConHora(int m) {
    final inicio = _horaInicio;
    if (inicio == null) return _etiquetaAviso(m);
    final suena = inicio - m;
    final hora = formatClockTime(suena % 1440);
    final dia = suena < 0 && m != 1440 ? ' del día anterior' : '';
    return '${_etiquetaAviso(m)} ($hora$dia)';
  }

  /// Resumen de la regla que se está eligiendo, con el mismo texto que el
  /// detalle y Plantillas (`describeRule`): "De lunes a viernes".
  String get _resumenRegla {
    final tipo = switch (_rep) {
      _Repeticion.no => null,
      _Repeticion.diaria => 'DAILY',
      _Repeticion.semanal => 'WEEKLY',
      _Repeticion.mensual => 'MONTHLY',
    };
    final dias = switch (_rep) {
      _Repeticion.semanal => ([..._dias]..sort()),
      _Repeticion.mensual => [_diaMes],
      _ => null,
    };
    final t = LocalTask(
      id: '',
      title: '',
      recurrenceType: tipo,
      recurrenceDays: dias == null ? null : jsonEncode(dias),
    );
    return [describeRule(t), ?shortMonthNote(t)].join('. ');
  }

  void _marcarDias(List<int> dias) => _cambio(
    () => _dias
      ..clear()
      ..addAll(dias),
  );

  /// Regla en desplegable, siete círculos L-D con el resumen, "Desde" y "Hasta
  /// (opcional)" (lámina 7).
  Widget _repeticion(ThemeData tema) {
    final inicio = _fechaElegida ?? _hoy;
    final suave = tema.textTheme.bodySmall?.copyWith(
      color: tema.colorScheme.onSurfaceVariant,
    );
    final hasta = _campoTexto(
      clave: const Key('tarea-form-fin'),
      controlador: _fin,
      etiqueta: 'Hasta (opcional)',
      pista: 'Sin fin',
      ayuda: _soloEsta ? null : 'dd/mm/aaaa',
      habilitado: !_soloEsta,
      error: _errorFecha(_fin),
      teclado: TextInputType.datetime,
      formateadores: _soloFechaHora,
      alElegir: () => _elegirFecha(_fin),
      ayudaElegir: 'Elegir la fecha de fin',
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DropdownButtonFormField<_Repeticion>(
          key: const Key('tarea-form-repeticion'),
          initialValue: _rep,
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: 'Regla',
            border: OutlineInputBorder(),
          ),
          items: [
            if (!_siguientes)
              const DropdownMenuItem(
                value: _Repeticion.no,
                child: Text('No se repite'),
              ),
            const DropdownMenuItem(
              value: _Repeticion.diaria,
              child: Text('Cada día'),
            ),
            const DropdownMenuItem(
              value: _Repeticion.semanal,
              child: Text('Días de la semana'),
            ),
            const DropdownMenuItem(
              value: _Repeticion.mensual,
              child: Text('Cada mes'),
            ),
          ],
          onChanged: _soloEsta
              ? null
              : (r) => _elegirRepeticion(r ?? _Repeticion.no),
        ),
        if (_rep == _Repeticion.semanal) ...[
          const SizedBox(height: 8),
          Wrap(
            children: [
              for (var i = 0; i < 7; i++)
                DayCircle(
                  key: Key('tarea-form-dia-${i + 1}'),
                  letter: _letrasDias[i],
                  name: _nombresDias[i],
                  selected: _dias.contains(i + 1),
                  onChanged: _soloEsta
                      ? null
                      : (s) => _cambio(
                          () => s ? _dias.add(i + 1) : _dias.remove(i + 1),
                        ),
                ),
            ],
          ),
          Row(
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: _dias.isEmpty
                      ? Text(
                          'Elige al menos un día',
                          style: suave?.copyWith(color: tema.colorScheme.error),
                        )
                      : Semantics(
                          liveRegion: true,
                          child: Text(
                            _resumenRegla,
                            key: const Key('tarea-form-resumen-regla'),
                            style: suave,
                          ),
                        ),
                ),
              ),
              TextButton(
                key: const Key('tarea-form-lv'),
                onPressed: _soloEsta
                    ? null
                    : () => _marcarDias([1, 2, 3, 4, 5]),
                child: const Text('L–V', semanticsLabel: 'De lunes a viernes'),
              ),
              TextButton(
                key: const Key('tarea-form-sd'),
                onPressed: _soloEsta ? null : () => _marcarDias([6, 7]),
                child: const Text('S–D', semanticsLabel: 'Fines de semana'),
              ),
            ],
          ),
        ],
        if (_rep == _Repeticion.mensual) ...[
          const SizedBox(height: 12),
          DropdownButtonFormField<int>(
            key: const Key('tarea-form-dia-mes'),
            initialValue: _diaMes,
            decoration: const InputDecoration(
              labelText: 'Día del mes',
              border: OutlineInputBorder(),
            ),
            items: [
              for (var d = 1; d <= 31; d++)
                DropdownMenuItem(value: d, child: Text('Día $d')),
            ],
            onChanged: _soloEsta
                ? null
                : (d) => _cambio(() => _diaMes = d ?? inicio.day),
          ),
        ],
        if (_rep == _Repeticion.mensual)
          Padding(
            padding: const EdgeInsets.only(top: 8, left: 4),
            child: Text(
              _resumenRegla,
              key: const Key('tarea-form-resumen-regla'),
              style: suave,
            ),
          ),
        // "Desde" es la misma fecha que eligen los atajos de "Fecha". En "Solo
        // esta" la fecha es la de la ocurrencia y va arriba: solo queda "Hasta".
        if (_repite) ...[
          const SizedBox(height: 16),
          if (_soloEsta)
            hasta
          else
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _campoTexto(
                    clave: const Key('tarea-form-fecha'),
                    controlador: _fecha,
                    etiqueta: 'Desde',
                    ayuda: _siguientes ? 'Esta ocurrencia' : 'dd/mm/aaaa',
                    habilitado: !_siguientes,
                    error: _errorFecha(_fecha),
                    teclado: TextInputType.datetime,
                    formateadores: _soloFechaHora,
                    alElegir: () => _elegirFecha(_fecha),
                    ayudaElegir: 'Elegir la fecha de inicio',
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(child: hasta),
              ],
            ),
        ],
      ],
    );
  }

  /// Atajo de fecha elegido (lámina 7): hoy, mañana, otro día o sin fecha.
  String get _atajoElegido {
    final f = _fechaElegida;
    if (f == null) return _fecha.text.trim().isEmpty ? 'sin-fecha' : '';
    if (f == _hoy) return 'hoy';
    if (f == _hoy.addDays(1)) return 'manana';
    return 'otro-dia';
  }

  /// "Otro día": abre el selector; si se cancela, no cambia nada.
  Future<void> _otroDia() => _elegirFecha(_fecha);

  /// Atajos "Hoy", "Mañana", "Otro día" y "Sin fecha" con la fecha completa
  /// debajo (lámina 7). Al editar "esta y las siguientes" la fecha es la de la
  /// ocurrencia y no se cambia aquí.
  Widget _fechaSeccion(ThemeData tema) {
    final f = _fechaElegida;
    final elegido = _atajoElegido;
    Widget atajo(String clave, String texto, VoidCallback alTocar) =>
        ChoiceChip(
          key: Key('tarea-form-$clave'),
          label: Text(texto),
          selected: elegido == clave,
          onSelected: (_) => alTocar(),
        );
    final debajo = f != null
        ? fechaCompleta(f)
        : _fecha.text.trim().isEmpty
        ? 'Sin fecha: la tarea queda en «Sin fecha»'
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!_siguientes)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              atajo(
                'hoy',
                'Hoy',
                () => _cambio(() => _fecha.text = _dmy(_hoy)),
              ),
              atajo(
                'manana',
                'Mañana',
                () => _cambio(() => _fecha.text = _dmy(_hoy.addDays(1))),
              ),
              atajo('otro-dia', 'Otro día', _otroDia),
              if (!_repite && !_soloEsta)
                atajo('sin-fecha', 'Sin fecha', () => _cambio(_fecha.clear)),
            ],
          ),
        if (debajo != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              _siguientes ? '$debajo · desde esta ocurrencia' : debajo,
              key: const Key('tarea-form-fecha-completa'),
              style: tema.textTheme.bodyMedium?.copyWith(
                color: tema.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
      ],
    );
  }

  /// Interruptor "Hora de inicio" con "Empieza", "Duración" y el texto de fin
  /// (lámina 7). Sin fecha ni repetición no se puede activar.
  Widget _horaSeccion(ThemeData tema, List<int> duraciones) {
    // "Solo esta" no puede quitar la hora de la plantilla (research R6).
    final fija = _soloEsta && widget.tarea!.startTime != null;
    final activa = _conHora && _hayCuando;
    final duracionFija = _soloEsta && widget.tarea!.durationMinutes != null;
    final texto = _textoFin;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 16),
        SwitchListTile(
          key: const Key('tarea-form-con-hora'),
          contentPadding: EdgeInsets.zero,
          title: Text('Hora de inicio', style: tema.textTheme.titleSmall),
          subtitle: _hayCuando
              ? null
              : const Text('Elige una fecha o una repetición para poner hora'),
          value: activa,
          onChanged: !_hayCuando || (fija && activa)
              ? null
              : (v) => _cambio(() {
                  _conHora = v;
                  if (v && _hora.text.trim().isEmpty) {
                    _hora.text = formatClockTime(_horaPorDefecto);
                  }
                }),
        ),
        if (activa) ...[
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _campoTexto(
                  clave: const Key('tarea-form-hora'),
                  controlador: _hora,
                  etiqueta: 'Empieza',
                  error: _errorSoloEsta ?? _errorHoraInicio,
                  teclado: TextInputType.datetime,
                  formateadores: _soloFechaHora,
                  alElegir: () => _elegirHora(_hora, 'Elige la hora de inicio'),
                  ayudaElegir: 'Elegir la hora de inicio',
                  iconoElegir: AppIcons.time,
                  iconoDelante: true,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: DropdownButtonFormField<int?>(
                  key: const Key('tarea-form-duracion'),
                  initialValue: _duracion,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Duración',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    if (!duracionFija)
                      const DropdownMenuItem<int?>(
                        value: null,
                        child: Text(
                          'Sin duración',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    for (final m in duraciones)
                      DropdownMenuItem<int?>(
                        value: m,
                        child: Text(
                          _etiquetaDuracion(m),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (m) => _cambio(() => _duracion = m),
                ),
              ),
            ],
          ),
          if (texto != null)
            Padding(
              padding: const EdgeInsets.only(top: 8, left: 12),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  texto,
                  key: const Key('tarea-form-aviso-fin'),
                  style: tema.textTheme.bodySmall?.copyWith(
                    color: tema.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          if (duracionFija)
            Padding(
              padding: const EdgeInsets.only(top: 4, left: 12),
              child: Text(
                'La duración de la tarea no se puede quitar solo en esta '
                'ocurrencia',
                style: tema.textTheme.bodySmall?.copyWith(
                  color: tema.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ],
    );
  }

  /// Desplegable de grupo con su icono y su color (lámina 7).
  Widget _grupoCampo(ThemeData tema, List<LocalTaskGroup> grupos) {
    Widget fila(IconData icono, Color color, String nombre) => Row(
      children: [
        Icon(icono, size: 20, color: color, fill: 1),
        const SizedBox(width: 12),
        Flexible(child: Text(nombre, overflow: TextOverflow.ellipsis)),
      ],
    );
    return DropdownButtonFormField<String?>(
      key: const Key('tarea-form-grupo'),
      initialValue: grupos.any((g) => g.id == _grupoId) ? _grupoId : null,
      isExpanded: true,
      decoration: const InputDecoration(
        labelText: 'Grupo',
        border: OutlineInputBorder(),
      ),
      items: [
        DropdownMenuItem<String?>(
          value: null,
          child: fila(
            AppIcons.noGroup,
            tema.colorScheme.onSurfaceVariant,
            'Sin grupo',
          ),
        ),
        for (final g in grupos)
          DropdownMenuItem<String?>(
            value: g.id,
            child: fila(
              iconoDeGrupo(g.icon) ?? AppIcons.groupDot,
              colorDeGrupo(g, brillo: tema.brightness),
              g.name,
            ),
          ),
      ],
      onChanged: _soloEsta ? null : (g) => _cambio(() => _grupoId = g),
    );
  }

  @override
  Widget build(BuildContext context) {
    final grupos = ref.watch(visibleGroupsProvider).value ?? const [];
    final demasiado = _largoTitulo > maxTituloTarea;
    final hayHora = _horaInicio != null;
    final tema = Theme.of(context);
    final duraciones = {...opcionesDuracion, ?_duracion}.toList()..sort();
    final avisos = {...opcionesAvisoMinutos, ?_aviso}.toList()..sort();

    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): _cancelar},
      child: ConfirmarSalida(
        hayCambios: _hayCambios && !_guardando,
        child: Scaffold(
          // Lámina 7: X para cerrar, título y "Guardar" arriba (además del de
          // abajo, para no tener que bajar hasta el final).
          appBar: AppBar(
            automaticallyImplyLeading: false,
            leading: IconButton(
              key: const Key('tarea-form-cerrar'),
              tooltip: 'Cerrar',
              icon: const Icon(AppIcons.close),
              onPressed: _cancelar,
            ),
            title: Text(
              _soloEsta
                  ? 'Editar esta ocurrencia'
                  : _siguientes
                  ? 'Editar esta y las siguientes'
                  : _editando
                  ? 'Editar tarea'
                  : 'Nueva tarea',
            ),
            actions: [
              TextButton(
                key: const Key('tarea-form-guardar-arriba'),
                onPressed: _valido && !_guardando ? _guardar : null,
                child: const Text('Guardar'),
              ),
              const SizedBox(width: 8),
            ],
          ),
          body: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: ListView(
                // Por debajo de 368 dp el margen lateral baja a 12 dp para que
                // los siete círculos de 48 dp (L a D) quepan en una fila
                // (QA del bloque 5, leve 2): 7 × 48 = 336 = 360 − 2 × 12.
                padding: EdgeInsets.symmetric(
                  horizontal: MediaQuery.sizeOf(context).width < 7 * 48 + 32
                      ? 12
                      : 16,
                  vertical: 16,
                ),
                children: [
                  if (_soloEsta)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: Text(
                        'Solo cambias esta ocurrencia: su fecha, su hora y su '
                        'duración. $_ayudaBloqueado.',
                        key: const Key('tarea-form-solo-esta-aviso'),
                        style: tema.textTheme.bodyMedium,
                      ),
                    ),
                  if (_siguientes)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: Text(
                        'Los cambios valen desde esta ocurrencia en adelante; '
                        'las anteriores se quedan como estaban.',
                        key: const Key('tarea-form-siguientes-aviso'),
                        style: tema.textTheme.bodyMedium,
                      ),
                    ),
                  TextField(
                    key: const Key('tarea-form-titulo'),
                    controller: _titulo,
                    enabled: !_soloEsta,
                    autofocus: !_soloEsta,
                    textInputAction: TextInputAction.done,
                    onChanged: (_) => _cambio(() {}),
                    onSubmitted: (_) => _guardar(),
                    decoration: InputDecoration(
                      labelText: 'Título',
                      border: const OutlineInputBorder(),
                      counterText: '$_largoTitulo/$maxTituloTarea',
                      counterStyle: demasiado
                          ? TextStyle(color: tema.colorScheme.error)
                          : null,
                      errorText: demasiado
                          ? 'Máximo $maxTituloTarea caracteres'
                          : null,
                    ),
                  ),
                  const SizedBox(height: 16),
                  _grupoCampo(tema, grupos),
                  _seccion('Fecha'),
                  _fechaSeccion(tema),
                  _horaSeccion(tema, duraciones),
                  _seccion('Repetir'),
                  _repeticion(tema),
                  _seccion('Alarma'),
                  if (hayHora)
                    DropdownButtonFormField<int?>(
                      key: const Key('tarea-form-aviso'),
                      initialValue: _aviso,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Avisar',
                        prefixIcon: Icon(AppIcons.alarm),
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        const DropdownMenuItem<int?>(
                          value: null,
                          child: Text('Sin alarma'),
                        ),
                        for (final m in avisos)
                          DropdownMenuItem<int?>(
                            value: m,
                            child: Text(
                              _etiquetaAvisoConHora(m),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: _soloEsta
                          ? null
                          : (m) => _cambio(() => _aviso = m),
                    )
                  else if (_hayCuando) ...[
                    SwitchListTile(
                      key: const Key('tarea-form-alarma-fija'),
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Avisarme a una hora'),
                      value: _alarmaFija,
                      onChanged: _soloEsta
                          ? null
                          : (v) => _cambio(() => _alarmaFija = v),
                    ),
                    if (_alarmaFija)
                      _campoTexto(
                        clave: const Key('tarea-form-hora-alarma'),
                        controlador: _horaAlarma,
                        etiqueta: 'A las',
                        ayuda: _soloEsta ? null : 'HH:MM',
                        habilitado: !_soloEsta,
                        error: _errorHora(_horaAlarma),
                        teclado: TextInputType.datetime,
                        formateadores: _soloFechaHora,
                        alElegir: () =>
                            _elegirHora(_horaAlarma, 'Elige la hora del aviso'),
                        ayudaElegir: 'Elegir la hora del aviso',
                        iconoElegir: AppIcons.time,
                      ),
                  ] else
                    Text(
                      'Sin fecha ni repetición la tarea no puede avisar. '
                      'Elige una fecha o una repetición para poner alarma.',
                      key: const Key('tarea-form-alarma-desactivada'),
                      style: tema.textTheme.bodyMedium,
                    ),
                  _seccion('Notas'),
                  TextField(
                    key: const Key('tarea-form-notas'),
                    controller: _notas,
                    enabled: !_soloEsta,
                    minLines: 3,
                    maxLines: 8,
                    onChanged: (_) => _cambio(() {}),
                    decoration: InputDecoration(
                      hintText: 'Notas (opcional)',
                      border: const OutlineInputBorder(),
                      counterText: '${_notas.text.length}/$maxNotasTarea',
                      errorText: _notas.text.length > maxNotasTarea
                          ? 'Máximo $maxNotasTarea caracteres'
                          : null,
                    ),
                  ),
                  const SizedBox(height: 24),
                  // El error de guardar va junto a "Guardar", que es donde mira
                  // quien acaba de pulsarlo (el título puede estar fuera de
                  // pantalla) y se anuncia a los lectores de pantalla.
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          _error!,
                          key: const Key('tarea-form-error'),
                          style: TextStyle(color: tema.colorScheme.error),
                        ),
                      ),
                    ),
                  // Lámina 7: Cancelar y Guardar del mismo ancho al final.
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          key: const Key('tarea-form-cancelar'),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size.fromHeight(48),
                          ),
                          onPressed: _cancelar,
                          child: const Text('Cancelar'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(48),
                          ),
                          onPressed: _valido && !_guardando ? _guardar : null,
                          child: const Text('Guardar'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Círculo de un día de la semana del selector de la regla (lámina 7): letra
/// dentro de un círculo de 40 dp, relleno si está elegido, con zona táctil de
/// 48 dp y el nombre completo para el lector de pantalla.
class DayCircle extends StatelessWidget {
  const DayCircle({
    super.key,
    required this.letter,
    required this.name,
    required this.selected,
    required this.onChanged,
  });

  final String letter;
  final String name;
  final bool selected;

  /// `null` si no se puede cambiar.
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final e = Theme.of(context).colorScheme;
    final activo = onChanged != null;
    final fondo = selected
        ? (activo ? e.primary : e.onSurface.withValues(alpha: 0.12))
        : Colors.transparent;
    final texto = selected
        ? (activo ? e.onPrimary : e.onSurface.withValues(alpha: 0.38))
        : (activo ? e.onSurfaceVariant : e.onSurface.withValues(alpha: 0.38));
    return Semantics(
      label: name,
      selected: selected,
      toggled: selected,
      enabled: activo,
      excludeSemantics: true,
      child: InkResponse(
        onTap: activo ? () => onChanged!(!selected) : null,
        radius: 24,
        child: SizedBox(
          width: 48,
          height: 48,
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: fondo,
                shape: BoxShape.circle,
                border: selected
                    ? null
                    : Border.all(
                        color: activo
                            ? e.outline
                            : e.onSurface.withValues(alpha: 0.12),
                      ),
              ),
              child: Text(
                letter,
                style: Theme.of(context).textTheme.labelLarge
                    ?.copyWith(color: texto, fontWeight: FontWeight.w500),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
