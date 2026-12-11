const fs=require('node:fs');
const path=require('node:path');
const source=JSON.parse(fs.readFileSync(path.join(__dirname,'../coverage/sprint2/coverage-summary.json'),'utf8'));
const data=Object.fromEntries(Object.entries(source).map(([key,value])=>[
 key==='total'?key:'src/'+key.replaceAll('\\','/').split('/functions/src/')[1],value,
]));
const out=path.join(__dirname,'../../docs/sprint-02/evidencias');
fs.mkdirSync(out,{recursive:true});
fs.writeFileSync(path.join(out,'cobertura-resumen.json'),JSON.stringify(data,null,2)+'\n');
