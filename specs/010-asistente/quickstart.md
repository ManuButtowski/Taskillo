# Quickstart: Asistente

Comandos desde la raíz del repositorio salvo que se diga otra cosa.

```bash
(cd packages/task_parser && dart pub get && dart analyze && dart test)
(cd apps/app && flutter analyze && flutter test --exclude-tags golden)
scripts/goldens.sh --check
```

## Escenarios

| | Pasos | Esperado |
| :--- | :--- | :--- |
| A | Modo avión, Calendario, botón del asistente, «mañana de 9 a 9:30 dentista», Crear | Aparece mañana 09:00–09:30; al volver la red llega al otro dispositivo |
| B | «los lunes y jueves a las 18:00 pesas en <grupo>» | Repetición, grupo e inicio correctos en el Calendario |
| C | «hoy a las 0:01 x»; luego una hora ocupada por otra tarea | Avisos de pasada y de solape; se puede crear |
| D | «cada 2 semanas el lunes regar» | Aviso, sin repetición, fecha del próximo lunes, texto en el título |
| E | Cambiar la hora en la tarjeta y seguir escribiendo; «Más opciones» y cancelar | El cambio se mantiene; vuelve con el texto |
| F | Android: primer toque del micrófono, cancelar; repetir, aceptar, denegar permiso | Nunca escucha sin aceptar; mensaje claro; el texto sigue |
| G | Android real: dictar tres frases; en modo avión; salir a mitad | Texto en vivo; error claro o reconocimiento local; indicador de micrófono apagado al salir |
| H | Windows: botón del micrófono, Windows + H, dictar | El texto entra en el campo y la tarjeta se actualiza |
| I | Widget `+` con la app cerrada y con un formulario a medias | Asistente con hoy; el formulario sigue al volver |
| J | TalkBack, letra al 130 %, 360 dp, claro y oscuro | Todo se lee, se alcanza y no se corta |
| K | Manuel: 30 frases propias | Al menos 24 sin corregir; ninguna pierde palabras. Los fallos pasan a `asistente.json` |

SC-002 se mide con cronómetro en A y G.
