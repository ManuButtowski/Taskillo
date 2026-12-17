import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/core/theme.dart';
import 'package:taskillo/data/local/database.dart';
import 'package:taskillo/shared/confirmar_salida.dart';
import 'package:taskillo/shared/ui/app_icons.dart';

import 'catalogo.dart';
import 'group_friends_section.dart';
import 'delete_group.dart';
import 'groups_providers.dart';
import 'groups_repository.dart';

/// Color preseleccionado al crear: solo el nombre es obligatorio.
final _colorInicial = paletaGrupos[7];

/// Editor de un grupo (láminas 9 y 14): crear (sin [grupo]) o editar. Guarda en
/// la base local sin esperar a la red (la sincronización corre aparte). Intro
/// guarda y Esc cancela.
///
/// - Pantalla completa (por defecto, rutas `/grupos/nuevo` y `/grupos/editar`):
///   barra con ✕ y "Guardar", vista previa, nombre, 12 colores con su nombre, 20
///   iconos más "sin icono" y "Borrar grupo" abajo.
/// - [panel] (Grupos en ventana amplia, lámina 14): cabecera con el grupo y sus
///   tareas, "Borrar grupo" arriba y "Cancelar" y "Guardar" abajo. Al guardar
///   llama a [onGuardado] y al cancelar o borrar, a [onCerrar].
class GroupFormScreen extends ConsumerStatefulWidget {
  const GroupFormScreen({
    super.key,
    this.grupo,
    this.panel = false,
    this.onGuardado,
    this.onCerrar,
    this.onCambios,
  });

  final LocalTaskGroup? grupo;
  final bool panel;
  final void Function(LocalTaskGroup? creado)? onGuardado;
  final VoidCallback? onCerrar;

  /// En el panel de amplio: dice en cada construcción si hay cambios sin
  /// guardar, para que la lista pregunte antes de cambiar de grupo.
  final ValueChanged<bool>? onCambios;

  @override
  ConsumerState<GroupFormScreen> createState() => _GroupFormScreenState();
}

class _GroupFormScreenState extends ConsumerState<GroupFormScreen> {
  late final TextEditingController _nombre;
  late String _colorHex;
  String? _icono;
  late bool _visibleEnWidget;
  String? _error;
  bool _guardando = false;

  @override
  void initState() {
    super.initState();
    _nombre = TextEditingController(text: widget.grupo?.name ?? '');
    _restablecerValores();
  }

  void _restablecerValores() {
    final g = widget.grupo;
    _nombre.text = g?.name ?? '';
    _colorHex = g?.colorHex.toUpperCase() ?? _colorInicial;
    _icono = g?.icon;
    _visibleEnWidget = g?.isVisibleInWidget ?? true;
    _error = null;
  }

  @override
  void dispose() {
    _nombre.dispose();
    super.dispose();
  }

  int get _largo => largoNombreGrupo(_nombre.text);

  /// Hay algo distinto de lo que se abrió (en crear, de lo inicial).
  bool get _hayCambios {
    final g = widget.grupo;
    return _nombre.text.trim() != (g?.name ?? '') ||
        _colorHex != (g?.colorHex.toUpperCase() ?? _colorInicial) ||
        _icono != g?.icon ||
        _visibleEnWidget != (g?.isVisibleInWidget ?? true);
  }

  bool get _valido => _largo > 0 && _largo <= maxNombreGrupo;

  void _cancelar() {
    if (!widget.panel) {
      Navigator.of(context).maybePop();
      return;
    }
    if (widget.grupo == null) {
      widget.onCerrar?.call();
    } else {
      setState(_restablecerValores);
    }
  }

  Future<void> _guardar() async {
    if (!_valido || _guardando) return;
    setState(() {
      _guardando = true;
      _error = null;
    });
    final repo = ref.read(groupsRepositoryProvider);
    final navigator = Navigator.of(context);
    try {
      final g = widget.grupo;
      LocalTaskGroup? creado;
      if (g == null) {
        creado = await repo.create(
          name: _nombre.text.trim(),
          colorHex: _colorHex,
          icon: _icono,
          isVisibleInWidget: _visibleEnWidget,
        );
      } else {
        await repo.update(
          g.id,
          name: _nombre.text.trim(),
          colorHex: _colorHex,
          icon: _icono,
          isVisibleInWidget: _visibleEnWidget,
        );
      }
      if (!mounted) return;
      if (widget.panel) {
        setState(() => _guardando = false);
        widget.onGuardado?.call(creado);
      } else {
        navigator.pop();
      }
    } on GroupValidationException catch (e) {
      if (!mounted) return;
      setState(() {
        _guardando = false;
        _error = e.message;
      });
    }
  }

  /// Borra el grupo con "Deshacer" (research R7): sin diálogo si no tiene
  /// tareas; con tareas, pregunta qué hacer con ellas. La escritura se difiere
  /// 6 s (`PendingDeletions`) y el aviso sobrevive al cierre del formulario.
  Future<void> _borrar() async {
    final g = widget.grupo;
    if (g == null || _guardando) return;
    final navigator = Navigator.of(context);
    setState(() => _guardando = true);
    final programado = await borrarGrupoConDeshacer(context, ref, g);
    if (!mounted) return;
    if (programado) {
      if (widget.panel) {
        widget.onCerrar?.call();
      } else {
        navigator.pop();
      }
    } else {
      setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    widget.onCambios?.call(_hayCambios && !_guardando);
    final contenido = widget.panel ? _panel(context) : _pantalla(context);
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): _cancelar},
      child: contenido,
    );
  }

  // ---------------------------------------------------------------------------
  // Pantalla completa (compacto y medio, lámina 9)
  // ---------------------------------------------------------------------------

  Widget _pantalla(BuildContext context) {
    final editando = widget.grupo != null;
    final e = Theme.of(context).colorScheme;
    return ConfirmarSalida(
      hayCambios: _hayCambios && !_guardando,
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            key: const Key('grupo-cerrar'),
            tooltip: 'Cancelar',
            icon: const Icon(AppIcons.close),
            onPressed: _cancelar,
          ),
          titleSpacing: 0,
          title: Text(editando ? 'Editar grupo' : 'Nuevo grupo'),
          actions: [
            TextButton(
              key: const Key('grupo-guardar'),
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
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                _VistaPrevia(
                  nombre: _nombre.text.trim(),
                  color: colorDeHex(_colorHex),
                  icono: iconoDeGrupo(_icono),
                ),
                const SizedBox(height: 20),
                _campoNombre(context),
                const SizedBox(height: 20),
                ..._seccionColor(context, columnas: 6),
                const SizedBox(height: 20),
                ..._seccionIcono(context, columnas: 6),
                const SizedBox(height: 20),
                _interruptorWidget(context),
                if (editando) ...[
                  const SizedBox(height: 20),
                  GroupFriendsSection(groupId: widget.grupo!.id),
                ],
                if (editando) ...[
                  const SizedBox(height: 28),
                  OutlinedButton.icon(
                    key: const Key('grupo-borrar'),
                    onPressed: _guardando ? null : _borrar,
                    icon: const Icon(AppIcons.delete),
                    label: const Text('Borrar grupo'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: e.error,
                      side: BorderSide(color: e.error.withValues(alpha: 0.4)),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Panel junto a la lista (amplio, lámina 14)
  // ---------------------------------------------------------------------------

  Widget _panel(BuildContext context) {
    final tema = Theme.of(context);
    final e = tema.colorScheme;
    final g = widget.grupo;
    final tareas = g == null
        ? null
        : ref.watch(groupTaskCountsProvider).value?[g.id] ?? 0;
    final nombre = _nombre.text.trim();
    final subtitulo = g == null
        ? 'Vista previa'
        : [
            if (nombre.isNotEmpty) nombre,
            if (tareas != null) textoDeTareas(tareas),
          ].join(' · ');
    return Card(
      key: const Key('grupo-editor-panel'),
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: LayoutBuilder(
          builder: (context, c) {
            final enDosColumnas = c.maxWidth >= 720;
            final color = _seccionColor(context, columnas: 6);
            final icono = _seccionIcono(context, columnas: 7);
            // Los botones quedan fuera del área que se desplaza: la barra de
            // scroll solo recorre el contenido y nunca tapa «Cancelar» ni
            // «Guardar».
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Flexible(
                  child: Scrollbar(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.only(right: 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              _CuadroDeGrupo(
                                color: colorDeHex(_colorHex),
                                icono: iconoDeGrupo(_icono),
                                nombre: nombre,
                                lado: 48,
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Semantics(
                                      header: true,
                                      child: Text(
                                        g == null
                                            ? 'Nuevo grupo'
                                            : 'Editar grupo',
                                        style: tema.textTheme.headlineSmall,
                                      ),
                                    ),
                                    if (subtitulo.isNotEmpty)
                                      Text(
                                        subtitulo,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: tema.textTheme.bodySmall
                                            ?.copyWith(
                                              color: e.onSurfaceVariant,
                                            ),
                                      ),
                                  ],
                                ),
                              ),
                              if (g != null)
                                OutlinedButton.icon(
                                  key: const Key('grupo-borrar'),
                                  onPressed: _guardando ? null : _borrar,
                                  icon: const Icon(AppIcons.delete, size: 18),
                                  label: const Text('Borrar grupo'),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: e.error,
                                    side: BorderSide(
                                      color: e.error.withValues(alpha: 0.4),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 24),
                          Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 420),
                              child: _campoNombre(context),
                            ),
                          ),
                          const SizedBox(height: 20),
                          if (enDosColumnas)
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: color,
                                  ),
                                ),
                                const SizedBox(width: 32),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: icono,
                                  ),
                                ),
                              ],
                            )
                          else ...[
                            ...color,
                            const SizedBox(height: 20),
                            ...icono,
                          ],
                          const SizedBox(height: 20),
                          _interruptorWidget(context),
                          if (widget.grupo != null) ...[
                            const SizedBox(height: 20),
                            GroupFriendsSection(groupId: widget.grupo!.id),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton(
                      key: const Key('grupo-cancelar'),
                      onPressed: _guardando ? null : _cancelar,
                      child: const Text('Cancelar'),
                    ),
                    FilledButton(
                      key: const Key('grupo-guardar'),
                      onPressed: _valido && !_guardando ? _guardar : null,
                      child: const Text('Guardar'),
                    ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Partes comunes
  // ---------------------------------------------------------------------------

  Widget _campoNombre(BuildContext context) {
    final demasiado = _largo > maxNombreGrupo;
    return TextField(
      key: const Key('grupo-form-nombre'),
      controller: _nombre,
      autofocus: !widget.panel,
      textInputAction: TextInputAction.done,
      onChanged: (_) => setState(() => _error = null),
      onSubmitted: (_) => _guardar(),
      decoration: InputDecoration(
        labelText: 'Nombre',
        border: const OutlineInputBorder(),
        counterText: '$_largo/$maxNombreGrupo',
        counterStyle: demasiado
            ? TextStyle(color: Theme.of(context).colorScheme.error)
            : null,
        errorText: demasiado ? 'Máximo $maxNombreGrupo caracteres' : _error,
      ),
    );
  }

  /// Visibilidad del grupo en el widget y la notificación de Android (spec 006,
  /// FR-007). Se ofrece en todas las plataformas: el ajuste se sincroniza.
  Widget _interruptorWidget(BuildContext context) => SwitchListTile(
    key: const Key('grupo-visible-widget'),
    contentPadding: EdgeInsets.zero,
    title: Text(
      'Mostrar en el widget y la notificación',
      style: Theme.of(context).textTheme.titleSmall,
    ),
    subtitle: const Text('En la app se sigue viendo igual'),
    value: _visibleEnWidget,
    onChanged: (v) => setState(() => _visibleEnWidget = v),
  );

  Widget _titulo(BuildContext context, String texto) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(texto, style: Theme.of(context).textTheme.titleSmall),
  );

  List<Widget> _seccionColor(BuildContext context, {required int columnas}) => [
    _titulo(context, 'Color'),
    _Rejilla(
      columnas: columnas,
      hijos: [
        for (var i = 0; i < paletaGrupos.length; i++)
          _Muestra(
            nombre: nombresColoresGrupos[i],
            color: colorDeHex(paletaGrupos[i]),
            seleccionado: _colorHex == paletaGrupos[i],
            onTap: () => setState(() => _colorHex = paletaGrupos[i]),
          ),
      ],
    ),
  ];

  List<Widget> _seccionIcono(BuildContext context, {required int columnas}) => [
    _titulo(context, 'Icono (opcional)'),
    _Rejilla(
      columnas: columnas,
      hijos: [
        _OpcionDeIcono(
          clave: 'sin-icono',
          nombre: 'Sin icono',
          icono: AppIcons.noIcon,
          seleccionado: _icono == null,
          conBorde: true,
          onTap: () => setState(() => _icono = null),
        ),
        for (final e in catalogoIconos.entries)
          _OpcionDeIcono(
            clave: e.key,
            nombre: nombresIconos[e.key] ?? e.key,
            icono: e.value,
            seleccionado: _icono == e.key,
            onTap: () => setState(() => _icono = e.key),
          ),
      ],
    ),
  ];
}

/// Rejilla de [columnas] columnas iguales (colores e iconos), con 4 dp entre
/// celdas; cada celda conserva al menos 48 dp de zona táctil.
class _Rejilla extends StatelessWidget {
  const _Rejilla({required this.columnas, required this.hijos});

  final int columnas;
  final List<Widget> hijos;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        const hueco = 4.0;
        var cols = columnas;
        while (cols > 1 && (c.maxWidth - hueco * (cols - 1)) / cols < 48) {
          cols--;
        }
        final ancho = (c.maxWidth - hueco * (cols - 1)) / cols;
        return Wrap(
          spacing: hueco,
          runSpacing: 6,
          children: [for (final h in hijos) SizedBox(width: ancho, child: h)],
        );
      },
    );
  }
}

/// Cuadrado redondeado del color del grupo con su icono (o la inicial, para que
/// el color nunca sea la única pista).
class _CuadroDeGrupo extends StatelessWidget {
  const _CuadroDeGrupo({
    required this.color,
    required this.icono,
    required this.nombre,
    this.lado = 40,
  });

  final Color color;
  final IconData? icono;
  final String nombre;
  final double lado;

  @override
  Widget build(BuildContext context) {
    final sobre = colorSobre(color);
    // Icono e inicial en blanco, como en las láminas, si llegan a 3:1 (la
    // inicial es texto grande en negrita; el icono, un elemento gráfico). Solo
    // un color fuera de la paleta (ya guardado) puede quedarse sin ese
    // contraste: ahí se usa el de más contraste. `catalogo_test.dart` lo
    // comprueba con toda la paleta.
    const blanco = Color(0xFFFFFFFF);
    final colorTexto = contrasteWcag(blanco, color) >= 3 ? blanco : sobre;
    final colorIcono = colorTexto;
    final inicial = nombre.isEmpty ? '' : nombre.characters.first.toUpperCase();
    return ExcludeSemantics(
      child: Container(
        width: lado,
        height: lado,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(lado / 4),
        ),
        child: icono != null
            ? Icon(icono, color: colorIcono, size: lado * 0.5, fill: 1)
            : Text(
                inicial,
                style: Theme.of(context).textTheme.titleMedium
                    ?.copyWith(color: colorTexto, fontWeight: FontWeight.w700),
              ),
      ),
    );
  }
}

/// Vista previa del editor en pantalla completa (lámina 9).
class _VistaPrevia extends StatelessWidget {
  const _VistaPrevia({
    required this.nombre,
    required this.color,
    required this.icono,
  });

  final String nombre;
  final Color color;
  final IconData? icono;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final e = tema.colorScheme;
    return Semantics(
      container: true,
      label: 'Vista previa: ${nombre.isEmpty ? 'sin nombre' : nombre}',
      excludeSemantics: true,
      child: Container(
        key: const Key('grupo-vista-previa'),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: e.surfaceContainerLow,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            _CuadroDeGrupo(color: color, icono: icono, nombre: nombre),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    nombre.isEmpty ? 'Nombre del grupo' : nombre,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: tema.textTheme.titleSmall,
                  ),
                  Text(
                    'Vista previa',
                    style: tema.textTheme.bodySmall?.copyWith(
                      color: e.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Muestra extends StatefulWidget {
  const _Muestra({
    required this.nombre,
    required this.color,
    required this.seleccionado,
    required this.onTap,
  });

  final String nombre;
  final Color color;
  final bool seleccionado;
  final VoidCallback onTap;

  @override
  State<_Muestra> createState() => _MuestraState();
}

class _MuestraState extends State<_Muestra> {
  bool _enfocada = false;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final esquema = tema.colorScheme;
    return Semantics(
      label: widget.nombre,
      button: true,
      selected: widget.seleccionado,
      excludeSemantics: true,
      onTap: widget.onTap,
      // El nombre del color como ayuda al pasar el ratón (escritorio).
      child: Tooltip(
        message: widget.nombre,
        excludeFromSemantics: true,
        child: InkWell(
          onTap: widget.onTap,
          onFocusChange: (v) => setState(() => _enfocada = v),
          borderRadius: BorderRadius.circular(12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 48,
                height: 48,
                child: Center(
                  child: Container(
                    key: _enfocada ? const Key('muestra-foco') : null,
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: widget.color,
                      shape: BoxShape.circle,
                      // Foco del teclado: aro primario. Elegida: aro del color
                      // del texto.
                      border: _enfocada
                          ? Border.all(color: esquema.primary, width: 4)
                          : widget.seleccionado
                          ? Border.all(color: esquema.onSurface, width: 3)
                          : null,
                    ),
                    child: widget.seleccionado
                        ? Icon(
                            AppIcons.check,
                            size: 20,
                            color: colorSobre(widget.color),
                          )
                        : null,
                  ),
                ),
              ),
              Text(
                widget.nombre,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: tema.textTheme.labelSmall?.copyWith(
                  color: esquema.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OpcionDeIcono extends StatelessWidget {
  const _OpcionDeIcono({
    required this.clave,
    required this.nombre,
    required this.icono,
    required this.seleccionado,
    required this.onTap,
    this.conBorde = false,
  });

  final String clave;
  final String nombre;
  final IconData icono;
  final bool seleccionado;
  final bool conBorde;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final e = Theme.of(context).colorScheme;
    return Semantics(
      label: nombre,
      button: true,
      selected: seleccionado,
      excludeSemantics: true,
      onTap: onTap,
      child: Tooltip(
        message: nombre,
        excludeFromSemantics: true,
        child: Center(
          child: Material(
            key: Key('icono-$clave'),
            color: seleccionado ? e.primaryContainer : Colors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: conBorde
                  ? BorderSide(color: e.outlineVariant)
                  : BorderSide.none,
            ),
            child: InkWell(
              onTap: onTap,
              customBorder: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              child: SizedBox(
                width: 48,
                height: 48,
                child: Icon(
                  icono,
                  fill: seleccionado ? 1 : 0,
                  color: seleccionado
                      ? e.onPrimaryContainer
                      : e.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Cuadrado del grupo para la lista de Grupos (mismo dibujo que el editor).
class GroupSquare extends StatelessWidget {
  const GroupSquare({super.key, required this.grupo, this.lado = 40});

  final LocalTaskGroup grupo;
  final double lado;

  @override
  Widget build(BuildContext context) => _CuadroDeGrupo(
    // Siempre el color de la paleta, sin aclarar en el tema oscuro: el blanco
    // de dentro necesita 3:1 y aclarado no lo daría en 6 de los 12 colores.
    color: colorDeGrupo(grupo),
    icono: iconoDeGrupo(grupo.icon),
    nombre: grupo.name.trim().isEmpty ? '?' : grupo.name.trim(),
    lado: lado,
  );
}
