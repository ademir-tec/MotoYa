const {CachedRoutingGateway,HttpRoutingGateway}=require('../../lib/infrastructure/http_routing.js');
const a={lat:-13.1588,lng:-74.2243},b={lat:-13.1497,lng:-74.2135};
const value={distanceKm:2.1,durationSeconds:420,geometry:'abc',provider:'test'};

test('concurrent identical routes share a provider call and return independent copies',async()=>{
 let resolve;const inner={route:jest.fn(()=>new Promise(done=>{resolve=done;}))};
 const cache=new CachedRoutingGateway(inner);
 const first=cache.route(a,b),second=cache.route(a,b);
 expect(inner.route).toHaveBeenCalledTimes(1);resolve(value);
 const [one,two]=await Promise.all([first,second]);one.distanceKm=999;
 expect(two.distanceKm).toBe(2.1);expect((await cache.route(a,b)).distanceKm).toBe(2.1);
});

test('a shared failed call is released so a later request can retry',async()=>{
 let reject;const inner={route:jest.fn().mockImplementationOnce(()=>new Promise((_,fail)=>{reject=fail;})).mockResolvedValue(value)};
 const cache=new CachedRoutingGateway(inner);
 const first=cache.route(a,b),second=cache.route(a,b);
 const results=Promise.allSettled([first,second]);reject(Error('provider down'));
 expect((await results).map(r=>r.status)).toEqual(['rejected','rejected']);
 await expect(cache.route(a,b)).resolves.toEqual(value);expect(inner.route).toHaveBeenCalledTimes(2);
});
test('cache hits exact directed points; expires and evicts with capacity',async()=>{let time=0;const inner={route:jest.fn().mockResolvedValue(value)};const cached=new CachedRoutingGateway(inner,100,1,()=>time);await cached.route(a,b);const result=await cached.route(a,b);result.distanceKm=999;expect((await cached.route(a,b)).distanceKm).toBe(2.1);expect(inner.route).toHaveBeenCalledTimes(1);time=100;await cached.route(a,b);await cached.route(b,a);await cached.route(a,b);expect(inner.route).toHaveBeenCalledTimes(4);});
test('failed result is not cached',async()=>{const inner={route:jest.fn().mockRejectedValueOnce(Error('down')).mockResolvedValue(value)};const cached=new CachedRoutingGateway(inner);await expect(cached.route(a,b)).rejects.toThrow();await expect(cached.route(a,b)).resolves.toEqual(value);expect(inner.route).toHaveBeenCalledTimes(2);});
test('can disable cache',async()=>{const inner={route:jest.fn().mockResolvedValue(value)};const c=new CachedRoutingGateway(inner,0);await c.route(a,b);await c.route(a,b);expect(inner.route).toHaveBeenCalledTimes(2);});
test('adapter sends longitude first and converts meters',async()=>{const request=jest.fn().mockResolvedValue({ok:true,json:async()=>({code:'Ok',routes:[{distance:2100,duration:420,geometry:'abc'}]})});const r=await new HttpRoutingGateway('https://routes.example',request).route(a,b);expect(r.distanceKm).toBe(2.1);expect(String(request.mock.calls[0][0])).toContain('-74.2243,-13.1588;-74.2135,-13.1497');expect(request.mock.calls[0][1].signal).toBeInstanceOf(AbortSignal);});
test.each(['','invalid','http://routes.example','https://user:pass@routes.example'])('rejects unsafe/unconfigured provider %s',async url=>{await expect(new HttpRoutingGateway(url).route(a,b)).rejects.toMatchObject({code:'failed-precondition'});});
test.each([{ok:false},{ok:true,json:async()=>({code:'NoRoute'})},{ok:true,json:async()=>({code:'Ok',routes:[{distance:-1,duration:1,geometry:''}]})}])('fails closed on provider errors',async response=>{await expect(new HttpRoutingGateway('https://routes.example',async()=>response).route(a,b)).rejects.toMatchObject({code:'unavailable'});});
test('timeout/network exceptions are sanitized',async()=>{await expect(new HttpRoutingGateway('https://routes.example',async()=>{throw Error('private details');}).route(a,b)).rejects.toMatchObject({code:'unavailable',message:'No se pudo obtener la ruta. Intenta nuevamente'});});
