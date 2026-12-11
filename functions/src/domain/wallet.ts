

// RF-C10: a driver asks for a top-up after paying MotoYa by Yape or Plin.
// It waits for support, who checks the bank statement and confirms it in
// the panel (reviewTopUp); only then does the balance grow (RN-17).

/** RN-15: the smallest top-up. */
export const minTopUp = 10;

/** Enough for weeks of commissions; more is almost surely a typo. */
export const maxTopUp = 500;

/** A driver waits for these before sending more. */
export const maxPendingTopUps = 3;

/** The payment screenshot, each request under its own name. */
export const topUpScreenshotPath = (uid: string, requestId: string) => `topUps/${uid}/${requestId}.jpg`;
