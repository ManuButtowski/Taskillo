# Decisiones de la pasada de pulido tras la 006

| Tarea | Decisión |
| :--- | :--- |
| T001 | Ya corregido por el bloque 1 de la 006 (`setPushToken` toma `pg_advisory_xact_lock(2006, 0)`; test de intercambio con 8 rondas). Comprobado: quitar el cerrojo hace fallar ese test (500 en un registro). Solo se añade a la guardia la comprobación previa de tokens en el test de `DELETE`. |
