# Decisiones técnicas · 008-social-y-privacidad

Planificación del 2026-12-16, con Opus (contrato de privacidad, esquema y autorización). Detalle y
alternativas en `specs/008-social-y-privacidad/research.md` (R0 a R15).

| Fecha | Decisión | Por qué | Modelo |
| :--- | :--- | :--- | :--- |
| 2026-12-16 | La 0007 crea `users.social_enabled`, `share_schedule`, `task_groups.is_visible_to_friends` y `private_schedule_mode` | No existían (la 001 y la 002 las dejaron fuera por el principio VI); la spec las daba por hechas (R0) | Opus |
| 2026-12-16 | `friendships` con `pending/accepted/declined` y bloqueos en una tabla aparte (`user_blocks`), en vez de `status = 'blocked'` de §5.2 | Un bloqueo es unilateral y puede ser mutuo; `declined` hace que el rechazo no se note (FR-003) (R1) | Opus |
| 2026-12-16 | Transiciones de amistad bajo `pg_advisory_xact_lock(2008, hashtext(pareja))` | Solicitudes cruzadas simultáneas → una sola amistad (FR-004) (R1) | Opus |
| 2026-12-16 | 404 único con cuerpo constante (`socialNotFound`), una sola consulta de acceso y suelo de 50 ms | "No existe" y "sin permiso" indistinguibles en contenido, tamaño, número de consultas y tiempo (FR-010, SC-002) (R2) | Opus |
| 2026-12-16 | Búsqueda por `POST /social/lookup` con límite de 10/min y 60/h compartido con solicitud e invitación, contando todos los intentos | Sin el nombre en los logs; el límite no revela qué nombres existen (R2, R10) | Opus |
| 2026-12-16 | Escrituras sobre relaciones idempotentes (204 siempre) | No sirven para sondear (R2) | Opus |
| 2026-12-16 | Cuadrante: filtro en SQL (títulos solo de grupos visibles, `HIDDEN` excluido), tipo de salida propio en lista blanca, validación estricta antes de enviar e ids aleatorios para todos los elementos | Privacidad por construcción: lo oculto no llega ni a la memoria del proceso; un campo nuevo no puede salir solo (R3) | Opus |
| 2026-12-16 | Oráculo de tests sobre el cuerpo en bruto con datos centinela y sin UUIDs reales | FR-021 y SC-001 comprobados en todas las rutas con datos de otros (R3) | Opus |
| 2026-12-16 | Ranking por consulta directa sobre `task_completions` (sin agregados ni caché), con banco de 200 amigos y plan B si no llega | Una sola fuente de verdad, como la racha de la 007 (R4) | Opus |
| 2026-12-16 | FR-019 con `task_completions.received_on` (día en que el servidor aplica el alta o el revivir), regla `received_on - cup_date <= RANKING_LATE_DAYS` para todos los miembros, incluido uno mismo | No depende del cliente ni de la zona al consultar; un solo orden para todos (R4) | Opus |
| 2026-12-16 | Racha de cada amigo calculada en el servidor con un puerto TS de `computeStreak` y los casos de `rachas.json` | Principio VIII; sin caché de racha (R4, R12) | Opus |
| 2026-12-16 | La privacidad de un grupo se cambia por `PATCH /groups/{id}/privacy` con red; el `push` ignora esos campos | Con "gana el último", un dispositivo atrasado volvería a hacer visible un grupo ocultado. Excepción al principio III en "Complexity Tracking" (R5) | Opus |
| 2026-12-16 | Todo lo social por rutas REST directas, nada por `/sync` | El `pull` solo lleva filas propias; los permisos deben regir al instante (R8) | Opus |
| 2026-12-16 | Copia local solo de la lista de amigos y el último ranking, que caduca a 7 días y se borra al cerrar o perder la sesión y al apagar lo social | Principio II: mínimo dato ajeno en el dispositivo (R6) | Opus |
| 2026-12-16 | Rutas sociales con `requireLiveSession` | Cierra en lo social la ventana de 15 min de la deuda S2 (R11) | Opus |
| 2026-12-16 | `kSyncSchemaVersion` 5 y drift v6 | Que un móvil que actualiza tarde tenga la privacidad real de sus grupos (R15) | Opus |

## Supuestos de la spec revisados (propuestas, la spec no se ha cambiado)

1. **"Visibilidad y modo de cada grupo ya existen en la spec 002"**: falso (R0). No cambia el
   alcance; la 008 crea las columnas y los controles. Propuesta: corregir esa línea de "Key
   Entities" al cerrar.
2. **Plazo de 7 días de FR-019**: se mantiene. El reloj adelantado ya lo frena la 007 (el servidor
   recorta `completedAt` a `now()`); con el reloj atrasado dentro de los 7 días se pueden llenar
   días anteriores de la semana, pero el tope de 20 copas al día limita igual que hacerlo con
   tareas de relleno sin tocar el reloj. 7 días cubren un móvil sin red durante un viaje. Propuesta:
   revisarlo con uso real (la variable permite cambiarlo sin desplegar código).
3. **Casos límite "cambiar mi nombre de usuario" y "borrar mi cuenta"**: no hay ruta para ninguno.
   Se cubren por construcción (relaciones por id, FK en cascada) y con un test SQL de borrado; no se
   crean las funciones (principio VI).
4. **"Mis amigos siguen en la lista pero sin acceso"** (US2): se interpreta como que mis amistades
   se conservan y yo sigo viendo mi lista; para mis amigos desaparezco también de su lista mientras
   lo tenga apagado (FR-007, "sin vistas de amigos"). Ver duda 6.

## Dudas para Manuel (con valor por defecto; se implementa el valor por defecto salvo que diga otra cosa)

| # | Duda | Por defecto | Alternativa |
| :--- | :--- | :--- | :--- |
| 1 | ¿Enlace de invitación de un uso o de varios? | Un uso, caduca a los 7 días, como mucho 5 activos | Varios usos (más cómodo para un grupo de WhatsApp, pero si se filtra cualquiera se hace amigo) |
| 2 | Al aceptar una invitación, ¿amistad directa o solicitud que el que invita debe aceptar? | Amistad directa (consintió al crear el enlace) | Solicitud al que invita |
| 3 | ¿Enseñar la zona horaria del amigo en su cuadrante? | No (revela su ubicación aproximada); la pantalla dice "Horario local de <nombre>" | Enviar la zona y convertir las horas |
| 4 | Racha que se ve en el ranking | La misma que ve el amigo en su perfil (todas sus copas) | Solo copas que cuentan para el ranking (FR-019) |
| 5 | ¿Compartir el enlace con la hoja de compartir de Android? | No: "Copiar enlace" (sin dependencias) | `share_plus` (gratis, una dependencia más) |
| 6 | Con lo social apagado, ¿desaparezco también de la lista de amigos de los demás? | Sí (FR-007) | Seguir en su lista sin acceso |
| 7 | Una solicitud rechazada: el emisor la ve "sin respuesta" para siempre, puede cancelarla y volver a enviarla (con límite) | Sí | Impedir reenviar a quien te rechazó durante un tiempo |
| 8 | `/security-audit` antes de desplegar la 008 | Pasada en modo guía sobre las rutas sociales (T029), o incluir la 008 en la auditoría completa prevista antes del primer despliegue | Ninguna |
| 9 | Bloques `OCUPADO` solapados | Uno por tarea, como dice §5.5 | Fusionarlos en uno (más privado: no revela cuántas tareas hay) |

## Decisiones de implementación (bloque 3)

- **Ventana de la racha en el ranking (T016, cambia R4).** Se leen los últimos 64 días de todos los
  miembros y, solo para quien llega al borde, el resto de su historia en una única consulta (antes se
  duplicaba la ventana con consultas solapadas: 64, 128, 256…). Mismo resultado; cada fila se lee
  como mucho una vez. Las consultas de la racha van con `LATERAL` por miembro para que usen el índice
  `idx_task_completions_cup_day` (lo vigila `ranking-plan.test.ts`). Medidas en `rendimiento.md`.
- **Dos grupos visibles con el mismo nombre en el desglose (QA del bloque 3, hallazgo 6).** La API
  los devuelve como dos entradas separadas (agrupa por grupo, sin exponer su id). No es una fuga.
  **Para T024:** mostrarlos también separados en la pantalla (no sumarlos por nombre); el total no
  cambia.

## Residuos aceptados

- El registro revela `username_taken` a quien tiene un código de correo válido (spec 001):
  enumeración limitada por los topes del registro. Para la auditoría.
- La deuda S2 sigue en `sync/*` (la 008 solo la cierra en las rutas sociales).
- Bloquear solo actúa si hay una relación (contracts/api.md §4, T008). Si A bloquea a su amiga B, la
  amistad se borra y B no puede bloquear a A (ya no hay fila: para B, A no existe). Si A desbloquea a B
  más tarde, B puede volver a buscar a A y enviarle una solicitud. El bloqueo mutuo solo se consigue
  con una solicitud pendiente de por medio. Es conforme a la spec y al contrato (QA del bloque 2,
  hallazgo 4); se anota para la auditoría de privacidad de la Fase 4.
- **Invitación vieja tras apagar y encender lo social** (QA de cierre, residuo anotado; decisión del
  coordinador al cerrar, 2026-12-17: se deja como está). Una invitación creada antes de apagar lo
  social vuelve a valer al encenderlo, hasta que caduca (7 días desde que se creó) o se usa. Mientras lo
  social está apagado da el 404 uniforme, como dice el contrato. No se revocan al apagar porque el
  plazo es corto, son de un solo uso y se pueden revocar a mano en Añadir amigo.
