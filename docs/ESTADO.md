# Estado del proyecto MotoYa

Última actualización: 26 de setiembre de 2026. Léelo al empezar una sesión nueva: resume lo construido, lo decidido con el dueño y lo que falta. Las reglas de negocio completas están en el documento de requerimientos (enlace en `CLAUDE.md`); este archivo no las repite.

## Quién es el dueño y cómo trabaja

- Álvaro Ademir (GitHub `ademir-tec`), de Huamanga. Escribe en español de Perú, a veces rápido y con errores de tipeo: interpretar la intención.
- Programa la app junto con Claude Code. Prefiere explicaciones simples, en español, sin jerga.
- Solo se sube a GitHub cuando él lo pide. Nunca subir `app/secrets.json`.
- Suele probar la app en el emulador mientras Claude la prueba: antes de tocar el emulador, tomar una captura para ver en qué pantalla está.
- Pide APK de prueba para celular de vez en cuando (ver "Cómo generar el APK"). Va siempre en `apk/MotoYa.apk` dentro del proyecto; cuando dice "actualiza", solo se regenera y se reemplaza ese archivo.

## Qué hay construido (app Flutter en `app/`)

Todo lo del servidor está simulado con servicios falsos (`Fake…Service`) mientras no exista Firebase. El tiempo de los viajes simulados corre 10 veces más rápido.

**Registro:** bienvenida con el logo, elegir pasajero o conductor, celular con código SMS (en prueba siempre `123456`), avatar predefinido, **nombre** (lo ve el conductor) y **alias** único tipo `@usuario` (todo junto, no lo ve el conductor). Si el alias ya existe, la app pide otro y sugiere alias libres (`UsernameService`, simulado con `FakeUsernameService`).

**Pasajero:**
- Inicio con mapa, motos cercanas (moto roja semitransparente) y radio de 1.5 km.
- Punto de recojo por GPS al abrir, por lista de lugares, buscando la dirección al escribir (Google Places, respaldo Photon; desde 3 letras, con una sesión de búsqueda por hoja para pagar una sola consulta) o eligiendo en el mapa.
- Elegir en el mapa: pantalla casi completa, pin naranja para el recojo y el destino, la dirección carga cuando el mapa queda quieto 2 s, botón "Listo" y flecha para volver al inicio.
- Ruta por calles, tarifa recomendada (S/ 2.14 por km desde el 26 set 2026, nocturna +S/ 2.00, mínimo S/ 3.00), precio con botones o escrito a mano, pago en efectivo, Yape o Plin.
- "¿Es para otra persona?" (el PIN va por WhatsApp a quien viaja).
- Búsqueda con ofertas y contraofertas, motivo al cancelar.
- Viaje en vivo: casco naranja con borde blanco en el mapa, PIN, espera gratis de 5 min y recargo, chat, compartir por WhatsApp, SOS con contactos, "¿Todo bien?" que activa el SOS a los 60 s, pago y reseña. Cancelar nunca cuesta dinero.
- Advertencias: "No se presentó" y cancelar después de "Llegué" (`TripOutcome.cancelledLate`) dan una advertencia (1 de 2, 2 de 2). Cada una se borra a los 90 días; 3 dentro de 90 días suspenden la cuenta de pasajero, y la suspensión no se levanta sola (`SuspendedView` en lugar del inicio, con "Escribir a soporte"). El perfil muestra las advertencias activas y cuándo se borra la próxima. Hoy se cuenta desde el historial del teléfono (`PassengerStanding.fromTrips`); después lo hará el servidor.
- Perfil pasajero según el diseño de Stitch: nombre y @alias, botón "Editar alias y avatar", reputación, viajes, puntualidad, método de pago preferido, contactos de emergencia, Mis viajes, sugerencias, reportar un problema, cerrar sesión y eliminar cuenta.

**Conductor:**
- Solicitudes: varias a la vez en tarjetas cortas (origen → destino, km, precio, pasajero, comisión estimada en rojo, "Aceptar", "Pedir más" y X). El mapa no dibuja rutas hasta aceptar (se achica a 24 % cuando hay tarjetas). Una respuesta pendiente a la vez: las demás quedan en pausa. Cada solicitud vence a los 45 s y queda 2 s en gris ("Ya no está disponible") para que la lista no se mueva bajo el dedo. El servicio simulado envía hasta 4 abiertas (`FakeDriverRequestService`, eventos `RequestArrived`/`RequestWithdrawn`).
- Conectarse pide la ubicación: primero el aviso de MotoYa (RF-C24), luego el permiso de Android "mientras se usa la app". Sin ubicación no se conecta (muestra el motivo y "Ajustes"). En línea, la posición sigue con un servicio en primer plano y la notificación fija "MotoYa: estás en línea" (`GeolocatorLocationTracker`), sin pedir "todo el tiempo". La posición se publica en `DriverPresenceService` y aparece como moto cercana en el mapa del pasajero (hoy solo en el mismo teléfono; con Firebase, en todos). Fuera de Huamanga, las compilaciones demo usan la Plaza Mayor.
- Registro en 5 pasos (`/conductor/registro/formulario`): nombre, DNI y selfie con la cámara frontal; moto con foto y placa; DNI, licencia B-IIb, SOAT (con vencimiento), tarjeta de propiedad y antecedentes opcional; QR de Yape o Plin (opcional, para cobrar el viaje); revisar y aceptar términos. Pantalla de estado (`/conductor/registro/estado`): en revisión, observado (corregir solo la foto observada y reenviar), aprobado o rechazado. La revisión de soporte se simula con botones de prueba (modo demo). Fotos con `image_picker` (`photoPickerProvider`).
- Inicio con interruptor En línea, saldo con botón "Recargar" (o aviso del mes de lanzamiento) y solicitudes con la comisión MotoYa y lo que gana ("Ganas"). En el mes de lanzamiento la comisión sale tachada con S/ 0.00. Puede aceptar o pedir hasta S/ 3.00 más.
- Si el saldo no cubre la comisión de una solicitud, no la ve y aparece "Recarga para recibir solicitudes" (RN-12; hoy lo filtra la app porque el servidor es simulado).
- **Saldo MotoYa** (`/conductor/saldo`): solo sirve para pagar la comisión; las ganancias del conductor van aparte (el dueño pidió no mezclarlos). Muestra el saldo y el historial de recargas y comisiones. Recargar saldo (`/conductor/recarga`, según la imagen de Stitch) tiene botón "Historial" y los últimos 3 movimientos con "Ver todo"; además: montos S/ 10, 20, 50 u otro (mínimo S/ 10), Yape o Plin, número 965 479 649 con "Copiar", número de operación (6 a 8 dígitos) y captura del comprobante (`image_picker`). Queda "En revisión" hasta que soporte la confirma; la simulación la confirma a los 20 s.
- Al terminar un viaje fuera del mes de lanzamiento, la comisión se descuenta del saldo (lo hace el servidor simulado, `FakeWalletService`).
- Viaje con navegación paso a paso **dentro de la app** (nunca abre Google Maps ni Waze); la línea de la ruta se borra detrás del conductor mientras avanza. "Llegué" a 100 m, PIN con 3 intentos, espera gratis de 5 min y recargo, "No se presentó" desde los 3 min si está a 30 m o menos del punto de recojo (el botón explica por qué aún no se activa; el servidor simulado también revisa la distancia), terminar, cobrar y calificar al pasajero.
- Pantalla "¡Viaje terminado!" (conductor y pasajero) con check verde animado (`TripDoneHeader`). El conductor ve un cuadro verde "Cobra a {nombre}" con el monto y el medio de pago, y otro con recorrido, comisión, "Ganas" y saldo.
- Perfil conductor según Stitch: rango con porcentaje y lo que falta para el siguiente, ganancias del día (sin relación con el saldo), cuadro "Saldo MotoYa" con "Recargar" y "Ver historial de movimientos", documentos con vencimiento, vehículo, contactos SOS y "Base MotoYa Huamanga" (soporte).
- Los datos del conductor son inventados ("Luis Gómez") hasta que exista el registro. La cuenta simulada ya salió del mes de lanzamiento, con S/ 21.50 de saldo, para ver la comisión; en la pantalla Saldo MotoYa hay un interruptor de prueba "mes de lanzamiento" (solo en modo demo).

**Pruebas:** 136 pruebas automáticas en `app/test`. Antes de subir: `dart format lib test`, `flutter analyze` y `flutter test` sin errores.

## Decisiones tomadas con el dueño

- **Mapa: Google Maps Platform**, con clave (proyecto de Google Cloud `motoya-509701`). Mapa, rutas (Routes API, modo auto) y direcciones (Geocoding API). Las rutas en modo moto de Google se cobran como Enterprise: apagadas. Si Google falla, la app cae al servicio gratuito por calles (OSRM en desarrollo, GraphHopper propio después) y al final a una línea recta.
- La clave está restringida a 4 APIs (Maps SDK for Android, Routes API, Geocoding API, Places API). Todavía **sin** restricción de "Apps de Android": para activarla hay que enviar primero las cabeceras `X-Android-Package` y `X-Android-Cert` en las llamadas (ya previsto en `GoogleRoutesService`) y agregar la SHA-1 `5B:21:88:8D:59:46:ED:09:6B:FB:9A:4E:89:09:9A:57:A7:BE:2D:54` (llave de desarrollo).
- Los cambios de restricciones de la clave tardan unos 5 minutos en aplicarse; mientras tanto Google responde `API_KEY_SERVICE_BLOCKED` a ratos.
- **Íconos del mapa** (en `app/assets/markers`, hechos con los PNG que dio el dueño, tamaños en `MapMarker`): moto roja semitransparente para motos cercanas (`moto.png`), casco naranja con borde blanco para "tu ubicación" durante el viaje y la del conductor (`rider.png`), pin naranja para recojo y destino (`pin.png`, `pin_icon.png` en listas). El 25 de setiembre el dueño pidió reducirlos: hoy miden 34 dp (moto y casco) y 50 dp (pin, con la mitad transparente). Si vienen de Flaticon con licencia gratuita, falta poner el crédito del autor en la app.
- **Arquitectura:** cliente–servidor sin servidor propio (serverless: Firebase + Cloud Functions por eventos) y, dentro de la app, capas por función con puertos y adaptadores (interfaces de rutas, direcciones y servicios de negocio). Diagramas en `docs/arquitectura/` (el HTML es la fuente; el PNG se genera con Edge sin ventana) y en la sección 8 del documento de requerimientos. El PDF del documento está en `docs/MotoYa-Documento-de-requerimientos.pdf`.
- **Lugares de Huamanga** (`huamangaPlaces`): corregidos el 26 set con Google Geocoding y OpenStreetMap (la UNSCH se reemplazó por Puerta 1, Av. Independencia 461, y Puerta 2, Av. Universitaria, a pedido del dueño; Terminal Terrestre en Emadi, Terminal Sur nueva; se quitaron San Juan Bautista y Jesús Nazareno porque no se pudieron ubicar bien). Falta confirmarlos en la calle.
- **Todas las llamadas a Google** (rutas, direcciones y búsqueda) envían `X-Android-Package` y `X-Android-Cert` cuando `GOOGLE_ANDROID_CERT_SHA1` está en `secrets.json` (ya puesto en esta PC). Así la clave ya se puede restringir a la app de Android.
- **Alias único:** el pasajero tiene nombre (lo ve el conductor) y alias `@usuario` único para identificar la cuenta (RN-75 actualizada en el documento).
- **Logo** nuevo (pin y motociclista en rojo) en `app/assets/brand`; ícono de la app generado con `flutter_launcher_icons`.
- La dirección al elegir en el mapa se consulta solo tras 2 s de mapa quieto (pedido del dueño, para ahorrar consultas).
- **"Prefiero conductora" retirado** (26 set 2026): en Huamanga casi no hay conductoras. El registro ya no pide el sexo. El mapa del inicio del pasajero ocupa el 52 % de la pantalla.
- **Comisión de MotoYa: S/ 0.333 por km** de la ruta planeada, redondeada al céntimo (3.2 km = S/ 1.07), desde el 26 set 2026 (antes S/ 1.00 cada 3 km). `DriverRules.commission`.
- **Sin deuda para el pasajero** (26 set 2026, RN-34 a RN-37 del documento): no hay penalidad en dinero. No presentarse o cancelar con el conductor esperando = advertencia, que se borra a los 90 días; 3 en 90 días = suspensión (la levanta solo soporte). El conductor no recibe dinero por la espera. Cambiar de alias no evita la suspensión: la cuenta es el celular verificado por SMS y el servidor debe bloquear también el teléfono (identificador de instalación + Play Integrity) al conectar Firebase (RN-72). El mes de lanzamiento no cobra comisión ni pide saldo. Rango Oro: sin descuento de comisión, solo prioridad.
- **Espera y "No se presentó"** (26 set 2026, RN-35): la espera gratis sigue en 5 min (luego S/ 0.50 por minuto), pero el conductor puede marcar "No se presentó" desde los 3 min, solo si está a 30 m o menos del punto acordado (no puede quedarse mucho tiempo estacionado). `WaitRules.noShowAfter` y `WaitRules.noShowWithinMeters`.

## Hallazgos que conviene recordar

- **GPS del emulador trabado** (27 set 2026): tras cerrar el emulador Pixel_9, Android se quedaba colgado al registrar el escucha de satélites (`registerGnssNmeaCallback`, lo llama `geolocator` en cada consulta) y la app mostraba "Buscando tu ubicación…" hasta dar "no responde". Es del emulador (en `dumpsys location` la posición sí estaba). `current()` ahora tiene un tope propio de 12 s, pero no sirve si Android bloquea el hilo principal. Si pasa: borrar datos del emulador (Wipe Data) o probar en un celular real.
- **Lentitud del mapa en el emulador:** medido. El código de MotoYa tarda 2–5 ms por cuadro en release; el emulador tarda 30–45 ms en componer el mapa de Google con la app. Se probó quitar sombras y tarjetas, "hybrid composition" (peor) y el renderizador "latest" (igual). Falta medir en un celular real.
- `uiautomator dump` no funciona mientras se ve el mapa de Google en el emulador (la pantalla nunca queda "inactiva"): tocar por coordenadas en esas pantallas.

## Cómo correr la app

- **Clave de Google:** copiar `app/secrets.example.json` a `app/secrets.json` y poner la clave. El dueño la tiene en Google Cloud (Claves y credenciales → "Maps Platform API Key" → Mostrar clave). Sin ese archivo la app usa los mapas gratuitos.
- **Android Studio:** File → Open → carpeta `app`. Hay tres configuraciones listas en `app/.run`: "MotoYa", "MotoYa pasajero" y "MotoYa conductor" (todas cargan `secrets.json`). Necesita el complemento Flutter; el SDK está en `C:\develop\flutter`.
- **Terminal (Git Bash):** `MSYS_NO_PATHCONV=1 flutter run -d emulator-5554 --dart-define=START_ROUTE=/pasajero --dart-define-from-file=secrets.json`. Emulador: `flutter emulators --launch Pixel_9`.
- **GPS del emulador en Huamanga:** `adb emu geo fix -74.2230 -13.1580` (adb en `C:/Users/alvar/AppData/Local/Android/sdk/platform-tools/adb.exe`).
- **Cómo generar el APK:** `flutter build apk --release --split-per-abi --dart-define=DEMO=true --dart-define-from-file=secrets.json`. El modo demo deja las ayudas de prueba ("entrar como conductor aprobado", PIN visible); nunca en la Play Store. Después, copiar `app/build/app/outputs/flutter-apk/app-arm64-v8a-release.apk` a `apk/MotoYa.apk` (la carpeta `apk/` no se sube a Git).

## Qué falta (en orden sugerido)

1. Probar el APK en un celular real (fluidez del mapa, GPS, íconos, cámara).
2. **El dueño, en Google Cloud:** agregar "Places API (New)" a las APIs permitidas de la clave (hoy responde `API_KEY_SERVICE_BLOCKED` y la búsqueda cae a Photon) y luego restringir la clave a "Apps de Android" con el paquete `pe.motoya.motoya` y la SHA-1 de esta PC.
3. Registro del conductor: falta el lado del servidor (subir fotos a Storage, cola de revisión en el panel) y usar los datos aprobados en el perfil y en las solicitudes (hoy siguen los de "Luis Gómez").
5. Saldo y recargas: las pantallas ya están (RF-C09 a RF-C11); falta el lado del servidor (Cloud Functions, subir la captura a Storage) y la cola de recargas en el panel de soporte.
6. Conectar Firebase (el dueño debe crear el proyecto): cuentas con SMS, datos, Cloud Functions para tarifas y dinero, notificaciones.
7. Panel de soporte `admin.motoya.pe` (carpeta `admin/`).
8. Confirmar en la calle los lugares de Huamanga.
