import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:live_activities/live_activities.dart';

/// ✨ INYECTADO: Live Activity de iOS (la franja del Dynamic Island / la
/// tarjeta en pantalla de bloqueo) para ver, mientras se usa OTRA app, el
/// hoyo actual + distancia al green + total de golpes sin tener que volver
/// a abrir TeeClub.
///
/// IMPORTANTE — esto requiere piezas nativas que no se pueden crear por
/// código (hay que hacerlas a mano en Xcode):
///   1. Una Widget Extension target en el proyecto iOS.
///   2. La capacidad "App Groups" en Runner y en esa extensión, con el
///      MISMO identificador que el de [_kAppGroupId] abajo.
///   3. NSSupportsLiveActivities = true en el Info.plist de ambos targets.
/// Ver LIVE_ACTIVITY_SETUP.md en la raíz del proyecto para el paso a paso
/// completo. Sin esos 3 pasos, este servicio simplemente no hace nada (no
/// rompe la app — `live_activities` ya viene pensado para fallar en
/// silencio en Android o en iOS < 16.1).
///
/// Solo soporta iOS por ahora. En Android no pasa nada (no se registró un
/// `CustomLiveActivityManager`, que es lo que requeriría el plugin para
/// dibujar el equivalente con RemoteViews).
class LiveActivityService {
  LiveActivityService._();
  static final LiveActivityService instance = LiveActivityService._();

  // ⚠️ Debe ser EXACTAMENTE el mismo identificador de App Group que se
  // configure en Xcode (Runner -> Signing & Capabilities -> App Groups, y
  // de nuevo en la Widget Extension). Ver LIVE_ACTIVITY_SETUP.md.
  static const String _kAppGroupId = 'group.com.salvatore.paragonapp';

  final LiveActivities _plugin = LiveActivities();

  String? _activityId;
  bool _inicializado = false;
  DateTime? _ultimaActualizacion;

  Future<void> _asegurarInit() async {
    if (_inicializado) return;
    try {
      await _plugin.init(appGroupId: _kAppGroupId);
      _inicializado = true;
    } catch (e) {
      // Sin Widget Extension configurada todavía, o iOS < 16.1, o Android:
      // no es un error real, solo significa que esta función no aplica acá.
      if (kDebugMode) print('[LiveActivity] init no disponible: $e');
    }
  }

  /// Arranca la Live Activity al entrar a la pantalla de GPS (inicio de la
  /// ronda). Si ya hay una activa la reutiliza en vez de duplicar.
  Future<void> iniciar({
    required int hoyo,
    required int par,
    required int distancia,
    required int total,
    required int vsPar,
  }) async {
    await _asegurarInit();
    if (!_inicializado || _activityId != null) return;
    try {
      final habilitadas = await _plugin.areActivitiesEnabled();
      if (!habilitadas) return;
      // El id que hay que usar para updateActivity es el que DEVUELVE
      // createActivity, no necesariamente el "sugerido" que se le pasa
      // como primer argumento (así lo hace el ejemplo oficial del plugin).
      final idSugerido = DateTime.now().millisecondsSinceEpoch.toString();
      final idReal = await _plugin.createActivity(idSugerido, {
        'hoyo': hoyo,
        'par': par,
        'distancia': distancia,
        'total': total,
        'vsPar': vsPar,
      });
      _activityId = idReal;
    } catch (e) {
      if (kDebugMode) print('[LiveActivity] no se pudo crear: $e');
    }
  }

  /// Actualiza los valores mostrados. Tiene un pequeño throttle (mín. 5s
  /// entre actualizaciones) para no saturar al sistema con cada lectura GPS.
  Future<void> actualizar({
    required int hoyo,
    required int par,
    required int distancia,
    required int total,
    required int vsPar,
  }) async {
    final id = _activityId;
    if (id == null) return;
    final ahora = DateTime.now();
    if (_ultimaActualizacion != null && ahora.difference(_ultimaActualizacion!) < const Duration(seconds: 5)) {
      return;
    }
    _ultimaActualizacion = ahora;
    try {
      await _plugin.updateActivity(id, {
        'hoyo': hoyo,
        'par': par,
        'distancia': distancia,
        'total': total,
        'vsPar': vsPar,
      });
    } catch (e) {
      if (kDebugMode) print('[LiveActivity] no se pudo actualizar: $e');
    }
  }

  /// Termina la Live Activity al salir de la ronda (cerrar la pantalla de
  /// GPS, p. ej. al volver a la tarjeta para firmar).
  Future<void> terminar() async {
    final id = _activityId;
    _activityId = null;
    _ultimaActualizacion = null;
    if (id == null) return;
    try {
      await _plugin.endActivity(id);
    } catch (e) {
      if (kDebugMode) print('[LiveActivity] no se pudo terminar: $e');
    }
  }

  // ──────────────────────────────────────────────────────────
  // ✨ INYECTADO: Live Activity de COUNTDOWN al tee time — distinta de la
  // de la ronda en juego (arriba). Se arranca cuando llega el push de
  // "Tee time en 60 minutos" (ver notifications_service.dart), y muestra
  // un reloj que cuenta hacia atrás SOLO. Para que el countdown tickee
  // sin que la app tenga que mandar actualizaciones cada segundo, el
  // widget de Swift usa `Text(timerInterval:)` con la fecha/hora real del
  // tee time (epoch) — por eso aquí solo mandamos el epoch una vez, no
  // hace falta "actualizar()" como con hoyo/distancia/total.
  // Usa un _activityId separado (_countdownActivityId) porque puede haber
  // a la vez una Live Activity de ronda Y una de countdown (countdown de
  // OTRO horario futuro mientras estás jugando uno ya empezado).
  // ──────────────────────────────────────────────────────────
  String? _countdownActivityId;
  int? _countdownTeeTimeEpoch;

  /// Arranca (o reemplaza si ya había una para otro horario) la Live
  /// Activity de countdown. [teeTimeEpoch] son segundos Unix de la hora de
  /// salida real del tee time.
  Future<void> iniciarCountdownTeeTime({
    required int teeTimeEpoch,
    required String horario,
  }) async {
    await _asegurarInit();
    if (!_inicializado) return;
    // Ya hay un countdown activo para ESTE mismo horario: no duplicar.
    if (_countdownActivityId != null && _countdownTeeTimeEpoch == teeTimeEpoch) return;
    try {
      final habilitadas = await _plugin.areActivitiesEnabled();
      if (!habilitadas) return;
      // Si había un countdown viejo (de otro horario), cerrarlo primero.
      if (_countdownActivityId != null) {
        try { await _plugin.endActivity(_countdownActivityId!); } catch (_) {}
        _countdownActivityId = null;
      }
      final idSugerido = 'countdown_${DateTime.now().millisecondsSinceEpoch}';
      final idReal = await _plugin.createActivity(idSugerido, {
        'tipo': 'tee_time',
        'teeTimeEpoch': teeTimeEpoch,
        'horario': horario,
      });
      _countdownActivityId = idReal;
      _countdownTeeTimeEpoch = teeTimeEpoch;
    } catch (e) {
      if (kDebugMode) print('[LiveActivity] no se pudo crear countdown: $e');
    }
  }

  /// Termina la Live Activity de countdown (p. ej. cuando arranca la ronda
  /// de verdad y entra la de hoyo/distancia/total).
  Future<void> terminarCountdownTeeTime() async {
    final id = _countdownActivityId;
    _countdownActivityId = null;
    _countdownTeeTimeEpoch = null;
    if (id == null) return;
    try {
      await _plugin.endActivity(id);
    } catch (e) {
      if (kDebugMode) print('[LiveActivity] no se pudo terminar countdown: $e');
    }
  }
}
