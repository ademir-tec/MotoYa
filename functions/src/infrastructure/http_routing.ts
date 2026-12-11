import { ApplicationError } from '../domain/errors.js';
import type { TripPoint } from '../domain/trips.js';
import type { RouteResult, RoutingGateway } from '../application/routing_port.js';

/** Only route geometry is cached. Prices, quotes, identity and balances never are. */
export class CachedRoutingGateway implements RoutingGateway {
  private readonly cache = new Map<string, { value: RouteResult; expiresAt: number }>();
  private readonly pending = new Map<string, Promise<RouteResult>>();
  constructor(private readonly inner: RoutingGateway, private readonly ttlMs = 60_000,
    private readonly capacity = 200, private readonly clock = Date.now) {}
  async route(a: TripPoint, b: TripPoint): Promise<RouteResult> {
    const key = JSON.stringify([a.lat, a.lng, b.lat, b.lng]);
    const hit = this.cache.get(key);
    if (hit && hit.expiresAt > this.clock()) return { ...hit.value };
    this.cache.delete(key);
    const pending = this.pending.get(key);
    if (pending) return { ...await pending };
    const request = this.inner.route(a, b);
    // Bound concurrent bookkeeping too; distinct routes still reach the provider.
    const tracked = this.capacity > 0 && this.ttlMs > 0 && this.pending.size < this.capacity;
    if (tracked) this.pending.set(key, request);
    try {
      const result = await request;
      if (this.capacity > 0 && this.ttlMs > 0) {
        if (this.cache.size >= this.capacity) this.cache.delete(this.cache.keys().next().value!);
        this.cache.set(key, { value: { ...result }, expiresAt: this.clock() + this.ttlMs });
      }
      return { ...result };
    } finally {
      if (tracked) this.pending.delete(key);
    }
  }
}

/** OSRM-compatible service. No public demo provider is selected implicitly. */
export class HttpRoutingGateway implements RoutingGateway {
  constructor(private readonly baseUrl: string, private readonly request: typeof fetch = fetch,
    private readonly allowLocal = false) {}
  async route(a: TripPoint, b: TripPoint): Promise<RouteResult> {
    let base: URL;
    try { base = new URL(this.baseUrl); } catch {
      throw new ApplicationError('failed-precondition', 'Configura ROUTING_URL para el proveedor de rutas');
    }
    const local = this.allowLocal && ['localhost', '127.0.0.1', '[::1]'].includes(base.hostname);
    if (base.username || base.password || (base.protocol !== 'https:' && !(local && base.protocol === 'http:'))) {
      throw new ApplicationError('failed-precondition', 'El proveedor de rutas debe utilizar HTTPS');
    }
    const url = new URL(`${base.href.replace(/\/$/, '')}/route/v1/driving/${a.lng},${a.lat};${b.lng},${b.lat}`);
    url.search = 'overview=full&geometries=polyline6';
    try {
      const response = await this.request(url, { signal: AbortSignal.timeout(8_000), redirect: 'error' });
      if (!response.ok) throw new Error('provider-status');
      const data = await response.json() as { code?: string; routes?: { distance?: number; duration?: number; geometry?: string }[] };
      const first = data.routes?.[0];
      if (data.code !== 'Ok' || !first || typeof first.distance !== 'number' || !Number.isFinite(first.distance)
        || first.distance <= 0 || typeof first.duration !== 'number' || !Number.isFinite(first.duration)
        || first.duration <= 0 || typeof first.geometry !== 'string' || first.geometry.length > 300_000) throw new Error('invalid-route');
      return { distanceKm: first.distance / 1000, durationSeconds: first.duration,
        geometry: first.geometry, provider: 'osrm-compatible' };
    } catch { throw new ApplicationError('unavailable', 'No se pudo obtener la ruta. Intenta nuevamente'); }
  }
}
