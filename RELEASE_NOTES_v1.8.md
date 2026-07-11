# TeeClub — Versión 1.8.0 (build 16)

## Notas para las tiendas (texto para el socio)

### Versión corta (App Store / Play Store — "Novedades")
Novedades de la 1.8:
• Solicita eventos privados (bodas, cumpleaños, bautizos y más) desde la app y sigue su estado paso a paso.
• Restaurantes: ahora ves si están abiertos y sus horarios, y pides con notas especiales por plato.
• Revista del club: léela dentro de la app.
• Juego mejorado: al iniciar entras directo al GPS del hoyo, con tus golpes por hoyo siempre a la vista y acceso rápido a la tarjeta.
• Pantalla principal renovada y correcciones de estabilidad.

*(Play Store limita a ~500 caracteres por idioma; la versión de arriba entra.)*

---

## Cambios de esta versión (interno)

**Restaurantes / pedidos**
- Horario de recepción de pedidos por restaurante (por día de la semana) + botón Pausar/Reanudar.
- La app muestra los restaurantes cerrados como "Cerrado" y bloquea el pedido fuera de horario.
- Notas por ítem en el pedido (se muestran en cocina y en el correo).

**Solicitudes de eventos privados**
- Nueva sección: el socio llena una planilla (tipo, fecha, horario, ambiente, invitados, etc.), la envía, edita o cancela.
- Flujo de estados (recibida → fecha confirmada → propuesta → aprobación → pago → confirmado) con notificaciones push y propuesta con monto + PDF.

**Revista**
- Newsletter del club embebido dentro de la app (WebView). El link se actualiza desde el panel admin, sin recompilar.

**Pantalla principal**
- Botones más compactos y del mismo tamaño en el home y submenús.
- Reordenada: Mi Carnet · Eventos / Golf · Raquetas / Restaurantes · Locker / Revista · Club. Se quitó GYM.
- "Solicitar evento" y "Contactos" ahora viven dentro de "Club".

**GPS / juego**
- Al entrar al partido se abre directo el GPS; botón "Ver tarjeta" para ir a la tarjeta y volver.
- Barra vertical de golpes por hoyo (9 de la vuelta actual, con acumulado); se quitó la línea de total.

**Correcciones**
- Reserva de canchas: arreglado el overflow (franja rayada) debajo del selector de fechas.

**Backend (repo teeclub-backend)**
- Módulos nuevos: `solicitudes_eventos.js`, `revista.js`; horarios/toggle en `pedidos.js` e `index.js`.
- Migraciones automáticas (tablas se crean solas al desplegar).
