import 'dart:async';
import 'package:flutter/material.dart';
import 'cart_request_service.dart';
import 'cart_screen.dart';
import 'main.dart'; // rootNavigatorKey

/// ✨ Insignia flotante (estilo "sirena") que aparece en CUALQUIER pantalla
/// de la app mientras el socio tenga una solicitud de carrito activa —
/// incluida la pantalla de GPS, que no tiene AppBar. Se monta una sola vez
/// a nivel de MaterialApp (ver main.dart) para que sea visible sin importar
/// a qué pantalla navegue el socio, y desaparece sola cuando el mesero
/// marca la solicitud como atendida.
///
/// ⚠️ Mismo patrón que EmergencyStatusBadge/NotificationBellBadge: este
/// widget vive como HERMANO del Navigator (ver el builder de MaterialApp en
/// main.dart), no como descendiente — su propio BuildContext no tiene un
/// Navigator ancestro. Antes este archivo usaba showDialog(context: context)
/// directo, lo cual dejaba la cortina gris del diálogo "pegada" en pantalla
/// (sin Navigator que la administre, nunca se podía cerrar bien) — por eso
/// abrir el carrito desde GPS dejaba esa capa blanca/gris fija hasta que
/// otra cosa forzaba un rebuild. Ahora usamos el overlay del
/// rootNavigatorKey, que sí cuelga del Navigator real de la app.
class CartStatusBadge extends StatefulWidget {
  const CartStatusBadge({super.key});

  @override
  State<CartStatusBadge> createState() => _CartStatusBadgeState();
}

class _CartStatusBadgeState extends State<CartStatusBadge> {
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

  void _abrirDetalle(BuildContext context, Map<String, dynamic> sol) {
    final mensajeMesero = CartRequestService.instance.mensajeNoLeido.value;
    final dialogAnchorContext = rootNavigatorKey.currentState?.overlay?.context;
    if (dialogAnchorContext == null) return;
    showDialog(
      context: dialogAnchorContext,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('🛒 Carrito de Alimentos'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              sol['estado'] == 'en_camino' ? 'El carrito va en camino.' : 'Tu solicitud está pendiente.',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            Text('Pediste: ${sol['mensaje']}', style: const TextStyle(color: Colors.grey)),
            if (mensajeMesero != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: Colors.green.shade50, borderRadius: BorderRadius.circular(10)),
                child: Text('💬 $mensajeMesero'),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              CartRequestService.instance.cancelarSolicitud();
              Navigator.pop(dialogContext);
            },
            child: const Text('Cancelar solicitud', style: TextStyle(color: Colors.redAccent)),
          ),
          TextButton(
            onPressed: () {
              CartRequestService.instance.marcarMensajeVisto();
              Navigator.pop(dialogContext);
            },
            child: const Text('Visto'),
          ),
          ElevatedButton(
            onPressed: () {
              CartRequestService.instance.marcarMensajeVisto();
              Navigator.pop(dialogContext);
              final uid = CartRequestService.instance.userId;
              final uname = CartRequestService.instance.userName ?? '';
              if (uid != null) {
                rootNavigatorKey.currentState?.push(MaterialPageRoute(
                  builder: (context) => CartScreen(userId: uid, userName: uname),
                ));
              }
            },
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1B5E20)),
            child: const Text('Ver mapa', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Map<String, dynamic>?>(
      valueListenable: CartRequestService.instance.solicitudActiva,
      builder: (context, sol, _) {
        if (sol == null) return const SizedBox.shrink();
        final topSafe = MediaQuery.of(context).padding.top;
        return Positioned(
          top: topSafe + 6,
          right: 8,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: () => _abrirDetalle(context, sol),
              child: ValueListenableBuilder<String?>(
                valueListenable: CartRequestService.instance.mensajeNoLeido,
                builder: (context, msj, _) {
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: Colors.black87,
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 6)],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 12,
                          height: 12,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: _verde ? Colors.greenAccent : Colors.redAccent,
                            boxShadow: [
                              BoxShadow(
                                color: (_verde ? Colors.greenAccent : Colors.redAccent).withValues(alpha: 0.8),
                                blurRadius: 8,
                                spreadRadius: 1,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          sol['estado'] == 'en_camino' ? 'Carrito en camino' : 'Carrito solicitado',
                          style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                        ),
                        if (msj != null) ...[
                          const SizedBox(width: 6),
                          const Icon(Icons.mail, color: Colors.amberAccent, size: 14),
                        ],
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        );
      },
    );
  }
}
