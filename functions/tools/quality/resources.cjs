const os=require('node:os');
const {execFile}=require('node:child_process');
const {promisify}=require('node:util');
async function freeMemoryBytes(){
 if(process.platform!=='win32')return os.freemem();
 const result=await promisify(execFile)('powershell.exe',['-NoProfile','-Command','(Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory * 1024'],{windowsHide:true,timeout:8000});
 const bytes=Number(result.stdout.trim());
 if(!Number.isFinite(bytes)||bytes<=0)throw Error('No se pudo comprobar la RAM libre; no se inicia la carga.');
 return bytes;
}
async function assertStartMemory(){
 const free=await freeMemoryBytes();
 console.log('RAM libre: '+(free/2**30).toFixed(2)+' GB. Mínimo de inicio: 2 GB; parada durante carga: 1 GB.');
 if(free<2*1024**3)throw Error('No se inicia k6: hay menos de 2 GB de RAM libre. Cierra aplicaciones pesadas que no necesites y repite.');
}
module.exports={freeMemoryBytes,assertStartMemory};
