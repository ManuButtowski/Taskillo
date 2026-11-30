# Quickstart · 003-tareas-recurrencias-alarmas

Verificación de extremo a extremo en Windows y en el emulador de Android (T024). Comandos de
`CLAUDE.md`. Las fechas de los escenarios son de ejemplo: usar las de la semana en curso.

## Preparación

```bash
cp .env.example .env            # si no existe
pnpm install
docker compose up -d postgres mailpit
pnpm db:migrate                 # aplica 0003 y 0004
pnpm test && pnpm typecheck     # API (incluye casos de packages/contrato/casos/ocurrencias.json)
pnpm dev                        # API en http://localhost:3000
cd apps/app && flutter pub get && dart run build_runner build && flutter test
flutter run -d windows --dart-define=API_BASE_URL=http://localhost:3000
flutter run -d <android> --dart-define=API_BASE_URL=http://10.0.2.2:3000
```

Misma cuenta en los dos dispositivos. En Android, permitir notificaciones y alarmas exactas
cuando la app lo pida.

## Escenarios

1. **Solo título (US1-1, SC-001).** En Tareas, escribir "Comprar pan" en el alta rápida e
   Intro. Sale en "Sin fecha". Cronometrar 5 veces desde que se pulsa el campo hasta verla:
   todas < 5 s.
2. **Tarea completa (US1-2 a US1-5).** Crear una tarea con fecha, 10:00, 45 min, grupo
   Trabajo, alarma 10 min antes y notas. La fecha y la hora se eligen con los selectores en
   español o se escriben (dd/mm/aaaa y HH:MM). Sin hora, los controles de duración y "N minutos
   antes" no están disponibles (solo "a las HH:MM"). Una a las 23:00 de 120 min muestra
   "termina a las 01:00 del día siguiente". A las 00:30 del día siguiente sigue en "Próximas",
   bajo Hoy, con la marca "empezó ayer".
3. **Recurrente (US2, SC-003).** "Gimnasio" lunes y jueves 18:00. En "Próximas" salen todos
   los lunes y jueves de los próximos dos meses y ningún otro día. Saltar el próximo lunes
   (desaparece, los demás siguen) y mover el próximo jueves a las 20:00 con "solo esta" (ese
   a las 20:00, los demás a las 18:00). Mensual el día 31: sale el 30 en meses de 30 días y
   el 28/29 en febrero.
4. **Esta y las siguientes (US3-3, US3-5).** En la recurrente, editar desde el jueves de la
   semana que viene a las 19:00 con "esta y las siguientes": las anteriores siguen a las
   18:00 y las siguientes a las 19:00. El diálogo no ofrece "todas". En una ocurrencia
   pasada solo hay "solo esta".
5. **Completar y desmarcar (US4, SC-005).** Completar la de hoy: la de mañana sigue
   pendiente. Con los dos dispositivos sin conexión, completar la misma ocurrencia en ambos;
   al reconectar, un único completado (comprobar en la BD: `SELECT count(*) FROM
   task_completions WHERE task_id = … AND occurrence_date = … AND deleted_at IS NULL` = 1).
   Desmarcar en uno: se ve pendiente en el otro.
6. **< 30 s entre dispositivos (§6.3, D4).** Completar en el PC y cronometrar hasta verlo en
   el móvil, 5 veces: todas < 30 s. Anotar las medidas junto a las de la 002.
7. **Sin conexión (§6.3).** Sin red en el móvil: completar dos y borrar una. Reconectar: el
   PC lo refleja.
8. **Alarmas en Android (US5, SC-004).** Recurrente diaria con alarma 1 min antes de dentro
   de 3 min: suena. Completar la del día siguiente antes de su hora (o adelantar el reloj
   del emulador): no suena, y la del día después sí. Crear la alarma en el PC: el móvil la
   programa tras sincronizar (US5-6). Comprobar la primera petición de permiso (US5-3).
9. **Alarmas en Windows (US5-5).** Con la app abierta y con la ventana minimizada, la alarma
   suena (notificación de Windows). Con la app cerrada, no suena. Con la sesión caducada no
   suena ninguna alarma ni aparece ningún título hasta que entre alguien.
10. **Zona horaria.** En el perfil, "Usar la de este dispositivo (Y)" solo aparece si la zona
    del dispositivo es distinta de la del perfil; no hay otra zona que elegir. Con el emulador
    en otra zona, pulsarlo: las tareas mantienen su hora de reloj y las alarmas se reprograman
    a esa hora en la zona nueva.
11. **Borrar un grupo con tareas (F1, D18).** Borrar Trabajo: el diálogo pregunta qué hacer
    con sus tareas, con "Dejarlas sin grupo" preseleccionada. "Deshacer" en la SnackBar
    devuelve el grupo y las tareas intactos y no sube nada. Si el "Deshacer" llega cuando el
    borrado ya se escribió, la SnackBar dice "Ya no se puede deshacer.". Repetir sin deshacer:
    en el otro dispositivo las tareas aparecen sin grupo (color neutro) o desaparecen, según lo
    elegido.
12. **Rechazos (D10).** Forzar un `rejected` (p. ej. completar sin conexión una ocurrencia de
    una tarea que el otro dispositivo borra): el indicador avisa "1 cambio no se pudo
    guardar" y el diálogo lo explica.
