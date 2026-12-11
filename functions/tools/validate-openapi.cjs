const parser=require('@apidevtools/swagger-parser');
parser.validate(require('../openapi.json')).then(()=>console.log('OpenAPI válido')).catch(error=>{console.error(error.message);process.exitCode=1;});
