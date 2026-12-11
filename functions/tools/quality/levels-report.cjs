const fs=require('node:fs');
const path=require('node:path');
function summarize(run,metrics){
 const measured=run.complete===true&&!run.resourceAbort&&Number(metrics?.steady_requests?.count)>0;
 if(!measured)return {users:run.peak,name:run.name,complete:false,code:run.effectiveCode??run.code};
 const p95=metrics.steady_http_ms?.['p(95)'];
 const error=metrics.steady_http_failed?.value;
 const checks=metrics.steady_checks?.value;
 if(![p95,error,checks].every(Number.isFinite))return {users:run.peak,name:run.name,complete:false,reason:'Faltan métricas estables'};
 const samples=run.samples||[];
 const max=key=>samples.length?Math.max(...samples.map(s=>s[key]).filter(Number.isFinite)):null;
 const min=key=>samples.length?Math.min(...samples.map(s=>s[key]).filter(Number.isFinite)):null;
 return {users:run.peak,usersObserved:metrics.vus?.max,name:run.name,complete:true,code:run.code,
   requests:metrics.steady_requests.count,errors:metrics.steady_errors.count,timeouts:metrics.steady_timeouts.count,
   errorsPercent:error*100,checksPercent:checks*100,p95HttpMs:p95,p95TotalMs:metrics.steady_total_ms?.['p(95)'],
   p95BlockedMs:metrics.steady_blocked_ms?.['p(95)'],p95ConnectingMs:metrics.steady_connecting_ms?.['p(95)'],
   allPhaseRequests:metrics.http_reqs?.count,allPhaseErrorsPercent:metrics.http_req_failed?.value*100,
   allPhaseP95HttpMs:metrics.http_req_duration?.['p(95)'],allPhaseChecksPercent:metrics.checks?.value*100,
   cpuHostMaxPercent:max('hostCpuPercent'),cpuApiMaxCorePercent:max('apiCpuCorePercent'),
   connectionsMaxObserved:max('connections'),eventLoopMaxMs:max('eventLoopMaxMs'),
   freeRamMinGB:min('freeMemoryGB'),apiRssMaxMB:max('apiRssMB'),
   passedSteady:p95<1500&&error<.01&&checks>.99,
   passed:p95<1500&&error<.01&&checks>.99&&metrics.http_req_duration?.['p(95)']<1500&&metrics.http_req_failed?.value<.01&&metrics.checks?.value>.99};
}
function writeReport(output,runs){
 const levels=runs.filter(r=>r.profile==='level').map(run=>{
  const file=path.join(output,run.name+'.json');
  return summarize(run,fs.existsSync(file)?JSON.parse(fs.readFileSync(file,'utf8')).metrics:{});
 });
 const data={method:'Separate k6 processes; shared warm API/emulators; 20s ramp, 40s steady, 10s rampdown, 10s pause between levels. Metrics and thresholds use requests started in the steady window.',levels};
 fs.writeFileSync(path.join(output,'k6-niveles.json'),JSON.stringify(data,null,2)+'\n');
 return data;
}
module.exports={summarize,writeReport};
