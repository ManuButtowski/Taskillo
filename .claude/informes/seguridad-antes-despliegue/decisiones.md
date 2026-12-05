# Decisiones técnicas · seguridad-antes-despliegue

| Fecha | Decisión | Por qué | Modelo |
| :--- | :--- | :--- | :--- |
| 2026-12-04 | Entran los hallazgos 1, 2, 3 y 4 | Baratos y todos de disponibilidad o abuso; el despliegue expone la API a Internet | Sonnet |
| 2026-12-04 | H1: login cuenta solo fallos (patrón `peek`); forgot y register limitan solo el envío y responden siempre 202 | Evita que un anónimo bloquee a una víctima y mantiene la anti-enumeración; el límite por IP queda de freno principal | Sonnet |
| 2026-12-04 | H2: semáforo en memoria de un push por usuario con 429 y `Retry-After`, más `lock_timeout`, `statement_timeout` y `DB_POOL_MAX` | Un solo proceso de API (sin Redis, presupuesto 0 €); la app ya respeta `Retry-After`. No cambia la semántica del push, por eso no es `[OPUS]` | Sonnet |
| 2026-12-04 | H4: `.max(7)` en los dos esquemas y regenerar contrato y modelos Dart | La base solo admite 1 a 7; único cambio de contrato de la pasada, aprobado aquí | Sonnet |
| 2026-12-04 | P8: primero el test de Dart; el arreglo (T010) solo si el test lo reproduce | Es el único candidato que cruzaría la frontera entre cuentas, pero la ventana es de 15 s y exige un 401; evitar código innecesario | Sonnet |
| 2026-12-04 | P6 entra completo: limitador en `/auth/refresh` y purga de sesiones rotadas de más de 24 h | Barato, cabe en el mantenimiento diario ya existente y reduce crecimiento en Neon (cuota gratuita) | Sonnet |
| 2026-12-04 | P7 entra parcial: IPv6 por `/64` y normalizar `+tag` solo en la clave de límite | Es barato y autocontenido; el tope global de envíos se aplaza porque necesita saber el límite real de IONOS | Sonnet |
| 2026-12-04 | P5 (cuota de filas y bytes por usuario) se aplaza | Exige conocer el límite de Neon y tocaría `applyUpsert` (sincronización, `[OPUS]`); el límite de 60 pushes por minuto y la purga a 90 días acotan el riesgo mientras haya pocos usuarios. Revisar antes de abrir el registro al público | Sonnet |
| 2026-12-04 | Resiliencia: una tarea (T008) con `unhandledRejection`, cierre con gracia y `statement_timeout` global | Pequeña, y evita un proceso colgado o a medias en el VPS | Sonnet |
| 2026-12-04 | Procedencia de generados y lockfiles, fijar acciones por SHA e imágenes por digest, grupo `docker`, vida absoluta de la familia de refresh y HMAC del código de registro: aplazados | Endurecimiento de cadena de suministro sin hallazgo explotable; una spec o pasada propia tras el despliegue. S2 de la pasada anterior sigue aplazado | Sonnet |
| 2026-12-04 | Producción exige `PUBLIC_BASE_URL` https, `sslmode` seguro (API y migrate) y `requireTLS` SMTP mediante variable explícita | Los enlaces de los correos salen de `PUBLIC_BASE_URL`; Mailpit local no soporta TLS, por eso no es incondicional | Sonnet |
| 2026-12-04 | `deploy.yml`: `API_IMAGE` tras migrar, y comprobar que el tag `v*` está en `main` | Defensa propia en el flujo mientras Manuel protege los tags (T019); no depende de ajustes de GitHub | Sonnet |
| 2026-12-04 | Firma de release: la configuración Gradle es código (T017); generar el keystore es de Manuel (T018) | Los secretos y la clave no pueden estar en el repositorio | Sonnet |
| 2026-12-04 | Los `[MANUEL]` (T018 a T020) no bloquean el cierre del código pero sí el primer despliegue | Dependen de VPS, GitHub y keystore | Sonnet |
| 2026-12-05 | P8 reproducido por T009: con Dio real y adaptador simulado, el 401 del push de A tras cerrar A y entrar B se reintenta con el `Bearer` de B. T010 sigue adelante | Confirma la carrera; el test queda con `skip` hasta T010 para no commitear en rojo | Sonnet |
