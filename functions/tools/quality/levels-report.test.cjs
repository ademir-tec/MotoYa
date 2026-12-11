const {test}=require('node:test');
const assert=require('node:assert/strict');
const {summarize}=require('./levels-report.cjs');
const run={name:'k6-nivel-100',peak:100,complete:true,code:0,resourceAbort:false,samples:[]};
function metrics(){return {steady_requests:{count:100},steady_errors:{count:0},steady_timeouts:{count:0},steady_http_ms:{'p(95)':100},steady_total_ms:{'p(95)':120},steady_http_failed:{value:0},steady_checks:{value:1},http_reqs:{count:150},http_req_failed:{value:0},http_req_duration:{'p(95)':200},checks:{value:1},vus:{max:100}};}
test('Reports measured metrics and observed users',()=>{const result=summarize(run,metrics());assert.equal(result.passed,true);assert.equal(result.requests,100);assert.equal(result.usersObserved,100);assert.equal(result.p95TotalMs,120);});
test('Does not hide errors during ramp even when steady phase passes',()=>{const data=metrics();data.http_req_failed.value=.04;const result=summarize(run,data);assert.equal(result.passedSteady,true);assert.equal(result.passed,false);assert.equal(result.allPhaseErrorsPercent,4);});
test('Enforces strict latency threshold',()=>{const data=metrics();data.steady_http_ms['p(95)']=1500;assert.equal(summarize(run,data).passed,false);});
test('Marks missing or interrupted measurement incomplete',()=>{assert.equal(summarize(run,{}).complete,false);assert.equal(summarize({...run,resourceAbort:true},metrics()).complete,false);});
