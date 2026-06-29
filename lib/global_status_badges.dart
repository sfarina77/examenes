import 'package:flutter/material.dart';
import 'notification_bell_badge.dart';

/// ✨ Barra superior que muestra la insignia flotante de notificaciones en
/// CUALQUIER pantalla de la app (incluida GPS, que no tiene AppBar).
///
/// ⚠️ FIX (28/jun): después de 5 intentos distintos (anclar diálogos,
/// bottom sheets, RepaintBoundary, mover de Stack a OverlayEntry, quitar el
/// parpadeo), el mapa de GPS seguía "lavándose" en blanco al pedir el
/// carrito. Como NotificationBellBadge (que SIEMPRE convivió bien con el
/// mapa) es la única de las 3 insignias que nunca causó el problema, se
/// decidió volver a mostrar SOLO esa acá y sacar CartStatusBadge y
/// EmergencyStatusBadge de este punto global — ya no se muestran flotando
/// sobre el mapa ni sobre ninguna otra pantalla. El socio sigue pudiendo
/// pedir el carrito y ver su estado normalmente dentro de CartScreen/
/// EmergencyScreen (cart_screen.dart / emergency_screen.dart), solo que ya
/// no hay un aviso flotante persiguiéndolo de pantalla en pantalla. Si en
/// el futuro se quiere recuperar ese aviso flotante, hay que investigar por
/// qué hasta una insignia ESTÁTICA y bien anclada sigue afectando al
/// GoogleMap (PlatformView) en iOS — no parece ser solo el parpadeo ni la
/// ubicación en el árbol de widgets.
class GlobalStatusBadges extends StatelessWidget {
  const GlobalStatusBadges({super.key});

  @override
  Widget build(BuildContext context) {
    final topSafe = MediaQuery.of(context).padding.top;
    return Positioned(
      top: topSafe + 6,
      left: 0,
      right: 0,
      child: RepaintBoundary(
        child: Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: const [
              NotificationBellBadge(),
            ],
          ),
        ),
      ),
    );
  }
}
