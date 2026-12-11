const http=require('node:http');
const fs=require('node:fs');
const path=require('node:path');
const {test,before:beforeAll,after:afterAll}=require('node:test');
const {expect}=require('expect');
const {initializeApp,deleteApp}=require('firebase-admin/app');
const {getAuth}=require('firebase-admin/auth');
const {getFirestore}=require('firebase-admin/firestore');
const {initializeTestEnvironment,assertFails}=require('@firebase/rules-unit-testing');
const {doc,setDoc,getDoc}=require('firebase/firestore');
const projectId='demo-motoya';
const base='http://127.0.0.1:5001/'+projectId+'/southamerica-west1/api';
const pickup={lat:-13.1588,lng:-74.2243,name:'Plaza'};
const destination={lat:-13.1497,lng:-74.2135,name:'Terminal'};
let app,db,auth,fixture,rules,ana,luis,bea;
let providerCalls=0;
const results=[];
const records=[];
function polyline(points){let last=[0,0],text='';for(const p of points){p.forEach((v,i)=>{const n=Math.round(v*1e6);let delta=n-last[i];last[i]=n;let code=delta<0?~(delta<<1):delta<<1;while(code>=32){text+=String.fromCharCode((32|(code&31))+63);code>>=5;}text+=String.fromCharCode(code+63);});}return text;}
async function api(route,token,body,method='POST'){
 const started=performance.now();const response=await fetch(base+route,{method,headers:{...(token?{Authorization:'Bearer '+token}:{}),'Content-Type':'application/json'},...(method==='GET'?{}:{body:JSON.stringify(body??{})})});
 const data=await response.json();results.push({method,path:route,status:response.status,ms:Math.round((performance.now()-started)*100)/100});return {status:response.status,data};
}
async function identity(uid,phone){try{await auth.getUser(uid);}catch{await auth.createUser({uid,phoneNumber:phone});}const custom=await auth.createCustomToken(uid);const response=await fetch('http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1/accounts:signInWithCustomToken?key=local-only',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({token:custom,returnSecureToken:true})});const data=await response.json();if(!data.idToken)throw Error('Emulator sign-in failed');return data.idToken;}
beforeAll(async()=>{
 if(process.env.GCLOUD_PROJECT!==projectId||!process.env.FIRESTORE_EMULATOR_HOST||!process.env.FIREBASE_AUTH_EMULATOR_HOST)throw Error('Solo se ejecuta con emuladores demo-motoya');
 fixture=http.createServer((req,res)=>{providerCalls++;res.setHeader('Content-Type','application/json');res.end(JSON.stringify({code:'Ok',routes:[{distance:2100,duration:420,geometry:polyline([[pickup.lat,pickup.lng],[destination.lat,destination.lng]])}]}));});
 await new Promise((resolve,reject)=>{fixture.once('error',reject);fixture.listen(8899,'127.0.0.1',resolve);});
 app=initializeApp({projectId},'sprint2-integration');db=getFirestore(app);auth=getAuth(app);
 [ana,luis,bea]=await Promise.all([identity('sprint2-ana','+51900000001'),identity('sprint2-luis','+51900000002'),identity('sprint2-bea','+51900000003')]);
 await db.doc('users/sprint2-ana').set({status:'active',name:'Ana Demo'});
 await db.doc('users/sprint2-bea').set({status:'active',name:'Bea Demo'});
 await db.doc('drivers/sprint2-luis').set({status:'approved',name:'Luis Demo',balance:10,plate:'1234-AB',rank:'Bronce',trips:1});
 rules=await initializeTestEnvironment({projectId,firestore:{host:'127.0.0.1',port:8080,rules:fs.readFileSync(path.join(__dirname,'../../../firestore.rules'),'utf8')}});
});
afterAll(async()=>{
 const sorted=results.map(x=>x.ms).sort((a,b)=>a-b);
 const quantile=p=>sorted.length?sorted[Math.min(sorted.length-1,Math.ceil(sorted.length*p)-1)]:null;
 const report={environment:'Firebase Auth/Firestore/Functions emulators; deterministic local OSRM fixture, not street routing',recordedAt:new Date().toISOString(),requests:results.length,p50Ms:quantile(.5),p95Ms:quantile(.95),providerCalls,results};
 const output=path.join(__dirname,'../../../docs/sprint-02/evidencias');fs.mkdirSync(output,{recursive:true});fs.writeFileSync(path.join(output,'integracion-http.json'),JSON.stringify(report,null,2)+'\n');
 if(rules)await rules.cleanup();
 if(db){for(const ref of records)await db.recursiveDelete(ref);await db.recursiveDelete(db.doc('users/sprint2-ana'));await db.recursiveDelete(db.doc('users/sprint2-bea'));await db.recursiveDelete(db.doc('drivers/sprint2-luis'));}
 if(fixture)await new Promise(resolve=>fixture.close(resolve));if(app)await deleteApp(app);
});
test('Swagger and OpenAPI are served by the real HTTP function',async()=>{for(const route of ['/docs','/docs/swagger-ui.css','/openapi.json']){const response=await fetch(base+route);expect(response.status).toBe(200);}expect((await fetch(base+'/openapi.json').then(r=>r.json())).openapi).toBe('3.0.3');});
test('HTTP requires verified identity',async()=>{expect((await api('/api/v1/quotes',null,{pickup,destination})).status).toBe(401);expect((await api('/api/v1/quotes','invalid',{pickup,destination})).status).toBe(401);});
test('real Firestore rules deny direct quote writes and reads',async()=>{const client=rules.authenticatedContext('sprint2-ana').firestore();await assertFails(setDoc(doc(client,'quotes/tampered'),{km:.01}));await assertFails(getDoc(doc(client,'quotes/tampered')));});
test('REST trip: server quote, ownership, concurrent request and finish, single debit',async()=>{
 const q=await api('/api/v1/quotes',ana,{pickup,destination,km:.01});expect(q.status).toBe(201);expect(q.data.distanceKm).toBe(2.1);records.push(db.doc('quotes/'+q.data.quoteId));
 const other=await api('/api/v1/requests',bea,{quoteId:q.data.quoteId,offer:q.data.recommended,payment:'cash'});expect(other.status).toBe(404);
 const create=()=>api('/api/v1/requests',ana,{quoteId:q.data.quoteId,offer:q.data.recommended,payment:'cash',km:.01,pickupName:'Plaza Mayor',destinationName:'Terminal'});
 const attempts=await Promise.all([create(),create()]);expect(attempts.map(x=>x.status).sort()).toEqual([201,409]);const request=attempts.find(x=>x.status===201);const id=request.data.requestId;records.push(db.doc('requests/'+id));
 expect((await db.doc('requests/'+id).get()).get('km')).toBe(2.1);
 expect((await api('/api/v1/requests/'+id+'/offers',luis,{position:pickup,etaMinutes:4})).status).toBe(200);
 expect((await api('/api/v1/requests/'+id+'/offers',ana,null,'GET')).data.offers).toHaveLength(1);
 for(let batch=0;batch<5;batch++){
   const polling=await Promise.all(Array.from({length:5},()=>api('/api/v1/requests/'+id+'/offers',ana,null,'GET')));
   expect(polling.every(r=>r.status===200)).toBe(true);
 }
 expect((await api('/api/v1/requests/'+id+'/offers',bea,null,'GET')).status).toBe(404);
 const accepted=await api('/api/v1/requests/'+id+'/accept',ana,{driverId:'sprint2-luis'});expect(accepted.status).toBe(200);expect(accepted.data.pin).toMatch(/^\d{4}$/);const tripId=accepted.data.tripId;records.push(db.doc('trips/'+tripId));
 expect((await api('/api/v1/trips/'+tripId+'/arrived',luis,{position:pickup})).status).toBe(200);
 expect((await api('/api/v1/trips/'+tripId+'/start',luis,{position:pickup,pin:accepted.data.pin})).data.result).toBe('started');
 const finishes=await Promise.all([1,2].map(()=>api('/api/v1/trips/'+tripId+'/finish',luis,{position:destination})));expect(finishes.map(x=>x.status).sort()).toEqual([200,409]);
 expect((await db.doc('drivers/sprint2-luis').get()).get('balance')).toBe(9.3);
 const moves=await db.collection('walletMoves').where('tripId','==',tripId).get();expect(moves.size).toBe(1);records.push(...moves.docs.map(d=>d.ref));
 expect((await db.doc('trips/'+tripId+'/private/pin').get()).exists).toBe(false);
});
