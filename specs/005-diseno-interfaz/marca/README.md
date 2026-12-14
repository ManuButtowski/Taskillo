# Marca de Taskillo

Originales aportados por Manuel el 2026-12-10. Son la fuente del logo de la app, de los iconos
de Windows y Android y de los correos y la página web. **No se redibujan**: se copian o se
reproducen sus trazados.

| Archivo | Qué es | Uso |
| :--- | :--- | :--- |
| `logo.svg` | Vector maestro: T con marca de verificación, degradado `#5BB8F0` → `#2C82DC`, viewBox `13.25 16.5 72 72` (se le quitó el bloque `<metadata>` de procedencia) | `CustomPainter` de la app y `<svg>` en línea de la página de nueva contraseña |
| `logo-transparente.png` | 1024 px, fondo transparente, logo ajustado | Primer plano del icono adaptativo de Android; referencia del golden |
| `logo-fondo-blanco.png` | 1024 px, fondo blanco, con margen | Referencia |
| `icono-app-redondeado.png` | 1024 px, fondo `#0B121F` con esquinas redondeadas y transparentes | Icono de Windows (`app_icon.ico`) |
| `icono-app-cuadrado.png` | 1024 px, fondo `#0B121F` a sangre | Imagen base del icono de Android |

## Logo de los correos

`apps/api/assets/logo-correo.png` (64 x 64 px, transparente, ~2,6 KB) se genera desde `logo.svg` con
ImageMagick (con librsvg) en Docker, desde la raíz del repositorio:

```bash
MSYS_NO_PATHCONV=1 docker run --rm -v "$PWD:/repo" alpine:3.20 sh -c "apk add --no-cache imagemagick imagemagick-svg librsvg >/dev/null && magick -background none -density 576 /repo/specs/005-diseno-interfaz/marca/logo.svg -resize 64x64 -strip PNG32:/repo/apps/api/assets/logo-correo.png"
```

## Origen de los mockups

Las láminas de `../mockups/` se hicieron en HTML/CSS con este logo, **Roboto** y **Material
Symbols Rounded**, con fecha de ejemplo miércoles 9 de diciembre de 2026. El proyecto que las
genera (`build.py` y `render.js` con Playwright) está fuera del repositorio.
