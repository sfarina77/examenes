# TeeClub · El Encanto — Versión 1.9.0 (build 17)

## Novedades (texto para App Store / Play — "Novedades")

Renovamos la app con la imagen de El Encanto:

- Nuevo diseño con los colores y tipografías del club: más elegante y fácil de usar.
- Nueva sección **Cuenta**: tu perfil, estado de cuenta, invitados y notificaciones en un solo lugar.
- Botón **Invitados** para generar pases de acceso a tus amigos.
- Canchas de **Pickleball** disponibles en Raquetas.
- **Solicitar Marshall** desde Asistencia en cancha.
- **Ranking del Torneo El Encanto** dentro de Golf, con filtros por categoría (Campeonato, A, B, C, Senior, Super Senior y Damas).
- Mejoras de estabilidad y rendimiento.

## Versión corta (por si el campo es limitado)

Nueva imagen del club, sección Cuenta, pases para invitados, Pickleball, Solicitar Marshall y el Ranking del Torneo El Encanto por categorías.

## Checklist de release

1. Backend desplegado (endpoints nuevos: /canchas/pizarra, /golf/ranking, Marshall).
2. Panel web desplegado (Pizarra Raquetas, filtro Pickleball, Marshall, rebrand).
3. `flutter pub get` (nueva dependencia google_fonts).
4. Build iOS (Xcode) → App Store Connect → TestFlight → enviar a revisión.
5. Build Android (appbundle) → Play Console → producción.
