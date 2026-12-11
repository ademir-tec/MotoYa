const fs=require('node:fs');
const path=require('node:path');
const {spawn,execFile}=require('node:child_process');
const {promisify}=require('node:util');
const os=require('node:os');
const {performance,monitorEventLoopDelay}=require('node:perf_hooks');
const {writeReport}=require('./levels-report.cjs');
const progressive=process.env.LOAD_PLAN==='niveles';
const {initializeApp}=require('firebase-admin/app');
const {getAuth}=require('firebase-admin/auth');
const {getFirestore,Timestamp}=require('firebase-admin/firestore');
const express=require('express');

const root=path.resolve(__dirname,'../../..');
const temp=path.join(root,'.codex-work/k6');
const evidenceRoot=path.join(root,'docs/sprint-02/evidencias');
const output=path.join(evidenceRoot,'ejecuciones-k6',new Date().toISOString().replace(/[:.]/g,'-'));
const {freeMemoryBytes,assertStartMemory}=require('./resources.cjs');
const k6=process.env.K6_BINARY || path.join(temp,'k6-v2.4.0-windows-amd64/k6.exe');
const count=2000;
const metadata={startedAt:new Date().toISOString(),target:'Local Express host of the exported Firebase HTTP function; real Auth/Firestore emulators, not managed Cloud Functions',accounts:count,cpuCount:os.cpus().length,totalMemoryGB:os.totalmem()/2**30,runs:[]};
let server;
async function parallel(items,limit,action){let next=0;await Promise.all(Array.from({length:limit},async()=>{while(next<items.length){const index=next++;await action(items[index],index);}}));}
async function runK6(name,smoke,peak=count){
 const stdout=fs.openSync(path.join(output,name+'.log'),'w');
 const summary=path.join(output,name+'.json');
 const child=spawn(k6,['run','--quiet','--summary-export',summary,path.join(__dirname,'requests.k6.js')],{
  env:{...process.env,BASE_URL:'http://127.0.0.1:8876',FIXTURES_FILE:path.join(temp,'identities.json'),MAX_VUS:String(smoke?10:peak),SMOKE:String(smoke),LOAD_PROFILE:progressive&&!smoke?'level':'original',K6_NO_USAGE_REPORT:'true',K6_NO_COLOR:'true'},
  stdio:['ignore',stdout,stdout],windowsHide:true,
 });
 const samples=[];let checking=false;let resourceAbort=false;
 const loop=monitorEventLoopDelay({resolution:20});loop.enable();
 let previousCpu=process.cpuUsage(),previousWall=performance.now(),previousHost=os.cpus();
 const monitor=setInterval(async()=>{
  if(checking)return;checking=true;
  try{
   const free=await freeMemoryBytes();
   const now=performance.now(),cpu=process.cpuUsage(),host=os.cpus();
   let idle=0,total=0;
   host.forEach((core,index)=>{const old=previousHost[index]?.times;if(!old)return;idle+=core.times.idle-old.idle;for(const key of Object.keys(core.times))total+=core.times[key]-old[key];});
   const apiCpuCorePercent=((cpu.user-previousCpu.user)+(cpu.system-previousCpu.system))/((now-previousWall)*1000)*100;
   const connections=await new Promise(resolve=>server.getConnections((error,count)=>resolve(error?null:count)));
   samples.push({at:new Date().toISOString(),freeMemoryGB:free/2**30,apiRssMB:process.memoryUsage().rss/2**20,
    hostCpuPercent:total?100*(1-idle/total):0,apiCpuCorePercent,connections,eventLoopMaxMs:loop.max/1e6});
   previousCpu=cpu;previousWall=now;previousHost=host;loop.reset();
   if(!resourceAbort&&free>0&&free<1024**3){resourceAbort=true;child.kill('SIGINT');console.log('Carga detenida: menos de 1 GB libre en el equipo');}
  }catch{}finally{checking=false;}
 },5000);
 const result=await new Promise((resolve,reject)=>{child.on('error',reject);child.on('exit',(code,signal)=>resolve({code,signal}));});
 clearInterval(monitor);loop.disable();fs.closeSync(stdout);
 metadata.runs.push({name,peak:smoke?10:peak,profile:progressive&&!smoke?'level':'original',...result,resourceAbort,samples,summaryAvailable:fs.existsSync(summary)});
 const effectiveCode=resourceAbort?2:(result.code??1);
 const complete=!resourceAbort&&[0,99].includes(result.code);
 const run=metadata.runs[metadata.runs.length-1];
 Object.assign(run,{effectiveCode,complete});
 if(complete){for(const ext of ['.json','.log']){const file=path.join(output,name+ext);if(fs.existsSync(file))fs.copyFileSync(file,path.join(evidenceRoot,name+ext));}}
 console.log(resourceAbort?name+': INTERRUMPIDA por memoria RAM insuficiente; no es una prueba completa':name+': terminado con código '+effectiveCode);
 return effectiveCode;
}
async function main(){
 if(process.env.GCLOUD_PROJECT!=='demo-motoya'||process.env.FIRESTORE_EMULATOR_HOST!=='127.0.0.1:8180'||process.env.FIREBASE_AUTH_EMULATOR_HOST!=='127.0.0.1:9299')throw Error('Solo permite los emuladores aislados de carga');
 if(!fs.existsSync(k6))throw Error('No se encontró k6');
 fs.mkdirSync(temp,{recursive:true});fs.mkdirSync(output,{recursive:true});
 await assertStartMemory();
 console.log('Evidencias de esta ejecución: '+output);
 const app=initializeApp({projectId:'demo-motoya'},'k6-seed');
 const db=getFirestore(app),auth=getAuth(app);
 const users=Array.from({length:count},(_,i)=>({uid:'k6-user-'+String(i+1).padStart(4,'0'),phoneNumber:'+'+String(51910000000+i)}));
 for(let start=0;start<count;start+=1000){const imported=await auth.importUsers(users.slice(start,start+1000));if(imported.failureCount)throw Error('No se pudieron importar todas las cuentas');}
 const expiresAt=Timestamp.fromMillis(Date.now()+30*60_000);
 for(let start=0;start<count;start+=100){const batch=db.batch();for(const user of users.slice(start,start+100)){const requestId='k6-request-'+user.uid.slice(-4);batch.set(db.doc('users/'+user.uid),{name:'Pasajero de carga',status:'active',activeRequestId:requestId});batch.set(db.doc('requests/'+requestId),{passengerId:user.uid,status:'searching',expiresAt});batch.set(db.doc(`requests/${requestId}/offers/k6-driver`),{driverId:'k6-driver',driverName:'Conductor de prueba',price:4.5,etaMinutes:4});}await batch.commit();}
const identities=[];
 await parallel(users,16,async(user,index)=>{
  const custom=await auth.createCustomToken(user.uid);
  const response=await fetch('http://127.0.0.1:9299/identitytoolkit.googleapis.com/v1/accounts:signInWithCustomToken?key=local-only',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({token:custom,returnSecureToken:true})});
  const value=await response.json();if(!value.idToken)throw Error('Falló una sesión del emulador');
  identities[index]={token:value.idToken,requestId:'k6-request-'+user.uid.slice(-4)};
 });
 fs.writeFileSync(path.join(temp,'identities.json'),JSON.stringify(identities));
 process.env.FUNCTIONS_EMULATOR='true';
 const {api}=require('../../lib/presentation/firebase_endpoints.js');
 const host=express();host.use(express.json({limit:'100kb'}));host.use(api);
 server=await new Promise(resolve=>{const current=host.listen(8876,'127.0.0.1',()=>resolve(current));});
 const check=await fetch('http://127.0.0.1:8876/api/v1/requests/'+identities[0].requestId+'/offers',{headers:{Authorization:'Bearer '+identities[0].token}});
 if(check.status!==200)throw Error('La API local no superó la comprobación inicial: '+check.status);
 console.log('2.000 cuentas preparadas; API real comprobada en localhost');
 const smoke=await runK6('k6-smoke-10',true);
 if(smoke!==0)throw Error('La prueba pequeña falló; se conserva su evidencia y no se inicia la carga mayor');
 if(progressive){
  let exit=0;
  for(const peak of [100,500,1000,2000]){
   console.log('Midiendo nivel '+peak+': 20 s subida, 40 s estables y 10 s bajada');
   const result=await runK6('k6-nivel-'+peak,false,peak);
   writeReport(output,metadata.runs);
   if(result!==0&&result!==99){metadata.error='Nivel '+peak+' incompleto, código '+result;process.exitCode=result;return;}
   if(result===99)exit=99;
   if(peak!==2000)await new Promise(resolve=>setTimeout(resolve,10000));
  }
  process.exitCode=exit;return;
 }
 console.log('Iniciando carga progresiva hasta 2.000 usuarios virtuales');
 const stress=await runK6('k6-2000',false);
 if(stress===2){metadata.error='Carga interrumpida por RAM insuficiente. Libera memoria y repite; esta ejecución no valida 2000 usuarios.';console.error(metadata.error);process.exitCode=2;return;}
 if(stress!==0&&stress!==99)throw Error('La carga terminó de forma inesperada: '+stress);
 process.exitCode=stress;
}
main().catch(error=>{metadata.error=error.message;process.exitCode=1;console.error(error.message);}).finally(async()=>{
 metadata.loadPlan=progressive?'niveles':'original';
 metadata.finishedAt=new Date().toISOString();fs.mkdirSync(output,{recursive:true});fs.writeFileSync(path.join(output,'k6-entorno.json'),JSON.stringify(metadata,null,2)+'\n');
 fs.writeFileSync(path.join(evidenceRoot,'k6-ultima-ejecucion.json'),JSON.stringify({...metadata,evidenceDirectory:path.relative(evidenceRoot,output)},null,2)+'\n');
 if(metadata.runs.some(run=>run.name==='k6-2000'&&run.complete))fs.copyFileSync(path.join(output,'k6-entorno.json'),path.join(evidenceRoot,'k6-entorno.json'));
 console.log('Registro guardado: '+output);
 // Tokens are ephemeral, emulator-only and never included in the evidence.
 const tokens=path.join(temp,'identities.json');if(fs.existsSync(tokens))fs.unlinkSync(tokens);
 if(server)await new Promise(resolve=>server.close(resolve));
 process.exit(process.exitCode??0);
});
