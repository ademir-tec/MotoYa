import { ApplicationError } from '../domain/errors.js';

export interface ApiIdentity { uid: string; phone?: string }
export interface ApiActions {
  quote(uid: string, data: Record<string, unknown>): Promise<unknown>;
  request(uid: string, data: Record<string, unknown>): Promise<unknown>;
  offers(uid: string, requestId: string): Promise<unknown>;
  accept(uid: string, data: Record<string, unknown>): Promise<unknown>;
  sendOffer(uid: string, data: Record<string, unknown>): Promise<unknown>;
  arrived(uid: string, data: Record<string, unknown>): Promise<unknown>;
  start(uid: string, data: Record<string, unknown>): Promise<unknown>;
  finish(uid: string, data: Record<string, unknown>): Promise<unknown>;
}
export interface ApiInput { method: string; path: string; authorization?: string; body?: unknown }
export interface ApiOutput { status: number; body: unknown }
const statuses: Record<string, number> = {
  'invalid-argument': 400, 'out-of-range': 400, unauthenticated: 401,
  'permission-denied': 403, 'not-found': 404, 'already-exists': 409,
  'failed-precondition': 409, aborted: 409, 'deadline-exceeded': 410,
  'resource-exhausted': 429, unavailable: 503,
};

export function createRestRouter(actions: ApiActions, verify: (token: string) => Promise<ApiIdentity>) {
  return async (input: ApiInput): Promise<ApiOutput> => {
    try {
      const match = /^Bearer ([^\s]+)$/i.exec(input.authorization ?? '');
      if (!match) throw new ApplicationError('unauthenticated', 'Inicia sesión para continuar');
      let identity: ApiIdentity;
      try { identity = await verify(match[1]); } catch {
        throw new ApplicationError('unauthenticated', 'La sesión no es válida');
      }
      if (!identity.uid || !identity.phone) throw new ApplicationError('unauthenticated', 'Verifica tu celular para continuar');
      const data = input.body === undefined ? {} : input.body;
      if (data === null || Array.isArray(data) || typeof data !== 'object') throw new ApplicationError('invalid-argument', 'Envía un objeto JSON');
      const body = data as Record<string, unknown>;
      const method = input.method.toUpperCase();
      const route = input.path.split('?')[0].replace(/\/$/, '');
      const uid = identity.uid;
      if (method === 'POST' && route === '/api/v1/quotes') return { status: 201, body: await actions.quote(uid, body) };
      if (method === 'POST' && route === '/api/v1/requests') return { status: 201, body: await actions.request(uid, body) };
      const offers = /^\/api\/v1\/requests\/([A-Za-z0-9_-]{1,64})\/offers$/.exec(route);
      if (method === 'GET' && offers) return { status: 200, body: await actions.offers(uid, offers[1]) };
      if (method === 'POST' && offers) return { status: 200, body: await actions.sendOffer(uid, { ...body, requestId: offers[1] }) };
      const accept = /^\/api\/v1\/requests\/([A-Za-z0-9_-]{1,64})\/accept$/.exec(route);
      if (method === 'POST' && accept) return { status: 200, body: await actions.accept(uid, { ...body, requestId: accept[1] }) };
      const trip = /^\/api\/v1\/trips\/([A-Za-z0-9_-]{1,64})\/(arrived|start|finish)$/.exec(route);
      if (method === 'POST' && trip) {
        const action = trip[2] as 'arrived' | 'start' | 'finish';
        return { status: 200, body: await actions[action](uid, { ...body, tripId: trip[1] }) };
      }
      return { status: 404, body: { error: { code: 'not-found', message: 'Endpoint no disponible' } } };
    } catch (error) {
      const known = error instanceof ApplicationError;
      const code = known ? error.code : 'internal';
      return { status: statuses[code] ?? 500,
        body: { error: { code, message: known ? error.message : 'No se pudo completar la operación' } } };
    }
  };
}
