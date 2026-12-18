import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'alarms/alarm_providers.dart';
import 'core/router.dart';
import 'core/theme.dart';
import 'core/theme_mode.dart';
import 'data/local/db_change_signal.dart';
import 'features/auth/auth_providers.dart';
import 'features/social/social_providers.dart';
import 'features/timeline/image_cache_guard.dart';
import 'features/stats/gamification_repository.dart';
import 'features/today_widget/today_providers.dart';
import 'features/today_widget/widget_launch.dart';
import 'push/push_providers.dart';
import 'sync/sync_status.dart';

class TaskilloApp extends ConsumerWidget {
  const TaskilloApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(alarmZoneWatcherProvider);
    // Escrituras de los motores de segundo plano (widget, avisos): research R5.
    ref.watch(dbChangeSignalProvider);
    // Widget y notificación de Android al día con lo que se ve (spec 006).
    ref.watch(todayPublishingProvider);
    // Una tarea de segundo plano pudo perder la sesión con la app viva.
    ref.watch(storedSessionWatcherProvider);
    // Tope y meta diaria al día al volver a primer plano (spec 007).
    ref.watch(gamificationRefreshWatcherProvider);
    // Lo social: la copia se borra al salir o al apagarlo y se refresca al
    // volver a primer plano (spec 008).
    ref.watch(socialCacheGuardProvider);
    // Fotos del timeline (spec 009): la caché de imágenes se vacía al cambiar
    // de cuenta o salir de la sesión.
    ref.watch(imageCacheSessionGuardProvider);
    // Ajustes de privacidad cambiados en otro dispositivo (spec 008).
    ref.watch(profileRefreshWatcherProvider);
    ref.watch(socialRefreshWatcherProvider);
    // Abrir la app desde el widget o la notificación (spec 006).
    ref.watch(widgetLaunchProvider);
    // Avisos de cambios de otros dispositivos (solo Android).
    ref.watch(pushProvider);
    // El estado de sincronización escucha al motor desde el arranque, no desde
    // el primer indicador que se monte (se leería "Sincronizado" tras un fallo
    // anterior). Solo se crea: no se observa, así no reconstruye la app.
    ref.read(syncStatusProvider);
    return MaterialApp.router(
      title: 'Taskillo',
      theme: temaClaro(),
      darkTheme: temaOscuro(),
      themeMode: ref.watch(themeModeProvider),
      // Textos del sistema (selector de fecha y hora, menús, "Atrás"...) en
      // español; las traducciones de Material vienen con `material_ui`.
      locale: const Locale('es'),
      supportedLocales: const [Locale('es')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      routerConfig: ref.watch(routerProvider),
      builder: (context, child) => Stack(
        children: [
          ?child,
          const _IndicadorDeRenovacion(),
        ],
      ),
    );
  }
}

/// Barra fina arriba del todo mientras se renueva la sesión en segundo plano.
/// No bloquea la interfaz ni intercepta toques.
class _IndicadorDeRenovacion extends ConsumerWidget {
  const _IndicadorDeRenovacion();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(renovandoSesionProvider)) return const SizedBox.shrink();
    return const Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: IgnorePointer(
        child: LinearProgressIndicator(
          minHeight: 3,
          semanticsLabel: 'Renovando la sesión',
        ),
      ),
    );
  }
}
