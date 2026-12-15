# Ejecutar y comprobar el Sprint 02

Necesitas Node.js 22, npm, Java 21 o superior, Firebase CLI 15.31.0, Python 3 y Flutter compatible con el proyecto. Los comandos se ejecutan en una terminal desde la raíz de MotoYa, salvo que se indique otra carpeta.

## Pruebas de backend y cobertura

```powershell
cd functions
npm ci
npm run test:coverage
npm test
```

La primera suite ejecuta Jest y produce `functions/coverage/sprint2/index.html`, `lcov.info` y `coverage-summary.json`. La segunda conserva las pruebas unitarias previas con el ejecutor de Node. La cobertura corresponde a los archivos seleccionados en `jest.config.cjs`; no representa todos los archivos del backend.

## Integración REST reproducible

Cierra los emuladores de pruebas anteriores que ocupen 5001, 8080 o 9099. No cierres servicios que no reconozcas. Desde `functions`, ejecuta:

```powershell
npm run test:integration
```

Este comando realiza los siguientes pasos:

1. Compila TypeScript.
2. Inicia Auth, Firestore y Functions con el proyecto local `demo-motoya`.
3. Inicia un proveedor HTTP de rutas fijo en `127.0.0.1:8799` dentro de la suite.
4. Crea identidades y datos sintéticos; verifica autenticación, reglas, documentación, cotización y recorrido del viaje. Ejecuta consultas de ofertas en grupos de cinco.
5. Guarda tiempos y códigos HTTP en `docs/sprint-02/evidencias/integracion-http.json`. No guarda tokens ni PIN.
6. Elimina los documentos del recorrido e intenta cerrar los servicios al terminar.

Esta suite de integración usa el ejecutor nativo de Node para cargar los SDK; las pruebas de negocio y cobertura usan Jest. Confirma que la integración termina con todas sus pruebas aprobadas. Si falla una aserción, los tiempos del JSON no convierten la ejecución en exitosa.

## Abrir Swagger para una revisión manual

La integración automática termina los emuladores. Para mantener Swagger disponible, inicia otro entorno local desde la raíz:

```powershell
firebase emulators:start --project demo-motoya --only auth,firestore,functions
```

Abre [Swagger local](http://127.0.0.1:5001/demo-motoya/southamerica-west1/api/docs). El contrato también está en `/openapi.json`. Para ejecutar operaciones, usa un Firebase ID Token de un usuario del emulador con teléfono verificado y perfil activo. La creación automática de esos usuarios pertenece a la suite de integración; no es un registro público adicional.

Para cotizar manualmente necesitas además un proveedor OSRM compatible configurado en `ROUTING_URL`. El proveedor fijo de la suite solo existe durante esa ejecución. El mensaje de proveedor no configurado en Swagger no se corrige agregando kilómetros en la petición.

## App Flutter

Desde `app`, ejecuta:

```powershell
flutter pub get
flutter analyze
flutter test
```

El modo demo mantiene el recorrido simulado. El modo real (`LIVE=true`) requiere una versión del backend que incluya `createRideQuote` y la solicitud con `quoteId`. Configura Firebase con los archivos locales del proyecto; no los publiques si contienen configuración reservada. Para una máquina de CI sin configuración, `dart run tool/prepare_ci.dart` genera opciones ficticias solo si no existe `lib/firebase_options.dart`.

La app en un emulador Android alcanza el equipo mediante `10.0.2.2`. Sus opciones `EMULATORS=true` y `TEST_LOGIN_UID` ya existen, pero el proyecto y los usuarios deben coincidir con el Firebase configurado en la app. Las pruebas HTTP de este entregable usan `demo-motoya`; no se debe afirmar que eso conecta automáticamente el APK de producción.

No reemplaces un APK destinado a usuarios reales con una compilación que requiere un backend aún no desplegado. Este trabajo verifica el código local y conserva separado el despliegue.

## Arquitectura y CI

Desde la raíz:

```powershell
python tool/check_architecture.py
```

El workflow `.github/workflows/sprint2.yml` prepara compilación, pruebas, cobertura, integración y análisis Flutter al publicarse en GitHub. No despliega Functions ni la app. La ejecución local no demuestra que el workflow ya corrió en GitHub.

## Proveedor para operación real

`ROUTING_URL` es configuración exclusiva del servidor. Debe apuntar a un servicio OSRM compatible propio o contratado con HTTPS. La implementación usa el perfil `driving`; valida las reglas de circulación y cobertura antes de usarlo como ruteo de motocicletas. El proveedor público de demostración no se selecciona automáticamente.

Si se incorpora un proveedor con credenciales, sus secretos corresponden a Secret Manager y al backend. La clave del SDK de mapas móvil es diferente: debe restringirse por aplicación Android, paquete y certificado, y por API. Ubicarla en un archivo ignorado evita publicarla en Git, pero no la vuelve invisible dentro del APK.
