import { FieldValue, GeoPoint, Timestamp, type Firestore, type Transaction, type DocumentReference, type DocumentSnapshot, type Query, type QuerySnapshot, type WhereFilterOp } from 'firebase-admin/firestore';
import { HttpsError } from 'firebase-functions/v2/https';
import { ApplicationError } from '../domain/errors.js';
import { Coordinates, Instant, WriteTransform, type DocumentData, type DocumentStore, type DocumentHandle, type DocumentCollection, type DocumentQuery, type StoredDocument, type QueryResult, type UnitOfWork } from '../application/ports.js';

function encode(value: any): any {
  if (value instanceof Instant) return new Timestamp(value.seconds, value.nanoseconds);
  if (value instanceof Coordinates) return new GeoPoint(value.latitude, value.longitude);
  if (value instanceof WriteTransform) {
    switch (value.kind) {
      case 'timestamp': return FieldValue.serverTimestamp();
      case 'delete': return FieldValue.delete();
      case 'increment': return FieldValue.increment(value.values[0] as number);
      case 'union': return FieldValue.arrayUnion(...value.values.map(encode));
    }
  }
  if (Array.isArray(value)) return value.map(encode);
  if (value != null && Object.getPrototypeOf(value) === Object.prototype) return Object.fromEntries(Object.entries(value).map(([k, v]) => [k, encode(v)]));
  return value;
}
function decode(value: any): any {
  if (value instanceof Timestamp) return new Instant(value.seconds, value.nanoseconds);
  if (value instanceof GeoPoint) return new Coordinates(value.latitude, value.longitude);
  if (Array.isArray(value)) return value.map(decode);
  if (value != null && Object.getPrototypeOf(value) === Object.prototype) return Object.fromEntries(Object.entries(value).map(([k, v]) => [k, decode(v)]));
  return value;
}
class FirebaseDocument implements DocumentHandle {
  constructor(readonly raw: DocumentReference) {}
  get id(): string { return this.raw.id; }
  get path(): string { return this.raw.path; }
  async get(): Promise<StoredDocument> { return new FirebaseRecord(await this.raw.get()); }
  set(data: DocumentData, options?: { merge: boolean }): Promise<unknown> { return options ? this.raw.set(encode(data), options) : this.raw.set(encode(data)); }
  update(data: DocumentData): Promise<unknown> { return this.raw.update(encode(data)); }
  delete(): Promise<unknown> { return this.raw.delete(); }
  collection(path: string): DocumentCollection { return new FirebaseCollection(this.raw.collection(path)); }
}
class FirebaseRecord implements StoredDocument {
  constructor(private readonly raw: DocumentSnapshot) {}
  get id(): string { return this.raw.id; }
  get exists(): boolean { return this.raw.exists; }
  get ref(): DocumentHandle { return new FirebaseDocument(this.raw.ref); }
  get(field: string): any { return decode(this.raw.get(field)); }
  data(): DocumentData | undefined { return decode(this.raw.data()); }
}
function result(raw: QuerySnapshot): QueryResult { return { docs: raw.docs.map(d => new FirebaseRecord(d)), size: raw.size, empty: raw.empty }; }
class FirebaseQuery implements DocumentQuery {
  constructor(readonly raw: Query) {}
  where(field: string, op: string, value: unknown): DocumentQuery { return new FirebaseQuery(this.raw.where(field, op as WhereFilterOp, encode(value))); }
  orderBy(field: string, direction?: 'asc' | 'desc'): DocumentQuery { return new FirebaseQuery(this.raw.orderBy(field, direction)); }
  limit(count: number): DocumentQuery { return new FirebaseQuery(this.raw.limit(count)); }
  async get(): Promise<QueryResult> { return result(await this.raw.get()); }
  count(): { get(): Promise<{ data(): { count: number } }> } { return this.raw.count(); }
}
class FirebaseCollection extends FirebaseQuery implements DocumentCollection {
  constructor(private readonly collection: FirebaseFirestore.CollectionReference) { super(collection); }
  doc(id?: string): DocumentHandle { return new FirebaseDocument(id == null ? this.collection.doc() : this.collection.doc(id)); }
  async add(data: DocumentData): Promise<DocumentHandle> { return new FirebaseDocument(await this.collection.add(encode(data))); }
}
class FirebaseUnitOfWork implements UnitOfWork {
  constructor(private readonly raw: Transaction) {}
  get(target: DocumentHandle): Promise<StoredDocument>;
  get(target: DocumentQuery): Promise<QueryResult>;
  async get(target: DocumentHandle | DocumentQuery): Promise<StoredDocument | QueryResult> {
    if (target instanceof FirebaseDocument) return new FirebaseRecord(await this.raw.get(target.raw));
    return result(await this.raw.get((target as FirebaseQuery).raw));
  }
  set(target: DocumentHandle, data: DocumentData, options?: { merge: boolean }): UnitOfWork {
    const ref = (target as FirebaseDocument).raw;
    if (options) this.raw.set(ref, encode(data), options); else this.raw.set(ref, encode(data));
    return this;
  }
  update(target: DocumentHandle, data: DocumentData): UnitOfWork { this.raw.update((target as FirebaseDocument).raw, encode(data)); return this; }
  delete(target: DocumentHandle): UnitOfWork { this.raw.delete((target as FirebaseDocument).raw); return this; }
}
export class FirebaseDocumentStore implements DocumentStore {
  constructor(private readonly raw: Firestore) {}
  doc(path: string): DocumentHandle { return new FirebaseDocument(this.raw.doc(path)); }
  collection(path: string): DocumentCollection { return new FirebaseCollection(this.raw.collection(path)); }
  runTransaction<T>(operation: (tx: UnitOfWork) => Promise<T>): Promise<T> { return this.raw.runTransaction(tx => operation(new FirebaseUnitOfWork(tx))); }
  recursiveDelete(target: DocumentHandle): Promise<unknown> { return this.raw.recursiveDelete((target as FirebaseDocument).raw); }
}
function translate(error: unknown): never {
  if (error instanceof ApplicationError) throw new HttpsError(error.code, error.message, error.details);
  throw error;
}
/** Compatibility boundary for existing Firebase endpoints and integration tests. */
export function bindFirebase<A extends unknown[], R>(operation: (store: DocumentStore, ...args: A) => R): (db: Firestore, ...args: A) => R {
  return (db, ...args) => {
    try {
      const value = operation(new FirebaseDocumentStore(db), ...args);
      return (value instanceof Promise ? value.catch(translate) : value) as R;
    } catch (error) { return translate(error); }
  };
}
