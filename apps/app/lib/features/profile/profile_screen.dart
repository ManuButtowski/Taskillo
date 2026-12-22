import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:taskillo/alarms/time_zones.dart';
import 'package:taskillo/core/breakpoints.dart';
import 'package:taskillo/core/theme.dart';
import 'package:taskillo/core/theme_mode.dart';
import 'package:taskillo/core/errores.dart';
import 'package:taskillo/data/generated/exports.dart';
import 'package:taskillo/features/assistant/speech/voice_notice.dart';
import 'package:taskillo/features/auth/auth_providers.dart';
import 'package:taskillo/features/auth/auth_repository.dart';
import 'package:taskillo/features/stats/cups_card.dart';
import 'package:taskillo/features/today_widget/notification_setting.dart';
import 'package:taskillo/features/today_widget/today_providers.dart';
import 'package:taskillo/features/today_widget/today_surface.dart';
import 'package:taskillo/shared/validadores.dart';
import 'package:taskillo/shared/widgets.dart';
import 'package:taskillo/shared/ui/app_icons.dart';
import 'package:taskillo/shared/ui/app_notice.dart';
import 'package:taskillo/shared/ui/initials_avatar.dart';
import 'package:taskillo/shared/ui/top_bar.dart';
import 'package:taskillo/sync/sync_indicator.dart';
import 'package:taskillo/sync/offline_notice.dart';

/// Perfil: datos de la cuenta, nombre visible, contraseña, dispositivos y
/// cierres de sesión.
class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  final _formNombre = GlobalKey<FormState>();
  final _formClave = GlobalKey<FormState>();
  late final TextEditingController _nombre;
  final _claveActual = TextEditingController();
  final _claveNueva = TextEditingController();

  // Nombre visible.
  bool _guardandoNombre = false;
  AuthException? _errorNombre;
  bool _nombreGuardado = false;

  // Contraseña.
  bool _guardandoClave = false;
  AuthException? _errorClave;
  String? _errorClaveActual;
  String? _errorClaveNueva;
  bool _claveGuardada = false;

  // Zona horaria.
  bool _guardandoZona = false;
  AuthException? _errorZona;
  bool _zonaGuardada = false;

  // Dispositivos.
  bool _cargandoDispositivos = true;
  List<Session> _dispositivos = const [];
  AuthException? _errorDispositivos;
  String? _cerrandoDispositivo;
  AuthException? _errorCierreDispositivo;

  // Cierres de sesión.
  bool _cerrandoSesion = false;
  AuthException? _errorCierre;

  AuthRepository get _repo => ref.read(authRepositoryProvider);

  @override
  void initState() {
    super.initState();
    final s = ref.read(sessionProvider);
    _nombre = TextEditingController(
      text: s is SessionActive ? s.user.displayName : '',
    );
    _cargarDispositivos();
  }

  @override
  void dispose() {
    _nombre.dispose();
    _claveActual.dispose();
    _claveNueva.dispose();
    super.dispose();
  }

  Future<void> _cargarDispositivos() async {
    setState(() {
      _cargandoDispositivos = true;
      _errorDispositivos = null;
    });
    try {
      final lista = await _repo.listSessions();
      if (!mounted) return;
      setState(() {
        _dispositivos = lista;
        _cargandoDispositivos = false;
      });
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() {
        _errorDispositivos = e;
        _cargandoDispositivos = false;
      });
    }
  }

  Future<void> _guardarNombre() async {
    if (_guardandoNombre || !_formNombre.currentState!.validate()) return;
    setState(() {
      _guardandoNombre = true;
      _errorNombre = null;
      _nombreGuardado = false;
    });
    try {
      await ref
          .read(sessionProvider.notifier)
          .cambiarNombre(_nombre.text.trim());
      if (!mounted) return;
      setState(() {
        _guardandoNombre = false;
        _nombreGuardado = true;
      });
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() {
        _guardandoNombre = false;
        _errorNombre = e;
      });
    }
  }

  Future<void> _usarZonaDelDispositivo(String zona) async {
    if (_guardandoZona) return;
    setState(() {
      _guardandoZona = true;
      _errorZona = null;
      _zonaGuardada = false;
    });
    try {
      await ref.read(sessionProvider.notifier).cambiarZonaHoraria(zona);
      if (!mounted) return;
      setState(() {
        _guardandoZona = false;
        _zonaGuardada = true;
      });
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() {
        _guardandoZona = false;
        _errorZona = e;
      });
    }
  }

  Future<void> _cambiarClave() async {
    if (_guardandoClave || !_formClave.currentState!.validate()) return;
    setState(() {
      _guardandoClave = true;
      _errorClave = null;
      _errorClaveActual = null;
      _errorClaveNueva = null;
      _claveGuardada = false;
    });
    try {
      await _repo.changePassword(
        currentPassword: _claveActual.text,
        newPassword: _claveNueva.text,
      );
      if (!mounted) return;
      _claveActual.clear();
      _claveNueva.clear();
      setState(() {
        _guardandoClave = false;
        _claveGuardada = true;
      });
      // El servidor ha cerrado las demás sesiones: se refresca la lista.
      _cargarDispositivos();
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() {
        _guardandoClave = false;
        switch (e.code) {
          // 403: la contraseña actual falla, pero la sesión sigue valiendo.
          case 'invalid_credentials':
            _errorClaveActual = 'La contraseña actual no es correcta.';
          case 'weak_password':
            _errorClaveNueva = textoDeError(e);
          default:
            _errorClave = e;
        }
      });
    }
  }

  Future<void> _cerrarDispositivo(Session s) async {
    if (_cerrandoDispositivo != null) return;
    setState(() {
      _cerrandoDispositivo = s.deviceId;
      _errorCierreDispositivo = null;
    });
    try {
      await _repo.closeDeviceSession(s.deviceId);
      if (!mounted) return;
      setState(() => _cerrandoDispositivo = null);
      await _cargarDispositivos();
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() {
        _cerrandoDispositivo = null;
        // Si ya no existía, basta con refrescar la lista.
        if (e.code == 'not_found') {
          _cargarDispositivos();
        } else {
          _errorCierreDispositivo = e;
        }
      });
    }
  }

  Future<void> _cerrarLocal() async {
    if (_cerrandoSesion) return;
    setState(() => _cerrandoSesion = true);
    if (!await _puedeCerrar()) return;
    await ref.read(sessionProvider.notifier).cerrarSesion();
  }

  /// Intenta sincronizar (máx. 5 s) y, si quedan cambios sin subir, avisa de
  /// que se perderán y pide confirmación. Si no se confirma, deja la pantalla
  /// lista para volver a intentarlo y devuelve `false`.
  Future<bool> _puedeCerrar() async {
    final pendientes = await ref
        .read(sessionProvider.notifier)
        .sincronizarAntesDeCerrar();
    if (!mounted) return false;
    final seguir = pendientes == 0 || await _confirmarPerdida(pendientes);
    if (!seguir && mounted) setState(() => _cerrandoSesion = false);
    return seguir && mounted;
  }

  Future<bool> _confirmarPerdida(int n) async {
    final cambios = n == 1 ? '1 cambio' : '$n cambios';
    final perder = n == 1 ? 'perderá' : 'perderán';
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cambios sin sincronizar'),
        content: Text(
          'Tienes $cambios sin sincronizar; si cierras sesión se $perder.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            key: const Key('confirmar-cerrar-con-cola'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Cerrar sesión y perderlos'),
          ),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _confirmarCerrarTodos() async {
    final ok = await showDialog<bool>(
      context: context,
      // Lámina 5 (T023): icono, título centrado y la acción en rojo.
      builder: (context) => AlertDialog(
        key: const Key('dialogo-cerrar-todos'),
        icon: const Icon(AppIcons.allDevices),
        title: const Text('Cerrar sesión en todos los dispositivos'),
        content: Text(
          'Tendrás que iniciar sesión de nuevo en cada uno, también en este.',
          style: Theme.of(context).textTheme.bodyMedium
              ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            key: const Key('confirmar-cerrar-todos'),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Cerrar todas las sesiones'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) await _cerrarTodos();
  }

  Future<void> _cerrarTodos() async {
    if (_cerrandoSesion) return;
    setState(() {
      _cerrandoSesion = true;
      _errorCierre = null;
    });
    if (!await _puedeCerrar()) return;
    try {
      await ref.read(sessionProvider.notifier).cerrarSesionEnTodos();
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() {
        _cerrandoSesion = false;
        _errorCierre = e;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final sesion = ref.watch(sessionProvider);
    final user = sesion is SessionActive ? sesion.user : null;
    final amplio = windowClassOf(context) == WindowClass.expanded;
    return Scaffold(
      appBar: const TopBar(title: 'Perfil', sync: SyncIndicator()),
      body: OfflineNoticeArea(
        child: SafeArea(child: amplio ? _amplio(user) : _compacto(user)),
      ),
    );
  }

  /// Compacto y medio (lámina 5): una sola columna, secciones separadas.
  Widget _compacto(User? user) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 560),
      child: ListView(
        key: const Key('perfil-una-columna'),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          if (user != null) ...[_cabecera(user), _separador()],
          const CupsCard(),
          _separador(),
          _accesoPrivacidad(),
          _accesoHistorial(),
          _separador(),
          ..._seccionNombre(),
          if (user != null) ...[
            const SizedBox(height: 24),
            ..._seccionZona(user),
          ],
          if (_conNotificacion) ...[_separador(), ..._seccionNotificacion()],
          if (_conVoz) ...[_separador(), ..._seccionVoz()],
          _separador(),
          ..._seccionTema(),
          _separador(),
          ..._seccionClave(amplio: false),
          if (user != null) ...[_separador(), ..._seccionCuenta(user)],
          _separador(),
          ..._seccionDispositivos(),
          _separador(),
          ..._seccionSesion(amplio: false),
        ],
      ),
    ),
  );

  /// Amplio (lámina 15): cuenta, nombre/zona y contraseña a la izquierda;
  /// dispositivos y cierres de sesión a la derecha.
  Widget _amplio(User? user) => SingleChildScrollView(
    padding: const EdgeInsets.all(20),
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1280),
        child: Row(
          key: const Key('perfil-dos-columnas'),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 3,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (user != null) ...[
                    _tarjeta(_cabecera(user, grande: true)),
                    const SizedBox(height: 16),
                  ],
                  _tarjeta(const CupsCard()),
                  const SizedBox(height: 16),
                  _tarjeta(
                    Column(children: [_accesoPrivacidad(), _accesoHistorial()]),
                  ),
                  const SizedBox(height: 16),
                  _tarjeta(
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ..._seccionNombre(enLinea: true),
                        if (user != null) ...[
                          const SizedBox(height: 16),
                          ..._seccionZona(user),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (_conNotificacion) ...[
                    _tarjeta(
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: _seccionNotificacion(),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (_conVoz) ...[
                    _tarjeta(
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: _seccionVoz(),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  _tarjeta(
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: _seccionTema(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  _tarjeta(
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: _seccionClave(amplio: true),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              flex: 2,
              child: _tarjeta(
                Column(
                  key: const Key('perfil-columna-dispositivos'),
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ..._seccionDispositivos(),
                    const SizedBox(height: 16),
                    ..._seccionSesion(amplio: true),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  /// Solo donde hay widget y notificación (Android).
  bool get _conNotificacion =>
      !identical(ref.watch(todaySurfaceProvider), TodaySurface.noop);

  List<Widget> _seccionNotificacion() => [
    _titulo('Notificaciones'),
    const NotificationSetting(),
  ];

  /// Solo si se ha aceptado dictar en el asistente (spec 010): para retirarlo.
  bool get _conVoz => ref.watch(voiceConsentProvider);

  List<Widget> _seccionVoz() => [
    _titulo('Voz del asistente'),
    const VoiceConsentSetting(),
  ];

  /// Entrada a Privacidad (spec 008): lo social, el cuadrante y los grupos.
  Widget _accesoPrivacidad() => ListTile(
    key: const Key('perfil-privacidad'),
    contentPadding: EdgeInsets.zero,
    leading: const Icon(AppIcons.privacy),
    title: const Text('Privacidad'),
    subtitle: const Text('Amigos, cuadrante compartido y bloqueados'),
    trailing: const Icon(AppIcons.next),
    onTap: () => context.push('/perfil/privacidad'),
  );

  /// Entrada al historial de completados (spec 009, T018).
  Widget _accesoHistorial() => ListTile(
    key: const Key('perfil-historial'),
    contentPadding: EdgeInsets.zero,
    leading: const Icon(AppIcons.history),
    title: const Text('Historial de completados'),
    subtitle: const Text('Comentarios, fotos y lo que has publicado'),
    trailing: const Icon(AppIcons.next),
    onTap: () => context.push('/perfil/historial'),
  );

  Widget _tarjeta(Widget hijo) => Card(
    margin: EdgeInsets.zero,
    child: Padding(padding: const EdgeInsets.all(20), child: hijo),
  );

  Widget _separador() => const Padding(
    padding: EdgeInsets.symmetric(vertical: 20),
    child: Divider(height: 1),
  );

  Widget _titulo(String t) {
    final tema = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Semantics(
        header: true,
        child: Text(
          t,
          style: tema.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Color get _secundario => Theme.of(context).colorScheme.onSurfaceVariant;

  /// Avatar con las iniciales, nombre visible, `@usuario` y correo.
  Widget _cabecera(User user, {bool grande = false}) {
    final tema = Theme.of(context).textTheme;
    final usuario = Text(
      '@${user.username}',
      key: const Key('perfil-usuario'),
      style: tema.bodyMedium?.copyWith(color: _secundario),
    );
    final correo = Text(
      user.email,
      key: const Key('perfil-correo'),
      style: tema.bodyMedium?.copyWith(color: _secundario),
    );
    return Row(
      key: const Key('perfil-cabecera'),
      children: [
        InitialsAvatar(user.displayName, size: grande ? 64 : 56),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                user.displayName,
                style: (grande ? tema.headlineSmall : tema.titleLarge)
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 2),
              if (grande)
                Wrap(children: [usuario, _punto(), correo])
              else ...[
                usuario,
                correo,
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _punto() => Text(' · ', style: TextStyle(color: _secundario));

  List<Widget> _seccionZona(User user) {
    final dispositivo = ref.watch(deviceTimeZoneProvider).value;
    final distinta = dispositivo != null && dispositivo != user.timezone;
    final tema = Theme.of(context).textTheme;
    return [
      _titulo('Zona horaria'),
      Row(
        children: [
          ExcludeSemantics(child: Icon(AppIcons.timeZone, color: _secundario)),
          const SizedBox(width: 12),
          Expanded(
            child: distinta
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(user.timezone, key: const Key('perfil-zona')),
                      Text(
                        'Este dispositivo está en $dispositivo',
                        style: tema.bodySmall?.copyWith(color: _secundario),
                      ),
                    ],
                  )
                : Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(user.timezone, key: const Key('perfil-zona')),
                      if (dispositivo != null)
                        Text(
                          ' · la misma que este dispositivo',
                          key: const Key('perfil-zona-igual'),
                          style: tema.bodySmall?.copyWith(color: _secundario),
                        ),
                    ],
                  ),
          ),
        ],
      ),
      if (distinta) ...[
        const SizedBox(height: 12),
        Text(
          'Tus tareas mantienen su hora de reloj y las alarmas se '
          'reprograman con la zona nueva.',
          style: tema.bodySmall?.copyWith(color: _secundario),
        ),
        const SizedBox(height: 12),
        if (_errorZona != null) ...[
          AvisoDeError(
            textoDeError(_errorZona!),
            onReintentar: esReintentable(_errorZona!)
                ? () => _usarZonaDelDispositivo(dispositivo)
                : null,
          ),
          const SizedBox(height: 12),
        ],
        Align(
          alignment: Alignment.centerLeft,
          child: _guardandoZona
              ? const IndicadorDeEnvio()
              : FilledButton.tonal(
                  key: const Key('perfil-usar-zona'),
                  onPressed: () => _usarZonaDelDispositivo(dispositivo),
                  child: Text('Usar la de este dispositivo ($dispositivo)'),
                ),
        ),
      ],
      if (_zonaGuardada) ...[
        const SizedBox(height: 12),
        const AvisoInformativo(
          'Zona horaria actualizada.',
          tipo: NoticeKind.success,
        ),
      ],
    ];
  }

  List<Widget> _seccionNombre({bool enLinea = false}) {
    final campo = TextFormField(
      key: const Key('perfil-nombre'),
      controller: _nombre,
      readOnly: _guardandoNombre,
      textInputAction: TextInputAction.done,
      validator: validarNombreVisible,
      onFieldSubmitted: (_) => _guardarNombre(),
      onChanged: (_) {
        if (_nombreGuardado) setState(() => _nombreGuardado = false);
      },
      decoration: const InputDecoration(
        labelText: 'Nombre visible',
        border: OutlineInputBorder(),
      ),
    );
    final boton = BotonPrincipal(
      key: const Key('perfil-guardar-nombre'),
      etiqueta: 'Guardar nombre',
      enEspera: _guardandoNombre,
      onPressed: _guardarNombre,
    );
    return [
      _titulo('Nombre visible'),
      Form(
        key: _formNombre,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (enLinea)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: campo),
                  const SizedBox(width: 12),
                  Padding(padding: const EdgeInsets.only(top: 4), child: boton),
                ],
              )
            else ...[
              campo,
              const SizedBox(height: 12),
              Align(alignment: Alignment.centerRight, child: boton),
            ],
            if (_errorNombre != null) ...[
              const SizedBox(height: 12),
              AvisoDeError(
                textoDeError(_errorNombre!),
                onReintentar: esReintentable(_errorNombre!)
                    ? _guardarNombre
                    : null,
              ),
            ],
            if (_nombreGuardado) ...[
              const SizedBox(height: 12),
              const AvisoInformativo(
                'Nombre actualizado.',
                tipo: NoticeKind.success,
              ),
            ],
          ],
        ),
      ),
    ];
  }

  List<Widget> _seccionClave({required bool amplio}) {
    final actual = CampoClave(
      key: const Key('clave-actual'),
      controller: _claveActual,
      etiqueta: 'Contraseña actual',
      readOnly: _guardandoClave,
      textInputAction: TextInputAction.next,
      validator: (v) =>
          (v ?? '').isEmpty ? 'Escribe tu contraseña actual.' : null,
      forceErrorText: _errorClaveActual,
      onChanged: (_) {
        if (_errorClaveActual != null) {
          setState(() => _errorClaveActual = null);
        }
      },
    );
    final nueva = CampoClave(
      key: const Key('clave-nueva'),
      controller: _claveNueva,
      etiqueta: 'Contraseña nueva',
      readOnly: _guardandoClave,
      ayuda: 'Al menos 10 caracteres.',
      autofillHints: const [AutofillHints.newPassword],
      validator: validarClaveNueva,
      forceErrorText: _errorClaveNueva,
      onChanged: (_) {
        if (_errorClaveNueva != null) {
          setState(() => _errorClaveNueva = null);
        }
      },
      onFieldSubmitted: (_) => _cambiarClave(),
    );
    final boton = BotonPrincipal(
      key: const Key('clave-guardar'),
      etiqueta: 'Cambiar contraseña',
      enEspera: _guardandoClave,
      onPressed: _cambiarClave,
    );
    return [
      _titulo('Cambiar contraseña'),
      Form(
        key: _formClave,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (amplio)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: actual),
                  const SizedBox(width: 12),
                  Expanded(child: nueva),
                  const SizedBox(width: 12),
                  Padding(padding: const EdgeInsets.only(top: 4), child: boton),
                ],
              )
            else ...[
              actual,
              const SizedBox(height: 16),
              nueva,
              const SizedBox(height: 12),
              Align(alignment: Alignment.centerRight, child: boton),
            ],
            if (amplio) ...[
              const SizedBox(height: 8),
              Text(
                'Al cambiarla se cierra la sesión en tus otros dispositivos.',
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: _secundario),
              ),
            ],
            if (_errorClave != null) ...[
              const SizedBox(height: 12),
              AvisoDeError(
                textoDeError(_errorClave!),
                onReintentar: esReintentable(_errorClave!)
                    ? _cambiarClave
                    : null,
              ),
            ],
            if (_claveGuardada) ...[
              const SizedBox(height: 12),
              const AvisoInformativo(
                'Contraseña cambiada. Hemos cerrado la sesión en tus '
                'otros dispositivos.',
                tipo: NoticeKind.success,
              ),
            ],
          ],
        ),
      ),
    ];
  }

  /// Correo y nombre de usuario, que no se pueden cambiar (lámina 5).
  List<Widget> _seccionCuenta(User user) => [
    _titulo('Cuenta'),
    _filaDeCuenta(AppIcons.email, user.email, 'Correo, no se puede cambiar'),
    const SizedBox(height: 12),
    _filaDeCuenta(AppIcons.username, '@${user.username}', 'Nombre de usuario'),
  ];

  Widget _filaDeCuenta(IconData icono, String valor, String detalle) => Row(
    children: [
      ExcludeSemantics(child: Icon(icono, color: _secundario)),
      const SizedBox(width: 16),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(valor),
            Text(
              detalle,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: _secundario),
            ),
          ],
        ),
      ),
    ],
  );

  List<Widget> _seccionDispositivos() {
    final Widget contenido;
    if (_cargandoDispositivos) {
      contenido = const Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: Center(
          child: CircularProgressIndicator(
            semanticsLabel: 'Cargando dispositivos',
          ),
        ),
      );
    } else if (_errorDispositivos != null) {
      contenido = AvisoDeError(
        textoDeError(_errorDispositivos!),
        onReintentar: _cargarDispositivos,
      );
    } else if (_dispositivos.isEmpty) {
      contenido = const Text('No hay dispositivos con sesión abierta.');
    } else {
      contenido = Column(
        children: [
          for (var i = 0; i < _dispositivos.length; i++) ...[
            if (i > 0) const Divider(height: 1),
            _filaDispositivo(_dispositivos[i]),
          ],
        ],
      );
    }
    return [
      _titulo('Dispositivos'),
      contenido,
      if (_errorCierreDispositivo != null) ...[
        const SizedBox(height: 12),
        AvisoDeError(textoDeError(_errorCierreDispositivo!)),
      ],
    ];
  }

  Widget _filaDispositivo(Session s) {
    final nombre = s.name ?? _nombrePlataforma(s.platform);
    final cerrando = _cerrandoDispositivo == s.deviceId;
    final tema = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          ExcludeSemantics(
            child: Icon(
              _icono(s.platform),
              key: Key('icono-dispositivo-${s.deviceId}'),
              color: _secundario,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(nombre),
                Text(
                  'Última actividad: ${_fecha(s.lastSeenAt.toLocal())}',
                  style: tema.textTheme.bodySmall?.copyWith(color: _secundario),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (s.current)
            Text(
              'Este dispositivo',
              style: tema.textTheme.labelLarge?.copyWith(
                color: context.tokens.success,
                fontWeight: FontWeight.w600,
              ),
            )
          else
            Tooltip(
              message: 'Cerrar sesión en $nombre',
              child: OutlinedButton(
                key: Key('cerrar-${s.deviceId}'),
                onPressed: _cerrandoDispositivo == null
                    ? () => _cerrarDispositivo(s)
                    : null,
                child: cerrando
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          semanticsLabel: 'Cerrando sesión',
                        ),
                      )
                    : const Text('Cerrar sesión'),
              ),
            ),
        ],
      ),
    );
  }

  /// Sistema, claro u oscuro. Con poco ancho para la letra, los tres van en
  /// columna para que ningún nombre se parta.
  List<Widget> _seccionTema() => [
    _titulo('Tema'),
    LayoutBuilder(
      builder: (context, hueco) {
        final escala = MediaQuery.textScalerOf(context).scale(16) / 16;
        return SegmentedButton<ThemeMode>(
          key: const Key('perfil-tema'),
          direction: hueco.maxWidth < 320 * escala
              ? Axis.vertical
              : Axis.horizontal,
          segments: const [
            ButtonSegment(value: ThemeMode.system, label: Text('Sistema')),
            ButtonSegment(value: ThemeMode.light, label: Text('Claro')),
            ButtonSegment(value: ThemeMode.dark, label: Text('Oscuro')),
          ],
          selected: {ref.watch(themeModeProvider)},
          onSelectionChanged: (elegido) =>
              ref.read(themeModeProvider.notifier).elegir(elegido.single),
        );
      },
    ),
    const SizedBox(height: 8),
    Text(
      '«Sistema» sigue el ajuste de este dispositivo.',
      style: Theme.of(context).textTheme.bodySmall
          ?.copyWith(color: _secundario),
    ),
  ];

  List<Widget> _seccionSesion({required bool amplio}) {
    final rojo = Theme.of(context).colorScheme.error;
    // En amplio van lado a lado: menos relleno para que quepan en una línea.
    final relleno = amplio ? const EdgeInsets.symmetric(horizontal: 12) : null;
    final local = OutlinedButton.icon(
      key: const Key('cerrar-local'),
      style: OutlinedButton.styleFrom(padding: relleno),
      onPressed: _cerrandoSesion ? null : _cerrarLocal,
      icon: const Icon(AppIcons.logout),
      label: Text(
        amplio ? 'Cerrar sesión aquí' : 'Cerrar sesión en este dispositivo',
      ),
    );
    final todos = OutlinedButton.icon(
      key: const Key('cerrar-todos'),
      style: OutlinedButton.styleFrom(
        padding: relleno,
        foregroundColor: rojo,
        side: BorderSide(color: rojo.withValues(alpha: 0.5)),
      ),
      onPressed: _cerrandoSesion ? null : _confirmarCerrarTodos,
      icon: const Icon(AppIcons.allDevices),
      label: const Text('Cerrar sesión en todos'),
    );
    return [
      if (_errorCierre != null) ...[
        AvisoDeError(
          textoDeError(_errorCierre!),
          onReintentar: esReintentable(_errorCierre!) ? _cerrarTodos : null,
        ),
        const SizedBox(height: 12),
      ],
      if (amplio)
        Row(
          children: [
            Expanded(child: local),
            const SizedBox(width: 8),
            Expanded(child: todos),
          ],
        )
      else ...[
        local,
        const SizedBox(height: 12),
        todos,
      ],
    ];
  }
}

IconData _icono(SessionPlatform p) => switch (p) {
  SessionPlatform.android => AppIcons.phone,
  _ => AppIcons.computer,
};

String _nombrePlataforma(SessionPlatform p) => switch (p) {
  SessionPlatform.android => 'Android',
  SessionPlatform.windows => 'Windows',
  SessionPlatform.linux => 'Linux',
  SessionPlatform.macos => 'macOS',
};

String _fecha(DateTime d) {
  String dos(int n) => n.toString().padLeft(2, '0');
  return '${dos(d.day)}/${dos(d.month)}/${d.year} ${dos(d.hour)}:${dos(d.minute)}';
}
