import { Instant as Timestamp } from '../domain/values.js';
import { type DocumentStore as Firestore, type NotificationSender } from './ports.js';
import { ApplicationError as HttpsError } from '../domain/errors.js';
import { type TripNotice } from '../domain/push.js';

/** The phone where the caller gets their notices; the latest one wins. */
export async function registerPushTokenFor(
  db: Firestore,
  uid: string,
  data: Record<string, unknown>,
  now = Date.now(),
): Promise<{ ok: true }> {
  const token = typeof data.token === 'string' ? data.token.trim() : '';
  if (token.length < 20 || token.length > 4096 || /\s/.test(token)) {
    throw new HttpsError('invalid-argument', 'El aviso del celular no es válido');
  }
  await db.doc(`pushTokens/${uid}`).set({ token, updatedAt: Timestamp.fromMillis(now) });
  return { ok: true };
}

/** Sends [notice] to [uid]'s phone, if it has one; a dead token is erased. */
export async function sendNotice(db: Firestore, uid: string, notice: TripNotice, tripId: string, sender: NotificationSender): Promise<void> {
  const ref = db.doc(`pushTokens/${uid}`);
  const token = (await ref.get()).get('token');
  if (typeof token !== 'string') return;
  try {
    await sender.send({
      token,
      notification: { title: notice.title, body: notice.body },
      data: { tripId },
      android: {
        priority: 'high',
        notification: { channelId: 'trip', tag: notice.tag, color: '#D9480F', icon: 'ic_stat_motoya' },
      },
    });
  } catch (e) {
    const code = (e as { code?: string }).code ?? '';
    if (code === 'messaging/registration-token-not-registered' || code === 'messaging/invalid-argument') {
      await ref.delete();
      return;
    }
    // A notice is a courtesy: the trip goes on without it.
    console.warn('Trip notice not sent', code || e);
  }
}
