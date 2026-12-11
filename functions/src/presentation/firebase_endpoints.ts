import { logFinanceExportFor, markAlertsSeenFor, updatePricingAndNotifyFor } from '../panel_reporting.js';
import { initializeApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { getFirestore, type Firestore } from 'firebase-admin/firestore';
import { getStorage } from 'firebase-admin/storage';
import { setGlobalOptions } from 'firebase-functions/v2';
import { defineSecret, defineString } from 'firebase-functions/params';
import { onDocumentCreated, onDocumentUpdated } from 'firebase-functions/v2/firestore';
import { HttpsError, onCall, onRequest, type CallableRequest } from 'firebase-functions/v2/https';
import { ApplicationError } from '../domain/errors.js';
import { sprint2Services } from './sprint2_composition.js';
import { openApi, swaggerAsset, swaggerHtml } from './api_documentation.js';

import { adjustBalanceFor, revealDriverIdentityFor, revealPhoneFor, setAccountStatusFor } from '../accounts.js';
import { addCaseNoteFor, updateCaseFor } from '../cases.js';
import { addExpenseFor, deleteExpenseFor } from '../expenses.js';
import { mfaStartFor, mfaVerifyFor, stepUp } from '../mfa.js';
import { chatNotice, registerPushTokenFor, sendNotice, tripNotice } from '../push.js';
import { checkUsernameFor, saveProfileFor } from '../profile_store.js';
import { requestDriverChangeFor, reviewDriverChangeFor } from '../driver_changes.js';
import { handleMercadoPagoNotice, mercadoPagoApi, topUpWithYapeFor } from '../mercadopago.js';
import { requestTopUpFor } from '../wallet.js';
import { resubmitDriverDocumentsFor, submitDriverApplicationFor } from '../registration.js';
import { deleteAccountFor, markSuggestionReadFor, sendFeedbackFor } from '../self_service.js';
import { driverDocumentFor, reviewDriverFor, reviewTopUpFor, topUpScreenshotFor } from '../review.js';
import { staffCaller, type Role } from '../staff.js';
import { bootstrapOwnerFor, createStaffFor, setStaffActiveFor } from '../team.js';
import {
  acceptRideOfferFor,
  cancelRideRequestFor,
  cancelTripFor,
  finishTripFor,
  markArrivedFor,
  markNoShowFor,
  reviewTripFor,
  sendRideOfferFor,
  sendSosFor,
  setReviewHiddenFor,
  startTripFor,
  updateRideOfferFor,
} from '../trips.js';

initializeApp();

// Santiago, next to Firestore. The cap keeps a runaway client from
// running up the bill.
setGlobalOptions({ region: 'southamerica-west1', maxInstances: 10 });

const db = getFirestore();
const auth = getAuth();
const sprint2 = sprint2Services(db, auth);

function callableError(error: unknown): never {
  if (error instanceof ApplicationError) throw new HttpsError(error.code, error.message);
  throw error;
}

export const createRideQuote = onCall(async request => {
  const { uid } = verifiedCaller(request);
  try { return await sprint2.quote(uid, request.data ?? {}); } catch (error) { return callableError(error); }
});

/** REST transport shares the same use cases as the mobile callable API. */
export const api = onRequest({ maxInstances: 3, timeoutSeconds: 30 }, async (req, res) => {
  res.set('Cache-Control', 'no-store');
  res.set('X-Content-Type-Options', 'nosniff');
  if (req.method === 'GET') {
    if (req.path === '/openapi.json') { res.json(openApi); return; }
    if (req.path === '/docs' || req.path === '/docs/') { res.type('html').send(swaggerHtml(req.path.endsWith('/'))); return; }
    const asset = swaggerAsset(req.path);
    if (asset) { res.sendFile(asset); return; }
  }
  const result = await sprint2.rest({ method: req.method, path: req.path,
    authorization: req.get('authorization'), body: req.body });
  res.status(result.status).json(result.body);
});

/** The owner's panel email, set in functions/.env (never in Git). */
const ownerEmail = defineString('OWNER_EMAIL');

/** The caller, who must have verified a phone by SMS (RF-P01). */
function verifiedCaller(request: CallableRequest): { uid: string; phone: string } {
  const phone = request.auth?.token.phone_number;
  if (!request.auth || !phone) {
    throw new HttpsError('unauthenticated', 'Verifica tu celular para continuar');
  }
  return { uid: request.auth.uid, phone };
}

function text(value: unknown): string {
  return typeof value === 'string' ? value : '';
}

// ---------------------------------------------------------------- App

/** RN-75: whether an alias is free for the caller. */
export const checkUsername = onCall((request) => {
  const { uid } = verifiedCaller(request);
  return checkUsernameFor(db, uid, text(request.data?.username));
});

/** Saves the caller's name, alias and avatar (RN-73, RN-75). */
export const saveProfile = onCall((request) => {
  const { uid, phone } = verifiedCaller(request);
  return saveProfileFor(db, uid, phone, {
    name: text(request.data?.name),
    username: text(request.data?.username),
    avatarId: request.data?.avatarId,
    termsVersion: request.data?.termsVersion,
  });
});

/** RF-P32: deletes the caller's account and personal data. */
export const deleteAccount = onCall((request) => {
  const { uid, phone } = verifiedCaller(request);
  return deleteAccountFor(db, auth, getStorage().bucket(), uid, phone);
});

/** RN-66, RF-P20: a suggestion or a problem for support. */
export const sendFeedback = onCall((request) => {
  const { uid } = verifiedCaller(request);
  return sendFeedbackFor(db, uid, (request.data ?? {}) as Record<string, unknown>);
});

/** RF-C04: the driver sends the registration for support to review. */
export const submitDriverApplication = onCall((request) => {
  const { uid, phone } = verifiedCaller(request);
  return submitDriverApplicationFor(
    db,
    getStorage().bucket(),
    uid,
    phone,
    (request.data ?? {}) as Record<string, unknown>,
  );
});

/** RF-C05: the observed photos, taken again. */
export const resubmitDriverDocuments = onCall((request) => {
  const { uid } = verifiedCaller(request);
  return resubmitDriverDocumentsFor(db, getStorage().bucket(), uid);
});

/**
 * Mercado Pago's credentials, in Secret Manager (never in Git):
 * `firebase functions:secrets:set MP_ACCESS_TOKEN` and MP_WEBHOOK_SECRET.
 * On the emulators they come from functions/.secret.local; "none" means
 * not set up yet.
 */
const mpAccessToken = defineSecret('MP_ACCESS_TOKEN');
const mpWebhookSecret = defineSecret('MP_WEBHOOK_SECRET');

function mercadoPago() {
  const token = mpAccessToken.value();
  return token && token !== 'none' ? mercadoPagoApi(token) : null;
}

/** RF-C10 with Mercado Pago: Yape without leaving the app, credited at once. */
export const topUpWithYape = onCall({ secrets: [mpAccessToken] }, (request) => {
  const { uid } = verifiedCaller(request);
  return topUpWithYapeFor(db, mercadoPago(), uid, (request.data ?? {}) as Record<string, unknown>);
});

/** Mercado Pago's notices about those payments (set this URL in its panel). */
export const mercadoPagoWebhook = onRequest({ secrets: [mpAccessToken, mpWebhookSecret] }, async (req, res) => {
  const mp = mercadoPago();
  if (!mp || req.method !== 'POST') {
    res.status(mp ? 405 : 503).end();
    return;
  }
  const query = req.query as Record<string, string | undefined>;
  const body = (req.body ?? {}) as { type?: string; data?: { id?: string | number } };
  try {
    const status = await handleMercadoPagoNotice(db, mp, mpWebhookSecret.value(), {
      signature: req.get('x-signature') ?? undefined,
      requestId: req.get('x-request-id') ?? undefined,
      dataId: query['data.id'] ?? (body.data?.id != null ? String(body.data.id) : undefined),
      type: query.type ?? body.type,
    });
    res.status(status).end();
  } catch (e) {
    console.error('Mercado Pago notice failed', e);
    // Mercado Pago tries again later.
    res.status(500).end();
  }
});

/** RF-C10: a top-up paid by Yape or Plin, for support to confirm. */
export const requestTopUp = onCall((request) => {
  const { uid } = verifiedCaller(request);
  return requestTopUpFor(db, getStorage().bucket(), uid, (request.data ?? {}) as Record<string, unknown>);
});

/** RF-C25: an approved driver's new motorbike, SOAT, licence or helmet. */
export const requestDriverChange = onCall((request) => {
  const { uid } = verifiedCaller(request);
  return requestDriverChangeFor(db, getStorage().bucket(), uid, (request.data ?? {}) as Record<string, unknown>);
});

// -------------------------------------------------------------- Trips

type TripAction<T> = (
  db: Firestore,
  uid: string,
  data: Record<string, unknown>,
) => Promise<T>;

/** A step of a trip, by a person who verified their phone. */
function trip<T>(action: TripAction<T>) {
  return onCall((request) => {
    const { uid } = verifiedCaller(request);
    return action(db, uid, (request.data ?? {}) as Record<string, unknown>);
  });
}

// Passenger (RF-P05 to RF-P12).
export const createRideRequest = trip(async (_db, uid, data) => {
  try { return await sprint2.request(uid, data); } catch (error) { return callableError(error); }
});
export const updateRideOffer = trip(updateRideOfferFor);
export const cancelRideRequest = trip(cancelRideRequestFor);
export const acceptRideOffer = trip(acceptRideOfferFor);

// Driver (RF-C07 to RF-C14).
export const sendRideOffer = trip(sendRideOfferFor);
export const markArrived = trip(markArrivedFor);
export const startTrip = trip(startTripFor);
export const finishTrip = trip(finishTripFor);
export const markNoShow = trip(markNoShowFor);

// Either of the two.
export const cancelTrip = trip(cancelTripFor);
export const sendSos = trip(sendSosFor);
export const reviewTrip = trip(reviewTripFor);

// Notices on the passenger's phone with MotoYa in the background: the
// motorbike arrived, the trip ended.
export const registerPushToken = trip(registerPushTokenFor);
export const notifyTripChange = onDocumentUpdated('trips/{tripId}', async (event) => {
  const before = event.data?.before.data();
  const after = event.data?.after.data();
  if (!before || !after || typeof after.passengerId !== 'string') return;
  const notice = tripNotice(event.params.tripId, before, after);
  if (notice) await sendNotice(db, after.passengerId, notice, event.params.tripId);
});
export const notifyTripMessage = onDocumentCreated('trips/{tripId}/messages/{messageId}', async (event) => {
  const message = event.data?.data();
  if (!message) return;
  const trip = (await db.doc(`trips/${event.params.tripId}`).get()).data();
  if (!trip || typeof trip.passengerId !== 'string') return;
  const notice = chatNotice(event.params.tripId, trip, message);
  if (notice) await sendNotice(db, trip.passengerId, notice, event.params.tripId);
});

// -------------------------------------------------------------- Panel

const support: readonly Role[] = ['agent', 'admin', 'owner'];
const managers: readonly Role[] = ['admin', 'owner'];

type PanelAction<T> = (
  staff: Awaited<ReturnType<typeof staffCaller>>,
  data: Record<string, unknown>,
  request: CallableRequest,
) => Promise<T>;

interface PanelOptions {
  /** Actions that ask for the authenticator code again (10.1). */
  stepUp?: boolean | ((data: Record<string, unknown>) => boolean);
  /** Only the second-factor functions themselves skip it. */
  secondFactor?: boolean;
}

/**
 * Section 11: with PANEL_APP_CHECK=true in functions/.env, the panel
 * functions only answer the real panel (App Check with reCAPTCHA
 * Enterprise). Off until the owner creates the reCAPTCHA key.
 */
const panelAppCheck = process.env.PANEL_APP_CHECK === 'true';

/**
 * A panel function: checks the caller's role and that this session
 * passed the second factor, asks the code again for sensitive actions,
 * then runs [action].
 */
function panel<T>(allowed: readonly Role[], action: PanelAction<T>, options: PanelOptions = {}) {
  return onCall({ enforceAppCheck: panelAppCheck }, async (request) => {
    const staff = await staffCaller(
      db,
      request.auth && {
        uid: request.auth.uid,
        role: request.auth.token.role,
        authTime: request.auth.token.auth_time,
      },
      allowed,
      { requireSecondFactor: options.secondFactor ?? true },
    );
    const data = (request.data ?? {}) as Record<string, unknown>;
    const sensitive = typeof options.stepUp === 'function' ? options.stepUp(data) : options.stepUp;
    if (sensitive) await stepUp(db, staff, data.otp);
    return action(staff, data, request);
  });
}

const everyone: readonly Role[] = ['agent', 'admin', 'owner', 'accountant'];

/** Section 10.1: the QR to scan the first time, or "already set up". */
export const mfaStart = panel(
  everyone,
  (staff, _data, request) => mfaStartFor(db, staff, request.auth?.token.email ?? ''),
  { secondFactor: false },
);

/** The code after the password: marks this session as verified. */
export const mfaVerify = panel(
  everyone,
  (staff, data, request) => mfaVerifyFor(db, staff, request.auth!.token.auth_time, data),
  { secondFactor: false },
);

/** RF-S34: exporting finance data asks the code and reaches the owner. */
export const logExport = panel(
  ['owner', 'accountant'],
  (staff,data)=>logFinanceExportFor(db,staff,data),
  { stepUp: true },
);

/** The first sign-in of the owner gives the account its role. */
export const bootstrapOwner = onCall({ enforceAppCheck: panelAppCheck }, (request) => {
  if (!request.auth) throw new HttpsError('unauthenticated', 'Inicia sesión en el panel');
  return bootstrapOwnerFor(
    db,
    auth,
    { uid: request.auth.uid, email: request.auth.token.email },
    ownerEmail.value(),
  );
});

export const createStaff = panel(managers, (staff, data) => createStaffFor(db, auth, staff, data), {
  stepUp: true,
});
export const setStaffActive = panel(managers, (staff, data) => setStaffActiveFor(db, auth, staff, data), {
  stepUp: true,
});

export const reviewDriver = panel(support, (staff, data) => reviewDriverFor(db, staff, data));
export const reviewDriverChange = panel(support, (staff, data) => reviewDriverChangeFor(db, staff, data));
export const driverDocument = panel(support, (staff, data) =>
  driverDocumentFor(db, getStorage().bucket(), staff, data),
);
export const reviewTopUp = panel(support, (staff, data) => reviewTopUpFor(db, staff, data));
export const topUpScreenshot = panel(support, (staff, data) =>
  topUpScreenshotFor(db, getStorage().bucket(), staff, data),
);

// A ban (no end date) asks the code again; short suspensions do not.
export const setAccountStatus = panel(support, (staff, data) => setAccountStatusFor(db, staff, data), {
  stepUp: (data) => data.status === 'suspended' && data.days == null,
});
export const adjustBalance = panel(managers, (staff, data) => adjustBalanceFor(db, staff, data), {
  stepUp: true,
});
export const revealPhone = panel(support, (staff, data) => revealPhoneFor(db, staff, data));

export const updatePricing = panel(
  ['owner'],
  (staff,data)=>updatePricingAndNotifyFor(db,staff,data),
  { stepUp: true },
);

export const updateCase = panel(support, (staff, data) => updateCaseFor(db, staff, data));
export const addCaseNote = panel(support, (staff, data) => addCaseNoteFor(db, staff, data));
export const markSuggestionRead = panel(managers, (staff, data) => markSuggestionReadFor(db, staff, data));
export const setReviewHidden = panel(support, (staff, data) => setReviewHiddenFor(db, staff, data));
export const revealDriverIdentity = panel(support, (staff, data) => revealDriverIdentityFor(db, staff, data));
export const addExpense = panel(['owner'], (staff, data) => addExpenseFor(db, staff, data));
export const deleteExpense = panel(['owner'], (staff, data) => deleteExpenseFor(db, staff, data));

/** The owner has read the security alerts. */
export const markAlertsSeen = panel(['owner'], () => markAlertsSeenFor(db));
