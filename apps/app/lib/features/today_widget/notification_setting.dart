// El ajuste "Notificación «Tareas de hoy»" de Perfil (research R9 de la spec
// 006). Es del dispositivo, no de la cuenta, y solo existe en Android.
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../shared/ui/app_notice.dart';
import 'today_providers.dart';

/// Pide el permiso de notificaciones si falta; `true` si se puede notificar.
final notificationPermissionProvider = Provider<Future<bool> Function()>(
  (ref) => () async {
    final android = FlutterLocalNotificationsPlugin()
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    try {
      return await android?.requestNotificationsPermission() ?? false;
    } on PlatformException {
      // Por ejemplo, con otra petición de permiso ya abierta.
      return false;
    }
  },
);

/// Interruptor de la notificación, desactivado de inicio.
class NotificationSetting extends ConsumerStatefulWidget {
  const NotificationSetting({super.key});

  @override
  ConsumerState<NotificationSetting> createState() =>
      _NotificationSettingState();
}

class _NotificationSettingState extends ConsumerState<NotificationSetting> {
  /// `null` mientras se lee.
  bool? _activa;
  bool _cambiando = false;
  bool _denegado = false;

  @override
  void initState() {
    super.initState();
    _leer();
  }

  Future<void> _leer() async {
    final activa = await ref.read(todaySurfaceProvider).notificationEnabled();
    if (mounted) setState(() => _activa = activa);
  }

  Future<void> _cambiar(bool activar) async {
    // Antes de esperar: la pantalla puede haberse cerrado al volver.
    final superficie = ref.read(todaySurfaceProvider);
    final publicador = ref.read(todayPublisherProvider);
    final pedirPermiso = ref.read(notificationPermissionProvider);
    setState(() {
      _cambiando = true;
      _denegado = false;
    });
    if (activar && !await pedirPermiso()) {
      if (mounted) {
        setState(() {
          _cambiando = false;
          _denegado = true;
        });
      }
      return;
    }
    await superficie.setNotificationEnabled(activar);
    if (mounted) {
      setState(() {
        _activa = activar;
        _cambiando = false;
      });
    }
    await publicador.publish();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SwitchListTile(
        key: const Key('perfil-notificacion'),
        contentPadding: EdgeInsets.zero,
        title: const Text('Notificación «Tareas de hoy»'),
        subtitle: const Text(
          'Las pendientes de hoy, fijas en el panel de notificaciones. '
          'No se ven con el móvil bloqueado.',
        ),
        value: _activa ?? false,
        onChanged: _activa == null || _cambiando ? null : _cambiar,
      ),
      if (_denegado) ...[
        const SizedBox(height: 12),
        const AppNotice(
          kind: NoticeKind.warning,
          message:
              'Android no permite las notificaciones de Taskillo. Actívalas '
              'en los ajustes del sistema (Aplicaciones, taskillo, '
              'Notificaciones) y vuelve a probar.',
        ),
      ],
    ],
  );
}
