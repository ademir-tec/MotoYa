# Estado del proyecto MotoYa

Última actualización: 25 de setiembre de 2026. Léelo al empezar una sesión nueva: resume lo construido, lo decidido con el dueño y lo que falta. Las reglas de negocio completas están en el documento de requerimientos (enlace en `CLAUDE.md`); este archivo no las repite.

## Quién es el dueño y cómo trabaja

- Álvaro Ademir (GitHub `ademir-tec`), de Huamanga. Escribe en español de Perú, a veces rápido y con errores de tipeo: interpretar la intención.
- Programa la app junto con Claude Code. Prefiere explicaciones simples, en español, sin jerga.
- Solo se sube a GitHub cuando él lo pide. Nunca subir `app/secrets.json`.
- Suele probar la app en el emulador mientras Claude la prueba: antes de tocar el emulador, tomar una captura para ver en qué pantalla está.
- Pide APK de prueba para celular de vez en cuando (ver "Cómo generar el APK").

## Qué hay construido (app Flutter en `app/`)

Todo lo del servidor está simulado con servicios falsos (`Fake…Service`) mientras no exista Firebase. El tiempo de los viajes simulados corre 10 veces más rápido.

**Registro:** bienvenida con el logo, elegir pasajero o conductor, celular con código SMS (en prueba siempre `123456`), avatar predefinido, **nombre** (lo ve el conductor) y **alias** único tipo `@usuario` (todo junto, no lo ve el conductor). Si el alias ya existe, la app pide otro y sugiere alias libres (`UsernameService`, simulado con `FakeUsernameService`).

**Pasajero:**
- Inicio con mapa, motos cercanas (moto roja semitransparente) y radio de 1.5 km.
- Punto de recojo por GPS al abrir, por lista de lugares o eligiendo en el mapa.
- Elegir en el mapa: pantalla casi completa, pin naranja para el recojo y el destino, la dirección carga cuando el mapa queda quieto 2 s, botón "Listo" y flecha para volver al inicio.
- Ruta por calles, tarifa recomendada (S/ 2.40 por km, nocturna +S/ 2.00), precio con botones o escrito a mano, pago en efectivo, Yape o Plin.
- "¿Es para otra persona?" (el PIN va por WhatsApp a quien viaja) y "Prefiero conductora" (20 s solo conductoras, luego todos).
- Búsqueda con ofertas y contraofertas, motivo al cancelar.
- Viaje en vivo: casco naranja con borde blanco en el mapa, PIN, espera gratis de 5 min y recargo, chat, compartir por WhatsApp, SOS con contactos, "¿Todo bien?" que activa el SOS a los 60 s, pago y reseña.
- Perfil pasajero según el diseño de Stitch: nombre y @alias, botón "Editar alias y avatar", reputación, viajes, puntualidad, método de pago preferido, contactos de emergencia, Mis viajes, sugerencias, reportar un problema, cerrar sesión y eliminar cuenta.

**Conductor:**
- Inicio con interruptor En línea, saldo con botón "Recargar" (o aviso del mes de lanzamiento) y solicitudes con la comisión MotoYa y lo que gana ("Ganas"). En el mes de lanzamiento la comisión sale tachada con S/ 0.00. Puede aceptar o pedir hasta S/ 3.00 más.
- Si el saldo no cubre la comisión de una solicitud, no la ve y aparece "Recarga para recibir solicitudes" (RN-12; hoy lo filtra la app porque el servidor es simulado).
- **Saldo MotoYa** (`/conductor/saldo`): solo sirve para pagar la comisión; las ganancias del conductor van aparte (el dueño pidió no mezclarlos). Muestra el saldo y el historial de recargas y comisiones. Recargar saldo (`/conductor/recarga`, según la imagen de Stitch) tiene botón "Historial" y los últimos 3 movimientos con "Ver todo"; además: montos S/ 10, 20, 50 u otro (mínimo S/ 10), Yape o Plin, número 965 479 649 con "Copiar", número de operación (6 a 8 dígitos) y captura del comprobante (`image_picker`). Queda "En revisión" hasta que soporte la confirma; la simulación la confirma a los 20 s.
- Al terminar un viaje fuera del mes de lanzamiento, la comisión se descuenta del saldo (lo hace el servidor simulado, `FakeWalletService`).
- Viaje con navegación paso a paso **dentro de la app** (nunca abre Google Maps ni Waze); la línea de la ruta se borra detrás del conductor mientras avanza. "Llegué" a 100 m, PIN con 3 intentos, espera y recargo, "No se presentó" a los 10 min, terminar, cobrar y calificar al pasajero.
- Perfil conductor según Stitch: rango con porcentaje y lo que falta para el siguiente, ganancias del día (sin relación con el saldo), cuadro "Saldo MotoYa" con "Recargar" y "Ver historial de movimientos", documentos con vencimiento, vehículo, contactos SOS y "Base MotoYa Huamanga" (soporte).
- Los datos del conductor son inventados ("Luis Gómez") hasta que exista el registro. La cuenta simulada ya salió del mes de lanzamiento, con S/ 21.50 de saldo, para ver la comisión; en la pantalla Saldo MotoYa hay un interruptor de prueba "mes de lanzamiento" (solo en modo demo).

**Pruebas:** 115 pruebas automáticas en `app/test`. Antes de subir: `dart format lib test`, `flutter analyze` y `flutter test` sin errores.

## Decisiones tomadas con el dueño

- **Mapa: Google Maps Platform**, con clave (proyecto de Google Cloud `motoya-509701`). Mapa, rutas (Routes API, modo auto) y direcciones (Geocoding API). Las rutas en modo moto de Google se cobran como Enterprise: apagadas. Si Google falla, la app cae al servicio gratuito por calles (OSRM en desarrollo, GraphHopper propio después) y al final a una línea recta.
- La clave está restringida a 4 APIs (Maps SDK for Android, Routes API, Geocoding API, Places API). Todavía **sin** restricción de "Apps de Android": para activarla hay que enviar primero las cabeceras `X-Android-Package` y `X-Android-Cert` en las llamadas (ya previsto en `GoogleRoutesService`) y agregar la SHA-1 `5B:21:88:8D:59:46:ED:09:6B:FB:9A:4E:89:09:9A:57:A7:BE:2D:54` (llave de desarrollo).
- Los cambios de restricciones de la clave tardan unos 5 minutos en aplicarse; mientras tanto Google responde `API_KEY_SERVICE_BLOCKED` a ratos.
- **Íconos del mapa** (en `app/assets/markers`, hechos con los PNG que dio el dueño, tamaños en `MapMarker`): moto roja semitransparente para motos cercanas (`moto.png`), casco naranja con borde blanco para "tu ubicación" durante el viaje y la del conductor (`rider.png`), pin naranja para recojo y destino (`pin.png`, `pin_icon.png` en listas). El 25 de setiembre el dueño pidió reducirlos: hoy miden 34 dp (moto y casco) y 50 dp (pin, con la mitad transparente). Si vienen de Flaticon con licencia gratuita, falta poner el crédito del autor en la app.
- **Alias único:** el pasajero tiene nombre (lo ve el conductor) y alias `@usuario` único para identificar la cuenta (RN-75 actualizada en el documento).
- **Logo** nuevo (pin y motociclista en rojo) en `app/assets/brand`; ícono de la app generado con `flutter_launcher_icons`.
- La dirección al elegir en el mapa se consulta solo tras 2 s de mapa quieto (pedido del dueño, para ahorrar consultas).
- La penalidad de S/ 3.00 va completa al conductor, que la cobra por su QR de Yape o Plin. El mes de lanzamiento no cobra comisión ni pide saldo. Rango Oro: sin descuento de comisión, solo prioridad.

## Hallazgos que conviene recordar

- **Lentitud del mapa en el emulador:** medido. El código de MotoYa tarda 2–5 ms por cuadro en release; el emulador tarda 30–45 ms en componer el mapa de Google con la app. Se probó quitar sombras y tarjetas, "hybrid composition" (peor) y el renderizador "latest" (igual). Falta medir en un celular real.
- Las coordenadas de **UNSCH** en `huamangaPlaces` están mal (caen por la zona del aeropuerto): hay que verificarlas.
- `uiautomator dump` no funciona mientras se ve el mapa de Google en el emulador (la pantalla nunca queda "inactiva"): tocar por coordenadas en esas pantallas.

## Cómo correr la app

- **Clave de Google:** copiar `app/secrets.example.json` a `app/secrets.json` y poner la clave. El dueño la tiene en Google Cloud (Claves y credenciales → "Maps Platform API Key" → Mostrar clave). Sin ese archivo la app usa los mapas gratuitos.
- **Android Studio:** File → Open → carpeta `app`. Hay tres configuraciones listas en `app/.run`: "MotoYa", "MotoYa pasajero" y "MotoYa conductor" (todas cargan `secrets.json`). Necesita el complemento Flutter; el SDK está en `C:\develop\flutter`.
- **Terminal (Git Bash):** `MSYS_NO_PATHCONV=1 flutter run -d emulator-5554 --dart-define=START_ROUTE=/pasajero --dart-define-from-file=secrets.json`. Emulador: `flutter emulators --launch Pixel_9`.
- **GPS del emulador en Huamanga:** `adb emu geo fix -74.2230 -13.1580` (adb en `C:/Users/alvar/AppData/Local/Android/sdk/platform-tools/adb.exe`).
- **Cómo generar el APK:** `flutter build apk --release --split-per-abi --dart-define=DEMO=true --dart-define-from-file=secrets.json`. El modo demo deja las ayudas de prueba ("entrar como conductor aprobado", PIN visible); nunca en la Play Store.

## Qué falta (en orden sugerido)

1. Probar el APK en un celular real (fluidez del mapa, GPS, íconos).
2. Restringir la clave de Google a la app de Android.
3. Búsqueda de direcciones escribiendo (Places API).
4. Registro del conductor con documentos y selfie (RF-C01 a RF-C05).
5. Saldo y recargas: las pantallas ya están (RF-C09 a RF-C11); falta el lado del servidor (Cloud Functions, subir la captura a Storage) y la cola de recargas en el panel de soporte.
6. Conectar Firebase (el dueño debe crear el proyecto): cuentas con SMS, datos, Cloud Functions para tarifas y dinero, notificaciones.
7. Panel de soporte `admin.motoya.pe` (carpeta `admin/`).
8. Corregir las coordenadas de UNSCH y revisar los demás lugares de Huamanga.
