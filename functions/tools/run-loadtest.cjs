const {spawnSync}=require('node:child_process');
const {assertStartMemory}=require('./quality/resources.cjs');
async function main(){
 await assertStartMemory();
 const result=spawnSync('firebase --config ../firebase.loadtest.json emulators:exec --project demo-motoya --only auth,firestore "node tools/quality/local-loadtest.cjs"',{
  shell:true,stdio:'inherit',env:{...process.env,JAVA_TOOL_OPTIONS:'-Xmx1024m'},windowsHide:true,
 });
 process.exitCode=result.status??1;
}
main().catch(error=>{console.error(error.message);process.exitCode=2;});
