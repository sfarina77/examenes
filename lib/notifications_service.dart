import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:geolocator/geolocator.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'live_activity_service.dart';

const _kApiBase = 'https://paragon-api-dev-626760352198.us-central1.run.app';

// ✨ INYECTADO: handler de background para FCM. Tiene que ser una función
// TOP-LEVEL (no método de una clase) con este pragma exacto — si no,
// Flutter no puede invocarla cuando la app está en background o cerrada.
// Se registra en main.dart con FirebaseMessaging.onBackgroundMessage(...)
// ANTES de runApp. Solo nos interesa el aviso de "tee time en 60 min" para
// arrancar la Live Activity con el countdown; el resto de pushes ya se ven
// solos como notificación del sistema, no necesitan código acá.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await _procesarPushParaCountdown(message);
}

Future<void> _procesarPushParaCountdown(RemoteMessage message) async {
  final data = message.data;
  if (data['tipo'] != 'tee_time_countdown') return;
  final epoch = int.tryParse(data['tee_time_epoch']?.toString() ?? '');
  if (epoch == null) return;
  final horario = data['horario']?.toString() ?? '';
  await LiveActivityService.instance.iniciarCountdownTeeTime(teeTimeEpoch: epoch, horario: horario);
}

/// ✨ Servicio global (singleton) de notificaciones para el socio:
///  - Hace sondeo de /notificaciones (campanita real, ya no hardcodeada).
///  - Registra el token de push (FCM) del dispositivo, si Firebase está
///    configurado. Si todavía no está configurado (faltan los archivos
///    nativos de Firebase), falla en silencio y la app sigue funcionando
///    normal sin push, solo con la campanita por sondeo.
///  - Reporta la ubicación del socio SOLO en primer plano (cuando la app
///    está abierta), para que el admin pueda enviar push segmentado a
///    "socios en el club" sin pedir permiso de ubicación en background.
class NotificationsService {
  NotificationsService._();
  static final NotificationsService instance = NotificationsService._();

  /// Lista de notificaciones del socio (más reciente primero).
  final ValueNotifier<List<Map<String, dynamic>>> notificaciones = ValueNotifier([]);

  /// true si hay alguna notificación sin leer (para la campanita).
  final ValueNotifier<bool> hayNoLeidas = ValueNotifier(false);

  int? _userId;
  Timer? _pollTimer;
  Timer? _ubicacionTimer;
  bool _fcmRegistrado = false;
  bool _listenerForegroundRegistrado = false;

  /// Igual que el handler de background, pero para cuando la app está
  /// ABIERTA — ahí FCM no pasa por onBackgroundMessage, hay que escuchar
  /// onMessage aparte.
  void _escucharPushEnPrimerPlano() {
    if (_listenerForegroundRegistrado) return;
    _listenerForegroundRegistrado = true;
    FirebaseMessaging.onMessage.listen(_procesarPushParaCountdown);
  }

  void iniciar(int userId) {
    if (_userId == userId && _pollTimer != null) return; // ya corriendo para este socio
    _userId = userId;
    _pollTimer?.cancel();
    _ubicacionTimer?.cancel();

    _pollNotificaciones();
    _pollTimer = Timer.periodic(const Duration(seconds: 20), (_) => _pollNotificaciones());

    _registrarFcmToken();
    _reportarUbicacion();
    _escucharPushEnPrimerPlano();
    // Cada 5 minutos mientras la app esté abierta, para mantener el estado
    // "en el club" fresco (el backend lo considera vigente por ~2 horas).
    _ubicacionTimer = Timer.periodic(const Duration(minutes: 5), (_) => _reportarUbicacion());
  }

  void detener() {
    _pollTimer?.cancel();
    _ubicacionTimer?.cancel();
    _pollTimer = null;
    _ubicacionTimer = null;
    _userId = null;
    _fcmRegistrado = false;
    notificaciones.value = [];
    hayNoLeidas.value = false;
  }

  Future<void> _pollNotificaciones() async {
    final uid = _userId;
    if (uid == null) return;
    try {
      final res = await http
          .get(Uri.parse('$_kApiBase/notificaciones?user_id=$uid'))
          .timeout(const Duration(seconds: 8));
      if (res.statusCode != 200) return;
      final data = json.decode(res.body);
      if (data['success'] != true) return;
      final lista = List<Map<String, dynamic>>.from(data['data'] ?? []);
      notificaciones.value = lista;
      hayNoLeidas.value = lista.any((n) => n['leido'] != true);
    } catch (_) {}
  }

  /// Llamar una sola vez al abrir la campanita, para refrescar de inmediato.
  Future<void> refrescarAhora() => _pollNotificaciones();

  Future<void> marcarLeida(int destinatarioId) async {
    final uid = _userId;
    if (uid == null) return;
    try {
      await http.post(
        Uri.parse('$_kApiBase/notificaciones/$destinatarioId/leida'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({'user_id': uid}),
      ).timeout(const Duration(seconds: 6));
    } catch (_) {}
    await _pollNotificaciones();
  }

  Future<void> marcarTodasLeidas() async {
    final pendientes = notificaciones.value.where((n) => n['leido'] != true);
    for (final n in pendientes) {
      final id = (n['destinatario_id'] as num?)?.toInt();
      if (id != null) await marcarLeida(id);
    }
  }

  /// Registra (o renueva) el token de push del dispositivo. No-op silencioso
  /// si Firebase aún no está configurado en este proyecto/dispositivo.
  Future<void> _registrarFcmToken() async {
    if (_fcmRegistrado) return;
    final uid = _userId;
    if (uid == null) return;
    try {
      await FirebaseMessaging.instance.requestPermission(alert: true, badge: true, sound: true);
      // ✨ INYECTADO: en iOS, sin esto, los pushes que llegan mientras la app
      // está ABIERTA (foreground) no muestran ningún banner/alerta — FCM los
      // entrega al callback onMessage pero iOS no los presenta visualmente
      // por defecto. Esto le dice al sistema que sí los muestre como
      // alerta+sonido+badge incluso con la app en primer plano. En Android
      // no afecta (siempre se piden aquí los 3, son ignorados si no aplica).
      await FirebaseMessaging.instance.setForegroundNotificationPresentationOptions(
        alert: true, badge: true, sound: true,
      );
      final token = await FirebaseMessaging.instance.getToken();
      if (token == null) return;
      await http.post(
        Uri.parse('$_kApiBase/users/fcm-token'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({'user_id': uid, 'fcm_token': token}),
      ).timeout(const Duration(seconds: 8));
      _fcmRegistrado = true;
    } catch (_) {
      // Sin permiso o sin Firebase configurado: no es crítico, se reintenta
      // en el próximo ciclo.
    }
  }

  /// Reporta la posición GPS actual SOLO en primer plano (la app debe estar
  /// abierta para que esto se ejecute). El backend la compara contra los
  /// geofences del club para marcar al socio como "en el club".
  Future<void> _reportarUbicacion() async {
    final uid = _userId;
    if (uid == null) return;
    try {
      final permiso = await Geolocator.checkPermission();
      if (permiso == LocationPermission.denied) {
        final pedido = await Geolocator.requestPermission();
        if (pedido == LocationPermission.denied || pedido == LocationPermission.deniedForever) return;
      }
      if (permiso == LocationPermission.deniedForever) return;
      if (!await Geolocator.isLocationServiceEnabled()) return;

      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.medium),
      ).timeout(const Duration(seconds: 10));

      await http.post(
        Uri.parse('$_kApiBase/users/ubicacion'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({'user_id': uid, 'lat': pos.latitude, 'lng': pos.longitude}),
      ).timeout(const Duration(seconds: 8));
    } catch (_) {
      // Sin permiso, sin GPS, o sin Firebase: no es crítico, se reintenta
      // en el próximo ciclo.
    }
  }
}
