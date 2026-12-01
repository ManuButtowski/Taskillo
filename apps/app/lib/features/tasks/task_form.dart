import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/domain/clock_time.dart';
import 'package:taskillo/domain/occurrences/engine.dart';
import 'package:taskillo/domain/occurrences/local_date.dart';
import 'package:taskillo/features/schedule/day_layout.dart';
import 'package:taskillo/shared/confirmar_salida.dart';

import 'edit_scope_dialog.dart';
import 'pending_deletions.dart';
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

  int? get _horaInicio => _hayCuando ? _leerHora(_hora.text) : null;

  bool get _valido {
    if (_largoTitulo < 1 || _largoTitulo > maxTituloTarea) return false;
    if (_notas.text.length > maxNotasTarea) return false;
    if (_errorFecha(_fecha) != null || _errorFecha(_fin) != null) return false;
    if (_errorHora(_hora) != null) return false;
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
    if (plantilla != null && _leerHora(_hora.text) == null) {
      return 'La hora de la tarea no se puede quitar solo en esta ocurrencia';
    }
    return null;
  }

  /// Aviso de fin al día siguiente, o `null`.
  String? get _avisoFin {
    final inicio = _horaInicio, dur = _duracion;
    if (inicio == null || dur == null) return null;
    final fin = inicio + dur;
    if (fin < 1440) return null;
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
          final hora = _leerHora(_hora.text);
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
    );
    if (r == null || !mounted) return;
    _cambio(() => c.text = _dmy(LocalDate(r.year, r.month, r.day)));
  }

  /// Selector de hora del sistema, en 24 horas; escribe `HH:MM` en [c].
  Future<void> _elegirHora(TextEditingController c) async {
    final actual = _leerHora(c.text) ?? 9 * 60;
    final r = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: actual ~/ 60, minute: actual % 60),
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
    IconData iconoElegir = Icons.calendar_today_outlined,
  }) => TextField(
    key: clave,
    controller: controlador,
    enabled: habilitado,
    keyboardType: teclado,
    inputFormatters: formateadores,
    onChanged: (_) => _cambio(() {}),
    decoration: InputDecoration(
      labelText: etiqueta,
      helperText: ayuda,
      errorText: error,
      border: const OutlineInputBorder(),
      suffixIcon: alElegir == null
          ? null
          : IconButton(
              tooltip: ayudaElegir,
              icon: Icon(iconoElegir),
              onPressed: habilitado ? alElegir : null,
            ),
    ),
  );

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

  Widget _repeticion() {
    final inicio = _fechaElegida ?? _hoy;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DropdownButtonFormField<_Repeticion>(
          key: const Key('tarea-form-repeticion'),
          initialValue: _rep,
          decoration: InputDecoration(
            labelText: 'Repetir',
            border: const OutlineInputBorder(),
          ),
          items: [
            if (!_siguientes)
              const DropdownMenuItem(
                value: _Repeticion.no,
                child: Text('No se repite'),
              ),
            DropdownMenuItem(
              value: _Repeticion.diaria,
              child: Text('Cada día'),
            ),
            DropdownMenuItem(
              value: _Repeticion.semanal,
              child: Text('Días de la semana'),
            ),
            DropdownMenuItem(
              value: _Repeticion.mensual,
              child: Text('Cada mes'),
            ),
          ],
          onChanged: _soloEsta
              ? null
              : (r) => _elegirRepeticion(r ?? _Repeticion.no),
        ),
        if (_rep == _Repeticion.semanal) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (var i = 0; i < 7; i++)
                Semantics(
                  label: _nombresDias[i],
                  excludeSemantics: true,
                  child: FilterChip(
                    key: Key('tarea-form-dia-${i + 1}'),
                    label: Text(_letrasDias[i]),
                    selected: _dias.contains(i + 1),
                    onSelected: _soloEsta
                        ? null
                        : (s) => _cambio(
                            () => s ? _dias.add(i + 1) : _dias.remove(i + 1),
                          ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              TextButton(
                key: const Key('tarea-form-lv'),
                onPressed: _soloEsta
                    ? null
                    : () => _cambio(() {
                        _dias
                          ..clear()
                          ..addAll([1, 2, 3, 4, 5]);
                      }),
                child: const Text('L–V'),
              ),
              TextButton(
                key: const Key('tarea-form-sd'),
                onPressed: _soloEsta
                    ? null
                    : () => _cambio(() {
                        _dias
                          ..clear()
                          ..addAll([6, 7]);
                      }),
                child: const Text('S–D'),
              ),
            ],
          ),
          if (_dias.isEmpty)
            Text(
              'Elige al menos un día',
              style: TextStyle(color: Theme.of(context).colorScheme.error),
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
        if (_repite) ...[
          const SizedBox(height: 12),
          _campoTexto(
            clave: const Key('tarea-form-fin'),
            controlador: _fin,
            etiqueta: 'Termina (opcional)',
            ayuda: _soloEsta ? null : 'dd/mm/aaaa',
            habilitado: !_soloEsta,
            error: _errorFecha(_fin),
            teclado: TextInputType.datetime,
            formateadores: _soloFechaHora,
            alElegir: () => _elegirFecha(_fin),
            ayudaElegir: 'Elegir la fecha de fin',
          ),
        ],
      ],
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
          appBar: AppBar(
            title: Text(
              _soloEsta
                  ? 'Editar esta ocurrencia'
                  : _siguientes
                  ? 'Editar esta y las siguientes'
                  : _editando
                  ? 'Editar tarea'
                  : 'Nueva tarea',
            ),
          ),
          body: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: ListView(
                padding: const EdgeInsets.all(16),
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
                  DropdownButtonFormField<String?>(
                    key: const Key('tarea-form-grupo'),
                    initialValue: grupos.any((g) => g.id == _grupoId)
                        ? _grupoId
                        : null,
                    decoration: InputDecoration(
                      labelText: 'Grupo (opcional)',
                      border: const OutlineInputBorder(),
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('Sin grupo'),
                      ),
                      for (final g in grupos)
                        DropdownMenuItem<String?>(
                          value: g.id,
                          child: Text(g.name),
                        ),
                    ],
                    onChanged: _soloEsta
                        ? null
                        : (g) => _cambio(() => _grupoId = g),
                  ),
                  _seccion('Cuándo'),
                  _campoTexto(
                    clave: const Key('tarea-form-fecha'),
                    controlador: _fecha,
                    etiqueta: _soloEsta
                        ? 'Fecha de esta ocurrencia'
                        : _repite
                        ? 'Empieza'
                        : 'Fecha (opcional)',
                    ayuda: _siguientes ? 'Desde esta ocurrencia' : 'dd/mm/aaaa',
                    habilitado: !_siguientes,
                    error: _errorFecha(_fecha),
                    teclado: TextInputType.datetime,
                    formateadores: _soloFechaHora,
                    alElegir: _siguientes ? null : () => _elegirFecha(_fecha),
                    ayudaElegir: 'Elegir la fecha',
                  ),
                  Wrap(
                    spacing: 8,
                    children: [
                      if (!_siguientes)
                        TextButton(
                          key: const Key('tarea-form-hoy'),
                          onPressed: () =>
                              _cambio(() => _fecha.text = _dmy(_hoy)),
                          child: const Text('Hoy'),
                        ),
                      if (!_siguientes)
                        TextButton(
                          key: const Key('tarea-form-manana'),
                          onPressed: () => _cambio(
                            () => _fecha.text = _dmy(_hoy.addDays(1)),
                          ),
                          child: const Text('Mañana'),
                        ),
                      if (!_repite && !_soloEsta && _fecha.text.isNotEmpty)
                        TextButton(
                          key: const Key('tarea-form-sin-fecha'),
                          onPressed: () => _cambio(_fecha.clear),
                          child: const Text('Sin fecha'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  _repeticion(),
                  const SizedBox(height: 16),
                  _campoTexto(
                    clave: const Key('tarea-form-hora'),
                    controlador: _hora,
                    etiqueta: 'Hora de inicio (opcional)',
                    ayuda: _hayCuando
                        ? 'HH:MM'
                        : 'Elige una fecha o una repetición para poner hora',
                    error: _errorHora(_hora) ?? _errorSoloEsta,
                    habilitado: _hayCuando,
                    teclado: TextInputType.datetime,
                    formateadores: _soloFechaHora,
                    alElegir: () => _elegirHora(_hora),
                    ayudaElegir: 'Elegir la hora de inicio',
                    iconoElegir: Icons.schedule,
                  ),
                  if (hayHora) ...[
                    const SizedBox(height: 16),
                    DropdownButtonFormField<int?>(
                      key: const Key('tarea-form-duracion'),
                      initialValue: _duracion,
                      decoration: InputDecoration(
                        labelText: 'Duración',
                        helperText:
                            _soloEsta && widget.tarea!.durationMinutes != null
                            ? 'La duración de la tarea no se puede quitar solo '
                                  'en esta ocurrencia'
                            : null,
                        border: const OutlineInputBorder(),
                      ),
                      items: [
                        if (!(_soloEsta &&
                            widget.tarea!.durationMinutes != null))
                          const DropdownMenuItem<int?>(
                            value: null,
                            child: Text('Sin duración'),
                          ),
                        for (final m in duraciones)
                          DropdownMenuItem<int?>(
                            value: m,
                            child: Text(_etiquetaDuracion(m)),
                          ),
                      ],
                      onChanged: (m) => _cambio(() => _duracion = m),
                    ),
                    if (_avisoFin != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Semantics(
                          liveRegion: true,
                          child: Text(
                            _avisoFin!,
                            key: const Key('tarea-form-aviso-fin'),
                            style: tema.textTheme.bodySmall,
                          ),
                        ),
                      ),
                  ],
                  _seccion('Alarma'),
                  if (hayHora)
                    DropdownButtonFormField<int?>(
                      key: const Key('tarea-form-aviso'),
                      initialValue: _aviso,
                      decoration: InputDecoration(
                        labelText: 'Avisarme',
                        border: const OutlineInputBorder(),
                      ),
                      items: [
                        const DropdownMenuItem<int?>(
                          value: null,
                          child: Text('Sin alarma'),
                        ),
                        for (final m in avisos)
                          DropdownMenuItem<int?>(
                            value: m,
                            child: Text(_etiquetaAviso(m)),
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
                        alElegir: () => _elegirHora(_horaAlarma),
                        ayudaElegir: 'Elegir la hora del aviso',
                        iconoElegir: Icons.schedule,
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
                      labelText: 'Notas (opcional)',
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
                  Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      TextButton(
                        onPressed: _cancelar,
                        child: const Text('Cancelar'),
                      ),
                      FilledButton(
                        onPressed: _valido && !_guardando ? _guardar : null,
                        child: const Text('Guardar'),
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
