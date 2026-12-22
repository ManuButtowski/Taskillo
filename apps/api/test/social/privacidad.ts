// Esquema y carga de la batería compartida de privacidad (`packages/contrato/casos/privacidad.json`,
// specs/008-social-y-privacidad/contracts/casos-compartidos.md; research R2, R3 y R12). La usan el
// test de forma (`casos.test.ts`) y, desde el bloque 2, los de `decideAccess`, `classifyTask` y el
// cuadrante de un amigo. La app lee la sección `clasificacion` (`classify_test.dart`).
// Spec 009 (specs/009-timeline-y-fotos/contracts/casos-compartidos.md; research R6, R8 y R11): casos
// de `acceso` con `"ruta": "post"` (hechos con `post`), y las secciones `comentarios` (quién ve un
// comentario o un me gusta) y `publicar` (regla de publicar; también la lee la app).
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { z } from 'zod';

const RUTA = fileURLToPath(new URL('../../../../packages/contrato/casos/privacidad.json', import.meta.url));

/** `YYYY-MM-DD` de una fecha que existe en el calendario. */
export const Fecha = z
  .string()
  .regex(/^\d{4}-\d{2}-\d{2}$/)
  .refine((s) => {
    const d = new Date(`${s}T00:00:00.000Z`);
    return !Number.isNaN(d.getTime()) && d.toISOString().slice(0, 10) === s;
  }, 'fecha inexistente');

const Hora = z.string().regex(/^([01]\d|2[0-3]):[0-5]\d$/);
const Color = z.string().regex(/^#[0-9A-F]{6}$/);

export const RUTAS_ACCESO = ['lookup', 'request', 'invite', 'accept', 'schedule', 'cups'] as const;
export const RESULTADOS_ACCESO = ['ok', 'not_found', 'social_disabled', 'self', 'blocked_by_you'] as const;
export const AMISTADES = ['none', 'pending_out', 'pending_in', 'declined_out', 'declined_in', 'accepted'] as const;
export const CLASES = ['visible', 'busy', 'hidden'] as const;
export const RESULTADOS_POST = ['ok', 'not_found', 'social_disabled'] as const;
export const BLOQUEOS_QUIEN_MIRA = ['ninguno', 'el', 'yo', 'mutuo'] as const;
export const BLOQUEOS_DUENIO = ['ninguno', 'el', 'duenio', 'mutuo'] as const;
export const MODOS = ['BUSY', 'HIDDEN'] as const;

/** Entrada de `decideAccess` (data-model.md, "Acceso"). */
export const Hechos = z.strictObject({
  viewerSocial: z.boolean(),
  targetExists: z.boolean(),
  isSelf: z.boolean(),
  targetSocial: z.boolean(),
  targetShare: z.boolean(),
  friendship: z.enum(AMISTADES),
  blockedByTarget: z.boolean(),
  blockedByViewer: z.boolean(),
});

const CasoAcceso = z.strictObject({
  nombre: z.string().min(1),
  ruta: z.enum(RUTAS_ACCESO),
  hechos: Hechos,
  esperado: z.enum(RESULTADOS_ACCESO),
});

/** Hechos de una publicación (spec 009, data-model.md "Acceso a una publicación"); el destino es su autor. */
export const HechosPublicacion = z.strictObject({
  exists: z.boolean(),
  live: z.boolean(),
  taskAlive: z.boolean(),
  groupVisible: z.boolean(),
  hiddenByViewer: z.boolean(),
});

const CasoAccesoPost = z.strictObject({
  nombre: z.string().min(1),
  ruta: z.literal('post'),
  hechos: z.strictObject({ ...Hechos.shape, post: HechosPublicacion }),
  esperado: z.enum(RESULTADOS_POST),
});

/** Quién ve un comentario o un me gusta (spec 009, research R8). */
const CasoComentario = z.strictObject({
  nombre: z.string().min(1),
  hechos: z.strictObject({
    esMio: z.boolean(),
    autorSocial: z.boolean(),
    bloqueoConQuienMira: z.enum(BLOQUEOS_QUIEN_MIRA),
    bloqueoConDuenio: z.enum(BLOQUEOS_DUENIO),
  }),
  esperado: z.enum(['visible', 'oculto']),
});

/** Si se ofrece o se aplica publicar según la tarea y su grupo (spec 009, research R2). */
const CasoPublicar = z.strictObject({
  nombre: z.string().min(1),
  /** Lo social del autor (ausente = encendido). La regla no lo mira (decisión 11): está para fijarlo. */
  autorSocial: z.boolean().optional(),
  tarea: z.strictObject({ viva: z.boolean() }),
  grupo: z.strictObject({ vivo: z.boolean(), visible: z.boolean() }).nullable(),
  esperado: z.boolean(),
});

const CasoClasificacion = z.strictObject({
  nombre: z.string().min(1),
  grupo: z.strictObject({ vivo: z.boolean(), visible: z.boolean(), modo: z.enum(MODOS) }).nullable(),
  esperado: z.enum(CLASES),
});

const Grupo = z.strictObject({
  clave: z.string().min(1),
  nombre: z.string().min(1),
  color: Color,
  visible: z.boolean(),
  modo: z.enum(MODOS),
  borrado: z.boolean().optional(),
});

const Recurrencia = z.strictObject({
  tipo: z.enum(['DAILY', 'WEEKLY', 'MONTHLY']),
  dias: z.array(z.number().int().min(1).max(31)).nullable(),
  desde: Fecha,
  hasta: Fecha.nullable(),
});

const Tarea = z.strictObject({
  clave: z.string().min(1),
  grupo: z.string().min(1).nullable(),
  titulo: z.string().min(1),
  notas: z.string().nullable(),
  fecha: Fecha.nullable(),
  hora: Hora.nullable(),
  duracion: z.number().int().min(1).max(1440).nullable(),
  recurrencia: Recurrencia.nullable(),
});

const Excepcion = z.strictObject({
  tarea: z.string().min(1),
  fecha: Fecha,
  tipo: z.enum(['SKIP', 'MOVE']),
  nuevaFecha: Fecha.nullable(),
  nuevaHora: Hora.nullable(),
  nuevaDuracion: z.number().int().min(1).max(1440).nullable(),
});

/** Forma exacta de `FriendScheduleItem` sin `id` (contracts/api.md §6). */
export const ItemVisible = z.strictObject({
  masked: z.literal(false),
  title: z.string().min(1),
  date: Fecha,
  startTime: Hora,
  durationMinutes: z.number().int().min(1).nullable(),
  groupName: z.string().min(1),
  colorHex: Color,
});
export const ItemOcupado = z.strictObject({
  masked: z.literal(true),
  title: z.literal('OCUPADO'),
  date: Fecha,
  startTime: Hora,
  durationMinutes: z.number().int().min(1).nullable(),
  colorHex: z.literal('#9CA3AF'),
});

const CasoCuadrante = z.strictObject({
  nombre: z.string().min(1),
  dia: Fecha,
  grupos: z.array(Grupo),
  tareas: z.array(Tarea).min(1),
  excepciones: z.array(Excepcion),
  esperado: z.array(z.discriminatedUnion('masked', [ItemVisible, ItemOcupado])),
  prohibido: z.array(z.string().min(1)).min(1),
});

const BateriaPrivacidad = z.strictObject({
  version: z.literal(1),
  acceso: z.array(z.union([CasoAcceso, CasoAccesoPost])).min(1),
  clasificacion: z.array(CasoClasificacion).min(1),
  cuadrante: z.array(CasoCuadrante).min(1),
  comentarios: z.array(CasoComentario).min(1),
  publicar: z.array(CasoPublicar).min(1),
});

export const privacidad = BateriaPrivacidad.parse(JSON.parse(readFileSync(RUTA, 'utf8')));
export type CasoAcceso = z.infer<typeof CasoAcceso>;
export type CasoAccesoPost = z.infer<typeof CasoAccesoPost>;
export type CasoComentario = z.infer<typeof CasoComentario>;
export type CasoPublicar = z.infer<typeof CasoPublicar>;

/** Casos de `acceso` con destino un usuario (las seis rutas de la 008). */
export const accesoUsuario: CasoAcceso[] = privacidad.acceso.filter((c): c is CasoAcceso => c.ruta !== 'post');
/** Casos de `acceso` con destino una publicación (`"ruta": "post"`, spec 009). */
export const accesoPost: CasoAccesoPost[] = privacidad.acceso.filter((c): c is CasoAccesoPost => c.ruta === 'post');
export type CasoClasificacion = z.infer<typeof CasoClasificacion>;
export type CasoCuadrante = z.infer<typeof CasoCuadrante>;
export type HechosAcceso = z.infer<typeof Hechos>;
