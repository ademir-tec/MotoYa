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

**Registro:** bienvenida con el logo, elegir pasajero o conductor, celular con código SMS (en prueba siempre `123456`), avatar predefinido y alias.

**Pasajero:**
- Inicio con mapa, motos cercanas (casco naranja semitransparente) y radio de 1.5 km.
- Punto de recojo por GPS al abrir, por lista de lugares o eligiendo en el mapa.
- Elegir en el mapa: pantalla casi completa, ícono de persona verde para el recojo y pin verde para el destino, la dirección carga cuando el mapa queda quieto 2 s, botón "Listo" y flecha para volver al inicio.
- Ruta por calles, tarifa recomendada (S/ 2.40 por km, nocturna +S/ 2.00), precio con botones o escrito a mano, pago en efectivo, Yape o Plin.
- "¿Es para otra persona?" (el PIN va por WhatsApp a quien viaja) y "Prefiero conductora" (20 s solo conductoras, luego todos).
- Búsqueda con ofertas y contraofertas, motivo al cancelar.
- Viaje en vivo: moto roja en el mapa, PIN, espera gratis de 5 min y recargo, chat, compartir por WhatsApp, SOS con contactos, "¿Todo bien?" que activa el SOS a los 60 s, pago y reseña.
- Perfil pasajero según el diseño de Stitch: reputación, viajes, puntualidad, método de pago preferido, contactos de emergencia, Mis viajes, sugerencias, reportar un problema, cerrar sesión y eliminar cuenta.

**Conductor:**
- Inicio con interruptor En línea, aviso del mes de lanzamiento y solicitudes con la comisión. Puede aceptar o pedir hasta S/ 3.00 más.
- Viaje con navegación paso a paso **dentro de la app** (nunca abre Google Maps ni Waze), "Llegué" a 100 m, PIN con 3 intentos, espera y recargo, "No se presentó" a los 10 min, terminar, cobrar y calificar al pasajero.
- Perfil conductor según Stitch: rango y lo que falta para el siguiente, documentos con vencimiento, vehículo y ganancias del día.
- Los datos del conductor son inventados ("Luis Gómez") hasta que exista el registro.

**Pruebas:** 97 pruebas automáticas en `app/test`. Antes de subir: `dart format lib test`, `flutter analyze` y `flutter test` sin errores.

## Decisiones tomadas con el dueño

- **Mapa: Google Maps Platform**, con clave (proyecto de Google Cloud `motoya-509701`). Mapa, rutas (Routes API, modo auto) y direcciones (Geocoding API). Las rutas en modo moto de Google se cobran como Enterprise: apagadas. Si Google falla, la app cae al servicio gratuito por calles (OSRM en desarrollo, GraphHopper propio después) y al final a una línea recta.
- La clave está restringida a 4 APIs (Maps SDK for Android, Routes API, Geocoding API, Places API). Todavía **sin** restricción de "Apps de Android": para activarla hay que enviar primero las cabeceras `X-Android-Package` y `X-Android-Cert` en las llamadas (ya previsto en `GoogleRoutesService`) y agregar la SHA-1 `5B:21:88:8D:59:46:ED:09:6B:FB:9A:4E:89:09:9A:57:A7:BE:2D:54` (llave de desarrollo).
- Los cambios de restricciones de la clave tardan unos 5 minutos en aplicarse; mientras tanto Google responde `API_KEY_SERVICE_BLOCKED` a ratos.
- **Íconos del mapa** (en `app/assets/markers`, hechos con los PNG que dio el dueño): casco naranja semitransparente para motos cercanas, moto roja para la moto del viaje, persona verde `#0E7A62` para el punto de recojo, pin verde `#0E7A62` para el destino. Si vienen de Flaticon con licencia gratuita, falta poner el crédito del autor en la app.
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
5. Saldo y recargas por Yape del conductor (RF-C09 a RF-C11).
6. Conectar Firebase (el dueño debe crear el proyecto): cuentas con SMS, datos, Cloud Functions para tarifas y dinero, notificaciones.
7. Panel de soporte `admin.motoya.pe` (carpeta `admin/`).
8. Corregir las coordenadas de UNSCH y revisar los demás lugares de Huamanga.
