import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Identidad de la app para las notificaciones de Windows (T017). Sin empaquetar
/// en MSIX, el plugin registra el AUMID en `HKCU\Software\Classes\AppUserModelId`
/// al inicializarse; comprobado con `show` en Windows 11 (decisiones.md).
const kWindowsAppName = 'Taskillo';
const kWindowsAumid = 'dev.devkomp.taskillo';
const kWindowsNotificationGuid = '367EE9F7-4265-43DF-8697-5210871FFE20';

const kWindowsNotificationSettings = WindowsInitializationSettings(
  appName: kWindowsAppName,
  appUserModelId: kWindowsAumid,
  guid: kWindowsNotificationGuid,
);
