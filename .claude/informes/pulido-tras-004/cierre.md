# Cierre · pulido-tras-004 · 2026-12-01

## Veredicto

**CERRADA CON CONDICIONES (PASS).** Los seis bloques están en PASS de QA (último:
`qa-2026-12-01-bloque6.md`), las tareas de código T001 a T030 y T027b están hechas y la batería
final está en verde: app 912/912, API 831/831, `flutter analyze`, typecheck, build, `pnpm contrato`,
`swagger_parser` y `build_runner` sin diff, sin secretos en `git diff origin/main..HEAD`
(`t029-bateria-y-deuda.md`). Sin push ni PR todavía: la CI debe estar en verde en el PR antes del merge.

## Qué se entregó

- **Cimientos:** test del controlador de sesión y arreglo de `_renovar` (D1 de la 002), test con el
  router real de todas las rutas, instancia única en Windows (mutex), tests de S3, `API_BASE_URL` con
  `http` rechazada en release salvo `localhost` y `127.0.0.1` (S4) y guía de entorno (S6).
- **Diseño:** revisión `/impeccable` (`impeccable.md`), pantallas de cuenta, grupos y tareas (deuda 10,
  D17, puntos 17 y 19 c-g de la 003), V2 a V4, foco y tamaños del cuadrante y del mes, tests menores y
  solapamiento entre días. Dynamic Color no se hace (decisión registrada).
- **Antes del despliegue:** base local de Windows movida al directorio de soporte con migración,
  fechas limitadas a 2000-2100 en Zod con contrato y modelos regenerados, alarmas de Android
  canceladas al caducar la sesión y reprogramadas al arrancar y al volver a primer plano.
- **API y sincronización:** `/auth/refresh` con 503 (declarado en el contrato en T027b, solo en
  refresh), `batchSize` validado y tests de purga, `Retry-After`, ciclo inmediato al recuperar la red
  e indicador desde el arranque, `HH:MM` mal formada descartada con aviso, zona del dispositivo al
  volver a primer plano. Sondeo de 25 s y pasos del ciclo sin cambios.
- Documentación: `CLAUDE.md`, `specs/README.md`, `quickstart.md` con los guiones manuales.

## Qué queda abierto (Manuel, `[MANUEL]`)

**SC-P2 sigue abierto** hasta que se hagan las dos obligatorias:

1. **T031, antes del primer despliegue:** dos arranques en Windows (cierra V1; comprueba también el
   caso del segundo arranque antes de que exista la ventana, ver deuda).
2. **T033, antes del primer despliegue:** T015 de la 004, SC-003 y arranque en frío en su móvil.

Sin bloquear: T032 (S7, SC-001 de la 001 con cronómetro), T034 (sonido de la notificación de
Windows), T035 (alarmas de Android y TalkBack), T036 (base movida), T037 (pasada visual) y T038
(**aplica**: SC-001 de la 002 con 3 medidas y arranque sin red, porque T022 tocó el planificador).
Guiones en `specs/pulido-tras-004/quickstart.md`; resultados en `verificacion-manual.md`.

## Deuda

Lista completa en `t029-bateria-y-deuda.md` (leves de QA de los bloques 1 a 5 sin corregir y P3 11
a 14 de `impeccable.md`, entre ellos el menú "Más opciones" que esconde Sin fecha, Grupos y Perfil).
Del bloque 6, dos leves recogidos:

1. El leve de bloque 2 "un bloque corto con otro detrás se queda en 22 dp" (T012) consta en la
   deuda pero no en la spec: queda anotado aquí como comportamiento conocido de PU-25.
2. `tasks.md` aún no tiene el resultado de T031 a T038; lo apunta Manuel. Se actualizará con la
   verificación manual; mientras tanto SC-P2 sigue abierto.

## Antes del PR

PR de `pulido-tras-004` a `main` sin líneas de atribución; `.claude/settings.json` no entra. Esperar la
CI en verde antes de fusionar. T031 y T033 pueden hacerse antes o después del merge, pero antes del
primer despliegue real.
