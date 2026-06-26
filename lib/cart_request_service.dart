import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

const _kApiBase = 'https://paragon-api-dev-626760352198.us-central1.run.app';

/// ✨ Servicio global (singleton) que mantiene el estado de la solicitud de
/// carrito del socio actual, sondeando el backend cada pocos segundos SIN
/// importar en qué pantalla esté el usuario (GPS, Club, Handicap, etc.).
/// Así el aviso de "carrito solicitado" y los mensajes del mesero se
/// mantienen visibles aunque el socio navegue a otra pantalla, en vez de
/// desaparecer al salir de la pantalla del carrito.
class CartRequestService {
  CartRequestService._();
  static final CartRequestService instance = CartRequestService._();

  /// Solicitud activa del socio (null si no hay ninguna pendiente/en camino).
  final ValueNotifier<Map<String, dynamic>?> solicitudActiva = ValueNotifier(null);

  /// Último mensaje del mesero que el socio aún no ha marcado como "visto".
  final ValueNotifier<String?> mensajeNoLeido = ValueNotifier(null);

  /// Historial de mensajes del mesero para la solicitud actual, con su hora
  /// (más reciente primero). El backend V1 solo guarda "el último mensaje
  /// vigente" por solicitud (sin tabla de historial), así que este historial
  /// se construye en el cliente a medida que llegan mensajes nuevos durante
  /// el sondeo, y se reinicia cuando empieza una solicitud distinta.
  final ValueNotifier<List<Map<String, dynamic>>> historialMensajes = ValueNotifier([]);

  int? _userId;
  String? _userName;
  Timer? _timer;
  String? _ultimoMensajeVisto;
  String? _ultimoMensajeAgregadoAt;
  int? _ultimaSolicitudId;

  int? get userId => _userId;
  String? get userName => _userName;

  void iniciar(int userId, {String? userName}) {
    _userName = userName ?? _userName;
    if (_userId == userId && _timer != null) return; // ya está corriendo para este socio
    _userId = userId;
    _timer?.cancel();
    _poll();
    _timer = Timer.periodic(const Duration(seconds: 6), (_) => _poll());
  }

  void detener() {
    _timer?.cancel();
    _timer = null;
    _userId = null;
    _userName = null;
    _ultimoMensajeVisto = null;
    _ultimoMensajeAgregadoAt = null;
    _ultimaSolicitudId = null;
    solicitudActiva.value = null;
    mensajeNoLeido.value = null;
    historialMensajes.value = [];
  }

  Future<void> _poll() async {
    final uid = _userId;
    if (uid == null) return;
    try {
      final res = await http
          .get(Uri.parse('$_kApiBase/carrito/solicitudes/mias?user_id=$uid'))
          .timeout(const Duration(seconds: 6));
      if (res.statusCode != 200) return;
      final data = json.decode(res.body);
      if (data['success'] != true) return;

      final nueva = data['data'];
      solicitudActiva.value = nueva;

      if (nueva == null) {
        mensajeNoLeido.value = null;
        _ultimoMensajeVisto = null;
        _ultimaSolicitudId = null;
        return;
      }

      final solicitudId = (nueva['solicitud_id'] as num?)?.toInt();
      if (solicitudId != _ultimaSolicitudId) {
        // ✨ Nueva solicitud distinta a la anterior — arrancamos historial limpio.
        _ultimaSolicitudId = solicitudId;
        _ultimoMensajeVisto = null;
        _ultimoMensajeAgregadoAt = null;
        historialMensajes.value = [];
      }

      final msj = nueva['mensaje_carrito'];
      final msjAt = nueva['mensaje_carrito_at']?.toString();
      // ✨ Deduplicar por la marca de tiempo del mensaje, no por si el socio
      // ya lo "vio" (eso solo se actualiza al tocar la insignia flotante).
      // Antes, si el socio se quedaba en la pantalla sin tocar la insignia,
      // cada sondeo (cada 6s) volvía a agregar el mismo mensaje al historial.
      if (msj != null && msjAt != null && msjAt != _ultimoMensajeAgregadoAt) {
        _ultimoMensajeAgregadoAt = msjAt;
        mensajeNoLeido.value = msj;
        final hora = DateTime.tryParse(msjAt) ?? DateTime.now();
        historialMensajes.value = [
          {'mensaje': msj, 'hora': hora},
          ...historialMensajes.value,
        ];
      }
    } catch (_) {}
  }

  /// Llamar una sola vez al pedir el carrito, para refrescar de inmediato.
  Future<void> refrescarAhora() => _poll();

  void marcarMensajeVisto() {
    if (mensajeNoLeido.value != null) {
      _ultimoMensajeVisto = mensajeNoLeido.value;
    }
    mensajeNoLeido.value = null;
    // ✨ Si la solicitud que estábamos mostrando ya no está activa (por
    // ejemplo, el mesero la cerró porque el carrito no está disponible),
    // la quitamos de inmediato en vez de esperar la ventana de 2 minutos
    // que el backend la sigue devolviendo — así la insignia/FAB vuelven a
    // su estado normal en cuanto el socio confirma que vio el aviso.
    final estado = solicitudActiva.value?['estado'];
    if (estado != null && estado != 'pendiente' && estado != 'en_camino') {
      solicitudActiva.value = null;
    }
  }

  Future<Map<String, dynamic>> solicitarCarrito({
    required int userId,
    required String mensaje,
    required double lat,
    required double lng,
  }) async {
    final res = await http
        .post(
          Uri.parse('$_kApiBase/carrito/solicitudes'),
          headers: {'Content-Type': 'application/json'},
          body: json.encode({'user_id': userId, 'mensaje': mensaje, 'latitud': lat, 'longitud': lng}),
        )
        .timeout(const Duration(seconds: 8));
    final data = json.decode(res.body);
    if (data['success'] == true) {
      solicitudActiva.value = data['data'];
      iniciar(userId);
      return {'ok': true};
    }
    return {'ok': false, 'error': data['error']?.toString() ?? 'No se pudo enviar la solicitud.'};
  }

  Future<void> cancelarSolicitud() async {
    final sol = solicitudActiva.value;
    if (sol == null) return;
    final id = sol['solicitud_id'];
    try {
      await http.post(Uri.parse('$_kApiBase/carrito/solicitudes/$id/cancelar')).timeout(const Duration(seconds: 6));
    } catch (_) {}
    await _poll();
  }
}
