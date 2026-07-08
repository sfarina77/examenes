import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'dart:async';
import 'main.dart'; // TeeClubAppBar
import 'cart_request_service.dart';
import 'calculator_dialog.dart';

// ✨ Pantalla del botón "Carrito Alimentos" del menú principal.
// V2: esta pantalla YA NO tiene mapa — el mapa con la ubicación del carrito
// vive únicamente en la app de la tablet del mesero. Aquí el socio solo ve
// el botón de solicitar/cancelar y el historial de mensajes del mesero con
// su hora. Si quiere ubicar el carrito caminando por la cancha, lo ve como
// un marcador más en la pantalla de GPS (gps_screen.dart).
class CartScreen extends StatefulWidget {
  final int userId;
  final String userName;
  const CartScreen({super.key, required this.userId, required this.userName});

  @override
  State<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends State<CartScreen> {
  Position? _miPosicion;
  bool _enviando = false;

  static const List<Map<String, dynamic>> _mensajesPredefinidos = [
    {'label': 'Bebidas', 'icon': Icons.local_drink},
    {'label': 'Comida', 'icon': Icons.lunch_dining},
    {'label': 'Bolas', 'icon': Icons.sports_golf},
    {'label': 'Otro', 'icon': Icons.more_horiz},
  ];

  @override
  void initState() {
    super.initState();
    CartRequestService.instance.iniciar(widget.userId, userName: widget.userName);
    _obtenerMiUbicacion();
  }

  Future<void> _obtenerMiUbicacion() async {
    try {
      final pos = await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy: LocationAccuracy.high));
      if (!mounted) return;
      setState(() => _miPosicion = pos);
    } catch (_) {}
  }

  Future<String?> _mostrarDialogoMensaje() {
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Solicitar carrito'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('¿Qué necesitas?', style: TextStyle(color: Colors.grey)),
            const SizedBox(height: 8),
            ..._mensajesPredefinidos.map((m) => ListTile(
                  leading: Icon(m['icon'] as IconData, color: const Color(0xFF1B5E20)),
                  title: Text(m['label'] as String),
                  onTap: () => Navigator.pop(context, m['label'] as String),
                )),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('CANCELAR', style: TextStyle(color: Colors.grey))),
        ],
      ),
    );
  }

  Future<void> _solicitarCarrito() async {
    final mensaje = await _mostrarDialogoMensaje();
    if (mensaje == null) return;
    if (!mounted) return;

    setState(() => _enviando = true);

    Position? pos = _miPosicion;
    if (pos == null) {
      try {
        pos = await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy: LocationAccuracy.high));
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('No pudimos obtener tu ubicación. Activa el GPS e intenta de nuevo.')),
          );
          setState(() => _enviando = false);
        }
        return;
      }
    }

    final r = await CartRequestService.instance.solicitarCarrito(
      userId: widget.userId,
      mensaje: mensaje,
      lat: pos.latitude,
      lng: pos.longitude,
    );

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(r['ok'] == true ? '🛒 Solicitud enviada al carrito' : (r['error'] ?? 'Error de conexión.')),
          duration: const Duration(seconds: 2),
        ),
      );
      setState(() => _enviando = false);
    }
  }

  Future<void> _cancelarSolicitud() async {
    await CartRequestService.instance.cancelarSolicitud();
  }

  String _formatHora(DateTime hora) {
    final h = hora.hour.toString().padLeft(2, '0');
    final m = hora.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: TeeClubAppBar(
        titulo: 'Carrito de Alimentos',
        botonesExtra: [
          IconButton(
            icon: const Icon(Icons.calculate_outlined),
            tooltip: 'Calculadora',
            onPressed: () => mostrarCalculadora(context),
          ),
        ],
      ),
      body: Column(
        children: [
          // Estado actual de la solicitud (si hay una activa).
          ValueListenableBuilder<Map<String, dynamic>?>(
            valueListenable: CartRequestService.instance.solicitudActiva,
            builder: (context, sol, _) {
              // ✨ Una solicitud "cancelada" puede seguir llegando del backend
              // durante una ventana de gracia de 2 minutos (solo para que su
              // mensaje final aparezca en el historial de abajo) — pero ya no
              // está activa, así que este banner no debe mostrarla como si
              // siguiera pendiente o en camino.
              final estado = sol?['estado'];
              final activa = estado == 'pendiente' || estado == 'en_camino';
              if (sol == null || !activa) return const SizedBox.shrink();
              final enCamino = estado == 'en_camino';
              return Container(
                margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                decoration: BoxDecoration(
                  color: enCamino ? const Color(0xFFE8F5E9) : Colors.amber.shade50,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: enCamino ? const Color(0xFF1B5E20) : Colors.amber, width: 1.2),
                ),
                child: Row(
                  children: [
                    Icon(enCamino ? Icons.directions_car : Icons.hourglass_top,
                        color: enCamino ? const Color(0xFF1B5E20) : Colors.amber.shade800),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            enCamino ? 'El carrito va en camino' : 'Tu solicitud está pendiente',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          Text('Pediste: ${sol['mensaje']}', style: TextStyle(color: Colors.grey.shade700, fontSize: 12)),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),

          const Padding(
            padding: EdgeInsets.fromLTRB(16, 20, 16, 8),
            child: Row(
              children: [
                Icon(Icons.chat_bubble_outline, size: 18, color: Color(0xFF1B5E20)),
                SizedBox(width: 8),
                Text('Mensajes del carrito', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
              ],
            ),
          ),

          Expanded(
            child: ValueListenableBuilder<List<Map<String, dynamic>>>(
              valueListenable: CartRequestService.instance.historialMensajes,
              builder: (context, mensajes, _) {
                if (mensajes.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        'Aún no tienes mensajes del mesero.\nSolicita el carrito y aquí verás sus respuestas.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.grey.shade500),
                      ),
                    ),
                  );
                }
                return ListView.separated(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  itemCount: mensajes.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, i) {
                    final m = mensajes[i];
                    final hora = m['hora'] as DateTime;
                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(
                        color: Colors.green.shade50,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.green.shade100),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.restaurant_menu, size: 18, color: Color(0xFF1B5E20)),
                          const SizedBox(width: 10),
                          Expanded(child: Text(m['mensaje']?.toString() ?? '')),
                          const SizedBox(width: 8),
                          Text(_formatHora(hora), style: TextStyle(color: Colors.grey.shade600, fontSize: 11)),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
      floatingActionButton: ValueListenableBuilder<Map<String, dynamic>?>(
        valueListenable: CartRequestService.instance.solicitudActiva,
        builder: (context, sol, _) {
          // ✨ Igual que en el banner: una fila "cancelado" en ventana de
          // gracia no debe mostrar el botón de "Cancelar solicitud" — para
          // el socio ya no hay nada que cancelar, así que debe volver a ver
          // "Solicitar carrito".
          final estado = sol?['estado'];
          final tieneSolicitud = estado == 'pendiente' || estado == 'en_camino';
          if (tieneSolicitud) {
            return FloatingActionButton.extended(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.close, color: Colors.white),
              label: const Text('Cancelar solicitud', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              onPressed: _cancelarSolicitud,
            );
          }
          return FloatingActionButton.extended(
            backgroundColor: const Color(0xFF1B5E20),
            foregroundColor: Colors.white,
            icon: const Icon(Icons.shopping_cart, color: Colors.white),
            label: Text(
              _enviando ? 'Enviando...' : 'Solicitar carrito',
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
            ),
            onPressed: _enviando ? null : _solicitarCarrito,
          );
        },
      ),
    );
  }
}
