import type { TripPoint } from '../domain/trips.js';

export interface RouteResult {
  distanceKm: number;
  durationSeconds: number;
  geometry: string;
  provider: string;
}
export interface RoutingGateway {
  route(pickup: TripPoint, destination: TripPoint): Promise<RouteResult>;
}
