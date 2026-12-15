# Resultados de verificación · Sprint 02

Este archivo conserva mediciones anteriores. Para la revisión del 11 de diciembre
de 2026, CI/CD publicado y k6 por niveles, consulta
[Resultados del trabajo final](../../trabajo-final/RESULTADOS.md). No mezcles cifras de ejecuciones distintas.

Fecha: 26 de noviembre de 2026, hora de Lima. Estos resultados permiten revisar el código local; no corresponden a una versión desplegada en producción.

## Pruebas ejecutadas

| Verificación | Resultado |
| --- | --- |
| TypeScript: `npm run build` | Compilación aprobada |
| Jest: `npm run test:coverage` | 62 pruebas aprobadas en cinco suites |
| Unitarias previas: `npm test` | 11 pruebas aprobadas |
| Integración HTTP con Auth, Firestore y Functions locales | Cuatro pruebas aprobadas: documentación, autenticación, reglas y recorrido del viaje |
| Flutter: `flutter test --no-pub` | 207 pruebas aprobadas |
| Flutter Analyze | Sin observaciones |
| Control de arquitectura | Aprobado: 242 bibliotecas |
| Validación de OpenAPI | Aprobada dentro de Jest |

Las pruebas de negocio, rutas y router HTTP usan Jest. La integración usa el ejecutor de Node con SDK reales conectados a emuladores. El host local ejecutó Node 24.21.0; Functions y CI indican Node 22. El workflow de GitHub y ese runtime requieren su propia evidencia.

## Cobertura

La cobertura selecciona cotizaciones, viajes, reglas de viajes del dominio, adaptador HTTP de rutas y router REST. No representa todos los archivos del backend ni la app Flutter.

| Métrica seleccionada | Resultado |
| --- | --- |
| Líneas | 75,19 % |
| Sentencias | 75,00 % |
| Funciones | 75,75 % |
| Ramas | 59,07 % |
| Líneas de cotizaciones | 100 % |
| Líneas del adaptador de rutas | 100 % |
| Líneas del router REST | 100 % |

El archivo completo de viajes incluye cancelaciones, reseñas y sanciones que esta suite no cubre por completo. El resumen portable está en [cobertura-resumen.json](cobertura-resumen.json). El HTML se genera en `functions/coverage/sprint2/index.html`.

## Integridad comprobada

Se verificó el rechazo de cotizaciones ajenas o vencidas, el uso de distancia del servidor pese a km manipulados, el límite de cotizaciones, el PIN y los permisos. La concurrencia real sobre Firestore local produjo una solicitud y un descuento de comisión. Las reglas rechazaron lecturas y escrituras directas de cotizaciones desde el cliente.

El proveedor local devolvió una ruta fija de 2,1 km y 420 segundos. Esto verifica la integración; no valida calles ni restricciones de circulación para motocicletas.

## Medición HTTP local

El detalle sin credenciales está en [integracion-http.json](integracion-http.json). Los tiempos del cliente incluyen esperas de trabajadores y posibles arranques en frío.

| Medida | Resultado |
| --- | --- |
| Peticiones registradas | 39 |
| p50 del conjunto | 73,04 ms |
| p95 del conjunto | 5.260,02 ms |
| Consultas de ofertas con HTTP 200 | 26; incluye 25 peticiones en cinco grupos de cinco |
| p50 de consultas de ofertas exitosas | 72,53 ms |
| p95 de consultas de ofertas exitosas | 5.260,02 ms |
| Consultas al proveedor de rutas fijo | Una |

El p95 supera la meta de 1.500 ms: **la meta no se alcanzó en esta ejecución**. Se requiere una medición específica que separe arranque en frío y estado estable antes de concluir capacidad. Los 401, 404 y 409 de las pruebas negativas son rechazos esperados; sus aserciones aprobaron.

Esta muestra pequeña no demuestra capacidad para 2.000 usuarios, disponibilidad mensual ni costos de producción.

## Límites y verificaciones pendientes

- k6: carga local ejecutada hasta 2.000 usuarios virtuales; meta de latencia incumplida, según el detalle siguiente.
- GitHub Actions: workflow preparado; no publicado ni ejecutado en GitHub.
- Proveedor HTTPS y rutas reales: requieren configuración y validación antes de operar.
- Despliegue y APK del Sprint: no se desplegó, compiló ni instaló esta versión. Las pruebas Flutter no sustituyen la prueba en Android.
- Auditoría de dependencias: npm reportó 32 avisos entre dependencias directas/transitivas de desarrollo y ejecución. No se presentan como resueltos ni como una auditoría de seguridad completa; no se aplicaron actualizaciones forzadas.

## k6 · carga progresiva hasta 2.000 usuarios virtuales

Se ejecutó una prueba con diez usuarios y otra con subida progresiva hasta
2.000, sostenidos veinte segundos. Cada usuario virtual usó una cuenta
distinta de Auth local y consultó las ofertas de su propia solicitud.

| Medida | Prueba pequeña | Carga progresiva |
| --- | --- | --- |
| Usuarios virtuales máximos observados | 10 | 2.000 |
| Peticiones completadas | 105 | 28.927 |
| Errores HTTP | 0 % | 0 % |
| Comprobaciones correctas | 100 % | 100 % |
| p50 | 39,17 ms | 2.697,60 ms |
| p95 | 49,70 ms | 4.711,03 ms |
| Promedio de peticiones por segundo | 6,72 | 239,15 |
| Meta p95 < 1.500 ms | Cumplida | Incumplida |
| Código de salida de k6 | 0 | 99: umbral de latencia incumplido |

Los tiempos agregan todas las etapas; no son una medición aislada del tramo
de 2.000 usuarios. El máximo observado está en la métrica `vus.max`, no solo
en la capacidad configurada `vus_max`. El número de usuarios virtuales no
equivale a una tasa fija de 2.000 peticiones por segundo.

La API se ejecutó como un único proceso Express que monta la función HTTP
exportada del backend, con Auth y Firestore Emulator. No se simuló su respuesta,
pero tampoco se midió el autoescalado de Cloud Functions administrado, TLS,
internet, GPS ni las escrituras de viajes. Generador, API y base comparten
el computador; el resultado no certifica capacidad de producción.

Durante la carga se observaron al menos 2,69 GB libres de memoria del equipo;
el proceso de la API llegó a 696,54 MB de RSS. No se activó la interrupción por
memoria. Esas muestras no sustituyen un perfilado completo de recursos.

La ejecución inicial registró un aviso por la ubicación de la opción opcional
`gracefulRampDown`; k6 la ignoró y completó las etapas. El script entregado
ubica esa opción dentro del escenario y su configuración se validó con
`k6 inspect`. Las cifras conservadas corresponden a la ejecución registrada,
sin eliminar el aviso de sus logs.

Evidencias: [resumen de diez usuarios](k6-smoke-10.json),
[resumen de 2.000 usuarios](k6-2000.json), [registro completo](k6-2000.log) y
[entorno y memoria](k6-entorno.json). Consulta [Método y reproducción](../carga-k6.md).
