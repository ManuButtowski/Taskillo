# Comparación con las láminas · material para T033 · 2026-12-11

Preparado por Desarrollo para la sesión de T033 con Manuel (SC-001). **T033 no está cerrada**: la
tabla "igual / diferencia aceptada / a corregir" la rellena Manuel lámina por lámina, y el informe
final será `verificacion-<fecha>.md`. Lo "a corregir" vuelve al Director como tareas.

- Láminas: `specs/005-diseno-interfaz/mockups/lamina-01` a `lamina-15`.
- Capturas de referencia (Linux, las de la CI): `apps/app/test/goldens/referencias/*.png`, generadas
  con los datos de las láminas (`test/goldens/laminas.dart`, miércoles 9 de diciembre de 2026, 10:15)
  y el estado "sincronizado". Con `scripts/goldens.sh --check`: 38 de 38 en verde (2026-12-11).
- Diferencias: números de `diferencias.md` (1 a 66).
- Escenarios: `specs/005-diseno-interfaz/quickstart.md` (1 a 15), para las capturas en Windows y en
  el emulador.

## Lámina por lámina

| Lámina | Qué muestra | Pantalla en la app | Captura golden o estado que la reproduce | Diferencias que le afectan | Escenario |
| :--- | :--- | :--- | :--- | :--- | :--- |
| 1 | Carga y registro en tres pasos con código de 8 casillas | `LoadingScreen`, `RegisterScreen` | `acceso_registro_codigo.png` (paso 2); la carga no tiene golden (test en `acceso_diseno_test.dart`) | 49, 51, 52, 53 | 1 |
| 2 | Inicio de sesión con error, "He olvidado mi contraseña" y "Revisa tu correo" | `LoginScreen`, `ForgotPasswordScreen` | `acceso_login_error.png`, `acceso_revisa_correo.png` | 49, 50, 53 | 1 |
| 3 | Los tres correos | `apps/api/src/mail/templates.ts` | Sin golden: **capturas en Mailpit** (pendiente, ver abajo) | 54 | 2 |
| 4 | Página de nueva contraseña (elegir, cambiada, enlace no válido) | `apps/api/src/routes/reset-pages.ts` | Sin golden: **capturas en el navegador** (pendiente) | 55 | 3 |
| 5 | Perfil en compacto | `ProfileScreen` | `perfil_compacto.png` | 48, 59, 60 | 12 |
| 6 | Calendario en Semana y Mes, Plantillas y "Sin fecha" | `CalendarScreen`, `TemplatesScreen`, `UndatedScreen` | `calendario_semana_claro/oscuro.png`, `calendario_mes_claro/oscuro.png`, `plantillas_claro/oscuro.png`, `sin_fecha_compacto.png`, `filas_claro/oscuro.png` | 2, 3, 4, 5, 6, 7, 13, 14, 40, 41, 42, 43, 44, 66 | 4, 9 |
| 7 | Formulario de tarea | `TaskFormScreen` | `formulario_arriba_claro/oscuro.png`, `formulario_abajo_claro.png` | 29 a 38, 64 | 8 |
| 8 | Cuadrante en Día y detalle en hoja | `DayScreen` (Día), `TaskDetailHost` | `cuadrante_dia_claro/oscuro.png`, `detalle_hoja_claro/oscuro.png` | 8, 9, 16, 17, 18, 19, 20, 25, 28, 62, 63, 65 | 5, 7 |
| 9 | Grupos y editor en compacto; Social | `GroupsScreen`, `GroupFormScreen`, `SocialScreen` | `grupos_compacto.png`, `grupos_editor_compacto.png`, `social_compacto.png` | 56, 58 | 10, 11 |
| 10 | Sin conexión, "Sin subir" y alarmas exactas | `SyncIndicator`, `OfflineNotice`, `TaskTile`, `exact_alarm_dialog.dart` | `sin_conexion_compacto.png`, `indicador_amplio.png`; el diálogo de alarmas no tiene golden | 1, 3, 47 | 13, 14 |
| 11 | Menú de la fila, "¿Qué quieres editar?" y borrar grupo con tareas | `TaskTile` (menú), `EditScopeDialog`, `delete_group.dart` | `dialogo_alcance_claro/oscuro.png`, `dialogo_borrar_grupo_claro.png` | 2, 45, 46 | 6, 10 |
| 12 | Calendario amplio con detalle fijo | `CalendarScreen` a 1280 dp | `calendario_amplio_claro.png` | 9, 10, 11 (cerrada por 39), 12, 39 | 4, 5 |
| 13 | Cuadrante en Semana (compacto con iconos, amplio con títulos y bandeja lateral) | `DayScreen` (Semana) | `cuadrante_semana_compacto_claro.png`, `cuadrante_semana_amplio_claro.png` | 21, 22, 23, 24, 25, 26, 27, 28, 61, 62, 65 | 7 |
| 14 | Grupos amplio, lista y editor juntos | `GroupsScreen` a 1100 dp o más | `grupos_amplio.png` | 56, 57, 58 | 10 |
| 15 | Perfil amplio en dos columnas | `ProfileScreen` a 1100 dp o más | `perfil_amplio.png` | 59, 60 | 12 |

Comunes a todas: tema claro y oscuro (`tema_claro/oscuro.png`, `componentes_claro/oscuro.png`),
logo (`logo.png`) y el guardia de 360 dp con la letra al 130 % (`test/features/accesibilidad_test.dart`,
escenario 15).

## Decisiones que tiene que tomar Manuel

1. **Diferencia 51, "Correo confirmado" en el paso 3 del registro** (lámina 1). La API no puede
   comprobar el código antes de crear la cuenta (FR-026), así que en vez del aviso verde "Correo
   confirmado" sale uno azul: "Cuenta para … El código se comprueba al crear la cuenta." QA lo da
   por correcto. Opciones: aceptarlo así, o abrir una spec futura que añada la comprobación previa
   en la API y entonces poner "Correo confirmado".
2. **"Saltar esta vez" en el detalle del Cuadrante** (diferencia 16; QA del bloque 4, hallazgo 3).
   Hoy, desde el Cuadrante, tocar un bloque abre el detalle con Completar, Editar y Borrar, y
   "Saltar esta vez" solo está en el menú "⋮" de la fila del Calendario. Opciones: aceptarlo, o
   añadir "Saltar esta vez" al detalle en las recurrentes (misma acción y mismo "Deshacer").
3. **Plantilla cuya única pendiente es una pasada movida al futuro** (QA del bloque 6, hallazgo 4).
   La tarjeta dice "Próxima: …" pero no responde al tocarla (no se puede empezar "esta y las
   siguientes" en una fecha pasada, R6). Caso raro. Opciones: (a) abrir esa ocurrencia con
   "Solo esta", o (b) añadir una línea de ayuda en la tarjeta ("Edítala desde el Calendario").
4. **Diferencia 61, Cuadrante en Semana a 360 dp** (nueva en T031). Las siete columnas miden 44 dp
   y la cabecera, los bloques y las marcas no llegan a 48 dp de ancho. Es la vista de conjunto de
   la lámina 13; cada tarea se abre también desde Día o desde el Calendario. Opciones: aceptarla
   como excepción (el guardia la admite así), o pedir otra forma para la semana en el móvil.
5. **Pregunta 1 de R2: alta rápida en línea** (diferencias 4 y 13). Se retiró del Calendario y de
   "Sin fecha" porque no sale en las láminas; crear es el botón + (foco en el título, Intro
   guarda). Confirmar o pedir que vuelva.
6. **Diferencia 28, primera hora visible del Cuadrante.** El eje empieza una hora antes de "ahora"
   (R4 de la 004), así que con el reloj de las láminas (10:15) no se ve "Reunión de equipo" de las
   08:45 sin desplazar. Confirmar.
7. **Diferencia 54, logo de los correos.** Se dibuja en HTML (plan A de R9) en vez de adjuntar el
   logo como imagen CID. Confirmar al ver los correos en Mailpit o pedir el plan B.
8. **Diferencia 57 (ya corregida).** En Grupos amplio, cambiar de grupo con cambios sin guardar
   ahora pregunta, como en compacto. Solo para que conste.

## Evidencias que faltan (necesitan a Manuel o un dispositivo)

- **Icono de Windows de 256 px** (QA del bloque 1, hallazgo 2): `windows/runner/resources/app_icon.ico`
  solo tiene la imagen de 256 px. Mirar si se ve borroso en la barra de tareas, la barra de título y
  el explorador; si es así, regenerar el ICO con 16, 24, 32, 48 y 256 px.
- **Capturas del icono**: en Windows (barra de tareas y ventana) y en el emulador de Android
  (lanzador con máscara circular y notificación de alarma).
- **Alarmas exactas en un Android real** sin el permiso (QA del bloque 5): primera alarma, diálogo
  "Alarmas a la hora exacta", "Ir a ajustes" abre "Alarmas y recordatorios"; con "Ahora no" no se
  abre nada y no vuelve a salir.
- **Correos en Mailpit** (lámina 3): los tres (código de registro, "Ya tienes una cuenta" y
  recuperación) en HTML y en texto plano.
- **Página de nueva contraseña en el navegador** (lámina 4): los tres estados, y en las herramientas
  del navegador que la CSP no cambia y que no hay peticiones a otros orígenes.
- **Capturas de cada lámina** en Windows (compacto ~400 dp, medio ~900 dp y amplio 1280 dp) y en el
  emulador, con los escenarios 1 a 15 de `quickstart.md`.
- **Rendimiento en Android** (T032): cambiar de modo y de periodo sin fotogramas de más de 16 ms y
  abrir el detalle, en el emulador o en un móvil.
