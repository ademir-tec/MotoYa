# MotoYa

Mototaxi en moto lineal para Huamanga, Ayacucho (Perú), al estilo inDrive. Dominio: motoya.pe.

- Documento de requerimientos (fuente de verdad): https://claude.ai/code/artifact/c34a3541-32ea-47fa-b9a6-c83ccc3a65cb
- Prototipo interactivo: https://claude.ai/artifact/2gZokpaxo3aH1EUm65mwQe

Cuando una regla de negocio no esté clara, se consulta el documento (las reglas tienen ID: RN-xx, RF-xx, RNF-xx) antes de inventar un valor.

**Al empezar una sesión, leer `docs/ESTADO.md`:** qué está construido, lo decidido con el dueño, hallazgos y lo que falta. Actualizarlo al terminar un avance importante.

## Estructura

| Carpeta | Qué es |
| --- | --- |
| `app/` | App móvil Flutter (Android e iOS), una sola app con modo pasajero y modo conductor |
| `admin/` | Panel web Flutter de soporte y administración (`admin.motoya.pe`) |
| `functions/` | Cloud Functions de Firebase: toda la lógica de dinero, tarifas, comisiones, sanciones y estados |
| `docs/` | Documentación y material de referencia |

## Stack

- Flutter + Firebase (Auth con SMS, Firestore, Storage, Cloud Functions, Cloud Messaging, App Check, Crashlytics).
- Mapa, rutas y direcciones: Google Maps Platform cuando hay clave (Maps SDK, Routes API en modo auto, Geocoding API). Sin clave: MapLibre + OpenFreeMap, GraphHopper u OSRM, y Photon. Si Google falla, la app cae a los servicios gratuitos.
- Rutas en moto de Google (`TWO_WHEELER`) se cobran como Enterprise: apagadas por defecto (`GOOGLE_ROUTES_TWO_WHEELER`).

## Reglas que no se rompen

- La app nunca escribe tarifas, comisiones, saldo, penalidades, sanciones, rangos ni aprobaciones: solo Cloud Functions (sección 11 del documento).
- Reglas de Firestore y Storage con "negar por defecto".
- Ninguna clave secreta en el código ni en Git.
- Pagos fuera de la app (efectivo, Yape, Plin). Recargas de saldo por Yape al 965 479 649, confirmadas por soporte.
- Pasajero: solo avatares predefinidos, nunca fotos propias. Conductor: siempre su selfie verificada.

## Estilo visual

- Botones y acciones: naranja `#D9480F`. Logo y marca: rojo `#D92D20`. SOS: rojo `#DC2626`. Positivo: verde `#0E7A62`. Avisos: `#FFF1C2`. Texto `#15171C`, fondos `#FFFFFF` y `#F3F5F7`.
- Moderno, minimalista, fácil de usar: una acción principal por pantalla, botones de 48 dp o más.

## Desarrollo

- Android Studio: abrir la carpeta `app`; las configuraciones de `app/.run` ya cargan `secrets.json`.
- Correr en el emulador desde Git Bash: `MSYS_NO_PATHCONV=1 flutter run -d emulator-5554 --dart-define=START_ROUTE=/pasajero` (sin `MSYS_NO_PATHCONV`, Git Bash convierte `/pasajero` en una ruta de Windows).
- Rutas y direcciones: en desarrollo se usan la demo pública de OSRM y Photon público. Con servidores propios: `--dart-define=GRAPHHOPPER_URL=...` y `--dart-define=PHOTON_URL=...`.
- Conductores, ofertas y viaje son simulados (`FakeOfferService`, `FakeTripService`, tiempo ×10) hasta conectar Firebase; se cambian en sus providers.
- Clave de Google Maps: copiar `app/secrets.example.json` a `app/secrets.json` (ignorado por Git), poner la clave y agregar `--dart-define-from-file=secrets.json` a `flutter run` y `flutter build`. La misma clave llega al SDK de Android por `build.gradle.kts`.
- Logo: `app/assets/brand/`. Tras cambiarlo, `dart run flutter_launcher_icons` regenera los íconos.
- APK de prueba para celular: `flutter build apk --release --split-per-abi --dart-define=DEMO=true --dart-define-from-file=secrets.json` (el modo demo mantiene las ayudas de prueba; nunca en la versión de la Play Store). El APK de `arm64-v8a` se copia a `apk/MotoYa.apk` (carpeta ignorada por Git). Cuando el dueño pide "actualiza el APK", solo se regenera y se reemplaza ese archivo; no hace falta enviárselo.
- El conductor navega dentro de la app (sin abrir Google Maps ni Waze). El proveedor de mapa y rutas puede cambiar (posiblemente Google Maps Platform): mantenerlo detrás de sus interfaces.
- Diseño de referencia: `docs/stitch` (pantallas de Stitch).
- Antes de subir: `dart format lib test`, `flutter analyze` y `flutter test` sin errores.

## Convenciones

- Texto de la interfaz en español de Perú; precios con el formato `S/ 7.80`.
- Código, nombres de variables y comentarios en inglés.
- Android primero; iOS después (requiere Mac o Codemagic).
