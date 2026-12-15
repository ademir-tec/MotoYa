# App y panel: automatización del sistema

El estudiante eligió añadir CI de la app con APK y CI/CD del panel administrativo.
La propuesta está en el [PR privado de MotoYa](https://github.com/ademir-tec/MotoYa/pull/1).
La página promocional tiene su propio pipeline, ya publicado y comprobado.

La [ejecución del PR](https://github.com/ademir-tec/MotoYa/actions/runs/48812974762)
aprobó backend, app, panel y generación del APK. Se cumplió la condición de la
autorización y el PR se integró en main con el commit
`0d0f287432d0b76da59da9bd3e300a2812d4898d`.
La [ejecución de main](https://github.com/ademir-tec/MotoYa/actions/runs/48816509296)
terminó correctamente con los cuatro trabajos aprobados. El panel se publicó
automáticamente en [el sitio separado de pruebas](https://motoya-509701-panel-final.web.app).

El APK final de main está disponible localmente en
`apk/MotoYa-demo-CI-0d0f2874.apk`. Se comprobó en su manifiesto binario el paquete
`pe.motoya.motoya.demo`, el nombre MotoYa Demo y la biblioteca ARM64. El archivo
no sustituye los APK anteriores. Su hash y procedencia están en
`evidencias/apk-ci.json` y `evidencias/apk-verificado.json`.

## Entregas preparadas

El workflow de MotoYa realiza tres verificaciones independientes y un despliegue:

- **Backend:** TypeScript, Jest, unitarias, integración HTTP y E2E con emuladores.
- **App:** Flutter Analyze, pruebas y APK ARM64 de MotoYa Demo, descargable como
  artefacto durante 14 días. No lleva SMS, claves de mapas ni firma de Google Play.
- **Panel:** Flutter Analyze, pruebas y compilación web conservada como artefacto.
- **Entrega del panel:** solo desde main y después de aprobar las tres
  verificaciones, usando el artefacto compilado y una identidad temporal.

La rama incluye la versión local de app, panel y backend porque la versión
guardada en el repositorio privado era anterior. Se excluyeron archivos de
credenciales, `.env`, `.secret.local`, `secrets.json`, certificados de firma,
`firebase_options.dart` y configuraciones locales del SDK. El PR permite revisar
el conjunto antes de integrarlo. Se fusionó únicamente después de aprobar sus
verificaciones y conforme a la autorización expresa recibida.

## Configuración de despliegue autorizada

La revisión automática rechazó inicialmente la configuración de seguridad porque
la autorización general de despliegue no cubría expresamente su alcance. Después,
el estudiante autorizó expresamente los recursos y permisos siguientes y la
integración condicionada a las pruebas y al APK. La identidad, sus permisos,
variables y el sitio separado ya se configuraron. El registro está en
`evidencias/identidad-panel.json`.

| Recurso | Configuración propuesta |
| --- | --- |
| Proyecto Firebase | `motoya-509701` |
| Sitio nuevo del panel | `motoya-509701-panel-final`, separado del sitio principal |
| Cuenta de servicio nueva | `github-panel-final@motoya-509701.iam.gserviceaccount.com` |
| Permiso | `roles/firebasehosting.admin` sobre el proyecto; permite gestionar sus sitios Hosting |
| Identidad externa | Pool `github-motoya-final`, proveedor `github` |
| Restricción | ID del repositorio `ademir-tec/MotoYa` y rama `refs/heads/main` |
| Acceso a la cuenta | `roles/iam.workloadIdentityUser` para esa identidad restringida |
| APIs de identidad | IAM, IAM Credentials y Security Token Service |
| Variables GitHub | `PANEL_FIREBASE_CONFIG`, `PANEL_WORKLOAD_IDENTITY_PROVIDER`, `PANEL_DEPLOY_SERVICE_ACCOUNT` |
| Claves privadas | No se crean ni se almacenan; se usan tokens temporales OIDC |

El permiso de Hosting alcanza todos los sitios Hosting del proyecto, aunque el
workflow despliega únicamente el sitio indicado en `firebase.panel.json`. Ese
alcance fue aprobado expresamente. No concede permisos sobre Firestore, Auth ni
despliegues de Cloud Functions. La condición usa el ID de repositorio
`1384632620`, además de `refs/heads/main`.

Los identificadores de Firebase web son configuración pública, no contraseñas de
usuarios. Sin las variables y la identidad, CI puede verificar una compilación
de prueba y el trabajo de despliegue permanece omitido. La configuración
autorizada permitió comprobar una ejecución exitosa y revisar el panel publicado.

## Integración

Después de aprobar las comprobaciones y el APK, se puede integrar el PR y
ejecutar el pipeline desde main, conforme a la autorización recibida. El sitio de pruebas conservará
el inicio de sesión y las autorizaciones del panel; no se publicarán contraseñas
ni se relajarán las reglas para mostrar datos sin iniciar sesión.

La entrega no publica el APK en Google Play ni despliega cambios del backend en
producción. Esas acciones tienen un alcance diferente del CI y la entrega de
pruebas solicitados.

Referencias:

- [Autenticación de GitHub Actions con Google Cloud](https://github.com/google-github-actions/auth).
- [Federación de identidad para pipelines](https://cloud.google.com/iam/docs/workload-identity-federation-with-deployment-pipelines).
