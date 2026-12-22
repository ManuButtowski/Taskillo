import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/occurrences/local_date.dart';
import '../../shared/confirmar_salida.dart';
import '../../shared/ui/app_icons.dart';
import '../../shared/ui/app_notice.dart';

import 'package:go_router/go_router.dart';

import '../tasks/tasks_providers.dart';
import '../tasks/tasks_repository.dart';
import 'assistant_card.dart';
import 'assistant_providers.dart';

/// Frases de ejemplo de la pantalla vacía (research R5).
const frasesDeEjemplo = [
  'Mañana de 9 a 9:30 dentista',
  'Los lunes y jueves a las 18:00 pesas',
  'Todos los días a las 8 vitaminas',
  'El 15 de cada mes pagar el alquiler',
];

/// Asistente de creación (spec 010, US1): una frase, una tarjeta en vivo con lo
/// entendido y un toque para crear la tarea. Todo es local: sin red, sin
/// servicios externos.
class AssistantScreen extends ConsumerStatefulWidget {
  const AssistantScreen({super.key, this.defaultDate});

  /// Día del enlace del widget: se propone si la frase no dice cuándo.
  final LocalDate? defaultDate;

  @override
  ConsumerState<AssistantScreen> createState() => _AssistantScreenState();
}

class _AssistantScreenState extends ConsumerState<AssistantScreen> {
  final _texto = TextEditingController();
  final _foco = FocusNode();
  bool _creando = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.defaultDate != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          ref
              .read(assistantInputProvider.notifier)
              .setDefaultDate(widget.defaultDate);
        }
      });
    }
  }

  @override
  void dispose() {
    _texto.dispose();
    _foco.dispose();
    super.dispose();
  }

  void _cambioDeTexto(String t) {
    ref.read(assistantInputProvider.notifier).setText(t);
    if (_error != null) setState(() => _error = null);
  }

  void _usarEjemplo(String frase) {
    _texto.value = TextEditingValue(
      text: frase,
      selection: TextSelection.collapsed(offset: frase.length),
    );
    _cambioDeTexto(frase);
    _foco.requestFocus();
  }

  void _cerrar() => Navigator.of(context).maybePop();

  /// Abre el formulario completo con todo lo de la tarjeta. Si allí se crea la
  /// tarea, el asistente se cierra; si se cancela, vuelve con el texto y los
  /// cambios intactos.
  Future<void> _masOpciones() async {
    final d = ref.read(assistantDraftProvider);
    final mensajes = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final creada = await context.push<bool>(
      '/tareas/nueva',
      extra: d.toTaskValues(),
    );
    if (creada == true) {
      mensajes
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Tarea creada')));
      if (mounted) navigator.pop(true);
    }
  }

  /// Crea la tarea con el repositorio de siempre: aparece al momento y se
  /// sincroniza cuando haya red. Un segundo toque mientras se guarda no hace
  /// nada.
  Future<void> _crear() async {
    if (_creando) return;
    final d = ref.read(assistantDraftProvider);
    if (!d.canCreate) return;
    _creando = true;
    setState(() => _error = null);
    final navigator = Navigator.of(context);
    final mensajes = ScaffoldMessenger.of(context);
    try {
      await ref.read(tasksRepositoryProvider).create(d.toTaskValues());
      mensajes
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Tarea creada')));
      if (mounted) navigator.pop(true);
    } on TaskValidationException catch (e) {
      _creando = false;
      if (mounted) setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final d = ref.watch(assistantDraftProvider);
    final vacio = d.text.trim().isEmpty;
    final puede = d.canCreate && !_creando;
    final margen = MediaQuery.sizeOf(context).width < 400 ? 12.0 : 16.0;

    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): _cerrar},
      child: ConfirmarSalida(
        hayCambios: !vacio && !_creando,
        child: Scaffold(
          key: const Key('pantalla-asistente'),
          appBar: AppBar(
            automaticallyImplyLeading: false,
            leading: IconButton(
              key: const Key('asistente-cerrar'),
              tooltip: 'Cerrar',
              icon: const Icon(AppIcons.close),
              onPressed: _cerrar,
            ),
            title: const Text('Asistente'),
          ),
          body: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: ListView(
                padding: EdgeInsets.fromLTRB(margen, 16, margen, 24),
                children: [
                  TextField(
                    key: const Key('asistente-campo'),
                    controller: _texto,
                    focusNode: _foco,
                    autofocus: true,
                    minLines: 1,
                    maxLines: 4,
                    maxLength: maxAssistantText,
                    // Intro crea; la frase se escribe de corrido.
                    keyboardType: TextInputType.text,
                    textInputAction: TextInputAction.done,
                    textCapitalization: TextCapitalization.sentences,
                    onChanged: _cambioDeTexto,
                    onSubmitted: (_) => _crear(),
                    decoration: const InputDecoration(
                      labelText: 'Cuéntame la tarea',
                      hintText: 'Mañana de 9 a 9:30 dentista',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (vacio)
                    _Ejemplos(onElegir: _usarEjemplo)
                  else ...[
                    const AssistantCard(),
                    const AssistantNotices(),
                    if (_error case final e?) ...[
                      const SizedBox(height: 12),
                      AppNotice(
                        key: const Key('asistente-error'),
                        kind: NoticeKind.error,
                        message: e,
                      ),
                    ],
                  ],
                  const SizedBox(height: 24),
                  FilledButton(
                    key: const Key('asistente-crear'),
                    onPressed: puede ? _crear : null,
                    child: const Text('Crear tarea'),
                  ),
                  if (!vacio)
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TextButton.icon(
                        key: const Key('asistente-mas-opciones'),
                        onPressed: _creando ? null : _masOpciones,
                        icon: const Icon(AppIcons.edit),
                        label: const Text('Más opciones'),
                      ),
                    ),
                  if (!vacio && !d.canCreate)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        'Escribe también de qué es la tarea.',
                        key: const Key('asistente-falta-titulo'),
                        style: tema.textTheme.bodySmall?.copyWith(
                          color: tema.colorScheme.onSurfaceVariant,
                        ),
                      ),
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

class _Ejemplos extends StatelessWidget {
  const _Ejemplos({required this.onElegir});

  final ValueChanged<String> onElegir;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Column(
      key: const Key('asistente-ejemplos'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text('Por ejemplo', style: tema.textTheme.titleSmall),
        ),
        const SizedBox(height: 8),
        for (final f in frasesDeEjemplo)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(AppIcons.assistant),
            title: Text(f),
            onTap: () => onElegir(f),
          ),
      ],
    );
  }
}
