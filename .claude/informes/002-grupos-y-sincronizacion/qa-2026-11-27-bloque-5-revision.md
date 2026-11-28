# QA 002-grupos-y-sincronizacion · bloque 5 (re-revisión) · 2026-11-27

**Resultado:** PASS

Alcance: solo el hallazgo medio y los dos leves corregidos en 0ebc595, 103044d, 57f1d0b, f54f029 y be8ffe9.

## Tests ejecutados
- `flutter analyze` en apps/app: sin problemas.
- `flutter test` en apps/app (batería completa): 288 aprobados, 0 fallidos.

## Criterios de aceptación
- [x] Medio, contraste de la inicial: cerrado. `colorSobre` (theme.dart) elige negro o blanco según el mayor contraste real. `_Fila` (groups_screen.dart) y el check del formulario lo usan. Recalculado a mano (sRGB, fórmula WCAG): el mejor primer plano da de 4,46 a 6,02 sobre los 12 colores. Los mínimos son #C026D3 con blanco (4,71), #E11D48 con blanco (4,70) y #2F6FEB con negro (4,59). Todos ≥ 4,5. El test comprueba los 12 colores y además los `CircleAvatar` reales renderizados en la pantalla.
- [x] Leve, colorSinGrupo: cerrado. #6B7280 da 4,83:1 sobre blanco, como se anunció. Sobre #1C1B1F me sale 3,54:1 (el commit dice 3,58; la diferencia es de redondeo en la luminancia y no importa). Supera 3:1 en las dos superficies. El test cubre blanco, #1C1B1F y las superficies reales de ambos temas.
- [x] Leve, contador del formulario: cerrado. `largoNombreGrupo` (`trim().length`, UTF-16) y `maxNombreGrupo` están en el repositorio. El formulario los usa para el contador, el mensaje, `_valido` y Guardar. La validación del repositorio usa el mismo helper. Tests nuevos: 41 emojis dan "82/80" y Guardar desactivado, 40 emojis dan "80/80" y Guardar activo, y 80 caracteres más un espacio dan "80/80".

## Comprobaciones pedidas
- Los commits verdes no debilitan los rojos. 103044d y be8ffe9 no tocan los tests de 0ebc595 ni de f54f029. be8ffe9 solo reformatea el helper de test `_g` de groups_screen_test.dart (formato, sin cambio de lógica). El `_contraste` de catalogo_test.dart pasó a delegar en `contrasteWcag`, que usa la misma fórmula. Los umbrales (4,5 y 3,0) se mantienen.
- El `dart format` de be8ffe9 no mete lógica ajena. Los cambios extra son de formato puro: `temaOscuro()` en theme.dart, el `orderBy` de `reorder` en groups_repository.dart, el `Icon` del check en group_form.dart y el helper `_g` del test.
- `_color` duplicado de group_form.dart (fallback #9CA3AF): no hace visible el neutro antiguo. Solo se llama en la línea 169 con entradas de `paletaGrupos`, que son 12 hex válidos, así que el fallback nunca se ejecuta. El neutro real de la pantalla de grupos viene de `colorSinGrupo` (#6B7280). Es código muerto y una duplicación que conviene unificar en el futuro (leve, sin impacto).

## Hallazgos
1. **[leve]** `_color` en group_form.dart conserva el literal #9CA3AF, inalcanzable hoy. Si algún día el formulario acepta un hex no paletado, mostraría el neutro antiguo (3:1 insuficiente sobre blanco). Sugerencia: reutilizar `colorSinGrupo` o la función de catalogo.dart. No bloquea.
