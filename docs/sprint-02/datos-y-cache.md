# Base de datos y estrategia de caché

## Persistencia

MotoYa usa Cloud Firestore, una base de datos NoSQL orientada a documentos y colecciones. No utiliza tablas relacionales ni una base SQL para los viajes. Firebase Auth almacena identidades; Firebase Storage almacena fotos y documentos; esos servicios tienen responsabilidades distintas de Firestore.

| Colección | Información y acceso en este recorrido |
| --- | --- |
| `users` | Perfil, estado y referencias de búsqueda/viaje activo. El servidor escribe. |
| `drivers` | Aprobación, documentos, saldo y viaje activo. El servidor controla cambios de negocio. |
| `config/pricing` | Política tarifaria del administrador. Se consulta al cotizar y en operaciones financieras. |
| `quotes` | Propietario, puntos, km, geometría, tarifa, límites, política y vencimiento. Solo servidor; no se abre lectura o escritura directa a clientes. |
| `quoteLimits` | Ventana de minuto y contador por pasajero. Solo servidor. |
| `requests` y `requests/{id}/offers` | Solicitud y respuestas. Los clientes leen según permisos; el servidor escribe. |
| `trips` y `trips/{id}/private/pin` | Estado del viaje y PIN privado separado. El conductor no recibe lectura del PIN. |
| `walletMoves` | Movimientos del saldo, incluida comisión. Se escriben con el cierre del viaje. |

## Transacciones y concurrencia

La transacción de solicitud lee el perfil y la cotización, comprueba sus condiciones y escribe solicitud, referencia activa y consumo de cotización. Si dos clientes intentan consumirla, Firestore reintenta o rechaza la operación conflictiva; al verificar nuevamente el estado solo una creación es válida.

El cierre del viaje consulta su estado y el conductor. En una misma transacción actualiza el viaje, saldo y referencias activas; registra el movimiento y elimina el PIN. Un segundo cierre encuentra el viaje terminado y recibe un conflicto. Esto evita un doble débito, aunque no devuelve una respuesta idempotente idéntica.

El doble en memoria comprueba reglas y secuencias de escritura. La prueba de integración comprueba la concurrencia sobre el emulador de Firestore. El emulador no reproduce todos los límites, latencias ni costos de la base administrada.

## Caché de recorridos

Se utiliza caché en memoria por instancia con el patrón cache-aside dentro de un decorador. El caso de uso consulta el decorador; si no hay una entrada vigente, este consulta HTTP y guarda el resultado exitoso.

| Decisión | Comportamiento |
| --- | --- |
| Clave | Coordenadas exactas de origen y destino, con dirección del recorrido. No se agrupan recojos distintos. |
| Contenido | Distancia, duración, geometría y nombre del proveedor. |
| Vigencia | 60 segundos desde la respuesta exitosa. |
| Capacidad | Máximo de 200 entradas por instancia; al llenarse elimina la entrada más antigua por inserción. |
| Errores | No se guardan en caché. Timeout del proveedor: ocho segundos. |
| Consistencia | El precio se recalcula consultando configuración; no se cachean saldo, permisos, cotizaciones ni estados del viaje. |
| Escalado | Las instancias no comparten caché. Un arranque en frío la pierde. Dos solicitudes simultáneas sin entrada pueden consultar ambas al proveedor. |
| Privacidad | Las coordenadas de la ruta permanecen temporalmente en memoria; no se imprimen tokens ni claves en las evidencias. |

La caché reduce consultas repetidas al proveedor de rutas, pero no elimina lecturas y escrituras de Firestore: cada cotización consulta perfil y configuración, actualiza la cuota y guarda un documento propio. No se afirma un ahorro porcentual sin medir tráfico representativo.

## Caducidad, índices y costos

La aplicación comprueba `expiresAt` antes del consumo. El vencimiento lógico no borra automáticamente el documento. Una política TTL de Firestore para `quotes.expiresAt` puede limpiar documentos vencidos, pero no está configurada por este cambio y sus eliminaciones deben considerarse en los costos. Los contadores mantienen un documento por usuario.

Las lecturas de perfil, conductor, cotización y configuración son por identificador. La consulta de ofertas lee una subcolección con límite 50, sin ordenar o filtrar por campos adicionales. Esas entradas no añaden un índice compuesto. Las consultas existentes conservan `firestore.indexes.json`.

Para medir un entorno administrado se deben registrar lecturas, escrituras, almacenamiento, errores y latencias en las consolas de Firebase/Google Cloud. Las pruebas locales no proporcionan una factura ni una predicción válida para 2.000 usuarios reales.
