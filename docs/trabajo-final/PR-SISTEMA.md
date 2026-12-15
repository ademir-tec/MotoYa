La app y el panel solo contaban con verificaciones locales y el repositorio privado conservaba una versión anterior del código. Esta entrega incorpora la versión local del sistema para que el CI pueda compilarla de forma reproducible, manteniendo los archivos privados fuera de Git.

El pipeline ejecuta pruebas del backend, integración y E2E con emuladores; analiza y prueba Flutter; genera un APK demo sin SMS ni credenciales de producción y conserva el panel web compilado. Se incluyen las correcciones responsive y de caché verificadas en la revisión final.

El despliegue del panel está preparado para un sitio separado. Solo se ejecuta desde main, después de aprobar backend, app y panel, y cuando están configurados sus identificadores públicos y la identidad de despliegue. La configuración de identidad y permisos está pendiente de aprobación concreta; no se han creado claves privadas ni aplicado cambios IAM. Sin esa configuración, el trabajo de despliegue se omite.

Verificación local: 209 pruebas de la app; cuatro recorridos afectados; 10 pruebas del panel; 64 Jest; 12 unitarias Node y cuatro E2E. Los resultados de Actions de esta rama deben revisarse antes de integrar. El APK es para demostración y está firmado para desarrollo; no es una entrega a Google Play.
