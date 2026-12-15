# Decisiones de la pasada de pulido tras la 006

| Tarea | Decisión |
| :--- | :--- |
| T001 | Ya corregido por el bloque 1 de la 006 (`setPushToken` toma `pg_advisory_xact_lock(2006, 0)`; test de intercambio con 8 rondas). Comprobado: quitar el cerrojo hace fallar ese test (500 en un registro). Solo se añade a la guardia la comprobación previa de tokens en el test de `DELETE`. |
| T004 | Windows vacía los arrendamientos al arrancar; la reconciliación de alarmas abandonada se reintenta a los 70 s. `cancelAll` ya no esperaba a un dueño caducado (la fila caducada se toma al instante): solo se añade su test. |
| T005 | `clasificarFallo` devuelve `null` para `LeaseTimeoutException` (ciclo no ejecutado); el indicador conserva lo que hubiera. |
| T006 | Sin cambio de contrato ni de esquema (se usan `/auth/refresh` y `/auth/logout`). Decisión por defecto a revisar: tras un cierre de sesión que no llegó al servidor, el refresh token queda en el almacén seguro (clave aparte) hasta cerrarse la sesión en el siguiente arranque con red, o hasta que el servidor responda 401. Es la opción preferida de tasks.md; sin ella no hay credencial con la que revocar. |
| T007 | (b) el aviso se da con una marca `session_lost_notice` en SharedPreferences que escribe `endLostSession` y consume `iniciar()`; la vuelta a primer plano con la app viva ya lo daba vía `sesionCaducada`. (a) Se interpreta "sigue siendo la sesión perdida" como: si ya hay refresh token guardado (el cliente borró el de la perdida), hay una sesión nueva y no se toca nada. |
