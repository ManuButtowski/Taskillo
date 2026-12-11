import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/core/errores.dart';
import 'package:taskillo/core/theme.dart';
import 'package:taskillo/shared/ui/app_icons.dart';
import 'package:taskillo/shared/validadores.dart';
import 'package:taskillo/shared/widgets.dart';

import 'auth_providers.dart';
import 'auth_repository.dart';

/// "He olvidado mi contraseña" (lámina 2): pide el enlace por correo. El enlace
/// del correo abre el navegador del sistema, donde se elige la contraseña nueva.
/// "Revisa tu correo" dice lo mismo exista o no la cuenta (FR-019).
class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  ConsumerState<ForgotPasswordScreen> createState() =>
      _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _correo = TextEditingController();
  bool _enviando = false;
  bool _enviado = false;
  bool _reenviado = false;
  AuthException? _error;

  @override
  void dispose() {
    _correo.dispose();
    super.dispose();
  }

  Future<void> _enviar({bool reenvio = false}) async {
    if (_enviando) return;
    if (!(_form.currentState?.validate() ?? true)) return;
    setState(() {
      _enviando = true;
      _error = null;
    });
    try {
      await ref
          .read(authRepositoryProvider)
          .requestPasswordReset(_correo.text.trim());
      if (!mounted) return;
      setState(() {
        _enviando = false;
        _enviado = true;
        _reenviado = reenvio;
      });
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() {
        _enviando = false;
        _error = e;
      });
    }
  }

  void _cambiarCorreo() => setState(() {
    _enviado = false;
    _reenviado = false;
    _error = null;
  });

  @override
  Widget build(BuildContext context) {
    final error = _error;
    return MarcoDeCuenta(
      tituloBarra: _enviado ? 'Revisa tu correo' : 'He olvidado mi contraseña',
      onAtras: _enviando
          ? null
          : _enviado
          ? _cambiarCorreo
          : () => context.go('/entrar'),
      children: [
        if (_enviado) ..._confirmacion(error) else ..._formulario(error),
      ],
    );
  }

  List<Widget> _aviso(AuthException? error) => [
    if (error != null) ...[
      AvisoDeError(
        textoDeError(error),
        onReintentar: esReintentable(error)
            ? () => _enviar(reenvio: _enviado)
            : null,
      ),
      const SizedBox(height: 16),
    ],
  ];

  List<Widget> _formulario(AuthException? error) {
    return [
      CabeceraDePaso(
        icono: AppIcons.recoverPassword,
        titulo: 'Recupera tu contraseña',
        texto: const Text(
          'Escribe el correo de tu cuenta y te enviaremos un enlace '
          'para elegir una contraseña nueva.',
        ),
      ),
      ..._aviso(error),
      Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              key: const Key('olvide-correo'),
              controller: _correo,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.email],
              autocorrect: false,
              readOnly: _enviando,
              validator: validarCorreo,
              onFieldSubmitted: (_) => _enviar(),
              decoration: const InputDecoration(
                labelText: 'Correo electrónico',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 24),
            BotonPrincipal(
              key: const Key('olvide-enviar'),
              etiqueta: 'Enviar enlace',
              enEspera: _enviando,
              onPressed: _enviar,
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: _enviando ? null : () => context.go('/entrar'),
              child: const Text('Volver a iniciar sesión'),
            ),
          ],
        ),
      ),
    ];
  }

  List<Widget> _confirmacion(AuthException? error) {
    final t = context.tokens;
    final correo = _correo.text.trim();
    return [
      // Mismo texto exista o no la cuenta: no se revela nada.
      CabeceraDePaso(
        icono: AppIcons.mailSent,
        colorIcono: t.success,
        fondoIcono: t.successSoft,
        titulo: 'Mira tu bandeja de entrada',
        texto: Text.rich(
          TextSpan(
            children: [
              const TextSpan(text: 'Si hay una cuenta con '),
              TextSpan(
                text: correo,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const TextSpan(
                text:
                    ', te llegará un mensaje con un enlace para elegir una '
                    'contraseña nueva. Ábrelo en el navegador; caduca en una '
                    'hora.',
              ),
            ],
          ),
        ),
      ),
      ..._aviso(error),
      if (_reenviado && error == null) ...[
        const AvisoInformativo('Hemos vuelto a enviar el correo.'),
        const SizedBox(height: 16),
      ],
      FilledButton.tonal(
        key: const Key('olvide-reenviar'),
        onPressed: _enviando ? null : () => _enviar(reenvio: true),
        child: _enviando
            ? const IndicadorDeEnvio()
            : const Text('Volver a enviar'),
      ),
      const SizedBox(height: 8),
      Wrap(
        alignment: WrapAlignment.center,
        spacing: 8,
        children: [
          TextButton(
            key: const Key('olvide-cambiar-correo'),
            onPressed: _enviando ? null : _cambiarCorreo,
            child: const Text('Cambiar correo'),
          ),
          TextButton(
            key: const Key('olvide-iniciar-sesion'),
            onPressed: () => context.go('/entrar'),
            child: const Text('Iniciar sesión'),
          ),
        ],
      ),
    ];
  }
}
