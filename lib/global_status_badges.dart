import 'package:flutter/material.dart';
import 'cart_status_badge.dart';
import 'emergency_status_badge.dart';
import 'notification_bell_badge.dart';

/// ✨ Barra superior que agrupa, en una sola fila centrada, las insignias
/// flotantes de solicitudes activas (carrito de alimentos y emergencias).
/// Viven juntas en un solo widget para que SIEMPRE queden centradas como
/// unidad y nunca se superpongan entre sí ni con el botón de volver: si
/// solo una está activa, la fila se encoge sola y el ícono restante se ve
/// centrado igual; si las dos están activas, aparecen una junto a la otra.
///
/// ⚠️ FIX (28/jun): CartStatusBadge/EmergencyStatusBadge parpadean solas
/// con un Timer.periodic cada 600ms mientras hay una solicitud activa. La
/// causa real del mapa de GPS "lavado" en blanco al pedir el carrito no era
/// el parpadeo en sí, sino DÓNDE vivía este widget: antes se montaba en un
/// Stack separado a nivel de MaterialApp.builder, como hermano de todo el
/// Navigator — fuera del Overlay real que usan diálogos/snackbars/rutas.
/// El GoogleMap (PlatformView nativo en iOS) no tolera bien convivir con
/// ese Stack aparte. Ahora GlobalStatusBadges se inserta como OverlayEntry
/// DENTRO del Overlay propio del Navigator (ver MainTabsContainer en
/// main.dart), el mismo mecanismo que siempre convivió bien con el mapa.
/// El RepaintBoundary se deja puesto de todos modos, para que el parpadeo
/// de esta esquina no fuerce repintados innecesarios más allá de sí misma.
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
              CartStatusBadge(),
              SizedBox(width: 14),
              EmergencyStatusBadge(),
              SizedBox(width: 14),
              NotificationBellBadge(),
            ],
          ),
        ),
      ),
    );
  }
}
