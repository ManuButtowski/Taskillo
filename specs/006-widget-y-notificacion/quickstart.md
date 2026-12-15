# Quickstart: validar la spec 006

Guía de comprobación. Los comandos generales están en `CLAUDE.md`; aquí solo lo propio de esta
spec. Resultados de las pruebas manuales en
`.claude/informes/006-widget-y-notificacion/verificacion-manual.md`.

## Requisitos

- API local (`docker compose up -d postgres mailpit`, `pnpm db:migrate`, `pnpm dev`).
- Emulador Android **con Google Play** (para FCM) o el móvil de Manuel, con la app en debug:
  `flutter run -d <android> --dart-define=API_BASE_URL=http://10.0.2.2:3000` (emulador) o con la IP
  del PC en la red local (móvil).
- Para los avisos (US4): `apps/app/android/app/google-services.json` y las tres `FCM_*` en `.env`
  (tarea `[MANUEL]` de Firebase). Sin ellos, todo menos US4 se puede probar.
- La app de Windows con la misma cuenta, para hacer cambios "desde el PC".

## Automático (lo que ejecuta QA)

```bash
pnpm typecheck && pnpm test             # API: migración, contrato, push-token, avisos
pnpm contrato && git diff --exit-code packages/contrato/openapi.json
cd apps/app
dart run swagger_parser && dart run build_runner build && git diff --exit-code lib/
flutter analyze
flutter test --exclude-tags golden      # en Windows; los goldens con scripts/goldens.sh --check
flutter build apk --debug
cd android && ./gradlew :app:testDebugUnitTest   # JUnit de TodayModel/TodayTexts
```

## Escenarios en emulador o móvil

Antes: crear en la app, para hoy, una tarea con hora (09:00), una sin hora, una recurrente diaria
con hora, una de un grupo "Privado" y una de ayer a las 23:00 de 120 min.

1. **US1 · lista**: añadir el widget. Aparecen las de hoy, primero con hora y en orden, después las
   sin hora; colores de grupo; la de ayer que cruza la medianoche **no** aparece. Comparar con la
   lista de hoy del Calendario (SC-004). Tema oscuro del sistema: legible. Redimensionar a 2×2 y a
   4×4; con muchas tareas, se desplaza.
2. **US1 · cambios en la app**: crear, editar, completar y borrar una tarea de hoy en la app → el
   widget cambia sin tocar nada.
3. **US1 · abrir**: tocar un título → se abre la app en el detalle de esa ocurrencia. Tocar `+` →
   formulario de crear con la fecha de hoy. Comprobar en API 26, 31, 34 y la última (research R7).
4. **US2 · completar sin abrir**: con la app cerrada (deslizarla de recientes) y en modo avión,
   tocar la casilla → desaparece en menos de 2 s (SC-001) y la app no se abre. Abrir la app: está
   completada. Quitar el modo avión → en el PC aparece completada.
5. **US2 · alarma**: tarea con alarma dentro de 3 min; completarla desde el widget → no suena.
6. **US2 · doble toque**: tocar dos veces muy rápido la misma casilla → un solo completado
   (`GET /sync/pull` o la base: una fila en `task_completions`).
7. **US1 · sin pendientes y sin sesión**: completar todas → estado vacío. Cerrar sesión → "Inicia
   sesión" sin tareas; iniciar con otra cuenta → solo las de esa cuenta.
8. **US1 · medianoche**: con la app cerrada, cambiar la hora del sistema a las 23:59 y esperar → el
   widget muestra el día siguiente.
9. **US3 · notificación**: Perfil → activar "Notificación Tareas de hoy". Android 13+: aparece el
   permiso; denegarlo → el interruptor vuelve a apagado con la explicación. Concederlo → aparece
   silenciosa, con el número y, desplegada, la lista en el orden del widget.
10. **US3 · acciones**: `Completar siguiente` → se completa la primera y cambian notificación y
    widget sin abrir la app; dos toques rápidos → solo una completada. `Añadir` → formulario.
11. **US3 · bloqueo y reinicio**: bloquear el móvil → no se ve ningún título (con "Mostrar todo el
    contenido" en los ajustes del sistema). Reiniciar → la notificación vuelve. Descartarla
    (Android 14+) y cambiar algo → reaparece.
12. **US4 · desde el PC** (con FCM configurado): app del móvil cerrada; crear una tarea de hoy en
    Windows → aparece en widget y notificación en menos de 1 minuto. Repetir 10 veces y anotar los
    tiempos (SC-002 en local; la prueba que cuenta es con el servidor desplegado).
13. **US4 · alarmas**: crear en el PC una tarea con alarma dentro de 5 min → suena en el móvil sin
    haber abierto la app.
14. **US4 · sesión cerrada**: "Cerrar sesión en todos" desde el PC → el móvil deja de recibir
    avisos (`selectPushTargets` vacío; log de la API sin envíos) y su widget pasa a "Inicia sesión"
    al primer intento de sincronizar.
15. **US5 · ocultar grupo**: en Windows, desmarcar "Mostrar en el widget y la notificación" en
    "Privado" → en el móvil desaparecen sus tareas del widget, de la notificación y del número;
    `Completar siguiente` no las toca; en la app siguen igual.
16. **Sin red y sin servicios de Google**: emulador sin Google Play → todo menos US4 funciona; al
    abrir la app se pone al día.
17. **SC-003**: 20 completados alternando widget y notificación, con y sin red → en el PC hay 20 y
    ninguno repetido.
18. **SC-005**: un día de uso con widget y notificación → Ajustes > Batería: Taskillo no aparece
    entre los que más gastan.
