import 'dart:async';
import 'package:flutter/material.dart';
import 'emergency_request_service.dart';
import 'emergency_screen.dart';
import 'main.dart'; // rootNavigatorKey

/// ✨ Insignia flotante de la solicitud de emergencia/asistencia, hermana de
/// CartStatusBadge (ver cart_status_badge.dart) — mismo patrón: blinking
/// timer propio, diálogo abierto vía rootNavigatorKey (porque este widget
/// vive fuera del árbol del Navigator), y un ícono que cambia de color
/// según el estado. Se combina con el del carrito en GlobalStatusBadges.
class EmergencyStatusBadge extends StatefulWidget {
  const EmergencyStatusBadge({super.key});

  @override
  State<EmergencyStatusBadge> createState() => _EmergencyStatusBadgeState();
}

const Map<String, String> _kTipoLabelBadge = {
  'llanta_pinchada': 'Caucho Pinchado',
  'sin_bateria': 'Sin Batería',
  'lesionado': 'Lesionado',
  'objeto_perdido': 'Perdí un objeto',
};

class _EmergencyStatusBadgeState extends State<EmergencyStatusBadge> {
  Timer? _blinkTimer;
  bool _verde = true;

  @override
  void initState() {
    super.initState();
    _blinkTimer = Timer.periodic(const Duration(milliseconds: 600), (_) {
      if (mounted) setState(() => _verde = !_verde);
    });
  }

  @override
  void dispose() {
    _blinkTimer?.cancel();
    super.dispose();
  }

  void _abrirDetalle(Map<String, dynamic> sol) {
    final mensajeProshop = EmergencyRequestService.instance.mensajeNoLeido.value;
    final estado = sol['estado'];
    final esActiva = estado == 'pendiente' || estado == 'en_camino';
    final titulo = estado == 'en_camino'
        ? 'Ya vamos en camino a ayudarte.'
        : estado == 'atendido'
            ? 'Tu caso fue atendido y cerrado.'
            : estado == 'cancelado'
                ? 'Tu solicitud fue cancelada.'
                : 'Tu solicitud está pendiente.';
    final label = _kTipoLabelBadge[sol['tipo']] ?? sol['tipo']?.toString() ?? '';

    final dialogAnchorContext = rootNavigatorKey.currentState?.overlay?.context;
    if (dialogAnchorContext == null) return;
    showDialog(
      context: dialogAnchorContext,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('🆘 Emergencia / Asistencia'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(titulo, style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            Text('Solicitaste: $label', style: const TextStyle(color: Colors.grey)),
            if (mensajeProshop != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: Colors.red.shade50, borderRadius: BorderRadius.circular(10)),
                child: Text('💬 $mensajeProshop'),
              ),
            ],
          ],
        ),
        actions: [
          if (esActiva)
            TextButton(
              onPressed: () {
                EmergencyRequestService.instance.cancelarSolicitud();
                Navigator.pop(dialogContext);
              },
              child: const Text('Cerrar caso', style: TextStyle(color: Colors.redAccent)),
            ),
          TextButton(
            onPressed: () {
              EmergencyRequestService.instance.marcarMensajeVisto();
              Navigator.pop(dialogContext);
            },
            child: const Text('Visto'),
          ),
          ElevatedButton(
            onPressed: () {
              EmergencyRequestService.instance.marcarMensajeVisto();
              Navigator.pop(dialogContext);
              final uid = EmergencyRequestService.instance.userId;
              final uname = EmergencyRequestService.instance.userName ?? '';
              if (uid != null) {
                rootNavigatorKey.currentState?.push(MaterialPageRoute(
                  builder: (context) => EmergencyScreen(userId: uid, userName: uname),
                ));
              }
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
            child: const Text('Ver mensajes', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Map<String, dynamic>?>(
      valueListenable: EmergencyRequestService.instance.solicitudActiva,
      builder: (context, sol, _) {
        if (sol == null) return const SizedBox.shrink();
        final estado = sol['estado'];
        final enCamino = estado == 'en_camino';
        final cerrado = estado == 'atendido' || estado == 'cancelado';
        // Ámbar parpadeando = pendiente; verde = en camino; gris = el caso
        // ya se cerró (atendido o cancelado, durante la ventana de gracia).
        final colorA = enCamino
            ? Colors.greenAccent
            : cerrado
                ? Colors.grey.shade400
                : Colors.amber;
        final colorB = enCamino
            ? const Color(0xFF1B5E20)
            : cerrado
                ? Colors.grey.shade700
                : Colors.redAccent;
        final colorActual = _verde ? colorA : colorB;
        return Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(24),
            onTap: () => _abrirDetalle(sol),
            child: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.black87,
                boxShadow: [
                  BoxShadow(color: colorActual.withValues(alpha: 0.7), blurRadius: 10, spreadRadius: 1),
                ],
              ),
              child: Icon(Icons.sos, color: colorActual, size: 24),
            ),
          ),
        );
      },
    );
  }
}
