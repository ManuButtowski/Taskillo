# Contrato Dart y Kotlin del widget

`widget.json` lista los nombres que escriben por separado la app (Dart) y el widget y la
notificación (Kotlin): campos de la instantánea, claves de los datos de la acción de completar y
URI de los enlaces. Lo leen los dos lados:

- Dart: `apps/app/test/features/today_widget/widget_contrato_test.dart`.
- Kotlin: `TodayContractTest` en `apps/app/android/app/src/test/kotlin/dev/devkomp/taskillo/today/`.

Un nombre que cambia en un solo lado hace fallar el test del otro. Un nombre nuevo se añade aquí y
en los dos lados.
