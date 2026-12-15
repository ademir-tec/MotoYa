# Prueba de carga local con k6

Esta guía permite reproducir la prueba del Sprint 02 y explicar qué significan sus resultados. k6 genera usuarios virtuales: procesos lógicos que ejecutan solicitudes HTTP. No requiere 2.000 teléfonos ni representa automáticamente a 2.000 usuarios reales de producción.

## Operación medida

Cada usuario virtual consulta las ofertas de su propia solicitud mediante `GET /api/v1/requests/{id}/offers`. La respuesta debe tener HTTP 200 y una oferta. Cada iteración espera un segundo después de la respuesta, por lo que los usuarios virtuales no equivalen a una tasa fija de peticiones por segundo.

Se crean 2.000 identidades diferentes con teléfono en Auth local, 2.000 perfiles, 2.000 solicitudes y una oferta por solicitud. Los datos se siembran antes de medir. La prueba de lectura no mide el alta de cuentas, las escrituras del recorrido completo, la navegación GPS ni la consulta del proveedor de rutas.

## Entorno

| Componente | Configuración |
| --- | --- |
| Generador | k6 2.4.0 para Windows; distribución oficial y SHA-256 verificado |
| API | La función HTTP exportada `api`, montada en Express local, puerto 8876 |
| Casos de uso | Los mismos del backend compilado; no se simula el resultado de la consulta |
| Autenticación | SDK Admin contra Auth Emulator, puerto 9299; token distinto por usuario |
| Persistencia | Firestore Emulator, puerto 8180; documentos y consultas reales del emulador |
| Proyecto | `demo-motoya`, sin operaciones en un proyecto de producción |
| Transporte | HTTP local; no mide TLS, internet ni infraestructura administrada |
| Recursos | JVM limitada a 1 GB de heap; API, generador y emuladores comparten el equipo |

El host Express evita que el emulador de Functions cree trabajadores adicionales durante una carga grande en el equipo. Esto conserva el controlador y la lógica de la API, pero **no mide el autoescalado ni la capacidad de Cloud Functions administrado**. El rendimiento del propio generador y del computador puede limitar la medición.

## Etapas

Primero se ejecuta una prueba pequeña de diez usuarios virtuales. Si aprueba, se ejecuta la carga progresiva:

| Etapa | Duración | Objetivo de usuarios virtuales |
| --- | --- | --- |
| Inicio | 10 s | 1 |
| Subida inicial | 10 s | 10 |
| Carga pequeña | 10 s | 25 |
| Carga intermedia | 10 s | 100 |
| Subida | 15 s | 500 |
| Subida | 15 s | 1.000 |
| Subida al máximo | 20 s | 2.000 |
| Sostenimiento | 20 s | 2.000 |
| Bajada | 10 s | 0 |

La duración de las etapas principales suma dos minutos. El informe de k6 indica los usuarios virtuales realmente observados y las iteraciones completadas o interrumpidas; el objetivo configurado por sí solo no demuestra que se alcanzó.

## Criterios de evaluación

- p95 de respuesta menor de 1.500 ms.
- Menos de 1 % de errores HTTP.
- Más de 99 % de comprobaciones correctas.

Una prueba que llega a 2.000 usuarios y falla estos criterios se informa como carga ejecutada con objetivos incumplidos. No se presenta como capacidad aprobada. El monitor conserva muestras de memoria y detiene el generador si detecta menos de 1 GB libre en Windows; en ese caso se registra la interrupción.

## Reproducir

Necesitas Node, Java, Firebase CLI y el binario oficial de k6. Desde `functions`, define la ubicación del ejecutable y ejecuta:

```powershell
$env:K6_BINARY = 'C:\RUTA\k6.exe'
npm run test:load
```

Reemplaza `C:\RUTA\k6.exe` por la ruta del ejecutable. En este equipo el runner también busca la distribución temporal verificada dentro de `.codex-work/k6`. El script inicia emuladores aislados con `firebase.loadtest.json` y borra el archivo temporal de tokens al terminar. No se publican credenciales en las evidencias.

## Evidencias

El runner guarda el resumen JSON y el registro de cada ejecución en `docs/sprint-02/evidencias`. `k6-entorno.json` identifica entorno, horas, códigos de salida, interrupciones y muestras de memoria. Revisa esos archivos junto con [Resultados](evidencias/RESULTADOS.md).

La distribución utilizada está en la [publicación oficial de k6 2.4.0](https://github.com/grafana/k6/releases/tag/v2.4.0).

## Cómo explicarlo

“Probé una operación de mi backend con k6. Cada usuario virtual tiene una cuenta y consulta su propia solicitud. La carga sube poco a poco hasta 2.000 y se mantiene veinte segundos. Revisamos el tiempo que cubre al 95 % de las respuestas y cuántas fallaron. La prueba corre en un equipo local, por eso no equivale a certificar la capacidad del servicio en la nube.”
