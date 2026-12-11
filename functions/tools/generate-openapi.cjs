const {writeFileSync}=require('node:fs');
const {join}=require('node:path');
const ref=name=>({$ref:'#/components/schemas/'+name});
const number={type:'number'};
const object=(properties,required=Object.keys(properties))=>({type:'object',properties,required});
const position=object({lat:{type:'number',minimum:-90,maximum:90},lng:{type:'number',minimum:-180,maximum:180}});
const point={...position,properties:{...position.properties,name:{type:'string',maxLength:120},detail:{type:'string',maxLength:120}}};
const schemas={
  Position:position,Point:point,
  QuoteInput:object({pickup:ref('Point'),destination:ref('Point')}),
  Quote:object({quoteId:{type:'string'},distanceKm:number,durationSeconds:number,geometry:{type:'string',description:'Polyline codificada con precisión 6'},recommended:number,min:number,max:number,expiresAt:{type:'integer',format:'int64',description:'Unix en milisegundos. Validez 5 minutos.'}}),
  RequestInput:object({quoteId:{type:'string'},offer:number,payment:{type:'string',enum:['cash','yape','plin']},pickupName:{type:'string',maxLength:120},destinationName:{type:'string',maxLength:120}},['quoteId','offer','payment']),
  Request:object({requestId:{type:'string'},recommended:number,min:number,max:number}),
  DriverOfferInput:object({position:ref('Position'),etaMinutes:{type:'integer',minimum:1,maximum:10},kind:{type:'string',enum:['accept','counter']},price:number},['position','etaMinutes']),
  OfferResult:object({price:number}),
  Offers:object({offers:{type:'array',maxItems:50,items:{type:'object',additionalProperties:true}}}),
  AcceptInput:object({driverId:{type:'string'}}),
  Accepted:object({tripId:{type:'string'},pin:{type:'string',pattern:'^[0-9]{4}$',description:'Solo el pasajero autenticado que acepta recibe este PIN.'}}),
  ArrivedInput:object({position:ref('Position')}),
  StartedInput:object({position:ref('Position'),pin:{type:'string',pattern:'^[0-9]{4}$'}}),
  Status:object({status:{type:'string'}}),
  StartResult:object({result:{type:'string',enum:['started','wrong','locked']},triesLeft:{type:'integer'},waitSurcharge:number},['result']),
  Finished:object({total:number,surcharge:number,commission:number,commissionWaived:number,balance:number}),
  Error:object({error:object({code:{type:'string'},message:{type:'string'}})}),
};
const response=(schema,description)=>({description,content:{'application/json':{schema:ref(schema)}}});
const operation=(operationId,summary,tag,input,output,status=200,parameters=[])=>({
  operationId,summary,tags:[tag],...(parameters.length?{parameters}:{}),
  ...(input?{requestBody:{required:true,content:{'application/json':{schema:ref(input)}}}}:{}),
  responses:{[status]:response(output,'Operación completada'),
    ...Object.fromEntries([[400,'Datos inválidos'],[401,'Token ausente, inválido o sin teléfono verificado'],[403,'Operación no permitida'],[404,'Recurso no encontrado'],[409,'Estado incompatible o cotización consumida'],[410,'Cotización o búsqueda vencida'],[429,'Límite excedido'],[500,'Error interno'],[503,'Proveedor de rutas no disponible']].map(([code,text])=>[code,response('Error',text)]))},
});
const id=(name)=>({name,in:'path',required:true,schema:{type:'string',pattern:'^[A-Za-z0-9_-]{1,64}$'}});
const paths={
  '/api/v1/quotes':{post:operation('createQuote','Cotizar ruta y tarifa desde el servidor','Cotización','QuoteInput','Quote',201)},
  '/api/v1/requests':{post:operation('createRequest','Solicitar viaje con cotización válida de un solo uso','Solicitudes','RequestInput','Request',201)},
  '/api/v1/requests/{requestId}/offers':{
    get:operation('listOffers','Consultar hasta 50 ofertas de la solicitud propia','Ofertas',null,'Offers',200,[id('requestId')]),
    post:operation('sendOffer','Responder como conductor aprobado','Ofertas','DriverOfferInput','OfferResult',200,[id('requestId')]),
  },
  '/api/v1/requests/{requestId}/accept':{post:operation('acceptOffer','Elegir conductor y obtener el PIN privado del viaje','Ofertas','AcceptInput','Accepted',200,[id('requestId')])},
  '/api/v1/trips/{tripId}/arrived':{post:operation('markArrived','Marcar llegada a menos de 100 m del recojo','Viajes','ArrivedInput','Status',200,[id('tripId')])},
  '/api/v1/trips/{tripId}/start':{post:operation('startTrip','Iniciar con PIN; tres intentos erróneos bloquean el viaje','Viajes','StartedInput','StartResult',200,[id('tripId')])},
  '/api/v1/trips/{tripId}/finish':{post:operation('finishTrip','Finalizar y cobrar la comisión una sola vez','Viajes','ArrivedInput','Finished',200,[id('tripId')])},
};
const spec={openapi:'3.0.3',info:{title:'MotoYa · API Sprint 2',version:'2.0.0',description:'API cliente-servidor con casos de uso compartidos con la app Flutter. Firebase ID Token de un teléfono verificado. La distancia y tarifa provienen de una cotización del servidor. El servidor OSRM compatible utiliza perfil driving: no certifica restricciones específicas para motocicletas.'},
  servers:[{url:'.',description:'Misma función HTTP que publica este documento'}],
  tags:['Cotización','Solicitudes','Ofertas','Viajes'].map(name=>({name})),
  security:[{FirebaseToken:[]}],paths,components:{securitySchemes:{FirebaseToken:{type:'http',scheme:'bearer',bearerFormat:'Firebase ID token'}},schemas}};
writeFileSync(join(__dirname,'../openapi.json'),JSON.stringify(spec,null,2)+'\n');
console.log('OpenAPI generado: 8 operaciones, 7 rutas');
