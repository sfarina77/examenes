import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

const _kApiBase = 'https://paragon-api-dev-626760352198.us-central1.run.app';

/// ✨ Servicio global (singleton) que mantiene el estado de la solicitud de
/// emergencia/asistencia del socio actual, sondeando el backend cada pocos
/// segundos sin importar en qué pantalla esté (mismo patrón que
/// CartRequestService, ver cart_request_service.dart).
class EmergencyRequestService {
  EmergencyRequestService._();
  static final EmergencyRequestService instance = EmergencyRequestService._();

  /// Solicitud activa del socio (null si no hay ninguna pendiente/en camino).
  final ValueNotifier<Map<String, dynamic>?> solicitudActiva = ValueNotifier(null);

  /// Último mensaje del proshop que el socio aún no ha marcado como "visto".
  final ValueNotifier<String?> mensajeNoLeido = ValueNotifier(null);

  /// Historial de mensajes del proshop para la solicitud actual (más
  /// reciente primero) — se construye en el cliente igual que en el carrito,
  /// ya que el backend solo guarda el último mensaje vigente por solicitud.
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
          .get(Uri.parse('$_kApiBase/emergencias/mias?user_id=$uid'))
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

      final msj = nueva['mensaje_proshop'];
      final msjAt = nueva['mensaje_proshop_at']?.toString();
      // ✨ El historial se deduplica por la marca de tiempo del mensaje, no
      // por si el socio ya lo "vio" — antes ambas cosas compartían la misma
      // bandera (_ultimoMensajeVisto), que solo se actualiza al tocar la
      // insignia flotante. Si el socio estaba dentro de esta pantalla sin
      // tocar la insignia, cada sondeo (cada 6s) volvía a agregar el mismo
      // mensaje al historial indefinidamente.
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

  /// Llamar una sola vez al pedir asistencia, para refrescar de inmediato.
  Future<void> refrescarAhora() => _poll();

  void marcarMensajeVisto() {
    if (mensajeNoLeido.value != null) {
      _ultimoMensajeVisto = mensajeNoLeido.value;
    }
    mensajeNoLeido.value = null;
    // ✨ Si la solicitud ya no está activa (el proshop la cerró/atendió o el
    // socio la canceló), la quitamos de inmediato al confirmar que el socio
    // vio el aviso, en vez de esperar la ventana de gracia de 2 minutos.
    final estado = solicitudActiva.value?['estado'];
    if (estado != null && estado != 'pendiente' && estado != 'en_camino') {
      solicitudActiva.value = null;
    }
  }

  Future<Map<String, dynamic>> solicitarEmergencia({
    required int userId,
    required String tipo,
    String? subtipo,
    String? detalle,
    required double lat,
    required double lng,
  }) async {
    final res = await http
        .post(
          Uri.parse('$_kApiBase/emergencias'),
          headers: {'Content-Type': 'application/json'},
          body: json.encode({
            'user_id': userId,
            'tipo': tipo,
            'subtipo': subtipo,
            'detalle': detalle,
            'latitud': lat,
            'longitud': lng,
          }),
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
      await http.post(Uri.parse('$_kApiBase/emergencias/$id/cancelar')).timeout(const Duration(seconds: 6));
    } catch (_) {}
    await _poll();
  }

  /// El socio responde con su número de contacto cuando el proshop lo pide
  /// (sol['solicita_telefono'] == true).
  Future<Map<String, dynamic>> responderTelefono(String telefono) async {
    final sol = solicitudActiva.value;
    if (sol == null) return {'ok': false, 'error': 'No hay una solicitud activa.'};
    final id = sol['solicitud_id'];
    try {
      final res = await http
          .post(
            Uri.parse('$_kApiBase/emergencias/$id/telefono'),
            headers: {'Content-Type': 'application/json'},
            body: json.encode({'telefono': telefono}),
          )
          .timeout(const Duration(seconds: 8));
      final data = json.decode(res.body);
      if (data['success'] == true) {
        solicitudActiva.value = data['data'];
        return {'ok': true};
      }
      return {'ok': false, 'error': data['error']?.toString() ?? 'No se pudo enviar el número.'};
    } catch (_) {
      return {'ok': false, 'error': 'Error de conexión.'};
    }
  }
}
