# Publicación de la página de MotoYa

La página existente está publicada en
[MotoYa en GitHub Pages](https://ademir-tec.github.io/Sprint01-MotoYa/).
Esta URL pertenece al repositorio del estudiante. No se utiliza `motoya.pe`.

## Compilación y despliegue comprobados

El [PR #1](https://github.com/ademir-tec/Sprint01-MotoYa/pull/1) incorporó solo
la página, sus recursos, el comprobador de archivos y un workflow independiente.
El estudiante autorizó su integración en main. El commit integrado es
`237c616584658ad8df0c54704d50a2b6536af9ec`.

La [ejecución de CI/CD](https://github.com/ademir-tec/Sprint01-MotoYa/actions/runs/48809623612)
terminó correctamente desde main. Compiló el sitio, comprobó los recursos y
el presupuesto JS/CSS, guardó el artefacto y lo desplegó. Los seis workflows
académicos anteriores se conservaron.

La primera ejecución en la rama de revisión compiló correctamente y fue
rechazada al desplegar por la protección del entorno github-pages. No se eliminó
esa protección: la publicación se realizó desde main después de la autorización
del estudiante. Los rechazos previos no se presentan como despliegues exitosos.

## Qué demuestra esta URL

La evidencia `evidencias/externos.json` conserva la respuesta HTTP, el título,
las cabeceras y la resolución DNS del hosting. Permite demostrar HTTPS,
subdominio del proveedor y distribución mediante CDN. No acredita un dominio
personalizado comprado ni un despliegue de los servicios de viaje.

La web es promocional: contiene grabaciones de viajes simulados y no solicita
viajes reales, no procesa pagos y no envía SMS. El backend y el panel de
administración no se desplegaron como parte de esta publicación.

El panel del sistema tiene un despliegue independiente, comprobado en
[Hosting de pruebas](https://motoya-509701-panel-final.web.app) mediante el
[CI/CD de MotoYa](https://github.com/ademir-tec/MotoYa/actions/runs/48816509296).
Consulta [CI/CD del sistema](CICD_SISTEMA.md) para app, APK, backend y panel. Ese
flujo tampoco despliega Functions ni modifica la base de datos.

## Cómo se actualiza

El código publicado está en `website/` del repositorio Sprint01-MotoYa.
Cuando un cambio en esa carpeta se integra en main, el workflow
`.github/workflows/final-web.yml` compila y comprueba el sitio antes de desplegar.
Las pull requests solo compilan y conservan un artefacto para revisar.
La variable de repositorio `ENABLE_WEB_PAGES=true` habilita el trabajo de entrega.

Para reproducir la compilación desde la raíz del proyecto, ejecuta:

```powershell
npm --prefix website ci
npm --prefix website run build -- --base=./
node tool/check_web_build.cjs website/dist
```

No hay credenciales en el código ni en los artefactos. Pages usa el permiso del
workflow y un token de identidad de GitHub para publicar el artefacto.

## Vista previa temporal adicional

También se creó un canal aislado de Firebase Hosting:
[vista previa de MotoYa](https://motoya-509701--trabajo-final-vazlgop4.web.app).
Caduca el 10 de enero de 2027. No se modificaron el sitio principal de Firebase,
Auth ni la base de datos. La URL de GitHub Pages es la referencia permanente
mientras Pages permanezca habilitado y no se elimine el repositorio.

## Configuración de datos pendiente de despliegue

`firestore.indexes.json` prepara TTL de cotizaciones y su exclusión de índice de
campo individual. La CLI instalada acepta esa configuración; el emulador no
certifica que TTL esté activo en la nube. Su activación afecta cotizaciones
vencidas y debe comprobarse en el entorno elegido antes de declararla completa.

