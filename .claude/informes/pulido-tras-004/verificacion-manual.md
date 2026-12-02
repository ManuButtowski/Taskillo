# Verificación manual de la pasada de pulido (T031–T038)

Fecha: 2026-12-02. Las hizo Claude por encargo de Manuel, con los guiones de
`specs/pulido-tras-004/quickstart.md`, la API local (`pnpm dev`), PostgreSQL y Mailpit en Docker y
una cuenta de prueba creada para la ocasión (sus credenciales no se apuntan aquí).

Dispositivos:

- **PC:** Windows 11 Pro 10.0.26300; `taskillo.exe` en release (`flutter build windows --release`
  desde una unidad `subst`). La versión anterior (527b45a) se compiló igual para T036.
- **Android:** emulador `Taskillo_Pixel` (Android 16), APK debug contra `http://10.0.2.2:3000`.
  El "PC" de T035 y T038 lo simuló un script que llama a la API con la misma cuenta.

Lo que exige un humano o un móvil real queda abierto al final.

## Resumen

| Prueba | Resultado |
| :--- | :--- |
| T031 Instancia única | Pasa salvo "pasa al frente", que queda para Manuel |
| T032 Alta en menos de 2 min | No hecha (cronómetro humano) |
| T033 Rendimiento y arranque en móvil real | No hecha (requiere móvil real; el perfil no va en emulador) |
| T034 Sonido de la notificación en Windows | No hecha (hay que oírlo) |
| T035 Alarmas: sesión caducada, permiso, TalkBack | Pasa los tres puntos; el guion del punto 1 debe corregirse |
| T036 Base local movida | Pasa |
| T037 Pasada visual | **Falla** en el cuadrante con letra al 130 %; el resto pasa en Android; foco con teclado en PC pendiente |
| T038 Sincronización y arranque sin red | Pasa (emulador) |

## T031 · Instancia única en Windows

- **Paso 2:** un segundo `taskillo.exe` termina solo y queda un único proceso. Pasa.
  - Que la ventana existente pase al frente **no se puede comprobar desde un script**: Windows
    bloquea `SetForegroundWindow` a procesos que no tienen el foco del usuario. Un doble clic
    real de Manuel es la prueba válida. Pendiente.
- **Paso 3:** con la ventana minimizada, el segundo arranque la restaura (deja de estar
  minimizada) y sale. Pasa.
- **Paso 4:** tras cerrar la app, vuelve a abrir con normalidad (el mutex se libera). Pasa.
- **Paso 5** (opcional, otro usuario de Windows): no hecho.

## T036 · Base local movida en Windows

Se usaron:

- la versión anterior (527b45a) con la base en `Documentos\taskillo.sqlite`: 2 grupos, 10 tareas
  y 2 completados;
- la versión nueva, con la misma cuenta.

Resultado:

- Los datos se conservan intactos: mismas filas por tabla.
- La base queda en `%APPDATA%\dev.devkomp\taskillo\taskillo.sqlite`.
- En `Documentos` ya no hay `taskillo.sqlite` ni sus `-wal`/`-shm`, y al reabrir no reaparecen.
- La sesión siguió válida: el refresco funcionó.

**Pasa.** La base original de Manuel está respaldada en el scratchpad de la sesión.

## T038 · SC-001 de la 002 y arranque sin red (emulador)

Cada medida va desde completar la tarea vía API, "en el PC", hasta que la casilla aparece marcada
en el emulador (leído con `uiautomator`):

| Medida | Tiempo |
| :--- | :--- |
| 1 | 25,1 s |
| 2 | 17,9 s |
| 3 | 12,0 s |

Las tres cumplen el límite de 30 s o menos. Pasa.

- **Arranque en modo avión:** arranca desde la base local y el indicador muestra "Sin conexión"
  desde el primer momento. Pasa.
- **Recuperación:** desde quitar el modo avión, con una tarea completada mientras tanto, la tarea
  aparece completada y el indicador pasa a "Sincronizado" en **5,1 s**, sin esperar al sondeo.
  Pasa.

Repetirlo en un móvil real es recomendable, pero no se espera diferencia: el planificador es el
mismo.

## T035 · Alarmas en Android

### 1. Sesión caducada (PU-09): pasa, con matiz del guion

Se hizo "Cerrar sesión en todos los dispositivos" desde la API. La app detectó la sesión caducada
**651 s** después, al refrescar el token de acceso, cuyo plazo es de 15 min. En ese momento:

- volvió al inicio de sesión;
- canceló las alarmas pendientes E y F.

Las alarmas C y D, que caían dentro de esos ~11 minutos, **sí sonaron**. Es lo esperado por
diseño: hasta que caduca el token de acceso la app no sabe que la sesión se revocó.

El guion dice "al llegar las horas no suena ninguna alarma", lo que solo es cierto para alarmas a
más de 15 min de la revocación. **Hay que corregir el guion** (ver la tarea de corrección). La
mejora de producto posible, que el servidor rechace en la sincronización los tokens de una
familia revocada, la valora el Director en la revisión de seguridad.

### 2. Permiso de alarmas exactas (PU-10): pasa

Se creó la alarma G, se quitó el permiso en "Alarmas y recordatorios", se devolvió y se reabrió
la app. Android 14+ mata la app al revocar el permiso y borra sus alarmas. Al volver a primer
plano la app las reprogramó, y la notificación "Alarma G" apareció a su hora (16:42:04).

### 3. TalkBack (H6): pasa

En Semana y Mes cada día se anuncia con su nombre completo y su fecha, no solo la inicial, y los
controles tienen nombre.

## T037 · Pasada visual (emulador Android)

Pasa:

- **Mes a Semana:** con un día elegido, Semana abre su semana.
- **Tema oscuro:** Hoy y Mes legibles; los días de otro mes se distinguen.
- **Letra al 130 %:**
  - formulario de tarea: sin cortes;
  - el aviso "¿Descartar los cambios?" funciona al salir con cambios;
  - Grupos (vacío), Perfil y Sin fecha: sin cortes ni solapes;
  - mes: correcto.

**Falla: cuadrante con letra al 130 %.** Bloques cortos contiguos (Alarma C a las 16:26 y
Alarma G a las 16:42, 15 min cada uno) muestran la banda de depuración
`BOTTOM OVERFLOWED BY 4.0 PIXELS` y los títulos se montan. En release no sale la banda, pero el
texto queda cortado.

**Defecto de diseño: cuadrante a 100 %.** Bloques consecutivos en la misma columna (C, G y E) no
tienen separación visible: parecen un solo bloque.

Sin probar (sin datos de grupos en la cuenta o sin cerrar sesión):

- color e icono de grupo en los dos temas;
- formularios de inicio de sesión y registro al 130 %;
- "+N" del mes.

Quedan para la pasada de Manuel.

En el PC no se hizo: el foco con teclado y la revisión de los temas requieren control del
escritorio.

## Pendiente para Manuel antes del despliegue

1. **T031, paso 2:** lanzar `taskillo.exe` con la ventana detrás de otra y ver que pasa al frente.
2. **T033 (obligatoria):** banco y arranque en frío en el móvil real; cierra T015 de la 004.
3. **T032:** tres altas con cronómetro.
4. **T034:** oír la notificación con la ventana abierta y minimizada.
5. **T037 en PC:** foco con Tab y Mayús+Tab y tema oscuro. En el móvil: lo que no se pudo probar,
   más volver a mirar el cuadrante cuando esté la corrección.

## T045 · Cuadrante tras T042 y T043 (2026-12-02, emulador)

APK debug nuevo, mismos datos (Alarma C 16:26, G 16:42 y E 17:00 en la misma columna):

- **Letra al 130 % y tema oscuro:** sin la banda de desborde. C y G muestran el título entero en
  letra más pequeña y no se montan. Entre C, G y E se ve un hueco.
- **Letra al 100 % y tema claro:** igual, con separación visible entre bloques contiguos.

**Pasa.** Tras la prueba el emulador quedó con letra al 100 % y tema claro.
