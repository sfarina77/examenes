import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'notifications_service.dart';
import 'main.dart'; // rootNavigatorKey

/// ✨ Insignia flotante de notificaciones — hermana de CartStatusBadge y
/// EmergencyStatusBadge dentro de GlobalStatusBadges (ver
/// global_status_badges.dart). Antes, si llegaba una notificación mientras
/// el socio estaba en la pantalla de GPS (que no tiene AppBar y por lo tanto
/// no tenía campanita visible), no se enteraba hasta volver a una pantalla
/// con AppBar. Al vivir acá, aparece en CUALQUIER pantalla — igual que la
/// insignia del carrito — mientras haya notificaciones sin leer.
class NotificationBellBadge extends StatelessWidget {
  const NotificationBellBadge({super.key});

  // Público y estático para poder abrir la lista de mensajes también desde el
  // AppBar (botón de mensajes), no solo desde la campanita flotante.
  static void abrir(BuildContext context) {
    NotificationsService.instance.refrescarAhora();
    // ⚠️ Igual que CartStatusBadge: este widget vive como hermano del
    // Navigator (ver el builder de MaterialApp en main.dart), no como
    // descendiente, así que su propio BuildContext no tiene un Navigator
    // ancestro — showModalBottomSheet(context: context) fallaría en
    // silencio. Usamos el overlay del rootNavigatorKey, que sí cuelga del
    // Navigator real de la app.
    final anchorContext = rootNavigatorKey.currentState?.overlay?.context;
    if (anchorContext == null) return;
    showModalBottomSheet(
      context: anchorContext,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (context) {
        return ValueListenableBuilder<List<Map<String, dynamic>>>(
          valueListenable: NotificationsService.instance.notificaciones,
          builder: (context, lista, _) {
            final hayNuevas = lista.any((n) => n['leido'] != true);
            return Container(
              padding: const EdgeInsets.all(20),
              constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.7),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Notificaciones', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Color(0xFF2C5545))),
                      if (hayNuevas)
                        TextButton(
                          onPressed: () => NotificationsService.instance.marcarTodasLeidas(),
                          child: const Text('Marcar todas leídas', style: TextStyle(fontSize: 12)),
                        ),
                    ],
                  ),
                  const Divider(),
                  if (lista.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 20),
                      child: Text('No tienes notificaciones por ahora.', style: TextStyle(color: Colors.grey)),
                    ),
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      children: lista.map((n) {
                        bool esNuevo = n['leido'] != true;
                        final fecha = DateTime.tryParse(n['created_at']?.toString() ?? '');
                        final subtitulo = fecha != null ? DateFormat('d MMM, h:mm a', 'es').format(fecha) : '';
                        return Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          decoration: BoxDecoration(
                            color: esNuevo ? Colors.blue.withValues(alpha: 0.05) : Colors.transparent,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: ListTile(
                            leading: Icon(Icons.notifications, color: esNuevo ? const Color(0xFF2C5545) : Colors.grey),
                            title: Text(n['titulo']?.toString() ?? '', style: TextStyle(fontWeight: esNuevo ? FontWeight.bold : FontWeight.normal)),
                            subtitle: Text('${n['mensaje'] ?? ''}\n$subtitulo'),
                            isThreeLine: true,
                            trailing: esNuevo ? const Icon(Icons.circle, color: Colors.blueAccent, size: 12) : null,
                            onTap: () {
                              if (esNuevo) {
                                final id = (n['destinatario_id'] as num?)?.toInt();
                                if (id != null) NotificationsService.instance.marcarLeida(id);
                              }
                            },
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: NotificationsService.instance.hayNoLeidas,
      builder: (context, hayNoLeidas, _) {
        // Solo se muestra mientras haya algo sin leer — igual que el
        // carrito/emergencias solo se muestran mientras hay algo activo. Al
        // marcar como leída (o leer todas), la insignia desaparece sola.
        if (!hayNoLeidas) return const SizedBox.shrink();
        return Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(24),
            onTap: () => NotificationBellBadge.abrir(context),
            child: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.black87,
                boxShadow: [
                  BoxShadow(color: Colors.amber.withValues(alpha: 0.7), blurRadius: 10, spreadRadius: 1),
                ],
              ),
              child: const Icon(Icons.notifications_active, color: Colors.amber, size: 24),
            ),
          ),
        );
      },
    );
  }
}
