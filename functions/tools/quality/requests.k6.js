import http from 'k6/http';
import { check, sleep } from 'k6';
import { SharedArray } from 'k6/data';
import exec from 'k6/execution';
import { Counter, Rate, Trend } from 'k6/metrics';

const base = __ENV.BASE_URL || 'http://127.0.0.1:5001/demo-motoya/southamerica-west1/api';
if (!/^http:\/\/(localhost|127\.0\.0\.1)(:\d+)?(?:\/|$)/.test(base)) throw new Error('Solo permite localhost');
const peak = Number(__ENV.MAX_VUS || 25);
if (!Number.isInteger(peak) || peak < 1 || peak > 2000) throw new Error('MAX_VUS debe estar entre 1 y 2000');
const identities = new SharedArray('local identities', () => __ENV.FIXTURES_FILE
  ? JSON.parse(open(__ENV.FIXTURES_FILE)) : [{ token: __ENV.ID_TOKEN, requestId: __ENV.REQUEST_ID }]);
if (!identities.length || identities.some(i => !i.token || !/^[A-Za-z0-9_-]{1,64}$/.test(i.requestId || ''))) throw new Error('Identidades del emulador inválidas');
if (__ENV.FIXTURES_FILE && identities.length < peak) throw new Error('Faltan cuentas de prueba');
const smoke = __ENV.SMOKE === 'true';
const level = __ENV.LOAD_PROFILE === 'level' && !smoke;
const steadyRequests = new Counter('steady_requests');
const steadyErrors = new Counter('steady_errors');
const steadyTimeouts = new Counter('steady_timeouts');
const steadyFailed = new Rate('steady_http_failed');
const steadyChecks = new Rate('steady_checks');
const steadyHttp = new Trend('steady_http_ms', true);
const steadyTotal = new Trend('steady_total_ms', true);
const steadyBlocked = new Trend('steady_blocked_ms', true);
const steadyConnecting = new Trend('steady_connecting_ms', true);
const steadyWaiting = new Trend('steady_waiting_ms', true);

export const options = {
  scenarios: { offers: { executor: 'ramping-vus', startVUs: 0,
    stages: smoke ? [{ duration: '5s', target: Math.min(10, peak) }, { duration: '5s', target: Math.min(10, peak) }, { duration: '5s', target: 0 }]
    : level ? [{ duration: '20s', target: peak }, { duration: '40s', target: peak }, { duration: '10s', target: 0 }]
    : [{ duration: '10s', target: 1 }, { duration: '10s', target: Math.min(10, peak) },
      { duration: '10s', target: Math.min(25, peak) }, { duration: '10s', target: Math.min(100, peak) },
      { duration: '15s', target: Math.min(500, peak) }, { duration: '15s', target: Math.min(1000, peak) },
      { duration: '20s', target: peak }, { duration: '20s', target: peak }, { duration: '10s', target: 0 }],
    gracefulRampDown: '5s', gracefulStop: '10s' } },
  discardResponseBodies: false,
  systemTags: ['status', 'method', 'name', 'scenario', 'expected_response'],
  thresholds: level ? {
    http_req_failed: ['rate<0.01'], http_req_duration: ['p(95)<1500'], checks: ['rate>0.99'],
    steady_requests: ['count>0'], steady_http_failed: ['rate<0.01'],
    steady_http_ms: ['p(95)<1500'], steady_checks: ['rate>0.99'],
  } : { http_req_failed: ['rate<0.01'], http_req_duration: ['p(95)<1500'], checks: ['rate>0.99'] },
};
export default function () {
  const identity = identities[(__VU - 1) % identities.length];
  const elapsed = (Date.now() - exec.scenario.startTime) / 1000;
  const steady = level && elapsed >= 20 && elapsed < 60;
  const tags = { name: 'listOwnOffers', level: String(peak), phase: steady ? 'steady' : 'ramp' };
  const start = Date.now();
  const response = http.get(`${base}/api/v1/requests/${identity.requestId}/offers`, {
    headers: { Authorization: `Bearer ${identity.token}` }, timeout: '10s', tags,
  });
  const total = Date.now() - start;
  let valid = false;
  try { valid = response.status === 200 && response.json('offers').length === 1; } catch (_) { /* The check records an invalid body. */ }
  check(response, { 'ofertas propias: HTTP 200 y una oferta': () => valid }, tags);
  if (steady) {
    const failed = response.status < 200 || response.status >= 400;
    steadyRequests.add(1); steadyErrors.add(failed ? 1 : 0);
    steadyTimeouts.add(/timeout/i.test(response.error || '') ? 1 : 0);
    steadyFailed.add(failed); steadyChecks.add(valid);
    steadyHttp.add(response.timings.duration); steadyTotal.add(total);
    steadyBlocked.add(response.timings.blocked); steadyConnecting.add(response.timings.connecting);
    steadyWaiting.add(response.timings.waiting);
  }
  sleep(1);
}
