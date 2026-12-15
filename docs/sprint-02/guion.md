# Guion breve · MotoYa Sprint 02

## 1. Qué presentamos

“MotoYa permite pedir una moto lineal en Huamanga sin caminar hasta un paradero. En este Sprint presento cómo se implementa y verifica el recorrido del viaje, desde la cotización hasta el cierre.”

## 2. Estilo y enfoque

“El estilo es cliente-servidor: la app y el panel piden operaciones al backend. El enfoque es Arquitectura Limpia: las reglas del negocio se separan de las pantallas, Firebase y el proveedor de rutas.”

En el diagrama de arquitectura, señala primero los clientes, después los controladores, luego los casos de uso y finalmente los adaptadores. Explica: “Los puertos son contratos. El adaptador de Firebase y el proveedor de rutas cumplen esos contratos; por eso puedo probar reglas sin conectarme a servicios reales.”

## 3. Qué hace el servidor

“El pasajero envía origen y destino. El servidor pide la ruta y obtiene los kilómetros. Después calcula la recomendación y guarda una cotización con un identificador. Para pedir una moto, la app envía ese identificador y su oferta. Así, cambiar los kilómetros dentro del APK no cambia los kilómetros de la solicitud.”

“La cotización pertenece a una persona, dura cinco minutos y se usa una sola vez. No es un pago ni una reserva de dinero.”

## 4. Qué significa SDD

“SDD significa que primero definimos cómo debe comportarse una función y cómo se acepta. Por ejemplo: dos solicitudes que intentan usar la misma cotización solo deben crear un viaje pendiente. Luego relacionamos esa condición con el código y una prueba.”

## 5. API y Swagger

“La API REST permite probar operaciones por HTTP. Swagger muestra qué datos pide cada operación y qué responde. Tenemos ocho operaciones: cotizar, solicitar, consultar ofertas, ofrecer, aceptar, llegar, iniciar y finalizar.”

“La app conserva los servicios callable de Firebase. REST y callable comparten la lógica de aplicación; no son dos sistemas con precios diferentes.”

## 6. Base de datos y caché

“Usamos Firestore, una base NoSQL de documentos. Guarda usuarios, conductores, cotizaciones, solicitudes, viajes y movimientos. Auth verifica quién entra y Storage guarda archivos.”

“La caché recuerda una ruta por un minuto para evitar pedirla repetidamente al proveedor. No guarda saldos ni decide precios. Las operaciones financieras consultan la información del servidor.”

## 7. Qué demuestran las pruebas

Abre el [resumen de resultados](evidencias/RESULTADOS.md) y usa las cifras registradas allí.

“Las pruebas comprueban permisos, distancias, vencimiento, PIN y comisión. También intentamos repetir solicitudes y cierres al mismo tiempo. Las transacciones hacen que una sola operación válida modifique el estado.”

“La prueba con Firebase local usa una ruta fija controlada. Sirve para verificar que las partes se conectan. No demuestra por sí sola que el sistema soporte 2.000 personas ni que una ruta real sea adecuada para motos.”

## Preguntas frecuentes

**¿Qué es k6 y qué significa 2.000 usuarios?** “k6 genera usuarios virtuales que llaman a mi API. Cada uno consulta las ofertas de su propia solicitud con una cuenta de prueba. La carga sube hasta 2.000 y mide demoras y errores. El resultado corresponde a una API local con emuladores; no certifica todavía la capacidad de Firebase en la nube.”

**¿Qué resultado obtuviste?** “La carga llegó a 2.000 usuarios virtuales y completó 28.927 consultas sin errores HTTP. El 95 % de las respuestas tardó hasta aproximadamente 4,71 segundos. Como mi meta era menos de 1,5 segundos, el objetivo de velocidad no se cumplió. Esa es una observación de la prueba, no una capacidad aprobada.”

**¿Qué es el backend?** “Es el código del servidor. Verifica permisos y ejecuta reglas que no deben depender del celular, como tarifas, comisiones y estados.”

**¿Cómo evita el doble cobro?** “La transacción comprueba que el viaje siga en curso y realiza juntos el cierre y el descuento. El segundo cierre encuentra el viaje terminado y se rechaza.”

**¿La caché cambia el saldo?** “No. Solo conserva temporalmente datos de una ruta. El saldo se actualiza con transacciones en Firestore.”

**¿Cómo protege las claves?** “Las credenciales del proveedor del backend deben quedar en Secret Manager. La clave de mapas del APK se restringe por paquete, certificado y APIs permitidas; un archivo oculto en Git por sí solo no la protege dentro de la app.”

**¿Ya está publicado?** “La entrega incluye código local y evidencias. El despliegue debe configurar el proveedor y verificar el entorno real.”
