# Resultados de la revisión final

Fecha de ejecución: 11 de diciembre de 2026, hora de Lima. Esta tabla se genera
desde los registros de esta carpeta. No reemplaza los registros anteriores de
Sprint 02 ni mezcla sus cifras con esta ejecución.

## Verificaciones funcionales

| Verificación | Resultado guardado |
| --- | --- |
| Flutter, suite completa | 209 pruebas aprobadas |
| Flutter, recorridos afectados tras último ajuste | 4 pruebas aprobadas |
| Flutter Analyze | Sin incidencias |
| Jest, cinco suites con cobertura seleccionada | 64 pruebas aprobadas |
| Unitarias Node | 12 pruebas aprobadas |
| E2E con SDK y emuladores | 4 pruebas aprobadas |
| Arquitectura | 242 bibliotecas; aprobado |
| Web, Chrome a 390 y 1440 px | Aprobado |

La cobertura de líneas seleccionadas es 75.57 % y la
cobertura de ramas es 59.83 %. No es la cobertura de
toda la app ni de todos los archivos del backend. La integración HTTP previa y
sus Actions exitosos se reutilizan; su SHA figura en la evidencia externa.

## Carga k6 por niveles

Fuente: `docs/sprint-02/evidencias/ejecuciones-k6/2026-12-11T14-48-58-066Z/k6-niveles.json`.
Se usan 20 segundos de subida, 40 segundos estables y 10 segundos de bajada por
nivel, con pausas entre ejecuciones. Las siguientes latencias corresponden al
tramo estable; el resultado también conserva umbrales de todas las fases.

| VU observados | Consultas estables | p95 estable | Errores estables | Checks correctos | Resultado |
| --- | --- | --- | --- | --- | --- |
| 100 | 3,917 | 32.01 ms | 0.00 % | 100.00 % | Cumple |
| 500 | 16,133 | 569.45 ms | 0.00 % | 100.00 % | Cumple |
| 1,000 | 16,681 | 1774.68 ms | 0.00 % | 100.00 % | No cumple; código 99 |
| 2,000 | 13,369 | 7980.30 ms | 0.00 % | 100.00 % | No cumple; código 99 |

El objetivo es p95 inferior a 1.500 ms, errores inferiores al 1 % y comprobaciones
superiores al 99 %. Los niveles fallidos completaron la medición y mantienen su
código de salida 99. No se modificaron los umbrales para convertirlos en éxitos.

El endpoint consulta ofertas de una solicitud propia con cuentas distintas.
Generador, API Express, Auth y Firestore Emulator comparten equipo; también hubo
otros procesos de verificación. No se midieron autoescalado administrado, una
base en producción, GPS ni carga de todo el recorrido de escritura. Los
resultados no constituyen un benchmark aislado ni una promesa para usuarios reales.
La mejora de caché de rutas no altera este endpoint de lectura de ofertas.

## Evidencia de interfaz y frontend

La suite de pantallas usa servicios simulados de forma explícita y verifica el
recorrido a 360 y 412 píxeles lógicos. El mapa de plataforma se sustituye por un
marcador de prueba. El backend se comprueba por separado con los SDK reales y
emuladores. Todavía se requiere una prueba en teléfono físico para comprobar
GPS, cámara, permisos, renderizado nativo y recepción de notificaciones.

La comprobación web valida recursos, FAQ, imágenes, errores JavaScript, ancho de
documento y posición del teléfono con movimiento reducido. Los tiempos de
pintado son locales y no se presentan como Core Web Vitals de producción.

## Acciones humanas y externas

- Ejecutar el protocolo de USABILIDAD.md con personas y completar usabilidad.csv.
- Probar en teléfono físico; no había uno conectado al ejecutar la revisión.
- Ensayar y realizar la exposición; el guion no acredita dominio oral.
- Activar TTL solo después de revisar su efecto en las cotizaciones del entorno
  elegido. La configuración está preparada y no está declarada como desplegada.
- Consultar PUBLICACION.md para la URL, el SHA y el resultado del CD.

## CI/CD del sistema en GitHub

La [ejecución de main](https://github.com/ademir-tec/MotoYa/actions/runs/48816509296) corresponde al commit `0d0f287432d0b76da59da9bd3e300a2812d4898d`. Estado comprobado: **completed / success**.

| Trabajo | Estado | Resultado |
| --- | --- | --- |
| backend | completed | success |
| flutter | completed | success |
| panel | completed | success |
| deploy-panel | completed | success |

La ejecución de revisión previa también aprobó backend, app, panel y APK. El despliegue del panel requiere la aprobación de los tres trabajos desde main. Consulta CICD_SISTEMA.md para distinguir CI, entrega del APK y CD web.

## APK demo descargado

Archivo: `apk/MotoYa-demo-CI-0d0f2874.apk`. Tamaño: 37,165,010 bytes. Procedencia: [Actions](https://github.com/ademir-tec/MotoYa/actions/runs/48816509296).

SHA-256: `01454b05cd57bc9bba2e9c772374d0fc1f000b62fc3c76ee409ec685cca1053c`.

Se verificaron el paquete independiente MotoYa Demo y la biblioteca ARM64. La comprobación del archivo no sustituye su instalación en un teléfono físico.
