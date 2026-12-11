import type { DocumentStore } from './ports.js';
import { WriteTransform } from '../domain/values.js';
import type { Staff } from '../domain/staff.js';
import { audit } from './staff.js';
import { raiseAlert } from './mfa.js';
import { updatePricingFor } from './pricing.js';

export async function logFinanceExportFor(db: DocumentStore,staff: Staff,data: Record<string,unknown>): Promise<{ok:true}> {
 const period=typeof data.period==='string'?data.period.slice(0,60):'';
 await audit(db,staff,{action:'export_finance',targetType:'finance',targetId:period||'periodo'});
 if(staff.role!=='owner')await raiseAlert(db,'export',staff,`Exportó finanzas: ${period}`);
 return {ok:true};
}
export async function markAlertsSeenFor(db: DocumentStore): Promise<{count:number}> {
 return db.runTransaction(async tx=>{
  const unseen=await tx.get(db.collection('alerts').where('seen','==',false).limit(200));
  for(const alert of unseen.docs)tx.update(alert.ref,{seen:true,seenAt:WriteTransform.serverTimestamp()});
  return {count:unseen.size};
 });
}
export async function updatePricingAndNotifyFor(db: DocumentStore,staff: Staff,data: Parameters<typeof updatePricingFor>[2]) {
 const result=await updatePricingFor(db,staff,data);
 await raiseAlert(db,'pricing_change',staff,'Cambió tarifas, comisión o el mes de lanzamiento');
 return result;
}
