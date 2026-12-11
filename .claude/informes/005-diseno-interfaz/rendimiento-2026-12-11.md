# Rendimiento · 005-diseno-interfaz · T032 · 2026-12-11

Alcance: SC-004 (cambiar de modo y de periodo sin fotogramas de más de 16 ms y abrir el detalle) con
50 recurrentes. Banco `apps/app/benchmark/rendimiento_main.dart`, ampliado en esta tarea con:

- **arranque**: de `main()` al primer fotograma (base en segundo plano, zonas horarias y
  `ProviderScope`);
- **F**: Cuadrante en Semana (primera carga, 12 saltos de semana como las flechas y 10 cambios
  Día/Semana);
- **G**: abrir el detalle desde el Calendario (elegir la ocurrencia, lo mismo que tocar la fila,
  hasta el fotograma con el detalle);
- en cada serie de fotogramas, la **espera** desde el vsync (`vsyncOverhead`), para separar el
  trabajo de `build` del de fuera de él.

Datos como en la 004: 50 recurrentes (20 diarias, 20 semanales, 10 mensuales, con hora y
duración, desde hace 60 días), 15 puntuales de hoy, 5 sin fecha y 5 grupos. Sin red.

Cómo repetirlo (desde `apps/app`): `flutter run -d windows --profile -t benchmark/rendimiento_main.dart`.
Escribe las líneas `BENCH|...`. **Nota:** tras `BENCH|fin|ok` el proceso de Windows se queda abierto
(no termina con `exit(0)`); hay que cerrar la ventana o `taskkill /IM taskillo.exe /F`. Es del banco,
no de la app; no se ha investigado.

## Resultado en Windows (Windows 11, build 26300, `--profile`, dos pasadas)

| Medida | Pasada 1 | Pasada 2 | Estado |
| :--- | :--- | :--- | :--- |
| Arranque hasta el primer fotograma | 5,5 ms | 9,7 ms | Bien (sin sesión ni red) |
| Lista del día visible (5) | mediana 51,3 ms (primera 206,3) | mediana 48,5 ms (primera 195,6) | Bien (< 1 s) |
| Completar hasta verse marcada (5) | mediana 32,2 ms, máx. 33,9 | mediana 32,8 ms, máx. 34,4 | Bien (< 100 ms), un fotograma |
| Calendario Mes: 24 saltos de mes | mediana 22,0 ms; 1 de 48 fotogramas > 16,7 (18,5) | mediana 22,7 ms; 0 de 48 | Cumple |
| Calendario Mes ↔ Semana (10) | 0 de 32 > 16,7 | 0 de 32 | Cumple |
| Cuadrante Día, desplazamiento | 0 de 1104 | 0 de 1101 | Cumple |
| **Cuadrante Semana: primera carga** | 47,5 ms | 48,1 ms | Bien |
| **Cuadrante Semana: 12 saltos de semana** | mediana 46,5 ms. Fotogramas: `build` máx. 17,1, `raster` máx. 8,2; 9 de 52 con duración total > 16,7 (máx. 25,6) | mediana 44,3 ms. `build` máx. 15,3, `raster` máx. 7,5, espera máx. 2,4; 10 de 52 con total > 16,7 (máx. 23,8) | **Al límite** (ver abajo) |
| **Cuadrante Día ↔ Semana (10)** | mediana 44,5 ms; `build` máx. 27,5 (2 de 36 > 16,7) | mediana 43,0 ms; `build` máx. 20,4 (2 de 36 > 16,7) | **No cumple del todo** |
| **Abrir el detalle (5)** | mediana 24,5 ms, máx. 35,0; 2 de 27 > 16,7 (máx. 22,7) | mediana 23,3 ms, máx. 27,8; 1 de 30 > 16,7 (19,0) | Bien en tiempo; un fotograma al límite |
| Crear un grupo (5) | mediana 17,0 ms | mediana 31,1 ms | Bien (< 100 ms) |

### Lectura

- **Calendario (Semana y Mes) y Cuadrante Día cumplen** con 50 recurrentes, igual que en la 004.
- **Cuadrante Semana, saltos de semana:** ningún fotograma pasa de 16,7 ms ni en `build` (hilo de
  interfaz) ni en `raster` (hilo de dibujo) en la pasada 2 (uno de 17,1 ms en la pasada 1), y la
  espera desde el vsync es de 2,4 ms como mucho. Lo que pasa de 16,7 ms (9 y 10 de 52) es la
  duración total del fotograma, que suma `build` (hasta 15 ms) y `raster` (hasta 7,5 ms) uno detrás
  de otro. Con los dos hilos en paralelo eso es latencia de un fotograma, no un salto visible; pero
  con el criterio de la 004 (duración total) no cumple.
- **Cuadrante Día ↔ Semana:** el primer fotograma del modo nuevo construye el eje entero y llega a
  20,4 y 27,5 ms de `build` (2 de 36 en cada pasada). Ese sí es un salto de un fotograma al cambiar
  de modo.
- **No he optimizado.** Las vías de `tasks.md` (cálculo en proveedores, `RepaintBoundary`) no
  atacan esto: el motor ya va en proveedores, la espera es mínima y el coste está en construir y
  colocar los bloques de siete días (o del día entero) en el primer fotograma. Opciones para el
  Director: (a) aceptar SC-004 en Windows con estas cifras (saltos de semana sin `build`/`raster`
  > 16,7 ms; dos fotogramas de 20-27 ms al cambiar de modo); (b) una tarea de optimización de la
  construcción de la semana (menos widgets por bloque, `const`, cachear `WeekTimeline` por semana),
  que podría pedir Opus si falla con Sonnet.

## Pendiente (necesita a Manuel o un dispositivo)

- **Android:** cambiar de modo y de periodo y abrir el detalle en el emulador o en un móvil (`flutter
  run -d <android> --profile -t benchmark/rendimiento_main.dart`). En la 004 el emulador daba ~20 ms
  por fotograma incluso en pantallas triviales, así que la medida que vale es la de un móvil real.
- Por eso **T032 queda sin marcar**: falta Android y la decisión sobre el cambio Día ↔ Semana.

## Salida del banco (pasada 2, copiada)

```text
F-semana-fotogramas-de-los-saltos|fotogramas=52|total p50=6.5 p90=18.6 p99=22.1 max=23.8 ms|build p50=1.9 max=15.3 ms|raster p50=4.6 max=7.5 ms|espera p50=1.0 max=2.4 ms|>16,7 ms: total=10 build=0 raster=0
F-cuadrante-fotogramas-de-los-modos|fotogramas=36|total p50=6.3 p90=17.0 p99=26.7 max=26.7 ms|build p50=0.6 max=20.4 ms|raster p50=4.0 max=5.5 ms|espera p50=0.9 max=5.4 ms|>16,7 ms: total=4 build=2 raster=0
G-detalle-fotogramas|fotogramas=30|total p50=3.5 p90=11.0 p99=19.0 max=19.0 ms|build p50=0.2 max=13.9 ms|raster p50=1.7 max=4.2 ms|espera p50=0.9 max=3.4 ms|>16,7 ms: total=1 build=0 raster=0
```
