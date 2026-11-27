import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/data/local/database.dart';

import 'catalogo.dart';
import 'groups_providers.dart';
import 'groups_repository.dart';

const _maxNombre = 80;

/// Color preseleccionado al crear: solo el nombre es obligatorio.
final _colorInicial = paletaGrupos[7];

Color _color(String hex) {
  final v = int.tryParse(hex.substring(1), radix: 16);
  return v == null ? const Color(0xFF9CA3AF) : Color(0xFF000000 | v);
}

/// Formulario de crear (sin [grupo]) y editar un grupo. Guarda en la base local
/// y cierra sin esperar a la red (la sincronización corre aparte). En
/// escritorio, Intro guarda y Esc cancela.
class GroupFormScreen extends ConsumerStatefulWidget {
  const GroupFormScreen({super.key, this.grupo});

  final LocalTaskGroup? grupo;

  @override
  ConsumerState<GroupFormScreen> createState() => _GroupFormScreenState();
}

class _GroupFormScreenState extends ConsumerState<GroupFormScreen> {
  late final TextEditingController _nombre;
  late String _colorHex;
  String? _icono;
  String? _error;
  bool _guardando = false;

  @override
  void initState() {
    super.initState();
    final g = widget.grupo;
    _nombre = TextEditingController(text: g?.name ?? '');
    _colorHex = g?.colorHex.toUpperCase() ?? _colorInicial;
    _icono = g?.icon;
  }

  @override
  void dispose() {
    _nombre.dispose();
    super.dispose();
  }

  int get _largo => _nombre.text.characters.length;
  bool get _valido => _nombre.text.trim().isNotEmpty && _largo <= _maxNombre;

  void _cancelar() => Navigator.of(context).maybePop();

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
      if (g == null) {
        await repo.create(
          name: _nombre.text.trim(),
          colorHex: _colorHex,
          icon: _icono,
        );
      } else {
        await repo.update(
          g.id,
          name: _nombre.text.trim(),
          colorHex: _colorHex,
          icon: _icono,
        );
      }
      if (mounted) navigator.pop();
    } on GroupValidationException catch (e) {
      if (!mounted) return;
      setState(() {
        _guardando = false;
        _error = e.message;
      });
    }
  }

  /// Pide confirmación y borra el grupo. En la 002 no hay tareas: la elección
  /// "borrar sus tareas o dejarlas sin grupo" llega en la 003.
  Future<void> _borrar() async {
    final g = widget.grupo;
    if (g == null || _guardando) return;
    final confirmado = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('¿Borrar el grupo «${g.name}»?'),
        content: const Text('Se borrará también en tus otros dispositivos.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Borrar'),
          ),
        ],
      ),
    );
    if (confirmado != true || !mounted) return;
    final navigator = Navigator.of(context);
    setState(() => _guardando = true);
    await ref.read(groupsRepositoryProvider).delete(g.id);
    if (mounted) navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final editando = widget.grupo != null;
    final demasiado = _largo > _maxNombre;
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): _cancelar},
      child: Scaffold(
        appBar: AppBar(title: Text(editando ? 'Editar grupo' : 'Nuevo grupo')),
        body: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                TextField(
                  key: const Key('grupo-form-nombre'),
                  controller: _nombre,
                  autofocus: true,
                  textInputAction: TextInputAction.done,
                  onChanged: (_) => setState(() => _error = null),
                  onSubmitted: (_) => _guardar(),
                  decoration: InputDecoration(
                    labelText: 'Nombre',
                    border: const OutlineInputBorder(),
                    counterText: '$_largo/$_maxNombre',
                    counterStyle: demasiado
                        ? TextStyle(color: Theme.of(context).colorScheme.error)
                        : null,
                    errorText: demasiado
                        ? 'Máximo $_maxNombre caracteres'
                        : _error,
                  ),
                ),
                const SizedBox(height: 24),
                Text('Color', style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (var i = 0; i < paletaGrupos.length; i++)
                      _Muestra(
                        nombre: nombresColoresGrupos[i],
                        color: _color(paletaGrupos[i]),
                        seleccionado: _colorHex == paletaGrupos[i],
                        onTap: () =>
                            setState(() => _colorHex = paletaGrupos[i]),
                      ),
                  ],
                ),
                const SizedBox(height: 24),
                Text(
                  'Icono (opcional)',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ChoiceChip(
                      label: const Text('Sin icono'),
                      selected: _icono == null,
                      onSelected: (_) => setState(() => _icono = null),
                    ),
                    for (final e in catalogoIconos.entries)
                      Semantics(
                        label: nombresIconos[e.key] ?? e.key,
                        button: true,
                        selected: _icono == e.key,
                        excludeSemantics: true,
                        child: ChoiceChip(
                          label: Icon(e.value),
                          selected: _icono == e.key,
                          onSelected: (_) => setState(() => _icono = e.key),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 32),
                // Wrap: con letra grande o en pantallas estrechas las acciones
                // pasan a otra línea en vez de desbordar.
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
                if (editando) ...[
                  // Lo destructivo, aparte de las acciones habituales.
                  const SizedBox(height: 24),
                  const Divider(),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: _guardando ? null : _borrar,
                      icon: const Icon(Icons.delete_outline),
                      label: const Text('Borrar grupo'),
                      style: TextButton.styleFrom(
                        foregroundColor: Theme.of(context).colorScheme.error,
                      ),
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
    final esquema = Theme.of(context).colorScheme;
    final claro =
        ThemeData.estimateBrightnessForColor(widget.color) == Brightness.light;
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
          customBorder: const CircleBorder(),
          child: Container(
            key: _enfocada ? const Key('muestra-foco') : null,
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: widget.color,
              shape: BoxShape.circle,
              // Foco del teclado: aro primario (el resalte por defecto casi
              // no se ve sobre el color). Seleccionada: aro del color del texto.
              border: _enfocada
                  ? Border.all(color: esquema.primary, width: 4)
                  : widget.seleccionado
                  ? Border.all(color: esquema.onSurface, width: 3)
                  : null,
            ),
            child: widget.seleccionado
                ? Icon(
                    Icons.check,
                    color: claro
                        ? const Color(0xFF000000)
                        : const Color(0xFFFFFFFF),
                  )
                : null,
          ),
        ),
      ),
    );
  }
}
