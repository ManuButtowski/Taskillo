// El contrato versionado (packages/contrato/openapi.json) debe coincidir con el generado desde Zod.
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { describe, expect, it } from 'vitest';
import { buildOpenApiDocument, serializeOpenApi } from '../src/openapi.js';

const CONTRATO = fileURLToPath(new URL('../../../packages/contrato/openapi.json', import.meta.url));

describe('contrato OpenAPI', () => {
  it('openapi.json está al día: ejecuta `pnpm --filter contrato generar` y súbelo', () => {
    const versionado = readFileSync(CONTRATO, 'utf8').replace(/\r\n/g, '\n');
    expect(versionado).toBe(serializeOpenApi(buildOpenApiDocument()));
  });

  // Spec 009, T016: una referencia anulable sale como `allOf: [$ref, {type: [object, null]}]`, y
  // swagger_parser la lee como obligatoria y NO nula (TimelinePost.photo: la app no podía leer una
  // publicación sin foto). Las propiedades anulables que son objetos van en línea.
  it('ninguna propiedad combina allOf, anyOf u oneOf con null (el modelo de Dart la leería no nula)', () => {
    const doc = buildOpenApiDocument() as { components?: { schemas?: Record<string, { properties?: Record<string, unknown> }> } };
    const malas: string[] = [];
    for (const [nombre, esquema] of Object.entries(doc.components?.schemas ?? {})) {
      for (const [prop, valor] of Object.entries(esquema.properties ?? {})) {
        const v = valor as Record<string, unknown>;
        const partes = [v.allOf, v.anyOf, v.oneOf].flatMap((x) => (Array.isArray(x) ? x : []));
        if (partes.some((x) => JSON.stringify(x).includes('"null"'))) malas.push(`${nombre}.${prop}`);
      }
    }
    expect(malas).toEqual([]);
  });

  it('documenta GET /health', () => {
    const doc = buildOpenApiDocument();
    expect(doc.openapi).toBe('3.1.0');
    expect(doc.paths?.['/health']?.get?.responses?.['200']).toBeDefined();
  });
});

// T019 · el OpenAPI cubre contracts/api.md: mismas rutas y los códigos de la sección "Errores".
const API_MD = fileURLToPath(new URL('../../../specs/001-cuenta-y-sesiones/contracts/api.md', import.meta.url));
const METHODS = ['get', 'post', 'put', 'patch', 'delete'] as const;

/** Rutas `MÉTODO /ruta` de la tabla de api.md, con el prefijo /api/v1 salvo `(sin prefijo)`. */
function rutasDeApiMd(): string[] {
  const rutas: string[] = [];
  for (const linea of readFileSync(API_MD, 'utf8').split(/\r?\n/)) {
    const m = linea.match(/^\| `(GET|POST|PUT|PATCH|DELETE) (\/[^\s`?]*)(?:\?[^`]*)?`( \(sin prefijo\))?/);
    if (m) rutas.push(`${m[1]} ${m[3] ? '' : '/api/v1'}${m[2]}`);
  }
  return rutas.sort();
}

function operaciones() {
  const doc = buildOpenApiDocument() as any;
  const ops: Record<string, any> = {};
  for (const [ruta, item] of Object.entries<any>(doc.paths ?? {})) {
    for (const m of METHODS) if (item[m]) ops[`${m.toUpperCase()} ${ruta}`] = item[m];
  }
  return { doc, ops };
}

/** Rutas sociales de la spec 008 (contracts/api.md §3 a §6) ya montadas. */
const SOCIAL_ROUTES = [
  'POST /api/v1/social/lookup',
  'GET /api/v1/friends',
  'POST /api/v1/friends/requests',
  'POST /api/v1/friends/requests/{userId}/accept',
  'POST /api/v1/friends/requests/{userId}/decline',
  'DELETE /api/v1/friends/{userId}',
  'GET /api/v1/blocks',
  'POST /api/v1/blocks',
  'DELETE /api/v1/blocks/{userId}',
  'POST /api/v1/invites',
  'GET /api/v1/invites',
  'DELETE /api/v1/invites/{inviteId}',
  'POST /api/v1/invites/preview',
  'POST /api/v1/invites/accept',
  'GET /api/v1/friends/{userId}/schedule',
  'GET /api/v1/friends/ranking',
  'GET /api/v1/friends/{userId}/cups',
];

/** Rutas de mi completado de la spec 009 (contracts/api.md §2). */
const COMPLETION_ROUTES = [
  'PUT /api/v1/me/completions/{completionId}/publication',
  'DELETE /api/v1/me/completions/{completionId}/publication',
  'PUT /api/v1/me/completions/{completionId}/comment',
  'PUT /api/v1/me/completions/{completionId}/photo',
  'DELETE /api/v1/me/completions/{completionId}/photo',
  'GET /api/v1/me/completions/{completionId}/photo',
];

/** Rutas de las publicaciones de la spec 009 (contracts/api.md §3 y §4). */
const POST_ROUTES = [
  'GET /api/v1/timeline',
  'GET /api/v1/posts/{postId}',
  'PUT /api/v1/posts/{postId}/like',
  'DELETE /api/v1/posts/{postId}/like',
  'GET /api/v1/posts/{postId}/comments',
  'POST /api/v1/posts/{postId}/comments',
  'DELETE /api/v1/posts/{postId}/comments/{commentId}',
  'POST /api/v1/posts/{postId}/hide',
];
/** Las de publicaciones con destino (404 uniforme); todas las de POST_ROUTES dan 403 social_disabled. */
const POST_404 = POST_ROUTES.filter((r) => r.includes('{postId}'));

/** Las que pueden dar el 404 uniforme y el 403 social_disabled (contracts/api.md §0). */
const SOCIAL_404 = [
  'POST /api/v1/social/lookup',
  'POST /api/v1/friends/requests',
  'POST /api/v1/friends/requests/{userId}/accept',
  'POST /api/v1/invites/preview',
  'POST /api/v1/invites/accept',
  'GET /api/v1/friends/{userId}/schedule',
  'GET /api/v1/friends/{userId}/cups',
];

const esErrorComun = (r: any) => r?.content?.['application/json']?.schema?.$ref === '#/components/schemas/Error';

describe('cobertura de contracts/api.md (T019)', () => {
  it('la lista de rutas del OpenAPI es exactamente la de api.md', () => {
    // Spec 002: rutas de specs/002-grupos-y-sincronizacion/contracts/api.md (van como encabezados).
    // Spec 006: rutas de specs/006-widget-y-notificacion/contracts/api.md.
    // Spec 007: rutas de specs/007-gamificacion/contracts/api.md (§2-3).
    // Spec 008: rutas de specs/008-social-y-privacidad/contracts/api.md (§2 a §6).
    // Spec 009: rutas de specs/009-timeline-y-fotos/contracts/api.md (§2 a §4).
    const esperadas = [
      ...rutasDeApiMd(),
      'GET /api/v1/sync/pull',
      'POST /api/v1/sync/push',
      'PUT /api/v1/me/push-token',
      'DELETE /api/v1/me/push-token',
      'GET /api/v1/me/gamification',
      'PUT /api/v1/me/gamification/streak-goal',
      'PATCH /api/v1/groups/{groupId}/privacy',
      ...SOCIAL_ROUTES,
      ...COMPLETION_ROUTES,
      ...POST_ROUTES,
    ].sort();
    expect(esperadas.length).toBeGreaterThanOrEqual(15);
    expect(Object.keys(operaciones().ops).sort()).toEqual(esperadas);
  });

  it('401 con el esquema de error común (y WWW-Authenticate) en todas las rutas Bearer', () => {
    const bearer = Object.entries(operaciones().ops).filter(([, op]) => op.security);
    expect(bearer.length).toBe(14 + SOCIAL_ROUTES.length + COMPLETION_ROUTES.length + POST_ROUTES.length);
    for (const [clave, op] of bearer) {
      expect(esErrorComun(op.responses['401']), clave).toBe(true);
      expect(op.responses['401'].headers?.['WWW-Authenticate'], clave).toBeDefined();
    }
  });

  it('401 en login y refresh; 403 en /me/password; 404 en DELETE /me/sessions/{deviceId}', () => {
    const { ops } = operaciones();
    for (const clave of ['POST /api/v1/auth/login', 'POST /api/v1/auth/refresh']) expect(esErrorComun(ops[clave].responses['401']), clave).toBe(true);
    expect(esErrorComun(ops['POST /api/v1/me/password'].responses['403'])).toBe(true);
    expect(esErrorComun(ops['DELETE /api/v1/me/sessions/{deviceId}'].responses['404'])).toBe(true);
  });

  it('503 service_unavailable solo en POST /auth/refresh (T027b) y POST /sync/push (T007), y 503 photos_unavailable al subir una foto (spec 009)', () => {
    const { ops } = operaciones();
    expect(esErrorComun(ops['POST /api/v1/auth/refresh'].responses['503'])).toBe(true);
    const con503 = Object.entries(ops).filter(([, op]) => op.responses['503']).map(([k]) => k);
    expect(esErrorComun(ops['POST /api/v1/sync/push'].responses['503'])).toBe(true);
    expect(esErrorComun(ops['PUT /api/v1/me/completions/{completionId}/photo'].responses['503'])).toBe(true);
    expect(con503.sort()).toEqual(['POST /api/v1/auth/refresh', 'POST /api/v1/sync/push', 'PUT /api/v1/me/completions/{completionId}/photo'].sort());
  });

  it('422 con el esquema de error en toda ruta con cuerpo o parámetros validados', () => {
    const { ops } = operaciones();
    const con422 = [
      'POST /api/v1/auth/register',
      'POST /api/v1/auth/register/complete',
      'POST /api/v1/auth/login',
      'POST /api/v1/auth/refresh',
      'POST /api/v1/auth/forgot-password',
      'POST /api/v1/auth/reset-password',
      'PATCH /api/v1/me',
      'POST /api/v1/me/password',
      'PUT /api/v1/me/push-token',
      'PUT /api/v1/me/gamification/streak-goal',
      'PATCH /api/v1/groups/{groupId}/privacy',
      'POST /api/v1/social/lookup',
      'POST /api/v1/friends/requests',
      'POST /api/v1/blocks',
      'POST /api/v1/invites/preview',
      'POST /api/v1/invites/accept',
      'GET /api/v1/friends/{userId}/schedule',
      'GET /api/v1/friends/ranking',
      'GET /api/v1/friends/{userId}/cups',
      'PUT /api/v1/me/completions/{completionId}/comment',
      'PUT /api/v1/me/completions/{completionId}/photo',
    ];
    for (const clave of con422) expect(esErrorComun(ops[clave].responses['422']), clave).toBe(true);
  });

  it('429 con el esquema de error y Retry-After en las rutas limitadas', () => {
    const { ops } = operaciones();
    const limitadas = [
      'POST /api/v1/auth/register',
      'POST /api/v1/auth/register/complete',
      'POST /api/v1/auth/login',
      'POST /api/v1/auth/forgot-password',
      'POST /api/v1/auth/reset-password',
      'POST /api/v1/me/password',
      'PUT /api/v1/me/push-token',
      'DELETE /api/v1/me/push-token',
      'PATCH /api/v1/groups/{groupId}/privacy',
      ...SOCIAL_ROUTES,
      ...COMPLETION_ROUTES,
      ...POST_ROUTES,
    ];
    for (const clave of limitadas) {
      expect(esErrorComun(ops[clave].responses['429']), clave).toBe(true);
      expect(ops[clave].responses['429'].headers?.['Retry-After'], clave).toBeDefined();
    }
  });

  it('spec 008: 404 y 403 con el esquema de error en las rutas sociales con destino; las idempotentes solo 204', () => {
    const { ops } = operaciones();
    for (const clave of [...SOCIAL_404, 'PATCH /api/v1/groups/{groupId}/privacy']) {
      expect(esErrorComun(ops[clave].responses['404']), clave).toBe(true);
    }
    for (const clave of SOCIAL_404) expect(esErrorComun(ops[clave].responses['403']), clave).toBe(true);
    // Spec 009: publicaciones.
    for (const clave of POST_404) expect(esErrorComun(ops[clave].responses['404']), clave).toBe(true);
    for (const clave of POST_ROUTES) expect(esErrorComun(ops[clave].responses['403']), clave).toBe(true);
    expect(Object.keys(ops['POST /api/v1/blocks'].responses).sort()).toEqual(['204', '401', '422', '429']);
    expect(Object.keys(ops['POST /api/v1/invites'].responses).sort()).toEqual(['201', '401', '403', '409', '429']);
    // Las páginas sin Bearer de las invitaciones no son API de la app: fuera del contrato.
    expect(Object.keys(operaciones().doc.paths)).not.toContain('/invitacion');
    for (const clave of ['POST /api/v1/friends/requests/{userId}/decline', 'DELETE /api/v1/friends/{userId}', 'DELETE /api/v1/blocks/{userId}', 'DELETE /api/v1/invites/{inviteId}']) {
      expect(Object.keys(ops[clave].responses).sort(), clave).toEqual(['204', '401', '429']);
    }
  });

  it('reset-password POST admite cuerpo JSON y de formulario con el mismo esquema', () => {
    const contenido = operaciones().ops['POST /api/v1/auth/reset-password'].requestBody.content;
    expect(Object.keys(contenido).sort()).toEqual(['application/json', 'application/x-www-form-urlencoded']);
    expect(contenido['application/json'].schema.$ref).toBe('#/components/schemas/ResetPasswordRequest');
    expect(contenido['application/x-www-form-urlencoded'].schema.$ref).toBe('#/components/schemas/ResetPasswordRequest');
  });

  it('reset-password devuelve HTML en GET y las respuestas de formulario del POST son HTML', () => {
    const { ops } = operaciones();
    expect(ops['GET /api/v1/auth/reset-password'].responses['200'].content['text/html']).toBeDefined();
    expect(ops['GET /api/v1/auth/reset-password'].responses['400'].content['text/html']).toBeDefined();
  });
});
