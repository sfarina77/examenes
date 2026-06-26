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
class GlobalStatusBadges extends StatelessWidget {
  const GlobalStatusBadges({super.key});

  @override
  Widget build(BuildContext context) {
    final topSafe = MediaQuery.of(context).padding.top;
    return Positioned(
      top: topSafe + 6,
      left: 0,
      right: 0,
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
    );
  }
}
