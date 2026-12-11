// Firebase boundary; business implementation lives in clean layers.
import * as useCases from './application/self_service.js';
import { bindFirebase } from './infrastructure/firebase_store.js';
export { phoneKey } from './domain/self_service.js';
export const deleteAccountFor = bindFirebase(useCases.deleteAccountFor);
export const markSuggestionReadFor = bindFirebase(useCases.markSuggestionReadFor);
export { suggestionTopics } from './domain/self_service.js';
export { problemTopics } from './domain/self_service.js';
export { feedbackPerDay } from './domain/self_service.js';
export const sendFeedbackFor = bindFirebase(useCases.sendFeedbackFor);
