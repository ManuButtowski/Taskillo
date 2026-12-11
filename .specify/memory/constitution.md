<!--
Informe de impacto de sincronización
- Versión: 1.2.0 → 1.3.0 (2026-12-11, MENOR)
  - QA por bloque solo en los bloques marcados `[QA]` (lógica crítica del principio VII,
    esquema o migraciones, tareas `[OPUS]`) y siempre al cerrar la spec. El resto de
    bloques lo cubren los tests de cada tarea y la CI. Motivo: las revisiones intermedias
    gastan uso del plan Pro y repiten lo que la CI ya comprueba.
  - Redacción: "(NO NEGOCIABLE)" pasa a "(sin excepciones)" y "Gobierno" dice qué
    significa (no se justifican en "Complexity Tracking").
  - "Flujo de trabajo y agentes": cada rol dice por qué existe (contexto propio,
    revisión independiente). Sin cambios de fondo.
  - Agentes revisados: director.md, desarrollo.md y qa.md (objetivo + criterios de
    terminado en vez de pasos; sin reglas duplicadas de esta constitución; canal para
    avisar de bloqueos).
- Versión anterior: 1.1.0 → 1.2.0 (2026-12-09, MENOR)
  - Principio nuevo: IX. Los errores se convierten en reglas. Un error que se repite se
    corrige con una regla de lint, un test o un paso de CI, no con más texto en los
    prompts; y el trabajo se da por bueno con pruebas ejecutadas (tests, golden tests,
    capturas), no porque el agente lo diga.
  - Registro nuevo: `.claude/informes/reglas-de-errores.md`.
  - Gobierno: el "Constitution Check" pasa a verificar I–IX.
  - Agentes revisados: director.md, desarrollo.md y qa.md. CI sin cambios
    (`flutter analyze` y `pnpm typecheck` ya bloquean el PR).
- Versión anterior: 1.0.0 → 1.1.0 (2026-11-25, MENOR)
  - Hosting: Render sustituido por el VPS IONOS de DEVKOMP desde el MVP; despliegue con
    GitHub Actions por SSH con clave.
  - Correo: SMTP de IONOS (no-reply@devkomp.es) con Resend como alternativa tras la misma
    interfaz; Mailpit en desarrollo.
  - Sección nueva: "Secretos". Principio V ampliado.
  - Decisión abierta del dominio sustituida por las tareas pendientes de Rafa.
- Versión anterior: plantilla → 1.0.0 (ratificación inicial)
- Principios añadidos: I–VIII (todos nuevos)
- Secciones añadidas: Stack y restricciones técnicas, Reglas de datos y sincronización,
  Reglas de privacidad, Flujo de trabajo y agentes, Gobierno
- Plantillas revisadas: plan-template.md ✅ (su "Constitution Check" se rellena con los
  principios de aquí), spec-template.md ✅, tasks-template.md ✅ (sin cambios de estructura)
- Pendiente: buzón, registros DNS y acceso SSH en IONOS (ver "Decisiones abiertas")
-->

# Constitución de Taskillo

Taskillo es un gestor de tareas personal para PC (Windows primero) y Android, sincronizado
mediante PostgreSQL, con gamificación y una capa social opcional. La fuente funcional
completa está en `docs/especificacion.md` (v2.0). Esta constitución recoge lo que **no se
negocia** al planificar o programar cualquier spec.

## Principios fundamentales

### I. Fricción cero

Crear o completar una tarea lleva segundos.

- Solo el título es obligatorio al crear una tarea; todo lo demás es opcional.
- Completar una tarea desde la lista del día es un solo toque.
- Ninguna pantalla bloquea al usuario esperando al servidor: la respuesta de la interfaz
  es inmediata con los datos locales.

### II. Privacidad soberana (sin excepciones)

El usuario decide qué comparte, y el filtrado se hace **siempre en el backend**.

- El cliente nunca recibe datos que el usuario no pueda ver. Ocultar en la interfaz algo
  que viaja en la respuesta HTTP es un fallo de seguridad, no una opción de diseño.
- Por defecto todo es privado: grupos no visibles para amigos, interruptor social
  apagado, casilla "Publicar en el timeline" desmarcada, tareas sin grupo tratadas como
  no visibles en modo `OCUPADO`.
- Cualquier cambio en las reglas de §5.5 de la especificación pasa por el Director y se
  revisa con Opus.

### III. Local-first

La app abre y funciona sin conexión y sincroniza al volver la red.

- Toda escritura se guarda primero en SQLite local (`drift`) y se encola para el servidor.
- Los IDs se generan en el cliente (UUIDv7).
- La app tolera que el servidor no responda o tarde: muestra un indicador discreto de
  "sincronizando" y nunca un bloqueo.

### IV. Coste 0 €

Nada que requiera un pago obligatorio.

- Solo servicios gratuitos o ya pagados por otros: VPS e SMTP de IONOS (cedidos por
  DEVKOMP), Neon, Cloudflare R2, GitHub Actions y GitHub Container Registry, Firebase
  Cloud Messaging y, como alternativa de correo, Resend.
- Al empezar cada fase se revisan los límites de las capas gratuitas, porque cambian.
- Toda dependencia nueva de pago, o con riesgo de serlo, necesita aprobación expresa de
  Manuel y queda anotada en `.claude/informes/`.

### V. Portabilidad

Solo PostgreSQL estándar y almacenamiento compatible con S3.

- Nada de extensiones o funciones propias de Neon. Extensiones permitidas: `citext`.
- El backend corre igual en Docker Compose local y en el VPS.
- Pasar la base de datos de Neon al PostgreSQL del VPS es `pg_dump` + `pg_restore` +
  cambiar la cadena de conexión, sin tocar código.
- Los servicios externos (correo, fotos) se usan a través de una interfaz propia, para
  poder cambiar de proveedor con una variable de entorno. Por ejemplo, el correo va por
  SMTP de IONOS o por Resend sin tocar el código.
- La configuración llega por variables de entorno (ver "Secretos").

### VI. Alcance mínimo

Cada fase se cierra y se usa antes de empezar la siguiente.

- Una spec solo implementa lo que su `spec.md` pide. Las columnas o pantallas de fases
  posteriores no se crean "por si acaso"; llegan con su migración cuando toque.
- iOS, Live Activities y varias alarmas por tarea están fuera del plan.
- YAGNI: si algo no lo pide un criterio de aceptación, no se programa.

### VII. Tests primero en la lógica crítica (sin excepciones)

Estas piezas se escriben con tests antes que el código y no se cierran sin ellos:

- Motor de ocurrencias (§5.3): meses de 28 a 31 días, día 31 en meses cortos (cae el
  último día), cambio de hora de verano, cruce de medianoche, excepciones `SKIP` y `MOVE`.
- Protocolo de sincronización (§5.4): idempotencia de completados, conflictos (gana el
  último en llegar), borrados con dispositivos sin conexión.
- Autenticación: rotación del refresh token, reutilización de un token rotado (revoca la
  familia), "cerrar todas las sesiones".
- Privacidad (Fase 4): los tests comprueban el **cuerpo JSON de la respuesta**, no la
  pantalla.

El resto del código lleva tests unitarios junto a cada tarea, sin exigir TDD estricto.

### VIII. Un contrato, dos lenguajes

El backend (TypeScript) y la app (Dart) no comparten código, así que comparten contrato.

- El contrato OpenAPI se genera desde los esquemas Zod del backend y vive en
  `packages/contrato/`.
- Los modelos Dart de la app se generan desde ese contrato; no se escriben a mano.
- Cambiar el contrato es una decisión del Director, no de Desarrollo.

### IX. Los errores se convierten en reglas

Un error que se repite no se arregla con más texto en los prompts, sino con algo que la
máquina compruebe sola.

- **Segunda vez, guardia automático.** Si un error de un agente (o de una persona) aparece
  por segunda vez, o QA lo marca como grave, su corrección incluye un guardia que lo
  detecte la próxima vez, en este orden de preferencia: una regla de lint (app:
  `apps/app/analysis_options.yaml`, que `flutter analyze` aplica; API: el compilador de
  TypeScript, o ESLint si algún día hace falta una regla que `tsc` no cubra), un test, o
  un paso de CI.
- **Texto solo como último recurso.** Una instrucción nueva en `CLAUDE.md` o en un agente
  solo se añade si el error no se puede automatizar, y se dice por qué.
- **Registro.** Cada guardia queda anotado en `.claude/informes/reglas-de-errores.md`
  (error, guardia y dónde vive), para no volver a discutirlo.
- **Pruebas, no promesas.** Una tarea o un bloque se da por bueno cuando hay pruebas
  ejecutadas: tests que pasan y, si cambia una pantalla, un test de widget o un golden
  test (`matchesGoldenFile`) y, cuando ayude, una captura. Los golden tests llevan la
  etiqueta `golden` y su imagen de referencia se genera en Linux, la plataforma de la CI;
  en Windows se excluyen con `flutter test --exclude-tags golden`.
- Coste 0 €: solo lints y herramientas gratuitas (principio IV).

## Stack y restricciones técnicas

| Capa | Elección |
| :--- | :--- |
| App (PC + Android) | Flutter (Dart). Windows primero; Linux y macOS sin pruebas. Widget de Android en Kotlin/XML con `home_widget` (Fase 2) |
| Caché local | SQLite con `drift` |
| Backend | TypeScript + Node.js + Hono |
| Acceso a datos | Drizzle ORM con migraciones SQL versionadas |
| Validación y contrato | Zod → OpenAPI → modelos Dart generados |
| Base de datos | PostgreSQL 16: Neon (nube) y Docker Compose (local) |
| Fotos | Cloudflare R2 con URLs prefirmadas (Fase 2 y 4) |
| Autenticación | Propia: Argon2id + JWT de acceso de 15 min + refresh token opaco rotativo de 30 días |
| Correo | SMTP de IONOS (`smtp.ionos.es:587`, STARTTLS) desde `no-reply@devkomp.es`; Resend como alternativa tras la misma interfaz; Mailpit en desarrollo |
| Push de datos a Android | Firebase Cloud Messaging (Fase 2) |
| Hosting | VPS IONOS de DEVKOMP desde el MVP: Docker Compose tras un proxy con HTTPS (Let's Encrypt), en un subdominio de `devkomp.es`. Base de datos en Neon |
| Despliegue | GitHub Actions: imagen en GitHub Container Registry y despliegue por SSH con clave dedicada |
| CI | GitHub Actions: tests + APK en Linux en cada cambio; build de Windows solo en releases. Plan B: hook `pre-push` local |

**Estructura del monorepo:**

```text
apps/api/            Backend Hono + Drizzle + migraciones
apps/app/            App Flutter (PC + Android)
packages/contrato/   OpenAPI y esquemas compartidos
docker-compose.yml   PostgreSQL 16 + API + Mailpit en local; API + proxy en el VPS
specs/               Una carpeta por spec de Spec-Kit
docs/                Especificación funcional
```

## Reglas de datos y sincronización

- **Hora de reloj.** Fechas y horas de tareas se guardan como hora local (`DATE` + `TIME`)
  junto a la zona horaria del usuario. Solo se convierten a `TIMESTAMPTZ` para programar
  alarmas.
- **Duración en minutos**, de 1 a 1440. Con hora y sin duración, la tarea es una marca
  puntual: no ocupa franja ni cuenta como solapamiento.
- **Columnas de sincronización** en toda tabla sincronizable: `updated_at`, `deleted_at`,
  `version`, `server_seq` (secuencia global `sync_seq`), mantenidas por un disparador común.
- **Borrado lógico** siempre en tablas sincronizables. Purga a los 90 días; un dispositivo
  con más de 90 días sin sincronizar hace una resincronización completa.
- **Ocurrencias** de las recurrentes: nunca se guardan, se calculan al vuelo con un único
  motor por lado (cliente y servidor) y la misma batería de casos de prueba.
- **Recurrencias:** diaria, días de la semana, mensual por día del mes (día inexistente →
  último día del mes). Editar solo "esta" o "esta y las siguientes"; nunca se reescriben
  ocurrencias pasadas.
- **Conflictos:** gana la última escritura que llega al servidor, sin fusionar campos.
- **Completar es idempotente:** único por `(task_id, occurrence_date)`.
- **Sincronización en Fase 1:** al abrir, al reconectar, tras cada cambio local y cada
  30 s en primer plano. Push por FCM en Fase 2. Sin WebSockets ni SSE.
- **Alarmas:** locales en cada dispositivo, una por tarea, programadas a 14 días vista y
  como máximo 400 pendientes en Android.
- **Cada consulta del backend filtra por el `user_id` del token.**

## Secretos

- **Ningún secreto en el repositorio**: ni en el código, ni en los commits, ni en los
  logs, ni en los informes. QA lo comprueba en cada revisión.
- **Local:** `.env` (ignorado por Git) a partir de `.env.example`, que sí se sube con
  todas las variables y valores de ejemplo. Cada variable nueva se añade a
  `.env.example` en la misma tarea.
- **CI y despliegue:** secretos de GitHub Actions (clave SSH de despliegue, host y usuario
  del VPS).
- **Producción:** `.env` en el VPS, legible solo por el usuario de Taskillo.
- **Acceso al VPS:** solo con clave SSH, con un usuario propio de Taskillo sin
  privilegios; nunca con contraseña. La clave privada de despliegue vive solo en los
  secretos de GitHub.

## Reglas de privacidad (Fase 4, contrato crítico)

Resumen de §5.5 de la especificación, que manda en caso de duda:

1. Sin amistad `accepted`, o con `social_enabled`/`share_schedule` apagados, la respuesta
   es `404` (no se revela si el usuario existe).
2. Grupo visible → título, grupo y color. Grupo no visible en `BUSY` → bloque "OCUPADO"
   con id aleatorio por petición, sin `task_id`, `group_id` ni notas. Grupo `HIDDEN` → no
   se envía. Tarea sin grupo → `BUSY`.
3. Timeline: solo completados publicados, no borrados y de grupos visibles en ese momento.
   Me gusta y comentarios pasan el mismo filtro.
4. Rankings de amigos: suman todas las copas; el desglose solo muestra grupos visibles y
   el resto como "Otros".
5. Fotos: URLs prefirmadas de corta duración, solo tras pasar el filtro.

## Flujo de trabajo y agentes

- **Spec-Kit:** cada spec vive en `specs/NNN-nombre/` con `spec.md`, `plan.md`, `tasks.md`
  y los artefactos que genere `/speckit-plan`.
- **Roles** (definidos en `.claude/agents/`). Existen para separar contextos, no por
  organigrama: el Director planifica leyendo specs y no código, Desarrollo trabaja tarea a
  tarea con poco contexto, y QA revisa con contexto limpio, sin haber escrito el código.
  - **Director**: al principio de la spec escribe `plan.md` y `tasks.md`; al final revisa
    el informe de QA y cierra la spec. No escribe código de la app.
  - **Desarrollo**: una tarea de `tasks.md` cada vez, con sus tests. No cambia contrato,
    esquema ni reglas de privacidad sin el Director.
  - **QA**: al terminar un bloque marcado `[QA]` y al cerrar la spec, ejecuta tests y
    revisa criterios de aceptación; emite `PASS` o `FAIL` en `.claude/informes/`.
- **Modelos:** Sonnet por defecto en los tres roles. Opus solo para arquitectura,
  privacidad, esquema de datos, motor de recurrencias, sincronización o un bloqueo que
  Sonnet no resolvió en dos intentos. Haiku solo para redactar (informes, resúmenes,
  commits, documentación) y tareas muy fáciles; nunca para lógica, privacidad ni esquema.
  Las tareas que necesitan Opus se marcan `[OPUS]` en `tasks.md`.
- **Ahorro de uso (plan Pro):** una sesión de Claude Code por spec; el Director lee specs y
  planes, no el repositorio entero; QA ejecuta solo los tests afectados mientras se
  corrige y la batería completa al cerrar.
- **Git:** una rama por spec (`NNN-nombre`), commits pequeños y PR a `main` al cerrar la
  spec. `main` siempre compila y pasa los tests.
- **Idioma:** documentación, specs, informes y mensajes de la interfaz en español. El
  código (identificadores, tablas, columnas) en inglés, como en el esquema de la
  especificación.

## Decisiones abiertas

Dependen de Rafa (DEVKOMP), desde el panel de IONOS. Mientras tanto se desarrolla en local
con Docker Compose y Mailpit.

- Crear el buzón `no-reply@devkomp.es`.
- Comprobar SPF, DKIM y DMARC de `devkomp.es` (antes de enviar correos a otras personas).
- Crear el subdominio de la API apuntando al VPS (antes del primer despliegue).
- Crear el usuario de Taskillo en el VPS con acceso por clave SSH (antes del primer
  despliegue).

## Gobierno

- Esta constitución prevalece sobre cualquier otra práctica del proyecto. Si una spec o un
  plan la contradicen, gana la constitución hasta que se enmiende.
- Toda enmienda la propone el Director, la aprueba Manuel y queda registrada en el
  informe de impacto de la cabecera, con su versión:
  - MAYOR: se elimina o redefine un principio.
  - MENOR: se añade un principio o una sección, o se amplía de forma material.
  - PARCHE: aclaraciones y redacción.
- El "Constitution Check" de cada `plan.md` verifica los principios I–IX; cualquier
  excepción se justifica en la tabla "Complexity Tracking" del plan. Los principios
  marcados "sin excepciones" (II y VII) no admiten esa justificación: cambiarlos exige
  enmendar la constitución.
- La guía de trabajo diaria está en `CLAUDE.md`.

**Versión**: 1.3.0 | **Ratificada**: 2026-11-25 | **Última enmienda**: 2026-12-11
