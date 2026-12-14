# Research · 005-diseno-interfaz

Decisiones técnicas del rediseño. Formato: decisión, por qué y alternativas. Desarrollo las
implementa tal cual; si una no encaja con el código, para y consulta al Director.

## R1. Cinco destinos y rutas

**Decisión**: `StatefulShellRoute.indexedStack` con cinco ramas, en este orden:

| Rama | Ruta | Pantalla | Subrutas (dentro de la rama, con la barra visible) |
| :--- | :--- | :--- | :--- |
| Calendario | `/` | `CalendarScreen` | `/sin-fecha`, `/plantillas` |
| Cuadrante | `/cuadrante` | `DayScreen` (Día/Semana) | — |
| Grupos | `/grupos` | `GroupsScreen` | — |
| Social | `/social` | `SocialScreen` | — |
| Perfil | `/perfil` | `ProfileScreen` | — |

- `/calendario` redirige a `/` (enlaces y tests antiguos).
- `/sin-fecha` y `/plantillas` son hijas de `/` (en go_router, `GoRoute(path: 'sin-fecha')` bajo
  `/`): se ven con flecha atrás y la pestaña Calendario marcada, como en la lámina 6.
- `/grupos/nuevo`, `/grupos/editar`, `/tareas/nueva` y `/tareas/editar` se abren en el navegador
  **raíz** (`parentNavigatorKey`), a pantalla completa y sin barra (láminas 7, 9 y 11).
- En amplio, Grupos no usa `/grupos/nuevo` ni `/grupos/editar`: lista y editor van en la misma
  vista con la selección como estado (R4). Las rutas siguen existiendo para compacto y medio.
- **Cada ruta nueva o movida lleva su caso en `test/core/router_rutas_test.dart`** (deuda de la
  004: "una ruta nueva lleva el suyo").

**Alternativas**: mantener Grupos y Perfil fuera del armazón (no cumple FR-004); Sin fecha y
Plantillas como rutas raíz (pierden la barra, contra la lámina 6).

## R2. "Hoy" dentro de Calendario

**Decisión**: `today_screen.dart` desaparece; Calendario en modo **Semana** (modo por defecto,
antes era Mes) con el día elegido y su lista debajo. Estado propio de la pestaña:
`calendarSelectedDayProvider` (`null` = hoy, sigue la medianoche como el `selectedDayProvider`
de la 004), `calendarModeProvider` (Semana/Mes) y `calendarAnchorProvider` (ya existen los dos
últimos). Cuadrante conserva su `selectedDayProvider`: **las dos pestañas no comparten día**
(SC-003: cada una conserva su estado). Tocar un día del calendario ya no salta al cuadrante: elige
el día (escenario US1-2). "Hoy" vuelve a hoy en el modo actual.

La alta rápida con Intro de la 004 no aparece en los mockups: **se retira**. El botón + (o
"Nueva tarea" en amplio) abre `/tareas/nueva` con el día elegido y el foco en el título, e Intro
en el título guarda. Crear sigue costando "título + Intro" más un toque.

**Pregunta 1 para Manuel**: si prefiere conservar la alta rápida en línea encima de la lista,
es una fila más en `calendar_screen.dart`; no cambia nada más del plan.

**Alternativas**: un `selectedDay` compartido entre Calendario y Cuadrante (cambiar de pestaña
movería la otra, contra SC-003).

## R3. Anchos de ventana

**Decisión**: `lib/core/breakpoints.dart` con tres clases por el ancho disponible:

| Clase | Ancho | Navegación | Detalle de tarea | Disposición |
| :--- | :--- | :--- | :--- | :--- |
| compacto | < 600 dp | barra inferior | hoja inferior | móvil (láminas 1-11) |
| medio | 600-1099 dp | raíl | panel lateral sobre el contenido, a la derecha | una columna, como móvil, con raíl |
| amplio | >= 1100 dp | raíl con logo | panel lateral fijo | escritorio (láminas 12-15) |

Amplio: Calendario en tres columnas (mes o semana + atajos | lista del día | detalle); Cuadrante
con la bandeja "Sin hora" a la izquierda; Grupos con lista y editor; Perfil en dos columnas. La
ventana por defecto de Windows (1280 dp) cae en amplio. No hay diseño de tablet (supuesto de la
spec): medio reutiliza el móvil con raíl.

**Alternativas**: un solo corte en 600 dp (las tres columnas no caben entre 600 y 1100).

## R4. Detalle de tarea como estado

**Decisión**: `selectedOccurrenceProvider` (familia por destino: Calendario y Cuadrante) guarda
`(taskId, occurrenceDate)`. `TaskDetailHost` envuelve la pantalla y pinta el detalle según el
ancho: en compacto, una hoja inferior propia dentro del `Scaffold` (con velo, arrastre para
cerrar y `PopScope` para el botón atrás de Android); en medio y amplio, el panel lateral. Como no
es una ruta ni un `showModalBottomSheet`, al cruzar 600 dp la selección se conserva y cambia de
forma sola (caso límite de la spec). Si la tarea se borra o deja de existir, la selección se
limpia. Completar, Editar y Borrar llaman a `task_actions.dart` (sin cambios de comportamiento);
el menú de la fila ("Editar", "Saltar esta vez", "Borrar") también.

**Alternativas**: `showModalBottomSheet` + ruta del panel (al cruzar 600 dp habría que cerrar
una y abrir la otra a mano).

## R5. Tema y tokens

**Decisión**: `ColorScheme` explícito en `theme.dart` (no `fromSeed`), con tokens tomados de las
láminas: primario azul de los botones (≈ `#1565C0`), fondo de página gris azulado claro (≈
`#F4F7FB`), superficies blancas, borde suave (≈ `#E2E8F0`), éxito verde, aviso ámbar y error rojo
con sus fondos suaves (avisos de las láminas 1, 2 y 10). Radios: pastilla (`StadiumBorder`) en
botones y selectores de modo; 12-16 dp en tarjetas y hojas. Campos con borde y etiqueta flotante
(`OutlineInputBorder`). Selector de modo (Mes/Semana, Día/Semana) con `SegmentedButton` y marca
✓. Tema oscuro derivado de los mismos tonos (superficies `#0F172A`-`#1E293B`, primario aclarado).
Los valores exactos los afina Desarrollo midiendo las láminas, **con la condición de que pase el
test de contraste** `test/core/theme_contrast_test.dart` (texto/fondo >= 4,5:1 y componentes >=
3:1 en claro y oscuro, SC-006). `colorSinGrupo`, `contrasteWcag` y `colorSobre` se conservan.

**Alternativas**: seguir con `fromSeed(0xFF3F6FD8)` (no reproduce grises ni avisos de los mockups).

## R6. Tipografía

**Decisión**: **Roboto empaquetada** en `assets/fonts/` (400, 500, 600 y 700, licencia Apache
2.0 junto a los ficheros) como `fontFamily` del tema. En Android es la misma letra del sistema;
en Windows evita Segoe UI y deja la app igual que las láminas; y permite que los goldens pinten
texto real (`flutter_test_config.dart` carga la fuente y los iconos de Material antes de los
tests). Sin descarga en tiempo de ejecución (supuesto de la spec).

**Alternativas**: `google_fonts` (descarga en ejecución, contra el supuesto); fuente del sistema
(Windows y Android distintos, goldens con cajas negras).

## R7. Logo e iconos

**Actualización (2026-12-10, Manuel aporta la marca)**: el logo **no se redibuja**. El original
está en `specs/005-diseno-interfaz/marca/` (ver su `README.md`): `logo.svg` (vector maestro,
degradado `#5BB8F0` → `#2C82DC`, viewBox `13.25 16.5 72 72`), `logo-transparente.png`,
`logo-fondo-blanco.png`, `icono-app-redondeado.png` e `icono-app-cuadrado.png` (fondo
`#0B121F`), todos a 1024 px.

**Decisión**: `logo.svg` se copia a `apps/app/assets/marca/logo.svg` y el `CustomPainter`
(`lib/shared/marca/taskillo_logo.dart`) reproduce **exactamente** sus dos trazados: la T como
trazo de 4,5 con uniones redondeadas recortada por la máscara (la marca engordada 8,5, con
`BlendMode.dstOut` o `Path.combine(difference)`) y la marca de verificación rellena, ambos con
el degradado lineal del SVG. Sin `flutter_svg`. Un golden compara el `CustomPainter` con
`logo-transparente.png` a ojo en la revisión de QA. Los iconos de la aplicación salen de los PNG
aportados, sin generarlos: `flutter_launcher_icons` (dev) usa `icono-app-cuadrado.png` como
imagen base, `logo-transparente.png` como primer plano del adaptativo de Android con fondo
`#0B121F`, e `icono-app-redondeado.png` para `windows/runner/resources/app_icon.ico`. El icono
pequeño de notificación de Android (silueta blanca) se deriva de los mismos trazados y
`icono_notificacion_test.dart` sigue en verde. Ya no hace falta `tool/generar_iconos_test.dart`.

**Iconos de la interfaz**: los mockups usan **Material Symbols Rounded** (README de los
mockups). Se usa el paquete `material_symbols_icons` (Apache 2.0, gratuito, con poda de
iconos en la compilación) y sus constantes `Symbols.*` con estilo redondeado, en lugar de
`Icons.*`. Los 20 iconos del catálogo de grupos (`groups/catalogo.dart`) se mapean a su
equivalente de Symbols sin cambiar los identificadores guardados (FR-026).

**Alternativas**: `flutter_svg` (dependencia nueva solo para un dibujo); PNG en la app (borroso
al escalar en el raíl y en la pantalla de carga); `Icons.*_rounded` de Material Icons (sin
dependencia, pero el trazo no coincide con las láminas); empaquetar la fuente de Symbols a mano
(hay que mantener los puntos de código).

## R8. Componentes compartidos

**Decisión**: en `lib/shared/ui/`: `GroupChip` (icono + nombre sobre el color del grupo al 12-16
% de opacidad, texto con contraste AA: FR-003), `AppNotice` (aviso rojo, ámbar, verde y azul de
las láminas 1, 2, 5 y 10), `EmptyState` (icono en círculo, título y texto: "Día libre",
Plantillas vacía), `SectionHeader` ("HOY · MIÉRCOLES 9 DE DICIEMBRE"), `TopBar` (título, logo
opcional, acción "Hoy", indicador de sincronización) y `InitialsAvatar`. Cada uno con widget
test y golden.

## R9. Correos (FR-023)

**Decisión (plan A, dentro de FR-026)**: plantilla HTML de tabla con estilos en línea (lo único
fiable en clientes de correo): cabecera con la marca **dibujada en HTML** (un cuadro azul con
"T" y "✓" en texto) y "Taskillo", tarjeta con borde, código destacado sobre fondo azul suave y
botón "Cambiar contraseña" como enlace con estilo. Fuente de sistema (`-apple-system, Segoe UI,
Roboto, sans-serif`). Sin imágenes ni URL externas: el único enlace es el de recuperación.
Asuntos, versión de texto plano y cabeceras actuales **no cambian** (los tests actuales lo
fijan; se añaden aserciones nuevas).

**Pregunta 2 para Manuel (plan B)**: el logo de verdad en el correo exige adjuntarlo como imagen
en línea (CID), lo que toca `mailer.ts` y los dos transportes (SMTP y Resend), fuera de lo que
permite FR-026. SVG y `data:` no se ven en Gmail. Con plan A la diferencia con la lámina 3 se
anota en la comparación de SC-001.

### R9 · actualización 2026-12-14: plan B (logo real como imagen CID)

Manuel vio el correo en Mailpit: la marca dibujada en HTML "no es exactamente nuestro logo".
Se pasa al plan B. Es una corrección pequeña de la 005 (diferencia 54, T028), no una spec
nueva; el plan está en `specs/pulido-logo-correos/tasks.md`.

- **Adjunto**: PNG incrustado con `cid:taskillo-logo` (`Content-ID`, `Content-Disposition:
  inline`, `image/png`). El HTML lleva `<img src="cid:taskillo-logo" width="32" height="32"
  alt="Taskillo">`. SVG y `data:` siguen descartados (Gmail no los pinta); nada de URL remota.
- **Interfaz**: `MailMessage` gana `attachments?: MailAttachment[]` (`filename`, `content:
  Buffer`, `contentType`, `cid`). Es opcional: `FakeMailer`, `sendInBackground`, `auth.ts` y
  `recovery.ts` (que hacen `{ to, ...plantilla }`) siguen valiendo sin tocarlos. Las tres plantillas
  devuelven el adjunto; los tres transportes lo envían: `SmtpMailer` (IONOS y Mailpit, el
  mismo transporte de nodemailer) con `attachments: [{ filename, content, contentType, cid }]`, y
  `ResendMailer` con `attachments: [{ filename, content (base64), content_type, content_id }]`.
- **Fichero**: `apps/api/assets/logo-correo.png`, derivado de `marca/logo.svg` (el vector
  maestro; no se redibuja) a 64 x 64 px (2x de los 32 px que se muestran), fondo transparente,
  de pocos KB. Vive en `apps/api/` porque `.dockerignore` excluye `specs/` y el contexto de
  la imagen no lo vería. Se lee una vez (caché en memoria) con ruta relativa a
  `import.meta.url` (`../../assets/` desde `src/mail/` y desde `dist/mail/`: sirve igual en
  `pnpm dev`, en los tests y en la imagen). El `Dockerfile` añade `COPY --from=build
  /repo/apps/api/assets ./assets` en la imagen final (`tsc` no copia ficheros que no son `.ts`).
- **Sin cambios**: contrato OpenAPI (`pnpm contrato` no debe dar diferencias), esquema,
  privacidad, respuestas de las rutas, asuntos y texto plano. El adjunto es una constante
  del servidor: no lleva datos de la cuenta.
- **Sin el PNG**: el logo es decorativo y nunca rompe el flujo. Si `loadLogo()` no puede leer
  el fichero, avisa una vez en el log (sin datos de cuenta), cachea el fallo y las plantillas
  salen sin `<img>` ni adjunto (queda la palabra "Taskillo" en texto), con el mismo asunto y
  texto plano; las respuestas de las rutas no cambian.
- **Cliente que bloquea imágenes**: el `alt="Taskillo"` y la palabra "Taskillo" en texto al
  lado del logo (como ahora) mantienen la identidad. Los adjuntos CID suelen verse sin pedir
  permiso, a diferencia de las imágenes remotas.
- **Condición abierta (no bloquea el cierre)**: Manuel comprueba a mano el aspecto en Mailpit
  y, tras desplegar, un correo real en Gmail y en Outlook. Si alguno lo muestra como adjunto
  descargable o roto, se abre una corrección con el cliente concreto.

## R10. Página de nueva contraseña (FR-024)

**Decisión**: los tres estados de la lámina 4 con el logo como **`<svg>` en línea** en el HTML
(no es un recurso que se descargue; la CSP `default-src 'none'; style-src 'unsafe-inline'; …` no
cambia), CSS en el `<style>` en línea que ya existe, fuente de sistema. Sin favicon (la CSP lo
bloquearía; se anota como diferencia). Tests: la cabecera CSP es idéntica a la actual y el HTML
no contiene `src=`, `url(` ni `http` salvo el `action` del formulario.

## R11. Cuadrante semanal

**Decisión**: `week_layout.dart` (puro) reparte las ocurrencias de un rango lunes-domingo por día
reutilizando `sliceForDay` y `layoutColumns` de `day_layout.dart` (sin cambiar su API), y añade
`dayFromDx(dx, anchoColumna)` para soltar en un día. `week_timeline.dart` pinta un eje común con
siete columnas y una cabecera fija de días (hoy resaltado), la línea de "ahora" en la columna de
hoy y los bloques con el color del grupo: en compacto solo el icono del grupo (o nada si no
tiene); en amplio, título y horario cortados con "…" (caso límite). Lo que cruza la medianoche
sale en los dos días, como en el modo Día. Tocar un bloque abre el detalle (R4). Arrastrar desde
la bandeja a cualquier día llama a `assignStartTime` de la 004 con la ocurrencia y el minuto;
si la tarea es de otro día, cambia también la fecha (misma regla "Solo esta / Esta y las
siguientes" en recurrentes). Selector de periodo: flechas de una semana, "Hoy" y el texto "7 –
13 de diciembre". La bandeja en compacto solo sale en modo Día (FR-014).

**Alternativas**: siete `DayTimeline` en fila (siete desplazamientos que habría que sincronizar).

## R12. Plantillas (FR-015)

**Decisión**: `TasksRepository.watchRecurring()` (consulta de solo lectura: tareas con
`recurrenceType` no nulo, no borradas, no pendientes de borrar). `rule_text.dart` (puro, tests
primero) con `describeRule(tarea)` ("De lunes a viernes", "Lunes, miércoles y viernes", "Cada
sábado", "Cada día", "Cada mes, el día 31" + "En meses más cortos, el último día") y
`nextOccurrence(tarea, hoy)` con el **motor existente** sobre un horizonte de 400 días
(`null` si terminó). `describeNext` da "hoy", "mañana, jueves 10" o "sábado 12" (y la fecha con
mes si no es de este mes). El mismo `describeRule` se usa en el detalle de tarea. Tocar una
tarjeta abre `/tareas/editar` con `TaskEditRequest(alcance: esta y las siguientes)` anclado en
la próxima ocurrencia (nunca se reescriben las pasadas). Una plantilla terminada se muestra con
"Terminada" y no se puede tocar.

**Pregunta 3 para Manuel**: ¿una plantilla terminada debería poder abrirse para alargar su
"Hasta"? Por defecto, no (YAGNI).

## R13. Indicador de sincronización y "Sin subir" (FR-020, FR-021)

**Decisión**: `SyncIndicator` pinta los cuatro estados de `SyncStatus` (sincronizado,
sincronizando, sin conexión, fallo) con icono de nube y, en amplio, texto ("Sincronizado"). Al
tocarlo, un aviso flotante explica el estado y los cambios pendientes (lámina 10); los rechazos
siguen abriendo su diálogo. El aviso "Sin conexión · N cambios pendientes" es un `AppNotice` ámbar
bajo la barra superior de cada destino. La marca "Sin subir" sale de un nuevo
`Outbox.watchPendingTaskIds()` (**solo lectura** de la tabla de la cola: ids de tareas y el
`task_id` de completados y excepciones con una entrada en la cola, enviada o no). No se filtra por
`attempts`: el motor llama a `markSent` **antes** del `POST /sync/push`, así que sin red la entrada
queda con `attempts = 1` y la tarea debe seguir marcada; la marca desaparece cuando la respuesta
del servidor borra la entrada, igual que el recuento del aviso (corregido por el hallazgo 1 de
`.claude/informes/005-diseno-interfaz/qa-bloque-2.md`). **No cambia el ciclo de sincronización ni el
sondeo** (D4 de la 002): T009 comprueba que `sync_engine.dart` y `sync_scheduler.dart` no cambian.

## R14. Formulario de tarea (FR-012)

**Decisión**: rediseño de `task_form.dart` sin cambiar `TaskValues` ni las validaciones:
`SegmentedButton`/chips "Hoy, Mañana, Otro día, Sin fecha" con la fecha completa debajo;
interruptor "Hora de inicio" que muestra "Empieza" y "Duración" (desplegable) y el texto
"Termina a las 11:00" o "Sin duración, es un aviso a esa hora"; regla en desplegable y, para
"Días de la semana", siete círculos L-D con el resumen de `describeRule`; "Desde" y "Hasta
(opcional)"; alarma con la hora resultante ("15 minutos antes (08:45)"); notas; Cancelar y
Guardar abajo y "Guardar" arriba. `showDatePicker` con la localización `es` (la semana ya empieza
en lunes) y `showTimePicker` en esfera con `alwaysUse24HourFormat: true`. Se reparte en dos
tareas (parte superior y parte inferior) para no romper `task_form_test.dart` de golpe.

## R15. Código de ocho casillas (FR-019)

**Decisión**: un único `TextField` (oculto a la vista, accesible) con ocho celdas dibujadas
encima y un guion visual entre la 4.ª y la 5.ª: acepta pegar con o sin guion, mayúsculas
automáticas y borrar hacia atrás; el lector de pantalla lee un campo "Código de 8 caracteres".

**Alternativas**: ocho `TextField` (pegar, foco y accesibilidad se complican).

## R16. Golden tests

**Decisión**: `apps/app/test/flutter_test_config.dart` carga Roboto y la fuente de iconos;
goldens en `test/goldens/` con `@Tags(['golden'])`, a 400×800 (compacto) y 1280×800 (amplio),
tema claro y, para Calendario, también oscuro. `scripts/goldens.sh` los genera con Docker
(`ghcr.io/cirruslabs/flutter:3.50.1`, la misma versión que la CI) montando el repositorio:
`flutter test --tags golden --update-goldens`. La CI ya ejecuta `flutter test` en Linux, así que
un golden desfasado rompe el PR. En Windows: `flutter test --exclude-tags golden`. Se anota en
`reglas-de-errores.md` (pantalla que cambia sin que nadie lo note → golden en CI).
