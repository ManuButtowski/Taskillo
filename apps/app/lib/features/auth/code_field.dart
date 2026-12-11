import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Deja solo letras y números en mayúsculas, como mucho ocho: así se puede
/// pegar el código con o sin guion (`K7QM-2XPA`, `k7qm2xpa`).
class CodeInputFormatter extends TextInputFormatter {
  const CodeInputFormatter();

  static final _noValido = RegExp('[^A-Z0-9]');

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    var limpio = newValue.text.toUpperCase().replaceAll(_noValido, '');
    if (limpio.length > 8) limpio = limpio.substring(0, 8);
    return TextEditingValue(
      text: limpio,
      selection: TextSelection.collapsed(offset: limpio.length),
    );
  }
}

/// Código de ocho casillas del registro (lámina 1, research R15): un único
/// campo de texto, invisible y accesible ("Código de 8 caracteres"), con las
/// ocho casillas dibujadas encima y un guion visual entre la cuarta y la
/// quinta. Se puede pegar con o sin guion, pasa a mayúsculas y se borra hacia
/// atrás como cualquier campo.
class CodeField extends StatefulWidget {
  const CodeField({
    super.key,
    required this.controller,
    this.errorText,
    this.readOnly = false,
    this.onChanged,
    this.onSubmitted,
    this.autofocus = false,
  });

  final TextEditingController controller;
  final String? errorText;
  final bool readOnly;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final bool autofocus;

  static const semanticsLabel = 'Código de 8 caracteres';

  @override
  State<CodeField> createState() => _CodeFieldState();
}

class _CodeFieldState extends State<CodeField> {
  final _foco = FocusNode(debugLabel: 'codigo');

  @override
  void initState() {
    super.initState();
    _foco.addListener(_repintar);
    widget.controller.addListener(_repintar);
  }

  @override
  void didUpdateWidget(CodeField old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.removeListener(_repintar);
      widget.controller.addListener(_repintar);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_repintar);
    _foco.dispose();
    super.dispose();
  }

  void _repintar() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final e = tema.colorScheme;
    final texto = widget.controller.text;
    final error = widget.errorText;
    final enfocado = _foco.hasFocus;

    Widget casilla(int i) {
      final actual = enfocado && i == texto.length.clamp(0, 7);
      final color = error != null
          ? e.error
          : actual
          ? e.primary
          : e.outline;
      return Expanded(
        child: Container(
          height: 52,
          margin: const EdgeInsets.symmetric(horizontal: 3),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: e.surface,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: color, width: actual ? 2 : 1),
          ),
          child: i < texto.length
              ? Text(
                  texto[i],
                  style: tema.textTheme.titleLarge?.copyWith(
                    color: e.onSurface,
                  ),
                )
              : actual
              ? Container(width: 2, height: 24, color: e.primary)
              : null,
        ),
      );
    }

    final casillas = ExcludeSemantics(
      child: Row(
        children: [
          for (var i = 0; i < 4; i++) casilla(i),
          SizedBox(
            width: 14,
            child: Text(
              '–',
              textAlign: TextAlign.center,
              style: tema.textTheme.titleLarge?.copyWith(
                color: e.onSurfaceVariant,
              ),
            ),
          ),
          for (var i = 4; i < 8; i++) casilla(i),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Stack(
            children: [
              casillas,
              // El campo de verdad, encima e invisible: recibe los toques, el
              // teclado, pegar y el lector de pantalla.
              Positioned.fill(
                child: Opacity(
                  opacity: 0,
                  alwaysIncludeSemantics: true,
                  child: Semantics(
                    label: CodeField.semanticsLabel,
                    child: TextField(
                      controller: widget.controller,
                      focusNode: _foco,
                      autofocus: widget.autofocus,
                      readOnly: widget.readOnly,
                      showCursor: false,
                      autocorrect: false,
                      enableSuggestions: false,
                      enableInteractiveSelection: false,
                      keyboardType: TextInputType.visiblePassword,
                      textCapitalization: TextCapitalization.characters,
                      textInputAction: TextInputAction.done,
                      autofillHints: const [AutofillHints.oneTimeCode],
                      inputFormatters: const [CodeInputFormatter()],
                      onChanged: widget.onChanged,
                      onSubmitted: widget.onSubmitted,
                      decoration: const InputDecoration.collapsed(
                        hintText: null,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (error != null) ...[
          const SizedBox(height: 8),
          Semantics(
            liveRegion: true,
            child: Text(
              error,
              textAlign: TextAlign.center,
              style: tema.textTheme.bodySmall?.copyWith(color: e.error),
            ),
          ),
        ],
      ],
    );
  }
}
