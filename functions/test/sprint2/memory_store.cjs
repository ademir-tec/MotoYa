const {Instant, WriteTransform}=require('../../lib/domain/values.js');
// Deterministic test double, not evidence of Firestore transaction behavior.
class MemoryStore {
  constructor(){this.records=new Map();this.sequence=0;this.queue=Promise.resolve();}
  doc(path){const db=this;return {id:path.split('/').pop(),path,
    async get(){const data=db.records.get(path);return {id:this.id,ref:this,exists:data!==undefined,get:key=>data?.[key],data:()=>data};},
    async set(data,options){db.records.set(path,options?.merge?{...db.records.get(path),...data}:{...data});},
    async update(data){const old=db.records.get(path);if(!old)throw Error('missing');const copy={...old};for(const[k,v]of Object.entries(data)){if(v instanceof WriteTransform){if(v.kind==='delete')delete copy[k];if(v.kind==='increment')copy[k]=(copy[k]??0)+v.values[0];if(v.kind==='timestamp')copy[k]=Instant.now();}else copy[k]=v;}db.records.set(path,copy);},
    async delete(){db.records.delete(path);},collection(name){return db.collection(path+'/'+name);}};}
  collection(path){const db=this;return {doc(id){return db.doc(path+'/'+(id??'id'+(++db.sequence)));}};}
  runTransaction(action){const execute=async()=>{const before=new Map([...this.records].map(([k,v])=>[k,{...v}]));const writes=[];const tx={get:r=>r.get(),set:(r,d,o)=>{writes.push(()=>r.set(d,o));return tx;},update:(r,d)=>{writes.push(()=>r.update(d));return tx;},delete:r=>{writes.push(()=>r.delete());return tx;}};try{const result=await action(tx);for(const write of writes)await write();return result;}catch(e){this.records=before;throw e;}};const result=this.queue.then(execute);this.queue=result.catch(()=>{});return result;}
}
module.exports={MemoryStore};
