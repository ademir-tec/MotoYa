import type { Auth } from 'firebase-admin/auth';
import type { Firestore } from 'firebase-admin/firestore';
import { ApplicationError } from '../domain/errors.js';
import { createQuoteFor } from '../application/quotes.js';
import { acceptRideOfferFor, createQuotedRequestFor, finishTripFor, markArrivedFor, sendRideOfferFor, startTripFor } from '../application/trips.js';
import { FirebaseDocumentStore } from '../infrastructure/firebase_store.js';
import { CachedRoutingGateway, HttpRoutingGateway } from '../infrastructure/http_routing.js';
import { createRestRouter } from './rest_router.js';

export function sprint2Services(raw: Firestore, auth: Auth) {
  const db = new FirebaseDocumentStore(raw);
  const routing = new CachedRoutingGateway(new HttpRoutingGateway(process.env.ROUTING_URL ?? '', fetch, process.env.FUNCTIONS_EMULATOR === 'true'));
  const quote = (uid: string, body: Record<string, unknown>) => createQuoteFor(db, routing, uid, body);
  const request = (uid: string, body: Record<string, unknown>) => createQuotedRequestFor(db, uid, body);
  const rest = createRestRouter({ quote, request,
    async offers(uid, requestId) {
      const ref = db.doc(`requests/${requestId}`);
      const snapshot = await ref.get();
      if (!snapshot.exists || snapshot.get('passengerId') !== uid) throw new ApplicationError('not-found', 'Esa solicitud no existe');
      const found = await ref.collection('offers').limit(50).get();
      return { offers: found.docs.map(doc => ({ id: doc.id, ...doc.data() })) };
    },
    async accept(uid, data) {
      const result = await acceptRideOfferFor(db, uid, data);
      const pin = await db.doc(`trips/${result.tripId}/private/pin`).get();
      return { ...result, pin: pin.get('pin') };
    },
    sendOffer: (uid, data) => sendRideOfferFor(db, uid, data),
    arrived: (uid, data) => markArrivedFor(db, uid, data),
    start: (uid, data) => startTripFor(db, uid, data),
    finish: (uid, data) => finishTripFor(db, uid, data),
  }, async token => {
    const decoded = await auth.verifyIdToken(token, true);
    return { uid: decoded.uid, phone: decoded.phone_number };
  });
  return { quote, request, rest };
}
