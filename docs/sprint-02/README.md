# MotoYa · Sprint 02

Este entregable permite explicar y ejecutar el recorrido de cotización, solicitud, oferta, asignación e inicio y cierre del viaje. Está dirigido al estudiante que presenta el proyecto y al docente que revisa el código.

## Contenido del entregable

| Requisito | Dónde revisarlo |
| --- | --- |
| Implementación del estilo cliente-servidor y enfoque limpio | [Diseño y patrones](arquitectura-y-patrones.md) y `app/lib`, `admin/lib`, `functions/src` |
| Especificaciones SDD, aceptación y tareas técnicas | [Especificaciones funcionales](SDD.md) |
| Endpoints REST y Swagger | [Contrato OpenAPI](../../functions/openapi.json) y [ejecución](ejecucion.md) |
| Base de datos y estrategia de caché | [Datos y caché](datos-y-cache.md) |
| Jest, cobertura y CI | `functions/test/sprint2`, `functions/jest.config.cjs`, `.github/workflows/sprint2.yml` |
| Escenarios de calidad y herramientas | [Plan de medición](escenarios-calidad.md) |
| Carga progresiva con 2.000 cuentas de prueba | [Prueba con k6](carga-k6.md) |
| Resultados de las verificaciones | [Evidencias](evidencias/RESULTADOS.md) |
| Explicación para la exposición | [Guion breve](guion.md) |

## Qué hace la versión del Sprint 02

El pasajero elige el recojo y el destino. El servidor consulta un proveedor de rutas, obtiene la distancia y devuelve una cotización con tarifa y límites. La app muestra esa respuesta. Para solicitar una moto envía el identificador de la cotización y la oferta elegida. El servidor verifica su propietario, vencimiento y uso, y registra la solicitud en una transacción. Un conductor aprobado responde; el pasajero elige una oferta y recibe el PIN. El inicio exige el PIN y el cierre descuenta la comisión mediante una transacción.

La app móvil conserva los transportes callable de Firebase y las suscripciones de Firestore. La API REST comparte sus casos de uso para verificar el recorrido con Swagger o Postman. No todas las funciones del panel están expuestas en la API REST del Sprint 02.

## Condiciones de ejecución

La verificación reproducible usa Firebase local y un proveedor de rutas controlado. Este proveedor devuelve una ruta fija para comprobar la integración; no representa una medición de rutas reales por las calles. Para operar con usuarios reales, configura `ROUTING_URL` con un servidor OSRM compatible mediante HTTPS y valida su cobertura y perfil de circulación. Las pruebas locales no equivalen a una certificación de producción.

Sigue [Ejecutar y comprobar](ejecucion.md) para reproducir las pruebas. El despliegue y la publicación en GitHub se realizan por separado.
