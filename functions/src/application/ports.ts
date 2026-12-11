import type { DocumentData } from '../domain/values.js';
export { Instant, Coordinates, WriteTransform, type DocumentData } from '../domain/values.js';
export interface StoredDocument {
  readonly id: string;
  readonly exists: boolean;
  readonly ref: DocumentHandle;
  data(): DocumentData | undefined;
  get(field: string): any;
}
export interface QueryResult { readonly docs: StoredDocument[]; readonly size: number; readonly empty: boolean; }
export interface DocumentQuery {
  where(field: string, op: string, value: unknown): DocumentQuery;
  orderBy(field: string, direction?: 'asc' | 'desc'): DocumentQuery;
  limit(count: number): DocumentQuery;
  get(): Promise<QueryResult>;
  count(): { get(): Promise<{ data(): { count: number } }> };
}
export interface DocumentHandle {
  readonly id: string;
  readonly path: string;
  get(): Promise<StoredDocument>;
  set(data: DocumentData, options?: { merge: boolean }): Promise<unknown>;
  update(data: DocumentData): Promise<unknown>;
  delete(): Promise<unknown>;
  collection(path: string): DocumentCollection;
}
export interface DocumentCollection extends DocumentQuery {
  doc(id?: string): DocumentHandle;
  add(data: DocumentData): Promise<DocumentHandle>;
}
export interface UnitOfWork {
  get(target: DocumentHandle): Promise<StoredDocument>;
  get(target: DocumentQuery): Promise<QueryResult>;
  set(target: DocumentHandle, data: DocumentData, options?: { merge: boolean }): UnitOfWork;
  update(target: DocumentHandle, data: DocumentData): UnitOfWork;
  delete(target: DocumentHandle): UnitOfWork;
}
export interface DocumentStore {
  doc(path: string): DocumentHandle;
  collection(path: string): DocumentCollection;
  runTransaction<T>(operation: (transaction: UnitOfWork) => Promise<T>): Promise<T>;
  recursiveDelete(target: DocumentHandle): Promise<unknown>;
}
export interface IdentityDirectory {
  createUser(data: { email: string; emailVerified: boolean; displayName: string; password: string }): Promise<{ uid: string }>;
  updateUser(uid: string, data: { disabled: boolean }): Promise<unknown>;
  deleteUser(uid: string): Promise<unknown>;
  setCustomUserClaims(uid: string, claims: Record<string, unknown>): Promise<void>;
  revokeRefreshTokens(uid: string): Promise<void>;
  generatePasswordResetLink(email: string): Promise<string>;
}
export interface FileStorage {
  file(path: string): {
    exists(): Promise<[boolean]>;
    download(): Promise<[Buffer]>;
    getMetadata(): Promise<[{ updated?: string; timeCreated?: string; contentType?: string; [key: string]: unknown }, ...unknown[]]>;
    getSignedUrl(options: { action: 'read'; expires: number }): Promise<[string]>;
  };
  deleteFiles(options: { prefix: string }): Promise<unknown>;
}
export interface NotificationSender { send(message: DocumentData): Promise<string>; }


