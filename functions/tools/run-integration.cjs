const {spawnSync}=require('node:child_process');
// Fixed command; no user-controlled shell interpolation.
const result=spawnSync('firebase emulators:exec --project demo-motoya --only auth,firestore,functions "node --test --test-concurrency=1 test/integration/http.test.cjs"',{
 shell:true,stdio:'inherit',env:{...process.env,ROUTING_URL:'http://127.0.0.1:8899'},
});
process.exitCode=result.status??1;
