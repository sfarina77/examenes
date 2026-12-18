# examenes — catálogo de exámenes (evaluacionsv.com)

_Memoria del proyecto para Claude Code. Creada el 18-dic-2026._

Publica `examenes.json` (catálogo de exámenes) y la política de privacidad (`politica/`) en evaluacionsv.com; también guarda los APK de la app (`evaluacionsv-app.apk`).
`admin_panel.py`: panel Streamlit que edita `examenes.json` a través de la API de GitHub; corre en Cloud Run con el `Dockerfile` (Python 3.10, puerto 8080). El token llega por `st.secrets["GITHUB_TOKEN"]`.
Los commits automáticos del panel tienen mensajes tipo "Se actualizó/creó el examen XXXX".

## Cómo trabajar aquí
- Idioma del proyecto: español (código, commits y documentación).
- No escribir secretos en el código ni en este archivo: usar Secret Manager o variables de entorno.
- Actualiza este CLAUDE.md cuando cambie algo que el próximo agente deba saber (despliegue, decisiones, pendientes).
