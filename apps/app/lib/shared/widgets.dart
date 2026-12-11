import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import 'marca/taskillo_logo.dart';
import 'ui/app_icons.dart';
import 'ui/app_notice.dart';

/// Marco común de las pantallas de cuenta (láminas 1 y 2): barra superior con
/// flecha atrás y título si hay [tituloBarra], contenido centrado con tope de
/// ancho y desplazable (teclado en Android, ventanas pequeñas en Windows).
/// [bajoBarra] va pegado a la barra (la barra de progreso del registro).
class MarcoDeCuenta extends StatelessWidget {
  const MarcoDeCuenta({
    super.key,
    required this.children,
    this.tituloBarra,
    this.onAtras,
    this.bajoBarra,
  });

  final List<Widget> children;
  final String? tituloBarra;

  /// Flecha atrás de la barra; nula, sin flecha.
  final VoidCallback? onAtras;
  final Widget? bajoBarra;

  static const double anchoMaximo = 420;

  @override
  Widget build(BuildContext context) {
    final titulo = tituloBarra;
    return Scaffold(
      appBar: titulo == null
          ? null
          : AppBar(
              leading: onAtras == null
                  ? null
                  : IconButton(
                      key: const Key('cuenta-atras'),
                      tooltip: 'Atrás',
                      icon: const Icon(AppIcons.back),
                      onPressed: onAtras,
                    ),
              automaticallyImplyLeading: false,
              titleSpacing: onAtras == null ? 16 : 0,
              title: Semantics(header: true, child: Text(titulo)),
            ),
      body: SafeArea(
        child: Column(
          children: [
            if (bajoBarra case final b?)
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: anchoMaximo + 48),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 4, 24, 0),
                    child: b,
                  ),
                ),
              ),
            Expanded(
              child: Align(
                alignment: titulo == null
                    ? Alignment.center
                    : Alignment.topCenter,
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                    24,
                    titulo == null ? 32 : 24,
                    24,
                    24,
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: anchoMaximo),
                    child: FocusTraversalGroup(
                      policy: OrderedTraversalPolicy(),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: children,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Cabecera de marca del inicio de sesión (lámina 1): logo, "Taskillo" y una
/// línea debajo.
class CabeceraDeMarca extends StatelessWidget {
  const CabeceraDeMarca({super.key, required this.subtitulo});

  final String subtitulo;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Column(
      children: [
        const ExcludeSemantics(child: TaskilloLogo(size: 72)),
        const SizedBox(height: 12),
        Semantics(
          header: true,
          child: Text(
            'Taskillo',
            textAlign: TextAlign.center,
            style: tema.textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          subtitulo,
          textAlign: TextAlign.center,
          style: tema.textTheme.bodyLarge?.copyWith(
            color: tema.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

/// Cabecera de un paso (lámina 2): icono opcional en un cuadrado redondeado de
/// color suave, título grande y explicación.
class CabeceraDePaso extends StatelessWidget {
  const CabeceraDePaso({
    super.key,
    required this.titulo,
    this.texto,
    this.icono,
    this.colorIcono,
    this.fondoIcono,
  });

  final String titulo;

  /// Texto o `Text.rich` debajo del título.
  final Widget? texto;
  final IconData? icono;
  final Color? colorIcono;
  final Color? fondoIcono;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final t = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (icono case final i?) ...[
          ExcludeSemantics(
            child: Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: fondoIcono ?? t.infoSoft,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(i, size: 30, color: colorIcono ?? t.info),
            ),
          ),
          const SizedBox(height: 20),
        ],
        Semantics(
          header: true,
          child: Text(titulo, style: tema.textTheme.headlineSmall),
        ),
        if (texto case final x?) ...[
          const SizedBox(height: 8),
          DefaultTextStyle.merge(
            style: tema.textTheme.bodyMedium?.copyWith(
              color: tema.colorScheme.onSurfaceVariant,
            ),
            child: x,
          ),
        ],
        const SizedBox(height: 24),
      ],
    );
  }
}

/// Separador con texto en medio ("¿Todavía no tienes cuenta?", lámina 1).
class SeparadorConTexto extends StatelessWidget {
  const SeparadorConTexto(this.texto, {super.key});

  final String texto;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    return Row(
      children: [
        const Expanded(child: Divider()),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text(
            texto,
            style: tema.textTheme.bodySmall?.copyWith(
              color: tema.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        const Expanded(child: Divider()),
      ],
    );
  }
}

/// Aviso de error en línea (rojo, `AppNotice`), anunciado por los lectores de
/// pantalla. Si hay [onReintentar], ofrece "Reintentar".
class AvisoDeError extends StatelessWidget {
  const AvisoDeError(this.mensaje, {super.key, this.onReintentar});

  final String mensaje;
  final VoidCallback? onReintentar;

  @override
  Widget build(BuildContext context) => AppNotice(
    kind: NoticeKind.error,
    message: mensaje,
    actionLabel: onReintentar == null ? null : 'Reintentar',
    onAction: onReintentar,
  );
}

/// Aviso en línea sin error (`AppNotice`): azul por defecto; [tipo] para el
/// verde de éxito o el ámbar.
class AvisoInformativo extends StatelessWidget {
  const AvisoInformativo(
    this.mensaje, {
    super.key,
    this.tipo = NoticeKind.info,
    this.icono,
  });

  final String mensaje;
  final NoticeKind tipo;
  final IconData? icono;

  @override
  Widget build(BuildContext context) =>
      AppNotice(kind: tipo, message: mensaje, icon: icono);
}

/// Botón principal con indicador de espera: mientras [enEspera] no se puede
/// pulsar y muestra un círculo de progreso.
class BotonPrincipal extends StatelessWidget {
  const BotonPrincipal({
    super.key,
    required this.etiqueta,
    required this.onPressed,
    this.enEspera = false,
  });

  final String etiqueta;
  final VoidCallback? onPressed;
  final bool enEspera;

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: enEspera ? null : onPressed,
      child: enEspera ? const IndicadorDeEnvio() : Text(etiqueta),
    );
  }
}

/// Círculo de progreso de 20 dp de los botones mientras se envía algo. Un único
/// widget (y una única etiqueta de accesibilidad, "Enviando") para todos los botones.
class IndicadorDeEnvio extends StatelessWidget {
  const IndicadorDeEnvio({super.key});

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      width: 20,
      height: 20,
      child: CircularProgressIndicator(
        strokeWidth: 2,
        semanticsLabel: 'Enviando',
      ),
    );
  }
}

/// Campo de contraseña con botón para mostrar u ocultar el texto.
class CampoClave extends StatefulWidget {
  const CampoClave({
    super.key,
    required this.controller,
    required this.etiqueta,
    this.validator,
    this.onFieldSubmitted,
    this.textInputAction = TextInputAction.done,
    this.autofillHints = const [AutofillHints.password],
    this.forceErrorText,
    this.onChanged,
    this.enabled = true,
    this.readOnly = false,
    this.ayuda,
  });

  final TextEditingController controller;
  final String etiqueta;
  final FormFieldValidator<String>? validator;
  final ValueChanged<String>? onFieldSubmitted;
  final TextInputAction textInputAction;
  final Iterable<String> autofillHints;
  final String? forceErrorText;
  final ValueChanged<String>? onChanged;
  final bool enabled;

  /// Solo lectura (mientras se envía): conserva el foco y no admite cambios.
  final bool readOnly;
  final String? ayuda;

  @override
  State<CampoClave> createState() => _CampoClaveState();
}

class _CampoClaveState extends State<CampoClave> {
  bool _oculta = true;

  // El botón de mostrar la contraseña no es parada de tabulación: Tab va del
  // campo al siguiente control (Intro en el campo ya envía). Sigue siendo pulsable.
  final _focoOjo = FocusNode(skipTraversal: true, debugLabel: 'mostrar-clave');

  @override
  void dispose() {
    _focoOjo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: widget.controller,
      enabled: widget.enabled,
      readOnly: widget.readOnly,
      obscureText: _oculta,
      autocorrect: false,
      enableSuggestions: false,
      textInputAction: widget.textInputAction,
      autofillHints: widget.autofillHints,
      forceErrorText: widget.forceErrorText,
      onChanged: widget.onChanged,
      onFieldSubmitted: widget.onFieldSubmitted,
      validator: widget.validator,
      decoration: InputDecoration(
        labelText: widget.etiqueta,
        helperText: widget.ayuda,
        border: const OutlineInputBorder(),
        suffixIcon: IconButton(
          focusNode: _focoOjo,
          tooltip: _oculta ? 'Mostrar contraseña' : 'Ocultar contraseña',
          icon: Icon(_oculta ? AppIcons.showPassword : AppIcons.hidePassword),
          onPressed: () => setState(() => _oculta = !_oculta),
        ),
      ),
    );
  }
}
