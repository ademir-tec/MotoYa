// Firebase boundary; business implementation lives in clean layers.
import * as useCases from './application/expenses.js';
import { bindFirebase } from './infrastructure/firebase_store.js';
export { expenseCategories } from './domain/expenses.js';
export { type ExpenseCategory } from './domain/expenses.js';
export const addExpenseFor = bindFirebase(useCases.addExpenseFor);
export const deleteExpenseFor = bindFirebase(useCases.deleteExpenseFor);
