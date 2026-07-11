import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// ✨ INYECTADO: puente con el companion app de Apple Watch, vía
/// WatchConnectivity (WCSession) del lado nativo iOS.
///
/// A propósito el Watch NO tiene lógica propia ni llama al backend: solo
/// MUESTRA lo que el teléfono le manda (hoyo/par/distancia/total/misGolpes,
/// los mismos valores que ya se calculan para la Live Activity, ver
/// live_activity_service.dart) y manda de vuelta acciones simples (sumar
/// golpe / restar golpe / guardar y siguiente hoyo) que acá se traducen en
/// las MISMAS llamadas que ya usan los botones +/- de la pantalla — así no
/// hay reglas de negocio duplicadas en Swift ni una segunda sesión/login en
/// el reloj.
///
/// IMPORTANTE — esto requiere piezas nativas hechas a mano en Xcode (ver
/// WATCH_APP_SETUP.md): un target de Watch App + WatchSessionManager.swift
/// del lado iPhone registrando el MethodChannel de abajo. Sin eso, este
/// servicio simplemente no hace nada (mismo patrón de "fallar en silencio"
/// que LiveActivityService).
///
/// Solo aplica en iOS — WatchConnectivity no existe en Android.
class WatchConnectivityService {
  WatchConnectivityService._();
  static final WatchConnectivityService instance = WatchConnectivityService._();

  static const MethodChannel _channel = MethodChannel('com.salvatore.paragonapp/watch');

  final StreamController<String> _accionesController = StreamController<String>.broadcast();

  /// Acciones que llegan DESDE el Watch: 'sumar', 'restar', 'guardar',
  /// 'hoyo_anterior' o 'hoyo_siguiente'.
  Stream<String> get acciones => _accionesController.stream;

  bool _listening = false;
  DateTime? _ultimaActualizacion;

  void _asegurarListener() {
    if (_listening) return;
    _listening = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'watchAccion') {
        final args = call.arguments;
        final accion = args is Map ? args['accion'] as String? : args as String?;
        if (accion != null) _accionesController.add(accion);
      }
      return null;
    });
  }

  /// Manda el estado actual de la ronda al Watch. Throttle de 3s (más corto
  /// que el de la Live Activity porque acá sí importa la respuesta rápida al
  /// tocar +/- en el reloj), salvo que [forzar] sea true (p. ej. justo
  /// después de guardar un golpe, para que el reloj refleje el cambio ya).
  Future<void> actualizar({
    required int hoyo,
    required int par,
    required int distancia,
    required int total,
    required int vsPar,
    required int misGolpes,
    bool forzar = false,
  }) async {
    _asegurarListener();
    final ahora = DateTime.now();
    if (!forzar &&
        _ultimaActualizacion != null &&
        ahora.difference(_ultimaActualizacion!) < const Duration(seconds: 3)) {
      return;
    }
    _ultimaActualizacion = ahora;
    try {
      await _channel.invokeMethod('actualizarEstado', {
        'hoyo': hoyo,
        'par': par,
        'distancia': distancia,
        'total': total,
        'vsPar': vsPar,
        'misGolpes': misGolpes,
      });
    } catch (e) {
      if (kDebugMode) print('[Watch] no se pudo actualizar: $e');
    }
  }

  /// Avisa al Watch que la ronda terminó, para que muestre un estado neutro
  /// en vez de quedarse pegado en el último hoyo jugado.
  Future<void> terminar() async {
    _asegurarListener();
    _ultimaActualizacion = null;
    try {
      await _channel.invokeMethod('terminarRonda');
    } catch (e) {
      if (kDebugMode) print('[Watch] no se pudo terminar: $e');
    }
  }
}
