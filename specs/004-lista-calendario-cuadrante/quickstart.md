# Quickstart: verificación de la 004

Prerrequisitos: `docker compose up -d postgres mailpit`, la API con `pnpm dev`, una cuenta con
sesión iniciada, dos grupos con color (p. ej. Trabajo y Casa) y la app en Windows
(`flutter run -d windows --dart-define=API_BASE_URL=http://localhost:3000`) y en el emulador de
Android (`--dart-define=API_BASE_URL=http://10.0.2.2:3000`).

Datos de partida: la recurrente "lunes y jueves a las 18:00" de Trabajo (60 min); una puntual de
hoy a las 10:00 con 90 min (Casa); otra de hoy a las 10:30 con 60 min (solapada); una de hoy a las
12:00 sin duración; una de hoy sin hora; una puntual a las 23:00 con 120 min; una "Sin fecha".

1. **Lista del día (US1, SC-001, SC-002):** abrir la app (con y sin conexión): primero las tareas
   con hora ordenadas y luego las que no la tienen, cada una con el color de su grupo; tocar la
   casilla de una la completa al instante; saltar la recurrente de hoy la quita; moverla a hoy la
   muestra con su hora nueva. Medir 5 veces el tiempo hasta ver la lista (el banco
   `apps/app/benchmark/rendimiento_main.dart` ya mide montar la pantalla; a mano queda el arranque en frío).
2. **Alta rápida:** escribir un título en Hoy y pulsar Intro: se crea con fecha de hoy y el foco
   queda en el campo.
3. **Sin fecha (US1-5):** abrir "Sin fecha", ver la tarea y asignarle la fecha de hoy: pasa a Hoy.
4. **Cuadrante (US2-1, 2, 3, 4):** abrir el cuadrante de hoy: bloque de 10:00 a 11:30 y otro de
   10:30 a 11:30 en columnas; la de las 12:00 es una marca fina; la de las 23:00 llega hasta
   las 24:00. Abrir el cuadrante de mañana: aparece de 00:00 a 01:00 (SC-004).
5. **Asignar hora (US2-5):** arrastrar la tarea "sin hora" de la bandeja a las 16:00 (en Android,
   mantener pulsado); queda a las 16:00. Repetir con una recurrente: elegir "Solo esta" y comprobar
   que las demás siguen sin hora. Probar también tocando la tarea de la bandeja y eligiendo la hora.
6. **Franja libre (US2-6):** pulsar un hueco a las 16:20: se abre la creación con 16:15 y el día.
   Guardar una tarea de 16:00 a 17:00 que se solape con otra: aparece el aviso y se guarda igual.
7. **Calendario (US3-1, 2):** mes y semana: un punto de cada color en el día con dos grupos; todos
   los lunes y jueves de los dos próximos meses con su punto.
8. **Día desde el calendario (US3-3, 4):** pulsar un día abre su cuadrante; volver, pasar de mes a
   semana y de semana a mes conserva el periodo.
9. **Sin conexión:** con la API parada, repetir 1, 4 y 7; completar, asignar hora y crear desde el
   cuadrante; al volver la API, los cambios llegan al otro dispositivo.
10. **Casos límite:** letra al 130 % y tema oscuro legibles; ventana ancha en Windows (raíl lateral,
    lista a 720 dp); con la app abierta pasada la medianoche, "Hoy" cambia de día; 28-3-2027 (cambio
    de hora) con el eje 00:00-24:00 intacto.
