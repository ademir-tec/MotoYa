# MotoYa

Aplicación móvil para pedir moto lineal como taxi en Huamanga, Ayacucho. El pasajero propone un precio, los conductores cercanos aceptan o contraofertan, y el viaje queda registrado con PIN, seguimiento, SOS y calificación. Un panel web permite al equipo de soporte aprobar conductores, confirmar recargas y atender alertas.

Proyecto del curso Arquitectura de Software, Escuela Profesional de Ingeniería de Sistemas, UNSCH.

<p>
  <img src="docs/entrega-final/img/p3.png" width="200" alt="Ruta y tarifa recomendada">
  <img src="docs/entrega-final/img/p5.png" width="200" alt="Viaje asignado con PIN">
  <img src="docs/entrega-final/img/c3.png" width="200" alt="Fin del viaje en el modo conductor">
</p>

## Entrega final

| Entregable | Archivo |
| --- | --- |
| Informe | [PDF](docs/entrega-final/MotoYa-Informe-final.pdf) · [Word](docs/entrega-final/MotoYa-Informe-final.docx) |
| Presentación | [PowerPoint](docs/entrega-final/MotoYa-Presentacion.pptx) · [PDF](docs/entrega-final/MotoYa-Presentacion.pdf) |
| Video explicativo | [Video](docs/entrega-final/MotoYa-Video.mp4) · [subtítulos](docs/entrega-final/MotoYa-Video.srt) · [guion](docs/entrega-final/GUION-VIDEO.md) |
| Evidencias de pruebas | [docs/entrega-final/evidencias](docs/entrega-final/evidencias) |

## Arquitectura

Estilo cliente-servidor sobre servicios administrados de Firebase. La app y el panel son clientes Flutter. Toda operación que toca dinero o estados pasa por Cloud Functions, que revisa identidad, permiso y estado antes de escribir en Firestore. El teléfono nunca escribe tarifas, comisiones, saldos ni aprobaciones.

![Arquitectura general](docs/entrega-final/img/arquitectura.png)

Dentro de cada componente el código sigue Arquitectura Limpia: el dominio no depende de Flutter ni de Firebase, y `tool/check_architecture.py` detiene el proceso si una dependencia apunta en la dirección prohibida.

![Capas](docs/entrega-final/img/capas.png)

| Carpeta | Contenido |
| --- | --- |
| `app/` | App móvil Flutter, con modo pasajero y modo conductor |
| `admin/` | Panel web Flutter de soporte y administración |
| `functions/` | Cloud Functions en TypeScript: tarifas, ofertas, viajes, comisiones, saldo y API REST |
| `firestore.rules`, `storage.rules` | Reglas de seguridad, con todo negado por defecto |
| `docs/` | Requerimientos, especificaciones (SDD), arquitectura y entregas |
| `.github/workflows/` | Integración continua y despliegue del panel |

## Ejecutar

Requisitos: Flutter 3.47, Node.js 22, Java 21, Python 3 y Firebase CLI.

```bash
# App en modo demostración: sin SMS, sin datos reales y con mapas gratuitos
cd app
flutter pub get
flutter run --dart-define=STANDALONE_DEMO=true --dart-define=DEMO=true
```

Con una clave de Google Maps, copiar `app/secrets.example.json` a `app/secrets.json` y agregar `--dart-define-from-file=secrets.json`. Ese archivo no se sube al repositorio.

## Pruebas

```bash
cd app && flutter analyze && flutter test           # 209 pruebas
cd admin && flutter test                            # 10 pruebas
cd functions && npm ci
npm run test:sprint2                                # Jest: 64 pruebas
npm test                                            # unitarias: 12 pruebas
npm run test:integration                            # con emuladores: 4 pruebas
npm run test:e2e                                    # extremo a extremo: 4 pruebas
python tool/check_architecture.py                   # control de capas
```

Resultado del 14 de diciembre de 2026: 303 pruebas aprobadas, ninguna fallida. Los registros están en [docs/entrega-final/evidencias](docs/entrega-final/evidencias).

En la prueba de carga con k6 (local, una sola computadora) el p95 fue de 32 ms con 100 usuarios virtuales y de 569 ms con 500; con 1 000 y 2 000 superó la meta de 1 500 ms, sin errores HTTP.

## Documentación

- [Desarrollo guiado por especificaciones (SDD)](docs/sprint-02/SDD.md)
- [Escenarios de calidad](docs/sprint-02/escenarios-calidad.md) y [prueba de carga](docs/sprint-02/carga-k6.md)
- [CI/CD del sistema](docs/trabajo-final/CICD_SISTEMA.md)
- [Documento de requerimientos (PDF)](docs/MotoYa-Documento-de-requerimientos.pdf)
