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
/// con un Timer.periodic cada 600ms mientras hay una solicitud activa —
/// eso significa que, mientras se espera el carrito, esta esquina se
/// repinta sin parar. Como GlobalStatusBadges vive como hermano del
/// Navigator dentro del mismo Stack que el contenido de la app (ver
/// MaterialApp.builder en main.dart), ese repintado repetido podía
/// arrastrar al GoogleMap de la pantalla de GPS (una vista nativa /
/// PlatformView en iOS, muy sensible a recompositarse seguido) y dejarlo
/// "lavado" en blanco — coincide justo con lo reportado: la pantalla se
/// pone blanca apenas se solicita el carrito y solo vuelve a la normalidad
/// cuando el mesero lo marca como atendido y la insignia (y su parpadeo)
/// desaparecen. El RepaintBoundary aísla el repintado de esta esquina para
/// que no le llegue al mapa.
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
