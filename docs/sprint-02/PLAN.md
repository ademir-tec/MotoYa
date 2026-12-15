# Sprint 02: implementación y validación

Se implementa sobre MotoYa sin sustituir los cambios existentes del usuario. No se despliega ni se ejecuta carga contra producción.

## Alcance funcional

Cotización de ruta en servidor, solicitud con cotización, ofertas, aceptación y operaciones de viaje. App Flutter, panel existente y Cloud Functions conservan sus capas. REST y callable comparten casos de uso.

## Trabajo y evidencia

1. Puerto de rutas, adaptadores HTTP con timeout y caché acotada de recorridos.
2. Cotización autenticada con propietario, vigencia, tarifa y distancia del servidor; consumo transaccional al solicitar.
3. Entradas REST protegidas y OpenAPI/Swagger; compatibilidad de la app con la cotización.
4. SDD, comportamiento de Firestore y caché, SOLID y trazabilidad.
5. Jest con cobertura, pruebas de integración locales y GitHub Actions.
6. Scripts de calidad/carga con límites locales y reporte de resultados reales. La carga de 2.000 usuarios no se declara lograda sin ejecución.

## Decisiones de operación

El mapa y la vista previa de la app no son autoridad financiera. Las solicitudes públicas requieren una cotización del servidor. La cotización tiene vigencia de cinco minutos y la ruta en memoria tiene TTL de un minuto; nunca se cachea el saldo. El proveedor de rutas en producción debe ser propio o contratado, mediante HTTPS. Las pruebas usan dobles o un proveedor local controlado.

## Resultado del trabajo local

Los puntos 1 a 5 cuentan con código, documentación y verificaciones locales.
En el punto 6 se ejecutaron la integración HTTP y k6 con carga progresiva
hasta 2.000 usuarios virtuales y cuentas distintas. La medición p95 supera la meta definida y se registra
como resultado pendiente de mejora, no como cumplimiento. CI está preparado
y pendiente de ejecución en GitHub. Revisa [Resultados](evidencias/RESULTADOS.md)
para las cifras y límites exactos.
