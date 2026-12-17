// Carga de `packages/contrato/casos/textos.json` (spec 009, T028; contracts/casos-compartidos.md): la regla
// del texto de los comentarios de una publicación y del completado. Lo leen comment-text.test.ts,
// publication.test.ts y push-publication.test.ts (y la app en T015 y T020).
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { z } from 'zod';

const RUTA = fileURLToPath(new URL('../../../../packages/contrato/casos/textos.json', import.meta.url));

const Caso = z.strictObject({
  nombre: z.string().min(1),
  entrada: z.string(),
  publicacion: z.enum(['valido', 'invalido']),
  completado: z.union([z.string(), z.null()]),
});

const Textos = z.strictObject({
  version: z.literal(1),
  descripcion: z.string(),
  casos: z.array(Caso).min(10),
});

export type CasoTexto = z.infer<typeof Caso>;

export const textos: CasoTexto[] = Textos.parse(JSON.parse(readFileSync(RUTA, 'utf8'))).casos;
