# Trabajo final de MotoYa

Esta carpeta reúne la entrega para el estudiante y el docente: los 16 criterios,
su implementación y la evidencia necesaria para explicarlos. La fecha de la
revisión es el 11 de diciembre de 2026, hora de Lima.

Empieza por estos documentos:

- [Entrega final](../entrega-final/README.md): informe, presentación, video y evidencias del 14 de diciembre de 2026.
- [Resultados reproducibles](RESULTADOS.md): verificaciones de esta revisión, sin mezclar ejecuciones.
- [Prueba con usuarios](USABILIDAD.md): protocolo y registro por completar con participantes reales.
- [Publicación](PUBLICACION.md): web existente, CDN y automatización.
- [CI/CD del sistema](CICD_SISTEMA.md): app, APK, backend y entrega del panel.
- [Configuración del panel](DESPLIEGUE_PANEL.md): identidad y permisos autorizados.

El código principal está en [MotoYa](https://github.com/ademir-tec/MotoYa).
La evidencia de CI ya existente está en
[Sprint01-MotoYa](https://github.com/ademir-tec/Sprint01-MotoYa/actions).
Los commits de ambos repositorios deben identificarse al presentar resultados:
un workflow exitoso anterior no verifica automáticamente cambios posteriores.

Los registros de `evidencias/` corresponden a pruebas locales y consultas
externas identificadas. No contienen credenciales de las cuentas de prueba.
Las pruebas de interfaz usan dobles de servicios externos; las E2E del backend
usan SDK reales contra Firebase Emulator.
