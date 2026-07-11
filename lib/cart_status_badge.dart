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
///
/// ⚠️ FIX (28/jun): ESTA era la causa real del mapa de GPS "lavado" en
/// blanco — no el lugar donde se monta el widget (ya probamos moverlo de un
/// Stack en MaterialApp.builder a un OverlayEntry del Navigator y el
/// problema seguía exactamente igual). Esta insignia tenía un
/// Timer.periodic cada 600ms que cambiaba de color con setState() MIENTRAS
/// HUBIERA UNA SOLICITUD ACTIVA, sin parar. En iOS, el GoogleMap es una
/// vista nativa (PlatformView) embebida en la jerarquía de Flutter:
/// cualquier widget en pantalla que cambie de apariencia visual de forma
/// continua obliga al motor a recomponer la vista nativa en cada frame, y
/// eso es justo lo que hace que se "lave" en blanco tras un rato. Coincide
/// 100% con lo reportado: pasa solo mientras hay una solicitud activa (que
/// es cuando este Timer corría) y se quita cuando el mesero la marca como
/// atendida (que es cuando el Timer deja de tener efecto visible). La
/// campanita de notificaciones (notification_bell_badge.dart) nunca tuvo
/// este problema porque nunca parpadeó. Por eso ahora esta insignia es
/// estática (sin Timer, sin parpadeo) — solo cambia de color según el
/// estado real de la solicitud.
class CartStatusBadge extends StatelessWidget {
  const CartStatusBadge({super.key});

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
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2C5545)),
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
        // ⚠️ FIX (28/jun): color FIJO según el estado (ya no parpadea entre
        // verde/rojo cada 600ms) — ver comentario arriba de la clase.
        final colorPunto = sol['estado'] == 'en_camino' ? Colors.greenAccent : Colors.amber;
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
                            color: colorPunto,
                            boxShadow: [
                              BoxShadow(
                                color: colorPunto.withValues(alpha: 0.8),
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
