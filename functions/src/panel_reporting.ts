import * as useCases from './application/panel_reporting.js';
import { bindFirebase } from './infrastructure/firebase_store.js';
export const logFinanceExportFor=bindFirebase(useCases.logFinanceExportFor);
export const markAlertsSeenFor=bindFirebase(useCases.markAlertsSeenFor);
export const updatePricingAndNotifyFor=bindFirebase(useCases.updatePricingAndNotifyFor);
