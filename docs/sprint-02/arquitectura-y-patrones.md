# Arquitectura implementada y patrones

## Estilo cliente-servidor

La app móvil y el panel web actúan como clientes. Cloud Functions recibe sus operaciones y aplica las reglas del negocio. Firestore almacena documentos; Storage guarda archivos; Auth verifica las identidades. El servidor consulta el proveedor de rutas para cotizar viajes.

```mermaid
flowchart TB
  subgraph Clientes
    A[App Flutter · pasajero y conductor]
    B[Panel Flutter Web · administración]
  end
  A -->|HTTPS · callable| C[Presentación · controladores Firebase]
  T[Swagger / Postman] -->|HTTPS · REST /api/v1| R[Presentación · router REST]
  B -->|HTTPS · callable| C
  C --> U[Aplicación · casos de uso]
  R --> U
  U --> D[Dominio · reglas y valores]
  U --> P[Puertos · DocumentStore y RoutingGateway]
  I[Infraestructura · adaptadores Firebase y HTTP] -. implementa .-> P
  I --> F[(Firestore · documentos)]
  I --> H[Proveedor de rutas]
  A -->|Lecturas autorizadas y suscripciones| F
  B -->|Lecturas autorizadas| F
```

Las flechas punteadas representan implementación de interfaces; las flechas continuas representan uso o comunicación. La app no escribe precios ni saldos directamente. Sus lecturas de Firestore quedan sujetas a reglas. El Admin SDK del servidor omite esas reglas, por eso cada caso de uso debe comprobar identidad, permisos y estado.

El backend se organiza en módulos funcionales y varias Cloud Functions. Esta implementación no constituye un único proceso monolítico ni una migración a microservicios.

## Enfoque de Arquitectura Limpia

El estilo describe quién se comunica con quién. El enfoque limpio describe cómo se organiza el código dentro de cada aplicación.

| Capa | Responsabilidad | Ejemplo verificable |
| --- | --- | --- |
| Dominio | Reglas y valores del negocio | `functions/src/domain/trips.ts`: tarifas, límites, PIN; `app/lib/domain`: entidades y contratos |
| Aplicación | Coordinar operaciones | `application/quotes.ts`, `application/trips.ts`, `app/lib/application/features/ride/ride_search.dart` |
| Infraestructura o datos | Acceder a Firebase y servicios HTTP | `infrastructure/firebase_store.ts`, `http_routing.ts`, `app/lib/data` |
| Presentación | Entrada/salida y estados de pantalla | `presentation/rest_router.ts`, `firebase_endpoints.ts`, `app/lib/presentation` |
| Composición | Elegir e inyectar implementaciones | `sprint2_composition.ts`, `app/lib/composition`, `admin/lib/composition` |

El dominio y la aplicación no importan Firebase ni Flutter. Las implementaciones externas dependen de los contratos internos. El script `tool/check_architecture.py` comprueba estas restricciones de importación; ese control no certifica por sí solo todas las decisiones de diseño.

## Módulos funcionales

Las responsabilidades se agrupan en cuatro áreas para explicar el sistema:

| Área | Funciones |
| --- | --- |
| Cuentas y perfiles | Registro, sesión, perfil, roles y estado de cuenta |
| Viajes y tarifas | Cotización, solicitudes, ofertas, asignación, PIN y estados del viaje |
| Conductores y billetera | Validación del conductor, documentos, saldo, recargas y movimientos |
| Administración y soporte | Aprobaciones, configuración de precios, casos, sanciones y reportes |

Estas áreas son agrupaciones del negocio. No representan cuatro servidores ni cuatro capas de Arquitectura Limpia.

## SOLID y patrones utilizados

| Principio o patrón | Aplicación concreta | Beneficio |
| --- | --- | --- |
| Responsabilidad única | El router convierte HTTP; `createQuoteFor` coordina la cotización; el adaptador consulta rutas. | Cambiar un transporte no mezcla sus detalles con el negocio. |
| Abierto/cerrado | Otra implementación de `RoutingGateway` sustituye al proveedor. | Incorporar un proveedor sin reescribir la regla tarifaria. |
| Sustitución | Los adaptadores deben cumplir el mismo resultado y reglas de error del puerto. | Pruebas contra contrato; el doble en memoria no sustituye la verificación de transacciones reales. |
| Segregación | `RoutingGateway` ofrece únicamente `route`. | El caso de uso no depende de operaciones que no necesita. |
| Inversión de dependencias | La aplicación recibe `DocumentStore` y `RoutingGateway`. | Las reglas no conocen Firestore ni `fetch`. |
| Adaptador | `FirebaseDocumentStore` traduce timestamps y transacciones. | El SDK queda fuera del dominio. |
| Decorador | `CachedRoutingGateway` envuelve otro proveedor. | Agrega caché sin modificar el caso de uso. |
| Unidad de trabajo | `runTransaction` agrupa consumo de cotización y solicitud; también el cierre y débito. | Evita escrituras parciales y descuentos duplicados. |
| Inyección de dependencias | Composición selecciona proveedores reales o de prueba. | Pruebas reproducibles y modo demo separado. |

## Límites de esta verificación

El modo real del pasajero utiliza la cotización del servidor. El modo demo conserva simulaciones y el conductor conserva proveedores de navegación en el dispositivo. La cotización evita confiar en kilómetros enviados por un APK; no impide que una persona falsifique coordenadas GPS. El control de conexión por ubicación existente en Flutter y las comprobaciones de estado del servidor no constituyen una solución completa contra GPS falso.
