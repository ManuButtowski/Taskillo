// Dónde se publica la instantánea de hoy: el widget y la notificación de Android
// (contracts/widget-snapshot.md §1-2 de la spec 006). En el resto no hay nada.
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:home_widget/home_widget.dart';

/// Clave de la instantánea en "HomeWidgetPreferences". La lee Kotlin.
const kTodaySnapshotKey = 'today_snapshot';

/// Ajuste de la notificación, también en "HomeWidgetPreferences": es del
/// dispositivo y Kotlin lo lee al repintar.
const kNotificationEnabledKey = 'notification_enabled';

/// Clase del widget que se repinta al publicar.
const kTodayWidgetProvider = 'dev.devkomp.taskillo.today.TodayWidgetProvider';

abstract interface class TodaySurface {
  /// Guarda la instantánea y repinta.
  Future<void> publish(String snapshotJson);

  Future<bool> notificationEnabled();

  /// Guarda el ajuste y repinta.
  Future<void> setNotificationEnabled(bool value);

  /// Plataformas sin widget: no hay nada que publicar y quien publica ni lee la
  /// base.
  static const TodaySurface noop = _NoopTodaySurface();
}

class _NoopTodaySurface implements TodaySurface {
  const _NoopTodaySurface();

  @override
  Future<void> publish(String snapshotJson) async {}

  @override
  Future<bool> notificationEnabled() async => false;

  @override
  Future<void> setNotificationEnabled(bool value) async {}
}

/// Android, con `home_widget`.
class HomeWidgetTodaySurface implements TodaySurface {
  const HomeWidgetTodaySurface();

  @override
  Future<void> publish(String snapshotJson) async {
    await HomeWidget.saveWidgetData<String>(kTodaySnapshotKey, snapshotJson);
    await _repaint();
  }

  @override
  Future<bool> notificationEnabled() async =>
      await HomeWidget.getWidgetData<bool>(kNotificationEnabledKey) ?? false;

  @override
  Future<void> setNotificationEnabled(bool value) async {
    await HomeWidget.saveWidgetData<bool>(kNotificationEnabledKey, value);
    await _repaint();
  }

  Future<void> _repaint() async {
    try {
      await HomeWidget.updateWidget(qualifiedAndroidName: kTodayWidgetProvider);
    } on PlatformException catch (e) {
      // Lo guardado se pintará en el siguiente repintado.
      debugPrint('widget: no se pudo repintar (${e.code})');
    }
  }
}
