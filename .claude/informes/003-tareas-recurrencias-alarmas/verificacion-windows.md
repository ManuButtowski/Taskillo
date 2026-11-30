# Verificación en Windows · 003 (T001 de la 004)

Fecha: 2026-11-30, 20:18–20:42. Windows 11 Pro, app en debug (`flutter run -d windows`) contra la API
local (`pnpm dev`, PostgreSQL y Mailpit en Docker). Hecha por Claude con control del escritorio, con
permiso de Manuel. Las notificaciones se comprobaron en el historial de notificaciones de Windows
(`wpndatabase.db`, copia de solo lectura), porque las capturas no muestran los avisos del sistema.

## Resultado: PASS, con dos notas

| Escenario | Resultado | Evidencia |
| :--- | :--- | :--- |
| SC-001 (solo título, 5 medidas) | PASS | "Comprar pan 1" a "5" con el alta rápida: cada una visible en la primera captura, a 0,5 s de pulsar Intro (límite 5 s) |
| Alarma con la app abierta | PASS | "Alarma app abierta" (20:23) registrada a las 20:23:11 |
| Alarma con la app minimizada | PASS | "Alarma minimizada" (20:26) registrada a las 20:26:11 |
| Alarma con la app cerrada | PASS | "Alarma cerrada" (20:29) no aparece mientras la app está cerrada |
| Sesión caducada | PASS | Sesiones revocadas en la BD local y app reabierta: pantalla "Tu sesión ha caducado", sin títulos; "Alarma caducada" (20:36) no aparece |
| Sin duplicados al reabrir | PASS | "Duplicado prueba" (20:40) sale una vez a las 20:40:07; al cerrar y reabrir la app no se repite |

La notificación funciona sin MSIX: no hace falta el plan B (`local_notifier`).

## Notas

1. **Sonido:** no se ha comprobado de oído. El aviso no lleva `<audio silent="true">`, así que
   Windows usa su sonido por defecto. Manuel puede confirmarlo la próxima vez que use la app.
2. **Dos instancias a la vez (deuda nueva, media):** Windows deja abrir la app dos veces sobre la
   misma `Documents\taskillo.sqlite`. Durante la prueba se abrió una segunda instancia por error y
   pasaron dos cosas: la instancia vieja mostraba datos desfasados, "Comprar pan 1" desapareció de
   la base local (en el servidor sigue) y, al reabrir, salieron de golpe las tres alarmas de antes
   (dos repetidas y la de la app cerrada con 1,5 min de retraso, dentro de `maxLate`). Con una sola
   instancia no se reproduce. Propuesta para la pasada de pulido: instancia única en Windows (mutex
   con nombre en `windows/runner/main.cpp` que traiga al frente la ventana existente).
3. La base local vive en `Documents\taskillo.sqlite` (directorio de documentos, no de soporte de la
   app, en Windows). Anotado por si se quiere mover en la pasada de pulido.
