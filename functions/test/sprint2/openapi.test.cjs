const {execFileSync}=require('node:child_process');
const path=require('node:path');
const {openApi,swaggerAsset,swaggerHtml}=require('../../lib/presentation/api_documentation.js');
test('OpenAPI is valid and describes eight authenticated operations',async()=>{
 expect(execFileSync(process.execPath,[path.join(__dirname,'../../tools/validate-openapi.cjs')],{encoding:'utf8'})).toContain('OpenAPI válido');
 const doc=openApi;
 expect(Object.values(doc.paths).flatMap(p=>Object.values(p))).toHaveLength(8);
 expect(doc.security).toEqual([{FirebaseToken:[]}]);
});
test('Swagger serves bundled assets only',()=>{expect(swaggerAsset('/docs/swagger-ui.css')).toMatch(/swagger-ui\.css$/);expect(swaggerAsset('/docs/../../package.json')).toBeNull();expect(swaggerHtml()).toContain('docs/../openapi.json');expect(swaggerHtml(true)).toContain("url:'../openapi.json'");});
