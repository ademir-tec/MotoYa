const {MemoryStore}=require('./memory_store.cjs');
const {Instant}=require('../../lib/domain/values.js');
const {createQuoteFor}=require('../../lib/application/quotes.js');
const {createQuotedRequestFor,sendRideOfferFor,acceptRideOfferFor,markArrivedFor,startTripFor,finishTripFor}=require('../../lib/application/trips.js');
const now=Date.UTC(2026,10,26,15);
const pickup={lat:-13.1588,lng:-74.2243,name:'Plaza'};
const destination={lat:-13.1497,lng:-74.2135,name:'Terminal'};
let db,requestId,tripId;
beforeEach(async()=>{
 db=new MemoryStore();await db.doc('users/ana').set({status:'active',name:'Ana'});
 await db.doc('drivers/luis').set({status:'approved',name:'Luis Quispe',balance:10,plate:'1234-AB',rank:'Bronce',trips:1});
 const q=await createQuoteFor(db,{route:async()=>({distanceKm:2.1,durationSeconds:420,geometry:'encoded',provider:'test'})},'ana',{pickup,destination},now);
 ({requestId}=await createQuotedRequestFor(db,'ana',{quoteId:q.quoteId,offer:q.recommended,payment:'cash'},now));
});
const offer=()=>sendRideOfferFor(db,'luis',{requestId,position:pickup,etaMinutes:4},now);
async function matched(){await offer();({tripId}=await acceptRideOfferFor(db,'ana',{requestId,driverId:'luis'},now));}
async function arrived(){await matched();await markArrivedFor(db,'luis',{tripId,position:pickup},now);}
async function started(){await arrived();const pin=(await db.doc(`trips/${tripId}/private/pin`).get()).get('pin');await startTripFor(db,'luis',{tripId,position:pickup,pin},now+60_000);}
test('full trip preserves fare, deletes PIN and debits commission once',async()=>{
 await started();const result=await finishTripFor(db,'luis',{tripId,position:destination},now+480_000);
 expect(result).toMatchObject({total:4.5,commission:.7,balance:9.3});
 expect((await db.doc(`trips/${tripId}/private/pin`).get()).exists).toBe(false);
 await expect(finishTripFor(db,'luis',{tripId,position:destination},now+490_000)).rejects.toMatchObject({code:'failed-precondition'});
 expect((await db.doc('drivers/luis').get()).get('balance')).toBe(9.3);
 expect([...db.records.keys()].filter(k=>k.startsWith('walletMoves/'))).toHaveLength(1);
});
test('three wrong PINs lock trip without starting it',async()=>{await arrived();const pin=(await db.doc(`trips/${tripId}/private/pin`).get()).get('pin');const wrong=pin==='0000'?'0001':'0000';
 for(let i=0;i<3;i++){const result=await startTripFor(db,'luis',{tripId,position:pickup,pin:wrong},now);expect(result.result).toBe(i===2?'locked':'wrong');}
 expect((await startTripFor(db,'luis',{tripId,position:pickup,pin},now)).result).toBe('locked');
 expect((await db.doc(`trips/${tripId}`).get()).get('status')).toBe('arrived');
});
test('driver cannot arrive farther than 100 meters',async()=>{await matched();await expect(markArrivedFor(db,'luis',{tripId,position:destination},now)).rejects.toMatchObject({code:'failed-precondition'});});
test('passenger cannot invoke driver actions',async()=>{await matched();await expect(markArrivedFor(db,'ana',{tripId,position:pickup},now)).rejects.toMatchObject({code:'not-found'});});
test('driver with insufficient balance cannot offer',async()=>{await db.doc('drivers/luis').update({balance:0});await expect(offer()).rejects.toMatchObject({code:'failed-precondition'});});
test('unapproved driver cannot offer',async()=>{await db.doc('drivers/luis').update({status:'pending'});await expect(offer()).rejects.toMatchObject({code:'permission-denied'});});
test('expired document stops offer',async()=>{await db.doc('drivers/luis').update({soatExpires:Instant.fromMillis(now-1)});await expect(offer()).rejects.toMatchObject({code:'failed-precondition'});});
test('parallel finish attempts result in one commission in test double',async()=>{await started();const results=await Promise.allSettled([1,2].map(()=>finishTripFor(db,'luis',{tripId,position:destination},now+480_000)));expect(results.filter(x=>x.status==='fulfilled')).toHaveLength(1);expect([...db.records.keys()].filter(k=>k.startsWith('walletMoves/'))).toHaveLength(1);});
