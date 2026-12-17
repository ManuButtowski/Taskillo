# Casos compartidos: Timeline, me gusta, comentarios y fotos (spec 009)

Principio VIII. Un caso nuevo se añade **solo** en el JSON, nunca duplicado en los tests de un lado. Se
describen en `packages/contrato/casos/README.md`.

## `packages/contrato/casos/privacidad.json` (ampliado)

### `acceso`: casos con `"ruta": "post"` (lo lee la API: `decideAccess`)

`hechos` lleva los de la 008 más `post: { exists, live, taskAlive, groupVisible, hiddenByViewer }`.
`esperado`: `ok | not_found | social_disabled`.

Casos mínimos:

1. Quien mira con lo social apagado → `social_disabled` (aunque la publicación no exista).
2. La publicación no existe → `not_found`.
3. Amigo aceptado, todo visible → `ok`.
4. Autor con lo social apagado → `not_found`.
5. El autor me bloqueó; lo bloqueé yo; bloqueo mutuo → `not_found`.
6. Sin amistad, solicitud pendiente en cada sentido o rechazada → `not_found`.
7. Retirada o de un completado desmarcado (`live: false`) → `not_found`.
8. Tarea borrada → `not_found`.
9. Grupo no visible, grupo borrado o tarea sin grupo (`groupVisible: false`) → `not_found`.
10. Oculta por mí → `not_found`.
11. Soy el autor y está viva → `ok`, también con el grupo no visible; soy el autor y está retirada →
    `not_found`.
12. Amistad aceptada y lo bloqueé yo (estado que la API no deja alcanzar; defensa en profundidad, como el 5d
    de la 008) → `not_found`.

### `comentarios` (nuevo; lo lee la API)

`{ "nombre", "hechos": { "esMio": bool, "autorSocial": bool, "bloqueoConQuienMira": "ninguno|el|yo|mutuo",
"bloqueoConDuenio": "ninguno|el|duenio|mutuo" }, "esperado": "visible|oculto" }`.

Casos mínimos: mío (visible aunque lo demás falle); de un tercero visible; tercero con lo social apagado;
bloqueo en cada sentido con quien mira; bloqueo en cada sentido con el dueño; ex amigo del dueño sin
bloqueos (visible). Los tests de la API los montan en la base y comprueban la lista de comentarios, los
conteos de `likeCount` y `commentCount` (mismo hecho aplicado a un me gusta) y el cuerpo en bruto.

### `publicar` (nuevo; lo leen la API y la app)

`{ "nombre", "tarea": { "viva": bool }, "grupo": null | { "vivo": bool, "visible": bool }, "esperado":
bool }`. Casos: sin grupo; grupo borrado (visible o no); vivo no visible; vivo visible; tarea borrada.
La API lo usa en el `push` (`publish`) y en `PUT …/publication`; la app, en `canOfferPublish` (casilla de la
ficha y botón Publicar del historial).

## `packages/contrato/casos/fotos.json` + `casos/fotos/*.webp` (nuevo; lo lee la API)

```json
{
  "version": 1,
  "casos": [
    { "nombre": "con pérdida, formato simple", "fichero": "simple-vp8.webp", "esperado": "valida",
      "trozosTrasSanear": ["VP8 "] },
    { "nombre": "con EXIF y XMP", "fichero": "con-exif-gps.webp", "esperado": "valida",
      "trozosTrasSanear": ["VP8X", "VP8 "], "prohibido": ["GPS"] },
    { "nombre": "animada", "fichero": "animada.webp", "esperado": "invalid_photo" }
  ]
}
```

Casos mínimos: `VP8 ` simple; `VP8L` sin pérdida; `VP8X` con alfa (`ALPH` + `VP8 `); con `EXIF` (con una
etiqueta GPS) y `XMP ` → válida y sin esos trozos tras sanear; con `ICCP` → válida y sin él; animada →
`invalid_photo`; PNG y JPEG con extensión `.webp` → `invalid_photo`; RIFF con tamaño que no cuadra; trozo
que se sale del fichero; fichero cortado a la mitad; cero bytes; `VP8 ` sin código de inicio; dimensiones 0
o mayores de 4096; `app-comprimida.webp` (generada por el compresor de la app en T014) → válida y sin
cambios al sanear. Los ficheros de más de 300 000 bytes se generan en el test (no se suben).

`prohibido` lista bytes o cadenas que no pueden quedar en el resultado saneado. Test de forma (API): cada
fichero existe, `esperado` dentro del conjunto, y `trozosTrasSanear` solo con nombres de trozo válidos.
