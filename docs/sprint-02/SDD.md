# Especificaciones SDD de MotoYa

En este Sprint, el desarrollo guiado por especificaciones (SDD) relaciona comportamiento, criterios de aceptación, tareas técnicas y pruebas. Los identificadores S2 distinguen estas especificaciones de los requisitos RF y reglas RN del proyecto.

## S2-01 · Cotizar un viaje

**Historia:** Como pasajero con perfil activo, quiero conocer una ruta y una tarifa recomendada para elegir mi oferta antes de pedir una moto.

**Entrada:** coordenadas del recojo y destino; sus nombres son descriptivos. La identidad proviene del token verificado.

**Salida:** `quoteId`, kilómetros, duración, geometría, recomendación, oferta mínima y máxima, vencimiento en milisegundos.

| ID | Criterio de aceptación |
| --- | --- |
| CA-01 | Dado un pasajero activo y dos puntos válidos de Huamanga separados al menos 100 m, el servidor consulta el proveedor y calcula la tarifa con la configuración del servidor. |
| CA-02 | Si el cliente envía `km` o `recommended` manipulados, esos campos no determinan el resultado. |
| CA-03 | Si falta el perfil, está suspendido, los puntos están fuera de cobertura o son inválidos, el servidor rechaza la operación. |
| CA-04 | Si el proveedor falla o devuelve distancia o duración inválida, no se crea una cotización utilizable. |
| CA-05 | La cotización pertenece a un pasajero, vence después de cinco minutos y contiene la política de precios utilizada. |
| CA-06 | Se permiten hasta diez intentos válidos de cotización por usuario y minuto de calendario del servidor. Los fallos del proveedor también consumen este límite técnico. |
| CA-07 | En modo real, la app muestra la tarifa y los límites recibidos del servidor. Si falla la consulta, limpia la cotización anterior y desactiva la búsqueda. |

**Tareas técnicas:** definir `RoutingGateway`; implementar adaptadores HTTP y caché; validar puntos; aplicar cuota; guardar cotización; conectar `ServerRoutingService` al pasajero; comprobar geometría polyline6 y errores.

**Código:** `functions/src/application/quotes.ts`, `functions/src/infrastructure/http_routing.ts`, `app/lib/data/features/places/server_routing_service.dart`.

**Pruebas:** `quotes.test.cjs`, `routing.test.cjs`, `server_quote_test.dart` e integración HTTP.

## S2-02 · Solicitar una moto

**Historia:** Como pasajero, quiero enviar mi oferta y forma de pago usando la cotización que revisé.

**Entrada:** `quoteId`, `offer`, `payment`; opcionalmente nombres de las direcciones. No se aceptan kilómetros como autoridad del precio.

| ID | Criterio de aceptación |
| --- | --- |
| CA-08 | Solo el propietario usa una cotización disponible y vigente. Una cotización ajena o inexistente devuelve 404; vencida devuelve 410. |
| CA-09 | La oferta respeta los límites guardados y el pago es efectivo, Yape o Plin. |
| CA-10 | La solicitud copia las coordenadas, distancia y recomendación de la cotización. Los nombres enviados son etiquetas, no coordenadas nuevas. |
| CA-11 | La creación de la solicitud, la marca de búsqueda del pasajero y el consumo de la cotización ocurren en una transacción. |
| CA-12 | Dos peticiones simultáneas con la misma cotización producen una sola solicitud. |
| CA-13 | Una persona con viaje o búsqueda activa no abre otra búsqueda. |

**Tareas técnicas:** entrada pública `createQuotedRequestFor`; comprobación de propietario y vencimiento; escritura atómica; envío de `quoteId` desde Flutter; prueba de concurrencia en Firestore local.

**Código:** `functions/src/application/trips.ts`, `app/lib/data/features/ride/firebase_offer_service.dart`.

**Pruebas:** `quotes.test.cjs` y `test/integration/http.test.cjs`.

## S2-03 · Ofrecer y asignar un conductor

**Historia:** Como conductor aprobado, quiero responder a una solicitud; como pasajero, quiero elegir una oferta e identificar el viaje con un PIN.

| ID | Criterio de aceptación |
| --- | --- |
| CA-14 | El conductor tiene cuenta aprobada, documentos vigentes, saldo suficiente y ningún viaje activo. La solicitud sigue disponible. |
| CA-15 | Su posición informada está dentro del radio permitido y el tiempo de llegada informado no supera diez minutos. Estos datos del dispositivo no equivalen a una prueba contra suplantación GPS. |
| CA-16 | La contraoferta respeta los incrementos y el máximo adicional del proyecto. |
| CA-17 | Solo el pasajero propietario consulta las ofertas por REST y elige un conductor. |
| CA-18 | La asignación cierra la solicitud, crea el viaje y marca a ambas personas ocupadas de forma atómica. |
| CA-19 | El PIN de cuatro dígitos se guarda en un documento privado. La respuesta de aceptación REST lo entrega únicamente al pasajero que acepta. |

**Tareas técnicas:** reutilizar reglas de oferta y asignación; limitar consulta REST a 50 resultados; verificar identidad; proteger documento privado con reglas de Firestore.

**Código:** `application/trips.ts`, `presentation/sprint2_composition.ts`, `firestore.rules`.

**Pruebas:** `trips.test.cjs`, `rest.test.cjs`, integración HTTP; regresiones existentes de concurrencia y reglas.

## S2-04 · Llegar, iniciar y terminar

**Historia:** Como conductor asignado, quiero marcar mi llegada, validar el PIN del pasajero y terminar el viaje con la comisión correspondiente.

| ID | Criterio de aceptación |
| --- | --- |
| CA-20 | Solo el conductor del viaje marca llegada a un máximo de 100 m del recojo según su posición informada. |
| CA-21 | El viaje inicia desde el estado de llegada y con el PIN correcto. Tres intentos incorrectos bloquean el inicio y generan un caso de soporte. |
| CA-22 | Al terminar un viaje en curso, se calcula el total, se descuenta la comisión, se registra el movimiento, se libera a ambos usuarios y se elimina el PIN. |
| CA-23 | Dos cierres simultáneos producen un solo descuento. El segundo intento recibe conflicto; la operación no promete repetir la misma respuesta exitosa. |

**Tareas técnicas:** reutilizar casos de uso y transacciones; verificar actor y estado; traducir errores HTTP; probar recorrido completo y cierre concurrente.

**Pruebas:** `trips.test.cjs` e integración sobre Auth, Firestore y Functions locales.

## Definición de terminado

Una especificación se considera verificada cuando el código compila, sus pruebas relevantes pasan, el contrato OpenAPI es válido y la evidencia identifica el entorno. Una prueba preparada o una meta de rendimiento no se presenta como un resultado medido. El resumen de resultados registra las limitaciones de la entrega.
