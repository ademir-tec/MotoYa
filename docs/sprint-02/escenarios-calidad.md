# Escenarios de calidad y medición

Los siguientes objetivos guían la verificación del recorrido del Sprint 02. La columna de evidencia distingue las comprobaciones automatizadas de las mediciones que requieren una ejecución específica.

| ID / atributo | Estímulo y entorno | Respuesta esperada / medida | Herramienta | Evidencia |
| --- | --- | --- | --- | --- |
| EC-01 Seguridad | Un cliente sin token llama a la API. | Rechazar con 401 antes de ejecutar el caso de uso. Ninguna solicitud creada. | Jest + Auth/Functions locales; Postman como exploración manual | `rest.test.cjs` e integración HTTP |
| EC-02 Integridad | Un APK envía `km: 0.01` o usa una cotización de otro pasajero. | Ignorar km del cliente; 404 para cotización ajena; conservar distancia del proveedor. | Jest y Firestore local | `quotes.test.cjs`, integración HTTP |
| EC-03 Concurrencia | Dos solicitudes usan una misma cotización al mismo tiempo. | Una creación 201, un conflicto 409 y un documento de solicitud. | Jest + Firestore/Functions locales | Integración HTTP; doble en memoria como apoyo |
| EC-04 Consistencia financiera | Dos cierres llegan simultáneamente para el mismo viaje. | Un descuento y un movimiento. El segundo cierre recibe 409. | Jest + Firestore local | `trips.test.cjs`, integración HTTP |
| EC-05 Resiliencia | El proveedor falla o no responde. | Timeout máximo configurado de 8 s; error controlado; sin cotización utilizable ni precio estimado en modo real. | Jest con adaptador HTTP y pruebas Flutter | `routing.test.cjs`, `server_quote_test.dart`. No equivale a una medición de interrupción de producción. |
| EC-06 Eficiencia | Se solicita la misma ruta dentro de 60 s. | Una consulta al proveedor mientras la entrada sigue vigente; repetir tras vencimiento. | Jest con reloj controlado y contador de llamadas | `routing.test.cjs` |
| EC-07 Mantenibilidad | Un cambio introduce dependencias externas en dominio/aplicación. | El control de arquitectura falla; compilación y pruebas detectan regresiones. | Python, TypeScript, Flutter Analyze y Jest | `tool/check_architecture.py` y pipeline |
| EC-08 Rendimiento | Usuarios consultan sus ofertas en entorno local con datos y token válidos. | Meta k6: p95 < 1.500 ms; fallos HTTP < 1%; comprobaciones > 99%. | k6, JSON y monitor de memoria | Ejecutado: p95 1.906,76 ms, errores 0 %, comprobaciones 100 %. Meta de latencia incumplida. |
| EC-09 Escalabilidad | Carga progresiva hasta 2.000 usuarios virtuales con cuentas distintas. | Observar degradación y recursos sin extrapolar capacidad de producción. | k6 + Auth/Firestore locales y host de la función HTTP | Máximo observado: 2.000 VU; 69.866 consultas. Entorno Express local, sin autoescalado de Cloud Functions administrado. |
| EC-10 Control de uso | Un usuario supera diez cotizaciones en un minuto. | Rechazar el siguiente intento con 429 sin consultar rutas. Restablecer cuota al cambiar de minuto. | Jest + contador persistente | `quotes.test.cjs` |

## Cómo medir

1. Ejecuta las pruebas funcionales y confirma los códigos HTTP.
2. Ejecuta la integración local para registrar tiempos por solicitud, p50 y p95. La muestra pequeña y el arranque de funciones impiden tratar estos valores como una certificación de rendimiento.
3. Para k6, inicia un entorno local persistente y crea una solicitud propia con un token del emulador. Usa esos valores solo en el entorno local.
4. Ejecuta el script con 25 usuarios; repite aumentando `MAX_VUS` si la máquina soporta la prueba. Conserva los JSON de cada ejecución.
5. Compara p95, tasa de errores, throughput y uso de CPU/memoria. En Firebase administrado incorpora lecturas/escrituras y costos. Este script restringe su destino a localhost; una prueba remota requiere otro plan de ejecución autorizado.

Ejemplo en PowerShell, desde `functions`, con k6 instalado:

```powershell
$env:ID_TOKEN = 'TOKEN_DEL_EMULADOR'
$env:REQUEST_ID = 'ID_SOLICITUD_PROPIA'
$env:MAX_VUS = '25'
k6 run --summary-export ../docs/sprint-02/evidencias/k6-25.json tools/quality/requests.k6.js
```

El token no se guarda en archivos del repositorio. La solicitud debe seguir disponible durante la prueba. Una prueba de consultas de ofertas no demuestra la capacidad de escrituras, seguimiento GPS ni del recorrido completo.
