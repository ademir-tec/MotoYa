// Firebase boundary; business implementation lives in clean layers.
import * as useCases from './application/pricing.js';
import { bindFirebase } from './infrastructure/firebase_store.js';
export { type Pricing } from './domain/pricing.js';
export { defaultPricing } from './domain/pricing.js';
export { pricingProblem } from './domain/pricing.js';
export { launchWindow } from './domain/pricing.js';
export const updatePricingFor = bindFirebase(useCases.updatePricingFor);
