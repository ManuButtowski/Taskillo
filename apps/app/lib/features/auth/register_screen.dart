import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/core/errores.dart';
import 'package:taskillo/shared/ui/app_icons.dart';
import 'package:taskillo/shared/ui/app_notice.dart';
import 'package:taskillo/shared/validadores.dart';
import 'package:taskillo/shared/widgets.dart';

import 'auth_providers.dart';
import 'auth_repository.dart';
import 'code_field.dart';

enum _Paso { correo, codigo, datos }

/// Registro en tres pasos (láminas 1 y 2, FR-019): 1) correo; 2) código de
/// ocho casillas; 3) usuario, nombre visible y contraseña. La API no tiene
/// una comprobación del código aparte (FR-026): "Comprobar código" revisa el
/// formato y el servidor lo comprueba al crear la cuenta; si no vale, se vuelve
/// al paso 2 con el error en el código.
class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _formCorreo = GlobalKey<FormState>();
  final _formDatos = GlobalKey<FormState>();
  final _correo = TextEditingController();
  final _codigo = TextEditingController();
  final _usuario = TextEditingController();
  final _nombre = TextEditingController();
  final _clave = TextEditingController();

  _Paso _paso = _Paso.correo;
  bool _enviando = false;
  AuthException? _error;
  String? _info;
  // Errores que se marcan en su propio campo.
  String? _errorCodigo;
  String? _errorUsuario;
  String? _errorClave;
  // Acción a repetir con "Reintentar".
  Future<void> Function()? _ultimaAccion;

  @override
  void dispose() {
    for (final c in [_correo, _codigo, _usuario, _nombre, _clave]) {
      c.dispose();
    }
    super.dispose();
  }

  void _limpiarAvisos() {
    _error = null;
    _info = null;
    _errorCodigo = null;
    _errorUsuario = null;
    _errorClave = null;
  }

  Future<void> _ejecutar(
    Future<void> Function() accion, {
    required void Function() alExito,
  }) async {
    if (_enviando) return;
    setState(() {
      _enviando = true;
      _limpiarAvisos();
      _ultimaAccion = () => _ejecutar(accion, alExito: alExito);
    });
    try {
      await accion();
      if (!mounted) return;
      setState(() {
        _enviando = false;
        alExito();
      });
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() {
        _enviando = false;
        switch (e.code) {
          case 'username_taken':
            _errorUsuario = textoDeError(e);
          case 'weak_password':
            _errorClave = textoDeError(e);
          case 'invalid_code':
            _paso = _Paso.codigo;
            _errorCodigo = textoDeError(e);
          default:
            _error = e;
        }
      });
    }
  }

  Future<void> _pedirCodigo() {
    if (!(_formCorreo.currentState?.validate() ?? true)) {
      return Future.value();
    }
    return _ejecutar(
      () => ref.read(sessionProvider.notifier).pedirCodigo(_correo.text.trim()),
      alExito: () {
        _codigo.clear();
        _paso = _Paso.codigo;
      },
    );
  }

  Future<void> _pedirOtroCodigo() => _ejecutar(
    () => ref.read(sessionProvider.notifier).pedirCodigo(_correo.text.trim()),
    alExito: () {
      _codigo.clear();
      _info = 'Te hemos enviado un código nuevo.';
    },
  );

  void _irA(_Paso paso) => setState(() {
    _paso = paso;
    _limpiarAvisos();
  });

  void _comprobarCodigo() {
    final error = validarCodigo(_codigo.text);
    if (error != null) {
      setState(() => _errorCodigo = error);
      return;
    }
    _irA(_Paso.datos);
  }

  Future<void> _completar() {
    if (!_formDatos.currentState!.validate()) return Future.value();
    return _ejecutar(
      () => ref
          .read(sessionProvider.notifier)
          .completarRegistro(
            email: _correo.text.trim(),
            code: codigoConGuion(_codigo.text),
            username: _usuario.text.trim(),
            displayName: _nombre.text.trim(),
            password: _clave.text,
          ),
      alExito: () {},
    );
  }

  @override
  Widget build(BuildContext context) {
    final error = _error;
    final avisos = <Widget>[
      if (error != null) ...[
        AvisoDeError(
          textoDeError(error),
          onReintentar: esReintentable(error) ? _ultimaAccion : null,
        ),
        const SizedBox(height: 16),
      ],
      if (_info case final info?) ...[
        AvisoInformativo(info),
        const SizedBox(height: 16),
      ],
    ];
    final (numero, nombre) = switch (_paso) {
      _Paso.correo => (1, 'Tu correo'),
      _Paso.codigo => (2, 'Código'),
      _Paso.datos => (3, 'Tus datos'),
    };
    return MarcoDeCuenta(
      tituloBarra: 'Crear cuenta',
      onAtras: _enviando
          ? null
          : switch (_paso) {
              _Paso.correo => () => context.go('/entrar'),
              _Paso.codigo => () => _irA(_Paso.correo),
              _Paso.datos => () => _irA(_Paso.codigo),
            },
      bajoBarra: ProgresoDeRegistro(paso: numero, nombre: nombre),
      children: switch (_paso) {
        _Paso.correo => _pasoCorreo(avisos),
        _Paso.codigo => _pasoCodigo(avisos),
        _Paso.datos => _pasoDatos(avisos),
      },
    );
  }

  List<Widget> _pasoCorreo(List<Widget> avisos) => [
    const CabeceraDePaso(
      titulo: '¿Cuál es tu correo?',
      texto: Text(
        'Escribe tu correo y te enviaremos un código para confirmarlo.',
      ),
    ),
    ...avisos,
    Form(
      key: _formCorreo,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            key: const Key('reg-correo'),
            controller: _correo,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.email],
            autocorrect: false,
            readOnly: _enviando,
            validator: validarCorreo,
            onFieldSubmitted: (_) => _pedirCodigo(),
            decoration: const InputDecoration(
              labelText: 'Correo electrónico',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 24),
          BotonPrincipal(
            key: const Key('reg-pedir'),
            etiqueta: 'Enviar código',
            enEspera: _enviando,
            onPressed: _pedirCodigo,
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: _enviando ? null : () => context.go('/entrar'),
            child: const Text('Ya tengo cuenta'),
          ),
        ],
      ),
    ),
  ];

  List<Widget> _pasoCodigo(List<Widget> avisos) {
    final correo = _correo.text.trim();
    return [
      const CabeceraDePaso(titulo: 'Escribe el código'),
      // Mismo texto exista o no una cuenta con ese correo (FR-019).
      AppNotice(
        key: const Key('reg-aviso-codigo'),
        kind: NoticeKind.info,
        icon: AppIcons.mail,
        message:
            'Si $correo es correcto, recibirás en unos minutos un código '
            'de 8 caracteres.',
      ),
      const SizedBox(height: 16),
      ...avisos,
      CodeField(
        key: const Key('reg-codigo'),
        controller: _codigo,
        readOnly: _enviando,
        errorText: _errorCodigo,
        autofocus: true,
        onChanged: (_) {
          if (_errorCodigo != null) setState(() => _errorCodigo = null);
        },
        onSubmitted: (_) => _comprobarCodigo(),
      ),
      const SizedBox(height: 8),
      Text(
        'Caduca en 30 minutos. Con o sin guion, como prefieras.',
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodySmall
            ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
      ),
      const SizedBox(height: 24),
      BotonPrincipal(
        key: const Key('reg-comprobar'),
        etiqueta: 'Comprobar código',
        enEspera: _enviando,
        onPressed: _comprobarCodigo,
      ),
      const SizedBox(height: 8),
      Wrap(
        alignment: WrapAlignment.center,
        spacing: 8,
        children: [
          TextButton(
            key: const Key('reg-otro-codigo'),
            onPressed: _enviando ? null : _pedirOtroCodigo,
            child: const Text('Pedir otro código'),
          ),
          TextButton(
            key: const Key('reg-cambiar-correo'),
            onPressed: _enviando ? null : () => _irA(_Paso.correo),
            child: const Text('Cambiar correo'),
          ),
        ],
      ),
    ];
  }

  List<Widget> _pasoDatos(List<Widget> avisos) {
    return [
      const CabeceraDePaso(titulo: 'Completa tu cuenta'),
      // La API solo comprueba el código al crear la cuenta (no hay otra
      // llamada): no se dice "Correo confirmado" antes de saberlo.
      AppNotice(
        key: const Key('reg-aviso-correo'),
        kind: NoticeKind.info,
        icon: AppIcons.mail,
        message:
            'Cuenta para ${_correo.text.trim()}. El código se comprueba al '
            'crear la cuenta.',
      ),
      const SizedBox(height: 16),
      ...avisos,
      Form(
        key: _formDatos,
        child: AutofillGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                key: const Key('reg-usuario'),
                controller: _usuario,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.newUsername],
                autocorrect: false,
                enableSuggestions: false,
                readOnly: _enviando,
                validator: validarUsuario,
                forceErrorText: _errorUsuario,
                onChanged: (_) {
                  if (_errorUsuario != null) {
                    setState(() => _errorUsuario = null);
                  }
                },
                decoration: const InputDecoration(
                  labelText: 'Nombre de usuario',
                  prefixText: '@',
                  helperText: 'Letras, números y guion bajo (3 a 30).',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                key: const Key('reg-nombre'),
                controller: _nombre,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.name],
                readOnly: _enviando,
                validator: validarNombreVisible,
                decoration: const InputDecoration(
                  labelText: 'Nombre visible',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              CampoClave(
                key: const Key('reg-clave'),
                controller: _clave,
                etiqueta: 'Contraseña',
                readOnly: _enviando,
                ayuda: 'Al menos 10 caracteres.',
                autofillHints: const [AutofillHints.newPassword],
                validator: validarClaveNueva,
                forceErrorText: _errorClave,
                onChanged: (_) {
                  if (_errorClave != null) setState(() => _errorClave = null);
                },
                onFieldSubmitted: (_) => _completar(),
              ),
              const SizedBox(height: 24),
              BotonPrincipal(
                key: const Key('reg-completar'),
                etiqueta: 'Crear cuenta',
                enEspera: _enviando,
                onPressed: _completar,
              ),
            ],
          ),
        ),
      ),
    ];
  }
}

/// "Paso N de 3 · Nombre" con una barra de tres tramos (lámina 1). El lector de
/// pantalla lee "Paso N de 3, Nombre".
class ProgresoDeRegistro extends StatelessWidget {
  const ProgresoDeRegistro({
    super.key,
    required this.paso,
    required this.nombre,
  });

  final int paso;
  final String nombre;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final e = tema.colorScheme;
    return Semantics(
      key: const Key('reg-progreso'),
      container: true,
      label: 'Paso $paso de 3, $nombre',
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Paso $paso de 3 · $nombre',
              style: tema.textTheme.labelMedium?.copyWith(
                color: e.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                for (var i = 1; i <= 3; i++) ...[
                  if (i > 1) const SizedBox(width: 8),
                  Expanded(
                    child: Container(
                      key: Key('reg-tramo-$i'),
                      height: 4,
                      decoration: BoxDecoration(
                        color: i <= paso ? e.primary : e.outlineVariant,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
