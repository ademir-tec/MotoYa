# CI/CD de la app, el backend y el panel

Esta guía permite al estudiante mostrar el criterio CI/CD sobre los componentes
del sistema MotoYa, además de la página promocional. El workflow está en
`.github/workflows/sprint2.yml` del repositorio privado MotoYa.

## Qué se automatiza

| Componente | Integración continua | Entrega o despliegue |
| --- | --- | --- |
| App Android | Análisis y pruebas Flutter con SDK 3.47.5 fijado | APK demo ARM64 como artefacto descargable durante 14 días |
| Backend | TypeScript, Jest, unitarias, integración HTTP, E2E y control de capas | Evidencias descargables; no despliega Functions en producción |
| Panel administrativo | Análisis, pruebas y compilación Flutter Web | Desde main, despliega el artefacto en un sitio de pruebas separado |
| Web promocional | Compilación Vite y comprobación de recursos/presupuesto | GitHub Pages, en su repositorio académico |

La app no necesita publicarse en Google Play para demostrar el flujo de pruebas
y generación de una entrega. El APK demo tiene un paquete independiente y firma
de desarrollo. El panel proporciona el ejemplo de CD web del sistema.

## Flujo del sistema

```mermaid
flowchart TD
  G[Push o pull request en MotoYa] --> B[Backend: compilar y probar]
  G --> A[App: analizar, probar y compilar APK]
  G --> P[Panel: analizar, probar y compilar web]
  A --> K[Guardar APK demo]
  B --> C{Main y tres trabajos aprobados}
  A --> C
  P --> C
  C --> I[Identidad temporal OIDC]
  I --> H[Publicar artefacto del panel en Hosting de pruebas]
```

Las pull requests verifican el código y generan artefactos. El despliegue del
panel requiere main, las tres verificaciones aprobadas y la identidad configurada.
Si una prueba o compilación falla, ese despliegue no se ejecuta.

## Evidencia de la entrega

El [PR privado #1](https://github.com/ademir-tec/MotoYa/pull/1) aprobó sus tres
trabajos y generó el APK en la
[ejecución de revisión](https://github.com/ademir-tec/MotoYa/actions/runs/48812974762).
Se integró en el commit `0d0f287432d0b76da59da9bd3e300a2812d4898d`.
La [ejecución de main](https://github.com/ademir-tec/MotoYa/actions/runs/48816509296)
terminó correctamente: backend, app, panel y despliegue aprobados. El panel está
publicado en [Hosting de pruebas](https://motoya-509701-panel-final.web.app).
El JSON `evidencias/ci-sistema-main.json` conserva el resultado comprobado.

El archivo `apk/MotoYa-demo-CI-0d0f2874.apk` proviene del artefacto aprobado de
main. Su paquete `pe.motoya.motoya.demo` y la biblioteca ARM64 se verificaron en el
APK descargado; su hash está en `evidencias/apk-verificado.json`. No se instaló
en un teléfono físico como parte de esa verificación.

## Identidad del despliegue

GitHub solicita una identidad temporal OIDC a Google Cloud. El proveedor exige
el ID del repositorio MotoYa y la rama main. La cuenta de servicio tiene el
permiso Hosting Admin autorizado para el proyecto; el workflow apunta al sitio
`motoya-509701-panel-final`. No se crearon claves privadas permanentes.

La configuración pública de Firebase web se prepara durante la compilación. No
incluye contraseñas del equipo ni permite omitir el inicio de sesión o los roles
del panel. El despliegue solo usa `--only hosting`: no publica reglas, índices,
Auth ni Functions.

## Cómo demostrarlo en la exposición

1. Abre la ejecución de revisión y señala las pruebas aprobadas de los tres trabajos.
2. Muestra el artefacto APK y explica su uso de demostración.
3. Abre la ejecución de main y el trabajo de despliegue del panel.
4. Abre la URL del panel de pruebas indicada en la entrega y muestra su acceso protegido.
5. Explica que CI verifica cambios y CD publica la compilación que pasó esas verificaciones.

La comprobación del panel publicado se limita a su acceso sin autenticar. No se
crearon cuentas, se introdujeron credenciales ni se realizaron operaciones
administrativas durante la revisión visual.
