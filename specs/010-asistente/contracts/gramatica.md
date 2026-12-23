# Gramática del parser

Contrato de comportamiento. Los casos ejecutables están en `packages/contrato/casos/asistente.json`; si
una regla y un caso se contradicen, se para y se consulta al Director. Ejemplos con **hoy = martes
2026-12-22 y ahora = 10:00**.

## G0. Principios

1. Se compara sin tildes ni mayúsculas; el título conserva el texto original. Las tildes escritas como letra
   más marca (NFD) se componen al entrar, solo para las letras con tilde, diéresis, eñe y cedilla; otra marca
   (`w` con tilde) se deja como está.
2. De cada tipo (fecha, hora, duración, repetición, grupo, alarma) vale el **primero**; lo demás se queda.
3. Solo sale del título lo que acaba en un campo.
4. Cifras o letras (uno a cincuenta y nueve; «un», «una», «media»).
5. Un número seguido de un nombre contable que no sea de tiempo («3 a 5 personas», «27 euros») no es fecha
   ni hora.

## G1. Fechas

| Frase | Resultado |
| :--- | :--- |
| hoy, mañana, pasado mañana, ayer | 22, 23, 24, 21 |
| en/dentro de 3 días, de una semana, de 2 semanas | 25; 29; 2027-01-05 |
| el 27, el día 27 | próximo 27 desde hoy incluido: 2026-12-27. «El 31» salta los meses sin 31 |
| el 3 de marzo, 3/3 | la próxima: 2027-03-03 |
| el 3 de sept, el 3 de sep., el 5 de dic | meses abreviados (ene, feb, mar, abr, may, jun, jul, ago, sep, sept, set, oct, nov, dic), con o sin punto, valen como el mes entero |
| el 3 marzo, el día 3 sept | sin «de»: solo con «el» o «día» delante (si no, «un mar de dudas» sería el 1 de marzo) |
| dentro de un mes, en 2 meses | el mismo día de dentro de N meses; si ese mes no lo tiene, su último día (31 de enero + 1 mes = 28 de febrero) |
| el 3 de marzo de 2025, 3/3/2025, 3-3-25, 2025-03-03 | esa fecha (la tarjeta avisa de pasada). Siempre día/mes |
| el lunes, lunes, el próximo lunes, el lunes que viene | primero **después** de hoy: 28. «El martes» = 29 |
| este martes | el primero desde hoy **incluido**: 22 |
| el lunes de la semana que viene | el de la semana ISO siguiente: 28 |
| la semana que viene | su lunes: 28 |
| el fin de semana, este finde | el sábado: 26 (en sábado o domingo, hoy) |
| lunes 27 | manda el número: 27, con `weekday_mismatch` (es domingo) |
| del 3 al 5 de marzo, del lunes al viernes | el primer día; la expresión entera se queda en el título |
| desde el 7 de enero (sin repetición) | esa fecha |
| hasta el viernes (sin repetición) | sin fecha; se queda en el título |
| el primer lunes de marzo | sin fecha (no se calcula) |
| 31 de febrero | sin fecha; se queda en el título, con `nonexistent_date` |

Con una fecha que no existe no se aplica ninguna hora: la hora supondría otra fecha.

Años de 2000 a 2100; fuera de ahí no es fecha.

## G2. Horas y tramos

- Formas: `9:30`, `9.30`, `9h`, `9h30`, `9h 30`, `21:30`, «las nueve y media», «y cuarto», «menos cuarto», «y
  diez», «menos diez», «en punto», «mediodía» (12:00), «medianoche» (00:00 del día siguiente).
- **Minutos dichos aparte**: «a las 9 y 30», «a las 9 y treinta», «a las 10 y cuarenta y cinco» (con «y», de 10 a
  59), «a las veintiuna treinta» (hora en letras seguida de 15, 20, 25, 30, 35, 40, 45, 50 o 55 en letras) y «a las 9
  horas 30 minutos» (o «9 horas y 30 minutos»): son la hora, no una duración. «Y 10 de enero», «y 30 minutos»,
  «y 3 personas» no son minutos: la hora queda sin ellos («a las 10 y 20 personas» = 10:00).
- **am y pm** pegados o no: «5pm», «5 pm», «5p.m.», «5:30pm», «11am». Con ellos basta el número: no hace falta «a las».
- Un número solo o con punto exige «a la(s)», «sobre las», «desde las» o un tramo. `9:30` vale por sí solo.
- Franja detrás («de la mañana», «de la tarde», «de la noche», «de la madrugada», «por la tarde», am, pm) o
  «esta tarde/noche»:
  - mañana: 1–11 tal cual, 12 → 12:00; tarde: 12 → 12:00, 1–11 → +12;
  - noche: 6–11 → +12; 12 y 1–5 → 00:00–05:00 del **día siguiente** a la fecha dicha;
  - madrugada: 12 → 00:00, 1–6 tal cual, del mismo día.
- La franja también vale delante («mañana por la noche a las 10»); «cada noche» y «todas las noches», como
  «esta noche», valen para la hora esté donde esté.
- Sin franja: 7–12 y 13–23 tal cual; **1–6 → tarde** (13–18) con `ambiguous_hour`, salvo con cero delante
  (`05:30`).
- Tramos: «de 9 a 9:30», «de las 9 a las 10», «desde las 9 hasta las 10», «entre las 9 y las 10», `9:00-9:30`.
  - Fin sin franja: la menor de {fin, fin+12} posterior al inicio; si no hay, el día siguiente. «De 9 a 5» =
    480 min; «de 11 a 1» = 120; «de 22 a 2» = 240.
  - Una franja al final vale también para el inicio si así sigue siendo anterior: «de 9 a 10 de la noche» =
    21:00, 60; «de 11 a 2 de la tarde» = 11:00, 180.
  - «De 2 a 3 horas», con inicio de 1 a 6 y sin «las», es cuánto dura: no es un tramo.
  - Inicio igual al fin: no es un tramo. Máximo 1440 minutos.
- Relativa: «en/dentro de 2 horas», «en media hora» = ahora + eso, con su fecha (otra fecha dicha se
  queda en el título).
- Hora sin fecha ni repetición: hoy si aún no ha pasado; si no, mañana. Vale igual para las horas de noche (12 a 5 de
  la noche, medianoche), que se miden con el reloj de esa hora: **de madrugada** (ahora entre 00:00 y 05:59), «esta
  noche a la 1» con ahora 00:30 es hoy 01:00 (aún no ha pasado) y «esta noche a las 12» con ahora 00:30 es mañana 00:00
  (ya pasó); con ahora 00:00 exacto, hoy 00:00. Con ahora a partir de las 06:00, la noche es la del día siguiente a hoy.
  Es la misma regla para todas, sin excepciones por hora. Si se dice la fecha («mañana por la noche a la 1»), manda
  la de G2: el día siguiente a la fecha dicha. Con «hoy» o «esta
  mañana/tarde/noche» dicho, hoy (y
  avisa). En su minuto exacto aún no ha pasado. «A las 9 del 27»: el 27.

## G3. Duración

«30 minutos», «45 min», «1h», `1h30`, «una hora y media», «hora y media», «media hora», «tres cuartos de
hora», «2 horas», con o sin «durante». De 1 a 1440. Sin hora de inicio no se aplica y se queda en el título.
Con tramo, manda el tramo.

## G4. Repetición

| Frase | Resultado |
| :--- | :--- |
| todos los días, cada día, a diario, diariamente | diaria |
| los lunes, cada lunes, todos los lunes | semanal [1] |
| (los) lunes y jueves; lunes, miércoles y viernes; lunes miércoles y viernes | semanal (dos o más días ya es repetición; la lista va con comas, con «y» o solo con espacios) |
| entre semana, (de) lunes a viernes, los días laborables | semanal [1–5] |
| de martes a jueves | semanal [2–4] |
| de viernes a lunes | semanal [1, 5, 6, 7] |
| los fines de semana | semanal [6, 7] |
| cada semana, todas las semanas, semanal, semanalmente, una vez a la semana | semanal, el día de la fecha dicha o de hoy |
| el 15 de cada mes, todos los meses el 15, cada mes el día 15 | mensual [15] |
| el último/primer día de cada mes | mensual [31] / [1] |
| cada mes, mensual, mensualmente, una vez al mes, la cuota de cada mes | mensual, el día de la fecha dicha o de hoy («la cuota de cada mes» es «cada mes»; «finales de cada mes» no) |
| una vez al día | diaria |
| cada mañana/tarde/noche, todas las noches | diaria; sin hora, la expresión se queda en el título |
| todos los días de lunes a viernes; cada semana los lunes | mandan los días dichos |
| … hasta el 30 de junio | fin 2027-06-30 |
| … desde/a partir del 1 de enero | no empieza antes de 2027-01-01 |

- **Inicio** = primera fecha que cumple la regla desde hoy (o desde «a partir de»); si es hoy y la hora ya
  pasó, la siguiente. Mensual 29–31: último día en meses cortos, como el motor.
- **Noche** (12 a 5, medianoche): la regla corre un día, como la fecha. «Los viernes a las 12 de la noche» =
  semanal [6] a las 00:00; el 15 → [16]; el 31 → [1]. El 28, 29 y 30 no se pueden escribir como regla: no
  admitida.
- Un «hasta» anterior al inicio no se aplica y se queda en el título.
- **No admitidas** (`unsupported_recurrence`): cada N días/semanas/meses con N > 1, cada N horas o minutos, semanas
  alternas, «un día sí y otro no», quincenal, trimestral, semestral, anual, «dos veces al día», «tres veces por semana», «una vez al año», «cada 3 de marzo», «el primer
  lunes de cada mes», «cada mes el lunes», «a finales de cada mes», varios días del mes. No hay repetición;
  se propone la primera fecha si se puede calcular (día de la semana o del mes dicho; si no, ninguna) y la
  expresión se queda en el título. «El primer lunes de cada mes» propone el próximo lunes. Ganan a una
  repetición admitida («los lunes cada 2 semanas»), salvo los adjetivos («los lunes informe anual»).

## G5. Grupo

«en X», «en el/la X», «en el grupo X», «grupo X», `#X`, donde X es un grupo existente; gana el nombre más
largo, por palabras completas. Si dos nombres coinciden sin tildes ni mayúsculas, el escrito igual y, si no,
el primero de la lista. Si X no existe, no se toca. Con «grupo X» o `#X`, X no puede ser además una fecha («en el grupo mañana»).
«En la oficina» vale también para un grupo llamado «La oficina».

## G6. Alarma

- «avísame/recuérdame/con aviso/con alarma N minutos|horas antes», «media hora antes», «un día antes»: N minutos (0–1440).
  Más de 1440 («2 días antes»): sin alarma, se queda en el título.
- Si hay varias, vale la primera que dice cuánto antes: «recuérdame … avísame 10 minutos antes» = 10.
- «con alarma», «con aviso», «avísame», «recuérdame» con hora: 0 (a la hora).
- Sin hora ni repetición con hora: sin alarma, con `alarm_needs_time`.

## G7. Título

1. Se quitan los fragmentos usados, con su preposición o artículo, y las órdenes del principio: «recuérdame
   (que)», «avísame (de)», «apunta (que)», «añade (que)», «crea/nueva tarea (de|para)». Una orden
   solo se quita si detrás queda texto («recuérdame mañana» se titula «Recuérdame»). Las expresiones que dan
   un dato a medias («antes del viernes», «del 3 al 5 de marzo») se quedan enteras.
2. Se limpian espacios, comas y conectores huérfanos **junto a un fragmento quitado**, nunca en otro sitio. «Comprar
   pan, mañana, y leche» = «Comprar pan y leche»; «comprar pan, mañana, con Ana» = «Comprar pan, con Ana».
3. Primera letra en mayúscula.
4. Más de 200 caracteres, ya limpio: los primeros 200 (corte en palabra) y la frase original en las notas.
5. Si no se reconoce nada: la frase entera, sin la orden del principio si queda texto. Si se ha quitado una
   orden, la frase original va en las notas: «apunta comprar pan» = «Comprar pan», con la frase en las notas.
   «Recuérdame comprar pan», igual y con `alarm_needs_time`.

## Avisos del parser

`ambiguous_hour`, `nonexistent_date`, `weekday_mismatch`, `unsupported_recurrence`, `alarm_needs_time`.
«Ya ha pasado» y «Se solapa» los calcula la app sobre el borrador editado.
