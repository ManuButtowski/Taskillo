// Esquema y carga de la batería compartida de rachas (`packages/contrato/casos/rachas.json`,
// specs/007-gamificacion/contracts/casos-compartidos.md; research R3 y R4). La
// leen el test de forma (`casos.test.ts`), la app (`streaks_test.dart`) y, desde la 008, la
// implementación TS (`apps/api/src/cups/streaks.ts`, `streaks.test.ts`).
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { z } from 'zod';

const RUTA = fileURLToPath(new URL('../../../../packages/contrato/casos/rachas.json', import.meta.url));

/** `YYYY-MM-DD` de una fecha que existe en el calendario. */
const Fecha = z
  .string()
  .regex(/^\d{4}-\d{2}-\d{2}$/)
  .refine((s) => {
    const d = new Date(`${s}T00:00:00.000Z`);
    return !Number.isNaN(d.getTime()) && d.toISOString().slice(0, 10) === s;
  }, 'fecha inexistente');

export const CATEGORIAS_RACHAS = [
  'seguidos',
  'hueco',
  'hoy-en-curso',
  'meta',
  'cambio-meta',
  'desmarcado',
  'futuro',
  'calendario',
] as const;

const Meta = z.strictObject({ effectiveFrom: Fecha, goal: z.number().int().min(1).max(1000) });

export const CasoRachas = z.strictObject({
  nombre: z.string().min(1),
  categoria: z.enum(CATEGORIAS_RACHAS),
  hoy: Fecha,
  totales: z.record(Fecha, z.number().int().min(0).max(1000)),
  metas: z.array(Meta),
  esperado: z.strictObject({ current: z.number().int().min(0), longest: z.number().int().min(0) }),
});

const BateriaRachas = z.strictObject({ version: z.literal(1), casos: z.array(CasoRachas).min(1) });

export const rachas = BateriaRachas.parse(JSON.parse(readFileSync(RUTA, 'utf8')));
export type CasoRachas = z.infer<typeof CasoRachas>;
