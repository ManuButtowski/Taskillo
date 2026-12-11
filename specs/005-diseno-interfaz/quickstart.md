# Quickstart · 005-diseno-interfaz

Verificación de extremo a extremo. Comandos en `CLAUDE.md`. Datos de ejemplo: los de las láminas
(grupos Trabajo, Gimnasio, Casa y Estudios; "Revisar API del backend" de lunes a viernes de 09:00
a 11:00 con aviso 15 minutos antes; "Rutina de fuerza" lunes, miércoles y viernes de 14:00 a
15:30; "Limpieza semanal" cada sábado a las 10:00; "Repaso del mes" el día 31 sin hora; dos
tareas sin fecha y una sin hora hoy).

## Preparación

```bash
docker compose up -d postgres mailpit
pnpm dev                                   # API
cd apps/app && flutter run -d windows --dart-define=API_BASE_URL=http://localhost:3000
```

Android: emulador con `API_BASE_URL=http://10.0.2.2:3000`. Ventana de Windows: probar a 1280 dp
(amplio), a ~900 dp (medio) y a ~400 dp (compacto).

## Escenarios

1. **Arranque y acceso** (láminas 1-2): carga con logo y "Cargando…"; login con error rojo;
   sesión caducada en ámbar; registro en 3 pasos con barra y código de 8 casillas (pegar
   `K7QM2XPA` y `K7QM-2XPA`); "He olvidado mi contraseña" y "Revisa tu correo".
2. **Correos** (lámina 3): en Mailpit (http://localhost:8025), los tres correos con el diseño nuevo
   y su versión de texto.
3. **Página de nueva contraseña** (lámina 4): abrir el enlace del correo; cambiar; volver a abrirlo
   (enlace no válido). En las herramientas del navegador, la CSP no cambia y no hay peticiones a
   otros orígenes.
4. **Calendario** (lámina 6): abre en Semana con hoy elegido; completar con un toque; tocar un día
   sin tareas ("Día libre"); Mes y Hoy; atajos Plantillas y "Sin fecha · N".
5. **Detalle** (láminas 8 y 12): tocar "Revisar API del backend": hoja en compacto, panel en
   amplio; ensanchar la ventana con la hoja abierta (pasa a panel con la misma tarea).
6. **Menú y deshacer** (lámina 11): "Saltar esta vez" en una recurrente y "Deshacer" antes de 6 s;
   editar la hora de una recurrente ("¿Qué quieres editar?").
7. **Cuadrante** (láminas 8 y 13): Día con bandeja "Sin hora" y solapes lado a lado; Semana con
   iconos (compacto) o títulos (amplio); arrastrar "Repasar TypeScript" a otro día de la semana.
8. **Formulario** (lámina 7): crear "Revisar API del backend" como en el escenario independiente
   de US4; fecha con semana desde el lunes y hora de 24 h.
9. **Plantillas** (lámina 6): cuatro tarjetas con regla, horario y "Próxima"; la del día 31 con su
   nota; tocar una abre su edición.
10. **Grupos** (láminas 9, 11 y 14): crear con color e icono, reordenar, borrar uno con tareas
    ("Dejarlas sin grupo"); en amplio, lista y editor juntos.
11. **Social** (lámina 9): solo el aviso "Próximamente".
12. **Perfil** (láminas 5 y 15): nombre visible, zona (botón solo si el dispositivo está en otra),
    cambiar contraseña, dispositivos y "Cerrar sesión en todos" con confirmación.
13. **Sin conexión** (lámina 10): parar la API o quitar la red, completar una tarea: aviso "Sin
    conexión · 1 cambio pendiente", marca "Sin subir"; tocar la nube; volver la red y ver que
    desaparecen.
14. **Alarma** (lámina 10): primera alarma en Android sin permiso de alarmas exactas: diálogo
    "Alarmas a la hora exacta" antes de ir a ajustes.
15. **Calidad**: tema oscuro en todas las pantallas; letra al 130 % en un móvil de 360 dp;
    tabulador y flechas en Windows.

## Pruebas automáticas

```bash
pnpm test && pnpm typecheck                     # API (incluye plantillas y página)
cd apps/app && flutter analyze && flutter test --exclude-tags golden   # Windows
bash scripts/goldens.sh                         # regenera goldens en Linux (Docker)
```
