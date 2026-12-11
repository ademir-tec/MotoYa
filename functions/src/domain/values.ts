export type DocumentData = Record<string, any>;

/** Values owned by MotoYa, independent of a database SDK. */
export class Instant {
  constructor(readonly seconds: number, readonly nanoseconds: number) {}
  static fromMillis(ms: number): Instant {
    const seconds = Math.floor(ms / 1000);
    return new Instant(seconds, Math.round((ms - seconds * 1000) * 1e6));
  }
  static fromDate(date: Date): Instant { return Instant.fromMillis(date.getTime()); }
  static now(): Instant { return Instant.fromMillis(Date.now()); }
  toMillis(): number { return this.seconds * 1000 + this.nanoseconds / 1e6; }
  toDate(): Date { return new Date(this.toMillis()); }
}
export class Coordinates {
  constructor(readonly latitude: number, readonly longitude: number) {}
}
export class WriteTransform {
  private constructor(readonly kind: 'timestamp' | 'delete' | 'increment' | 'union', readonly values: unknown[] = []) {}
  static serverTimestamp(): WriteTransform { return new WriteTransform('timestamp'); }
  static delete(): WriteTransform { return new WriteTransform('delete'); }
  static increment(value: number): WriteTransform { return new WriteTransform('increment', [value]); }
  static arrayUnion(...values: unknown[]): WriteTransform { return new WriteTransform('union', values); }
}
