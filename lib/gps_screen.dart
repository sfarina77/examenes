import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:geolocator/geolocator.dart';
import 'package:flutter_compass/flutter_compass.dart';
import 'package:http/http.dart' as http;
import 'package:wakelock_plus/wakelock_plus.dart'; // ✨ INYECTADO: Paquete de Batería
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'dart:async';
import 'package:flutter/services.dart';
import 'dart:io' show Platform;
import 'package:shared_preferences/shared_preferences.dart'; // ✨ INYECTADO: persistir cronómetros entre sesiones
import 'package:battery_plus/battery_plus.dart'; // ✨ INYECTADO: modo ahorro automático según batería real del equipo
import 'live_activity_service.dart'; // ✨ INYECTADO: Live Activity (Dynamic Island / pantalla de bloqueo)
import 'watch_connectivity_service.dart'; // ✨ INYECTADO: companion app de Apple Watch (distancia + anotar golpes)
import 'cart_request_service.dart'; // ✨ INYECTADO: reutiliza el mismo servicio de "Solicitar carrito" que cart_screen.dart
import 'caddie_chat_panel.dart'; // ✨ INYECTADO: Árbitro Virtual en hoja deslizable, sin salir del GPS

class HoleGpsScreen extends StatefulWidget {
  final int holeNumber;
  final Map<String, dynamic> holeData;

  // ✨ INYECTADO: contexto opcional de la ronda para poder anotar golpes y
  // moverse de hoyo en hoyo sin salir de la pantalla de GPS. Si no se pasan
  // (por ejemplo, si en el futuro se abre esta pantalla desde otro lugar sin
  // una ronda activa), la pantalla sigue funcionando igual que antes, solo
  // sin el panel de golpes ni las flechas de navegación.
  final Map<int, dynamic>? topografiaCancha;
  final List<dynamic>? playersData;
  final int totalHoyos;
  final bool tarjetaYaFirmada;
  final void Function(dynamic player, dynamic holeData, int? strokes)? onGuardarGolpe;
  // ✨ INYECTADO: id del horario/grupo (tee_time), necesario para Match Play
  // y Apuestas (Nassau) — sin esto no se puede mostrar el botón ⚔️.
  final int? teeTimeId;
  // ✨ INYECTADO: para poder calcular y mostrar el total de golpes acumulado
  // DE QUIEN ESTÁ MIRANDO LA PANTALLA (no de todo el grupo) — ver _miTotal().
  final int? currentUserId;

  const HoleGpsScreen({
    super.key,
    required this.holeNumber,
    required this.holeData,
    this.topografiaCancha,
    this.playersData,
    this.totalHoyos = 18,
    this.tarjetaYaFirmada = false,
    this.onGuardarGolpe,
    this.teeTimeId,
    this.currentUserId,
  });

  @override
  State<HoleGpsScreen> createState() => _HoleGpsScreenState();
}

class _HoleGpsScreenState extends State<HoleGpsScreen> {
  GoogleMapController? mapController;
  
  // Distancias al Green
  int _distFront = 0;
  int _distCenter = 0;
  int _distBack = 0;
  
  // Targeting
  LatLng? _puntoObjetivo;
  int _distanciaAlObjetivo = 0;
  int _distTargetPlaysLike = 0;
  int _distanciaObjetivoAlGreen = 0;
  
  // Clima
  int _playsLike = 0;
  // ✨ INYECTADO: "plays like" también para FRENTE y FONDO (antes solo el
  // centro tenía ajuste de viento/elevación — ver #30).
  int _playsLikeFront = 0;
  int _playsLikeBack = 0;
  final String _vientoInfo = '';
  double _windSpeedMph = 0.0;
  double _windDirectionDeg = 0.0;
  double _temperatura = 0.0;
  // ✨ FIX (#29): antes, si la consulta de clima fallaba (sin señal al abrir
  // el GPS), _temperatura se quedaba en 0.0 por defecto y eso metía un sesgo
  // fantasma de +3.6% a TODAS las distancias jugadas (la fórmula interpreta
  // 0°C como "mucho más frío que lo normal" y alarga la bola). Con esta bandera,
  // si el clima nunca se pudo confirmar, el ajuste de clima simplemente no se
  // aplica (factor 0) en vez de aplicar un valor por defecto inventado.
  bool _climaDisponible = false;
  // ✨ INYECTADO (#29): el clima se pedía UNA sola vez al abrir el GPS y
  // quedaba fijo el resto de la ronda (1.5-4 horas) — si el viento real
  // cambiaba a mitad de ronda, el cálculo seguía mostrando el viento viejo.
  // Ahora se refresca solo cada 10 minutos.
  Timer? _pollClima;

  // ✨ INYECTADO: cronómetro por hoyo (se reinicia en cada _cambiarHoyo) y
  // cronómetro de toda la partida (arranca al entrar al GPS y no se
  // reinicia). Solo se muestran los minutos, sin texto — un timer chiquito
  // a la izquierda de la franja de clima/brisa (por hoyo) y otro a la
  // derecha (partida completa). _tickCronometros solo fuerza el rebuild
  // cada 15s para que el número avance sin tener que tocar nada más.
  // ✨ FIX (#31): estos valores ahora son solo el respaldo sincrónico inicial
  // — el valor real se carga (o se crea) desde SharedPreferences en
  // _inicializarCronometros(), así sobreviven a que el jugador salga y
  // vuelva a entrar a esta pantalla (o la app se vaya a segundo plano).
  DateTime _inicioHoyo = DateTime.now();
  DateTime _inicioRonda = DateTime.now();
  Timer? _tickCronometros;
  int get _minutosHoyo => DateTime.now().difference(_inicioHoyo).inMinutes;
  int get _minutosRonda => DateTime.now().difference(_inicioRonda).inMinutes;

  // ✨ INYECTADO (#32): parpadeo del cronómetro de hoyo cuando pasa de 16
  // minutos. _blinkTimer alterna _blinkOn cada 500ms; el resto de la UI
  // (incluido el cronómetro de partida) no se ve afectado por esto.
  bool _blinkOn = true;
  Timer? _blinkTimer;

  // ✨ INYECTADO: cronómetro de 180s para "buscar pelota". Vive en ESTE
  // State (el mismo para toda la ronda, ver _cambiarHoyo — no se recrea al
  // cambiar de hoyo con las flechas), y se basa en un timestamp real
  // (_busquedaInicio) en vez de un contador que se decrementa — así, si el
  // jugador se mueve a otro hoyo para corregir un golpe (o la app pasa a
  // segundo plano), el tiempo restante sigue calculándose correctamente
  // desde cuándo se activó, sin reiniciarse. Se persiste en SharedPreferences
  // por si la app se cierra del todo durante la búsqueda.
  DateTime? _busquedaInicio;
  int? _busquedaHoyo;
  Timer? _busquedaTicker;
  String get _keyBusquedaInicio => 'tc_busqueda_inicio_${widget.teeTimeId ?? "sin_id"}';
  String get _keyBusquedaHoyo => 'tc_busqueda_hoyo_${widget.teeTimeId ?? "sin_id"}';
  static const int _busquedaDuracionSeg = 180;

  // ✨ INYECTADO: precisión y suavizado del GPS. El GPS del celular reporta
  // fixes con error horizontal variable (3-15m a cielo abierto, pero puede
  // saltar a 30-50m+ bajo árboles, nubes o cerca de edificios). Sin filtrar
  // esto, la yardada mostrada "salta" cada vez que llega un fix ruidoso.
  // _smoothLat/_smoothLng guardan la posición ya suavizada (promedio
  // ponderado por la precisión reportada); _gpsAccuracyM es la precisión del
  // último fix crudo, para mostrarle al jugador qué tan confiable es la
  // yardada en ese momento.
  double? _smoothLat;
  double? _smoothLng;
  double _gpsAccuracyM = 0.0;
  // ✨ INYECTADO: timestamp del último fix aceptado, para poder calcular la
  // velocidad implícita entre un fix y el siguiente y así detectar "teletransportes"
  // por rebote de señal (multipath) — ver _actualizarPosicionSuavizada.
  DateTime? _ultimoFixAceptado;

  bool _isLoadingLocation = true;
  final bool _modoTorneo = false; // false = entrenamiento (distancias ajustadas por clima)
  
  // Variables para la Brújula y Visión 3D
  bool _modoBrujula3D = false;
  double _heading = 0.0;
  StreamSubscription<CompassEvent>? _compassSubscription;
  StreamSubscription<Position>? _positionStreamSubscription; // ✨ INYECTADO: Flujo Continuo GPS

  // ✨ INYECTADO: control de re-encuadre automático (jugador + bandera
  // siempre visibles, sin que el usuario tenga que hacer zoom/girar a mano
  // — pensado para jugar con guante o lluvia).
  LatLng? _ultimaPosCentrada;
  DateTime _ultimoCentrado = DateTime.fromMillisecondsSinceEpoch(0);

  // ✨ INYECTADO: hoyo actualmente mostrado (mutable, para poder avanzar o
  // retroceder de hoyo sin cerrar la pantalla de GPS). Arranca con lo que
  // venga del widget pero puede cambiar con _cambiarHoyo().
  late int _currentHoleNumber;
  late Map<String, dynamic> _currentHoleData;

  // Topografía
  double greenCenterLat = 13.6700; 
  double greenCenterLng = -89.2800; 
  double greenAlt = 0.0;
  double greenFrontLat = 13.6700; 
  double greenFrontLng = -89.2800;
  double greenBackLat = 13.6700; 
  double greenBackLng = -89.2800;
  
  Position? _currentPosition;
  final Set<Marker> _markers = {};
  final Set<Polyline> _polylines = {};

  // ✨ INYECTADO: ubicación del carrito de alimentos, mostrada como un marcador
  // más en este mismo mapa (sin centrar cámara ni seguirlo) — si alguien lo
  // quiere ubicar, simplemente mueve el mapa hasta encontrarlo.
  // ✨ AJUSTE (batería): antes este polling arrancaba solo, sin que el
  // jugador lo pidiera, gastando una llamada de red cada 15s durante toda
  // la ronda aunque nadie estuviera viendo el carrito. Ahora es a demanda:
  // _carritoSolicitado controla si el polling corre o no, y el intervalo
  // sube a 30s (la posición del carrito no necesita refrescarse tan rápido).
  static const _kApiBaseCarrito = 'https://paragon-api-dev-626760352198.us-central1.run.app';
  LatLng? _posCarrito;
  Timer? _pollCarritoGps;
  bool _carritoSolicitado = false;
  // ✨ INYECTADO: si el mesero se marca "no disponible" desde su tablet, el
  // botón del carrito se oculta en vez de quedar ahí sin servicio. Empieza
  // en true (optimista) para que el botón no parpadee al abrir la pantalla
  // mientras se confirma el estado real con el backend.
  bool _carritoDisponible = true;
  Timer? _pollEstadoCarrito;

  // ✨ INYECTADO (precisión/batería): en vez de mantener el GPS en máxima
  // precisión todo el tiempo (consume mucha batería sostenida en una ronda
  // de 3-4 horas), el stream continuo va en "high" y cada 20s se pide un
  // solo fix puntual en "bestForNavigation" como ancla de precisión — el
  // costo de batería de un fix puntual es mucho menor que el de mantener
  // ese nivel de exigencia en el stream continuo.
  Timer? _pollAnclaPrecision;
  final Battery _battery = Battery(); // ✨ INYECTADO: modo ahorro automático

  BitmapDescriptor? _iconFrontFlag;
  BitmapDescriptor? _iconCenterFlag;
  BitmapDescriptor? _iconBackFlag;
  BitmapDescriptor? _iconBall;

  // ✨ INYECTADO: copia local y mutable de los jugadores/golpes, separada de
  // _playersData (que es una foto fija tomada al abrir esta pantalla).
  // Se refresca sola cada 15s desde el servidor para que, si un compañero
  // anota desde la tarjeta (u otro celular) mientras uno está en el GPS, se
  // vea reflejado acá sin tener que salir y volver a entrar.
  List<dynamic>? _playersDataLocal;
  Timer? _pollScores;

  // ✨ INYECTADO: anotación individual rápida (#33) — golpes que el jugador
  // está ajustando con +/- para su PROPIO hoyo actual, antes de confirmar
  // con la flecha. null = todavía no tocó nada, se muestra su score ya
  // guardado (o el par si no tiene).
  int? _miGolpesPendiente;

  // ✨ INYECTADO: acciones que llegan del Apple Watch (sumar/restar/guardar),
  // ver watch_connectivity_service.dart.
  StreamSubscription<String>? _watchAccionesSubscription;

  @override
  void initState() {
    super.initState();
    _currentHoleNumber = widget.holeNumber;
    _currentHoleData = widget.holeData;
    _playersDataLocal = widget.playersData;
    if (widget.teeTimeId != null) {
      _pollScores = Timer.periodic(const Duration(seconds: 15), (_) => _refrescarScoresDesdeServidor());
    }
    _watchAccionesSubscription = WatchConnectivityService.instance.acciones.listen(_manejarAccionWatch);

    // ✨ FIX (#31): antes acá se asignaba DateTime.now() directo a los dos
    // cronómetros, sin guardar nada — por eso se "reiniciaban" si el jugador
    // salía y volvía a entrar a esta pantalla (se perdía el estado en
    // memoria). Ahora se cargan (o se crean, si es la primera vez) desde
    // SharedPreferences, así el tiempo transcurrido sigue contando en base a
    // un timestamp real persistido, no a un contador que vive solo en RAM.
    _inicializarCronometros();
    _tickCronometros = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted) setState(() {});
    });
    _restaurarBusquedaPelota();
    // ✨ INYECTADO (#32): parpadeo rápido (cada 500ms) para el aviso rojo del
    // cronómetro de hoyo después de los 16 minutos.
    _blinkTimer = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (mounted) setState(() => _blinkOn = !_blinkOn);
    });

    // ✨ INYECTADO: Evita que la pantalla se apague mientras mides yardas en el campo
    WakelockPlus.enable();

    _initIconosEspeciales();
    _iniciarBrujula();
    _iniciarGpsContinuo();

    // ✨ AJUSTE (batería): el marcador del carrito de alimentos ya NO se
    // pide solo al entrar a esta pantalla — antes hacía una llamada de red
    // cada 15s durante toda la ronda aunque nadie lo necesitara. Ahora es a
    // demanda: el botón flotante 🛺 llama a _alPresionarBotonCarrito(), que
    // ofrece Ubicar/Solicitar y arranca el polling de posición (30s) solo
    // mientras el jugador lo pidió.
    // Lo único que SÍ se chequea solo, sin que el jugador lo pida, es si el
    // carrito está disponible — para poder ocultar el botón si el mesero se
    // marcó "sin servicio" desde su tablet.
    _verificarDisponibilidadCarrito();
    _pollEstadoCarrito = Timer.periodic(const Duration(seconds: 60), (_) => _verificarDisponibilidadCarrito());
    // ✨ INYECTADO: asegura que el sondeo de "mi solicitud activa" esté
    // corriendo aunque el jugador nunca haya abierto la pantalla de Carrito
    // de Alimentos — así, si solicita desde el GPS, ve el estado/mensajes
    // del mesero igual (CartRequestService es un singleton: si ya estaba
    // corriendo para este socio, este llamado no hace nada).
    if (widget.currentUserId != null) {
      CartRequestService.instance.iniciar(widget.currentUserId!);
    }

    // ✨ INYECTADO: al entrar al GPS ya se está "en juego" — se dispara el
    // bloqueo de la ronda (modo de juego, parejas y apuestas dejan de poder
    // editarse) y se congela el handicap de cada jugador en ese instante,
    // para que la tarjeta quede como un registro histórico inmutable. Es
    // idempotente: si la ronda ya estaba bloqueada, el backend no hace nada.
    _iniciarRondaSiAplica();

    // ✨ INYECTADO: arranca la Live Activity (Dynamic Island / pantalla de
    // bloqueo) al entrar al GPS. Si la Widget Extension nativa todavía no
    // está configurada en Xcode, esto no hace nada (ver live_activity_service.dart).
    _actualizarLiveActivity(iniciar: true);
  }

  // ✨ INYECTADO: acceso a la lista de jugadores que usa toda la pantalla.
  // Es la copia local (se refresca sola, ver _refrescarScoresDesdeServidor),
  // no _playersData directamente — así el resto del código no cambia.
  List<dynamic>? get _playersData => _playersDataLocal;

  // ✨ INYECTADO: refresca los golpes de TODO el grupo desde el servidor
  // mientras se está en el GPS (#32). No toca cámara ni mapa, solo los datos
  // de golpes — así si un compañero anota desde la tarjeta (u otro celular)
  // se ve reflejado acá sin salir y volver a entrar a esta pantalla.
  Future<void> _refrescarScoresDesdeServidor() async {
    final teeTimeId = widget.teeTimeId;
    if (teeTimeId == null) return;
    try {
      final res = await http
          .get(Uri.parse('$_kApiBaseCarrito/scores/card?tee_time_id=$teeTimeId'))
          .timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) return;
      final data = json.decode(res.body);
      if (data['success'] != true || data['data'] == null) return;
      if (!mounted) return;

      final nuevaLista = List<dynamic>.from(data['data']);
      setState(() {
        _playersDataLocal = nuevaLista;
      });

      // ✨ FIX (timer): si el servidor ya registró un score para el hoyo
      // en el que cree estar este jugador (porque otro anotó por él, o desde
      // la tarjeta completa), avanzamos el hoyo y reiniciamos el cronómetro.
      // Solo aplica si hay un usuario autenticado en esta pantalla.
      if (widget.currentUserId != null) {
        final yo = nuevaLista.cast<dynamic>().firstWhere(
          (p) => (p['user_id'] as num?)?.toInt() == widget.currentUserId,
          orElse: () => null,
        );
        if (yo != null) {
          final holes = (yo['holes'] as List?) ?? [];
          final hoyoActualData = holes.cast<Map<String, dynamic>>().firstWhere(
            (h) => (h['hole'] as num?)?.toInt() == _currentHoleNumber,
            orElse: () => <String, dynamic>{},
          );
          // Si el servidor ya tiene golpes para el hoyo actual → avanzar
          if (hoyoActualData['strokes'] != null && mounted) {
            _cambiarHoyo(1, autoAvance: true);
          }
        }
      }
    } catch (_) {
      // Sin señal: seguimos mostrando lo que ya tenemos, se reintenta solo
      // en el próximo ciclo de 15s.
    }
  }

  // ✨ INYECTADO (#31): claves de SharedPreferences para los cronómetros.
  // Se usan tanto el id del tee_time como el número de hoyo, así cada ronda
  // y cada hoyo dentro de esa ronda tienen su propio timestamp de inicio
  // guardado — entrar y salir de la pantalla de GPS (o que la app pase a
  // segundo plano) no reinicia nada.
  String get _keyInicioRonda => 'tc_inicio_ronda_${widget.teeTimeId ?? "sin_id"}';
  // ✨ FIX: ya NO se indexa por número de hoyo. Antes (_keyInicioHoyo(hoyo))
  // cada hoyo tenía su propia clave fija, así que al volver a un hoyo ya
  // visitado (ej. segunda vuelta de 9 jugando los mismos números 1-9, o
  // simplemente dar la vuelta completa) se restauraba el timestamp viejo de
  // la primera vez y el cronómetro mostraba horas en vez de arrancar en 0 —
  // este era el bug reportado. Ahora solo se guarda CUÁL hoyo se está
  // cronometrando en este momento (_keyHoyoActual) y desde cuándo
  // (_keyInicioHoyoActual); se restaura ÚNICAMENTE si coincide con el mismo
  // hoyo que se dejó (o sea, la app se fue a segundo plano sin cambiar de
  // hoyo) — cualquier cambio de hoyo real siempre arranca en 0.
  String get _keyHoyoActual => 'tc_hoyo_actual_${widget.teeTimeId ?? "sin_id"}';
  String get _keyInicioHoyoActual => 'tc_inicio_hoyo_actual_${widget.teeTimeId ?? "sin_id"}';

  // ✨ INYECTADO (#31): se llama una vez en initState. Si ya existía un
  // inicio guardado (porque el jugador ya había entrado antes a esta misma
  // ronda/hoyo), lo recupera; si no, lo crea ahora y lo guarda.
  Future<void> _inicializarCronometros() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final msRonda = prefs.getInt(_keyInicioRonda);
      if (msRonda != null) {
        _inicioRonda = DateTime.fromMillisecondsSinceEpoch(msRonda);
      } else {
        _inicioRonda = DateTime.now();
        await prefs.setInt(_keyInicioRonda, _inicioRonda.millisecondsSinceEpoch);
      }
      // ✨ FIX: solo se restaura el cronómetro del hoyo si el hoyo guardado
      // como "actual" es exactamente este (la app se fue a segundo plano sin
      // cambiar de hoyo). Si es otro hoyo, o no hay nada guardado todavía,
      // arranca en 0 — así una segunda vuelta por el mismo número de hoyo
      // nunca hereda el tiempo de la primera vez.
      final hoyoGuardado = prefs.getInt(_keyHoyoActual);
      final msHoyo = prefs.getInt(_keyInicioHoyoActual);
      if (hoyoGuardado == _currentHoleNumber && msHoyo != null) {
        _inicioHoyo = DateTime.fromMillisecondsSinceEpoch(msHoyo);
      } else {
        _inicioHoyo = DateTime.now();
        await prefs.setInt(_keyHoyoActual, _currentHoleNumber);
        await prefs.setInt(_keyInicioHoyoActual, _inicioHoyo.millisecondsSinceEpoch);
      }
      if (mounted) setState(() {});
    } catch (_) {
      // Sin SharedPreferences disponible (caso muy raro): seguimos con los
      // valores por defecto de los campos (DateTime.now() al declarar), el
      // cronómetro funciona igual, solo no sobrevive un reinicio de pantalla.
    }
  }

  // ✨ FIX: se llama cada vez que se cambia de hoyo (manual o al anotar y
  // auto-avanzar). Antes esta función "restauraba" un timestamp viejo si ya
  // existía uno guardado para ese número de hoyo — eso causaba que, al
  // volver a un hoyo ya jugado (ej. dando la vuelta completa), el
  // cronómetro arrancara con el tiempo acumulado de la primera vez en vez
  // de 0. Ahora SIEMPRE persiste el "ahora" optimista que ya se asignó en
  // _cambiarHoyo, sin excepción ni lookup — cambiar de hoyo reinicia el
  // cronómetro en 0 siempre.
  Future<void> _persistirInicioHoyo(int hoyo) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_keyHoyoActual, hoyo);
      await prefs.setInt(_keyInicioHoyoActual, _inicioHoyo.millisecondsSinceEpoch);
    } catch (_) {}
  }

  // ✨ INYECTADO (#24): manda al backend cuántos segundos duró el hoyo que se
  // acaba de dejar, para poder analizar después tiempos por hoyo/vuelta/
  // partida completa. "Fire and forget": si falla (sin señal) no bloquea la
  // navegación de hoyo ni se reintenta — el dato de ESTE hoyo se perderá,
  // pero no afecta el resto de la ronda. Solo se manda si hay un tee_time_id
  // real (si esta pantalla se abrió sin ronda asociada, no hay nada que guardar).
  Future<void> _registrarTiempoHoyo(int holeNumber, int segundos) async {
    final teeTimeId = widget.teeTimeId;
    if (teeTimeId == null || segundos <= 0) return;
    try {
      await http
          .post(
            Uri.parse('$_kApiBaseCarrito/tee-times/$teeTimeId/tiempo-hoyo'),
            headers: {'Content-Type': 'application/json'},
            body: json.encode({
              'hole_number': holeNumber,
              'segundos': segundos,
              'total_hoyos': widget.totalHoyos,
            }),
          )
          .timeout(const Duration(seconds: 10));
    } catch (_) {
      // Sin señal: se sigue jugando igual, solo no queda registrado este tramo.
    }
  }

  // ── Cronómetro de 180s para "buscar pelota" ─────────────────────────────

  // Si la app se cerró/pasó a segundo plano con una búsqueda activa, la
  // retoma calculando cuánto tiempo real ya pasó (no la reinicia). Si ya se
  // hubiera acabado el tiempo mientras la app estaba cerrada, simplemente la
  // limpia (no suena el pitido tarde, ya no tiene sentido).
  Future<void> _restaurarBusquedaPelota() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final ms = prefs.getInt(_keyBusquedaInicio);
      if (ms == null) return;
      final inicio = DateTime.fromMillisecondsSinceEpoch(ms);
      final elapsed = DateTime.now().difference(inicio).inSeconds;
      if (elapsed >= _busquedaDuracionSeg) {
        await prefs.remove(_keyBusquedaInicio);
        await prefs.remove(_keyBusquedaHoyo);
        return;
      }
      _busquedaInicio = inicio;
      _busquedaHoyo = prefs.getInt(_keyBusquedaHoyo);
      _iniciarTickerBusqueda();
      if (mounted) setState(() {});
    } catch (_) {}
  }

  void _iniciarTickerBusqueda() {
    _busquedaTicker?.cancel();
    _busquedaTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) { _busquedaTicker?.cancel(); return; }
      if (_busquedaInicio == null) { _busquedaTicker?.cancel(); return; }
      final restante = _busquedaDuracionSeg - DateTime.now().difference(_busquedaInicio!).inSeconds;
      if (restante <= 0) {
        _finalizarBusquedaPelota(sonar: true);
      } else {
        setState(() {});
      }
    });
  }

  // Segundos restantes del cronómetro de búsqueda (0 si no hay ninguna activa).
  int get _busquedaSegundosRestantes {
    if (_busquedaInicio == null) return 0;
    final restante = _busquedaDuracionSeg - DateTime.now().difference(_busquedaInicio!).inSeconds;
    return restante > 0 ? restante : 0;
  }

  Future<void> _activarBusquedaPelota() async {
    if (_busquedaInicio != null) return; // ya hay una activa, no reiniciar
    final ahora = DateTime.now();
    setState(() {
      _busquedaInicio = ahora;
      _busquedaHoyo = _currentHoleNumber;
    });
    _iniciarTickerBusqueda();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_keyBusquedaInicio, ahora.millisecondsSinceEpoch);
      await prefs.setInt(_keyBusquedaHoyo, _currentHoleNumber);
    } catch (_) {}
    HapticFeedback.mediumImpact();
    _registrarBusquedaPelotaEnBackend(_currentHoleNumber);
  }

  Future<void> _cancelarBusquedaPelota() async {
    _busquedaTicker?.cancel();
    setState(() {
      _busquedaInicio = null;
      _busquedaHoyo = null;
    });
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_keyBusquedaInicio);
      await prefs.remove(_keyBusquedaHoyo);
    } catch (_) {}
  }

  Future<void> _finalizarBusquedaPelota({required bool sonar}) async {
    _busquedaTicker?.cancel();
    final hoyoTerminado = _busquedaHoyo;
    if (mounted) {
      setState(() {
        _busquedaInicio = null;
        _busquedaHoyo = null;
      });
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_keyBusquedaInicio);
      await prefs.remove(_keyBusquedaHoyo);
    } catch (_) {}
    if (sonar) {
      // ✨ Pitido con el sonido de sistema (sin agregar paquetes ni assets
      // nuevos) + vibración, para que se note aunque el teléfono esté en el
      // bolsillo. Se repite 3 veces con una pequeña pausa para que sea
      // difícil no notarlo en la cancha.
      for (int i = 0; i < 3; i++) {
        SystemSound.play(SystemSoundType.alert);
        HapticFeedback.heavyImpact();
        await Future.delayed(const Duration(milliseconds: 400));
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('⏰ Se acabó el tiempo de buscar la pelota (hoyo ${hoyoTerminado ?? _currentHoleNumber}).'),
            backgroundColor: Colors.orange[800],
            duration: const Duration(seconds: 4),
          ),
        );
      }
    }
  }

  // Guarda en el backend quién activó la búsqueda y en qué hoyo, para que
  // quede en la información de la tarjeta/ronda (ver GET /scores/card ->
  // busquedas_pelota). "Fire and forget": si falla no bloquea al jugador.
  Future<void> _registrarBusquedaPelotaEnBackend(int holeNumber) async {
    final teeTimeId = widget.teeTimeId;
    final userId = widget.currentUserId;
    if (teeTimeId == null) return;
    try {
      await http.post(
        Uri.parse('$_kApiBaseCarrito/tee-times/$teeTimeId/busqueda-pelota'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({'user_id': userId, 'hole_number': holeNumber}),
      ).timeout(const Duration(seconds: 8));
    } catch (_) {
      // Sin señal: la búsqueda sigue funcionando en el teléfono igual, solo
      // no queda el registro en la tarjeta para esta activación puntual.
    }
  }

  // Par del hoyo actual: se guarda por jugador en `holes`, pero es el mismo
  // valor para todos — alcanza con leerlo del primer jugador disponible.
  int _parHoyoActual() {
    if (_playersData == null || _playersData!.isEmpty) return 4;
    return (_holeScoreDataPara(_playersData!.first)['par'] as num?)?.toInt() ?? 4;
  }

  // ✨ INYECTADO: empuja el estado actual (hoyo, par, distancia al green,
  // total de golpes y vs. par) a la Live Activity. `iniciar: true` solo la
  // primera vez (crea la actividad); el resto de las veces la actualiza.
  void _actualizarLiveActivity({bool iniciar = false, bool forzarWatch = false}) {
    final t = _miTotal();
    final hoyo = _currentHoleNumber;
    final par = _parHoyoActual();
    final distancia = _playsLike;
    final total = t?['total'] ?? 0;
    final vsPar = t?['vsPar'] ?? 0;
    if (iniciar) {
      // ✨ INYECTADO: si había un countdown de "tee time en 60 min" corriendo
      // (porque el aviso llegó mientras el jugador todavía no entraba al
      // GPS), lo cerramos acá — ya arrancó la ronda de verdad, el countdown
      // no aplica más.
      LiveActivityService.instance.terminarCountdownTeeTime();
      LiveActivityService.instance.iniciar(hoyo: hoyo, par: par, distancia: distancia, total: total, vsPar: vsPar);
    } else {
      LiveActivityService.instance.actualizar(hoyo: hoyo, par: par, distancia: distancia, total: total, vsPar: vsPar);
    }
    // ✨ INYECTADO: mismo estado, también al Apple Watch (ver
    // watch_connectivity_service.dart) — incluye misGolpes, que la Live
    // Activity no necesita pero el reloj sí (para mostrar/editar el golpe
    // del hoyo actual).
    WatchConnectivityService.instance.actualizar(
      hoyo: hoyo,
      par: par,
      distancia: distancia,
      total: total,
      vsPar: vsPar,
      misGolpes: _misGolpesActualesParaWatch(),
      forzar: iniciar || forzarWatch,
    );
  }

  // ✨ INYECTADO: golpes propios del hoyo actual, para mandar al Watch. Mismo
  // criterio que _miGolpesActuales(), pero sin depender de tener ya
  // calculados holeScore/par a mano (se usa desde varios puntos).
  int _misGolpesActualesParaWatch() {
    final yo = _miJugador();
    if (yo == null) return 0;
    final holeScore = _holeScoreDataPara(yo);
    final par = (holeScore['par'] as num?)?.toInt() ?? 4;
    return _miGolpesActuales(holeScore, par);
  }

  // ✨ INYECTADO: acciones que llegan del Apple Watch. Reusan EXACTAMENTE la
  // misma lógica que los botones +/- y la flecha "guardar y siguiente hoyo"
  // de _cajitaAnotacionIndividual(), para no duplicar reglas de negocio.
  void _manejarAccionWatch(String accion) {
    if (!mounted || widget.tarjetaYaFirmada) return;
    final yo = _miJugador();
    if (yo == null) return;
    final holeScore = _holeScoreDataPara(yo);
    final par = (holeScore['par'] as num?)?.toInt() ?? 4;
    final golpes = _miGolpesActuales(holeScore, par);
    switch (accion) {
      case 'restar':
        if (golpes > 1) {
          setState(() => _miGolpesPendiente = golpes - 1);
          _actualizarLiveActivity(forzarWatch: true);
        }
        break;
      case 'sumar':
        if (golpes < 15) {
          setState(() => _miGolpesPendiente = golpes + 1);
          _actualizarLiveActivity(forzarWatch: true);
        }
        break;
      case 'guardar':
        widget.onGuardarGolpe?.call(yo, holeScore, golpes);
        setState(() => _miGolpesPendiente = null);
        _actualizarLiveActivity(forzarWatch: true);
        _cambiarHoyo(1, autoAvance: true);
        break;
    }
  }

  Future<void> _iniciarRondaSiAplica() async {
    final teeTimeId = widget.teeTimeId;
    if (teeTimeId == null) return;
    try {
      await http
          .post(Uri.parse('$_kApiBaseCarrito/tee-times/$teeTimeId/iniciar-ronda'))
          .timeout(const Duration(seconds: 10));
    } catch (_) {
      // Si falla (sin señal, etc.) no bloqueamos el GPS — el backend lo
      // intentará de nuevo en la próxima oportunidad (p. ej. al abrir el
      // diálogo de Match Play/Apuestas).
    }
  }

  @override
  void dispose() {
    // ✨ INYECTADO (#24): manda el tiempo del hoyo en el que se queda el
    // jugador justo al salir de esta pantalla — así ese último tramo
    // también queda registrado, aunque haya salido sin anotar el hoyo
    // (el único otro punto donde se registra tiempo es el auto-avance al
    // anotar, ver _cambiarHoyo; las flechas manuales ya no lo hacen).
    // No se espera (fire-and-forget): dispose() no puede ser async.
    _registrarTiempoHoyo(_currentHoleNumber, DateTime.now().difference(_inicioHoyo).inSeconds);

    // ✨ INYECTADO: Limpiamos los recursos para ahorrar batería
    WakelockPlus.disable();
    _compassSubscription?.cancel();
    _positionStreamSubscription?.cancel();
    _pollCarritoGps?.cancel();
    _pollEstadoCarrito?.cancel();
    _pollScores?.cancel();
    _tickCronometros?.cancel();
    _pollClima?.cancel();
    _blinkTimer?.cancel();
    _pollAnclaPrecision?.cancel();
    _watchAccionesSubscription?.cancel();
    _busquedaTicker?.cancel();
    // ✨ INYECTADO: al salir del GPS (volver a la tarjeta) se termina la
    // Live Activity — ya no tiene sentido seguir mostrando hoyo/distancia.
    LiveActivityService.instance.terminar();
    // ✨ INYECTADO: mismo aviso al Apple Watch.
    WatchConnectivityService.instance.terminar();
    super.dispose();
  }

  // ✨ INYECTADO: consulta la posición del carrito y la refleja como marcador.
  // No mueve la cámara ni reordena nada más del mapa.
  // ✨ AJUSTE: la misma respuesta ya trae "disponible", así que de paso
  // actualizamos _carritoDisponible aquí — evita una segunda llamada de red
  // cuando el jugador ya tiene activado "Ubicar en el mapa".
  Future<void> _cargarCarritoGps() async {
    try {
      final res = await http
          .get(Uri.parse('$_kApiBaseCarrito/carrito/ubicacion?club_id=el_encanto'))
          .timeout(const Duration(seconds: 6));
      if (res.statusCode != 200) return;
      final data = json.decode(res.body);
      if (data['success'] != true || data['data'] == null) return;
      final d = data['data'];
      if (mounted && d['disponible'] == false && _carritoDisponible) {
        setState(() => _carritoDisponible = false);
      } else if (mounted && d['disponible'] != false && !_carritoDisponible) {
        setState(() => _carritoDisponible = true);
      }
      final lat = double.tryParse(d['latitud']?.toString() ?? '');
      final lng = double.tryParse(d['longitud']?.toString() ?? '');
      if (lat == null || lng == null) return;
      if (!mounted) return;
      setState(() {
        _posCarrito = LatLng(lat, lng);
        _actualizarMarkerCarrito();
      });
    } catch (_) {}
  }

  // ✨ INYECTADO: chequeo liviano (sin tocar el mapa) de si el carrito está
  // marcado "disponible" en el backend — corre solo, cada 60s, para poder
  // ocultar el botón 🛺 si el mesero se puso "sin servicio" desde su tablet.
  // Si el jugador ya tiene "Ubicar" activo, _cargarCarritoGps ya actualiza lo
  // mismo, pero igual dejamos este chequeo independiente porque debe seguir
  // funcionando aunque el jugador nunca haya activado "Ubicar".
  Future<void> _verificarDisponibilidadCarrito() async {
    try {
      final res = await http
          .get(Uri.parse('$_kApiBaseCarrito/carrito/ubicacion?club_id=el_encanto'))
          .timeout(const Duration(seconds: 6));
      if (res.statusCode != 200) return;
      final data = json.decode(res.body);
      if (data['success'] != true) return;
      // Si no hay fila de carrito todavía, lo tratamos como disponible
      // (estado inicial razonable) — solo lo ocultamos cuando el mesero
      // explícitamente marcó disponible=false.
      final disponible = data['data'] == null ? true : (data['data']['disponible'] != false);
      if (!mounted || disponible == _carritoDisponible) return;
      setState(() => _carritoDisponible = disponible);
    } catch (_) {}
  }

  void _actualizarMarkerCarrito() {
    _markers.removeWhere((m) => m.markerId.value == 'carrito_en_cancha');
    if (_posCarrito != null) {
      _markers.add(Marker(
        markerId: const MarkerId('carrito_en_cancha'),
        position: _posCarrito!,
        icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueOrange),
        infoWindow: const InfoWindow(title: '🛒 Carrito de Alimentos'),
      ));
    }
  }

  // ✨ INYECTADO (batería): enciende/apaga el polling del carrito a demanda.
  // Antes corría siempre cada 15s desde que se abría el GPS; ahora solo
  // mientras el jugador lo pidió, y a 30s en vez de 15s (la posición del
  // carrito no cambia tan rápido como para necesitar más frecuencia que eso).
  void _toggleUbicarCarrito() {
    setState(() => _carritoSolicitado = !_carritoSolicitado);
    if (_carritoSolicitado) {
      _cargarCarritoGps();
      _pollCarritoGps = Timer.periodic(const Duration(seconds: 30), (_) => _cargarCarritoGps());
    } else {
      _pollCarritoGps?.cancel();
      _pollCarritoGps = null;
      setState(() {
        _posCarrito = null;
        _actualizarMarkerCarrito();
      });
    }
  }

  // ✨ INYECTADO: punto de entrada único del botón 🛺. Antes este botón solo
  // ubicaba el carrito en el mapa; ahora pregunta Ubicar/Solicitar (igual
  // que pidió el usuario), y si el carrito está marcado "sin servicio" ni
  // siquiera deja abrir el menú (el botón ya está oculto en build(), pero
  // este chequeo es un respaldo por si el estado cambió justo al tocar).
  void _alPresionarBotonCarrito() {
    if (!_carritoDisponible) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('🛺 El carrito no está disponible en este momento.')),
      );
      return;
    }
    _mostrarOpcionesCarrito();
  }

  Future<void> _mostrarOpcionesCarrito() async {
    final solicitudActiva = CartRequestService.instance.solicitudActiva.value;
    final estado = solicitudActiva?['estado'];
    final tieneSolicitud = estado == 'pendiente' || estado == 'en_camino';

    // ✨ FIX (28/jun): esto era un showDialog(...). En esta pantalla el mapa
    // de Google es una vista nativa (PlatformView); abrir un AlertDialog
    // encima — y más al encadenar un segundo diálogo justo después
    // (_mostrarDialogoTipoPedido) — dejaba el mapa "lavado" en blanco/gris
    // en iOS hasta que algo más forzaba un rebuild completo de la pantalla
    // (glitch conocido de compositing Flutter + vista nativa al usar
    // showDialog sobre un GoogleMap). Cambiamos a showModalBottomSheet, que
    // no pisa el mapa de la misma forma y no dispara el problema — mismo
    // patrón que ya se usa sin problemas en otras pantallas de la app.
    final opcion = await showModalBottomSheet<String>(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 4),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text('🛺 Carrito de Alimentos', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.location_on_outlined, color: Color(0xFF1B5E20)),
              title: Text(_carritoSolicitado ? 'Dejar de ubicar en el mapa' : 'Ubicar en el mapa'),
              onTap: () => Navigator.pop(context, 'ubicar'),
            ),
            ListTile(
              leading: Icon(
                tieneSolicitud ? Icons.close : Icons.shopping_cart_outlined,
                color: tieneSolicitud ? Colors.redAccent : const Color(0xFF1B5E20),
              ),
              title: Text(tieneSolicitud ? 'Cancelar solicitud' : 'Solicitar carrito'),
              onTap: () => Navigator.pop(context, tieneSolicitud ? 'cancelar' : 'solicitar'),
            ),
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('CERRAR', style: TextStyle(color: Colors.grey))),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );

    if (opcion == 'ubicar') {
      _toggleUbicarCarrito();
    } else if (opcion == 'solicitar') {
      _solicitarCarritoDesdeGps();
    } else if (opcion == 'cancelar') {
      await CartRequestService.instance.cancelarSolicitud();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Solicitud cancelada.'), duration: Duration(seconds: 2)),
        );
      }
    }
  }

  // ✨ INYECTADO: mismo flujo de "Solicitar carrito" que ya existe en
  // cart_screen.dart (Bebidas/Comida/Bolas/Otro → CartRequestService), pero
  // disparado desde el botón 🛺 de la pantalla de GPS, usando la posición
  // del jugador que esta pantalla ya tiene (sin pedir una nueva).
  static const List<Map<String, dynamic>> _mensajesCarritoPredefinidos = [
    {'label': 'Bebidas', 'icon': Icons.local_drink},
    {'label': 'Comida', 'icon': Icons.lunch_dining},
    {'label': 'Bolas', 'icon': Icons.sports_golf},
    {'label': 'Otro', 'icon': Icons.more_horiz},
  ];

  Future<String?> _mostrarDialogoTipoPedido() {
    // ✨ FIX (28/jun): mismo cambio que _mostrarOpcionesCarrito — bottom
    // sheet en vez de AlertDialog, para evitar el glitch de "mapa lavado en
    // blanco" al abrir un diálogo sobre el GoogleMap en iOS.
    return showModalBottomSheet<String>(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 4),
              child: Text('Solicitar carrito', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: Text('¿Qué necesitas?', style: TextStyle(color: Colors.grey)),
            ),
            const SizedBox(height: 8),
            ..._mensajesCarritoPredefinidos.map((m) => ListTile(
                  leading: Icon(m['icon'] as IconData, color: const Color(0xFF1B5E20)),
                  title: Text(m['label'] as String),
                  onTap: () => Navigator.pop(context, m['label'] as String),
                )),
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('CANCELAR', style: TextStyle(color: Colors.grey))),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Future<void> _solicitarCarritoDesdeGps() async {
    if (widget.currentUserId == null) return;
    final mensaje = await _mostrarDialogoTipoPedido();
    if (mensaje == null || !mounted) return;

    double? lat = _currentPosition?.latitude;
    double? lng = _currentPosition?.longitude;
    if (lat == null || lng == null) {
      try {
        final pos = await Geolocator.getCurrentPosition(desiredAccuracy: LocationAccuracy.high);
        lat = pos.latitude;
        lng = pos.longitude;
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('No pudimos obtener tu ubicación. Activa el GPS e intenta de nuevo.')),
          );
        }
        return;
      }
    }

    final r = await CartRequestService.instance.solicitarCarrito(
      userId: widget.currentUserId!,
      mensaje: mensaje,
      lat: lat,
      lng: lng,
    );

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(r['ok'] == true ? '🛺 Solicitud enviada al carrito' : (r['error'] ?? 'Error de conexión.')),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  // Motor de la Brújula en tiempo real
  int _lastUpdateMs = 0;
  
  void _iniciarBrujula() {
    _compassSubscription = FlutterCompass.events?.listen((event) {
      if (event.heading != null) {
        int nowMs = DateTime.now().millisecondsSinceEpoch;
        
        if (nowMs - _lastUpdateMs > 200) {
          if (mounted) {
            setState(() {
              _heading = event.heading!;
            });
          }
          _lastUpdateMs = nowMs;
        }
        
        if (_modoBrujula3D && mapController != null && _currentPosition != null) {
          mapController!.animateCamera(CameraUpdate.newCameraPosition(
            CameraPosition(
              target: LatLng(_currentPosition!.latitude, _currentPosition!.longitude),
              bearing: _heading,
              tilt: 65.0, 
              zoom: 19.5,
            )
          ));
        }
      }
    });
  }

  Future<void> _initIconosEspeciales() async {
    _iconFrontFlag = await _dibujarBandera(Colors.red);
    _iconCenterFlag = await _dibujarBandera(Colors.white);
    _iconBackFlag = await _dibujarBandera(Colors.blue);
    _iconBall = await _dibujarBolaDeGolf();
    
    _procesarDatosDelHoyo();
    _obtenerUbicacionYCalcular();

    // ✨ INYECTADO (#29): refresca el clima cada 10 minutos en vez de pedirlo
    // una sola vez al abrir el GPS — una ronda dura 1.5-4 horas y el viento
    // real puede cambiar bastante en ese rango.
    _pollClima = Timer.periodic(const Duration(minutes: 10), (_) => _actualizarClima());
  }

  Future<BitmapDescriptor> _dibujarBandera(Color colorBandera) async {
    final ui.PictureRecorder pictureRecorder = ui.PictureRecorder();
    final Canvas canvas = Canvas(pictureRecorder);
    final Paint paintPalo = Paint()..color = Colors.grey.shade300;
    final Paint contorno = Paint()..color = Colors.black87..style = PaintingStyle.stroke..strokeWidth = 1.5;

    final Rect asta = const Rect.fromLTWH(28, 10, 4, 50);
    canvas.drawRect(asta, paintPalo);
    canvas.drawRect(asta, contorno);

    final Path pathBandera = Path()..moveTo(32, 12)..lineTo(58, 25)..lineTo(32, 38)..close();
    canvas.drawPath(pathBandera, Paint()..color = colorBandera);
    canvas.drawPath(pathBandera, contorno);

    canvas.drawOval(const Rect.fromLTWH(20, 56, 20, 8), Paint()..color = Colors.black);

    final ui.Image image = await pictureRecorder.endRecording().toImage(60, 70);
    final ByteData? byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    return BitmapDescriptor.fromBytes(byteData!.buffer.asUint8List());
  }

  Future<BitmapDescriptor> _dibujarBolaDeGolf() async {
    final ui.PictureRecorder pictureRecorder = ui.PictureRecorder();
    final Canvas canvas = Canvas(pictureRecorder);
    canvas.drawCircle(const Offset(25, 25), 15, Paint()..color = Colors.white);
    canvas.drawCircle(const Offset(25, 25), 15, Paint()..color = Colors.black87..style = PaintingStyle.stroke..strokeWidth = 2);
    final ui.Image image = await pictureRecorder.endRecording().toImage(50, 50);
    final ByteData? byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    return BitmapDescriptor.fromBytes(byteData!.buffer.asUint8List());
  }

  void _procesarDatosDelHoyo() {
    _markers.clear();
    
    double fallbackLat = 13.6700;
    double fallbackLng = -89.2800;

    greenCenterLat = double.tryParse(_currentHoleData['green_lat']?.toString() ?? '') ?? fallbackLat;
    greenCenterLng = double.tryParse(_currentHoleData['green_lng']?.toString() ?? '') ?? fallbackLng;
    greenAlt = double.tryParse(_currentHoleData['green_alt']?.toString() ?? '0') ?? 0.0;

    greenFrontLat = double.tryParse(_currentHoleData['green_front_lat']?.toString() ?? '') ?? greenCenterLat;
    greenFrontLng = double.tryParse(_currentHoleData['green_front_lng']?.toString() ?? '') ?? greenCenterLng;
    greenBackLat = double.tryParse(_currentHoleData['green_back_lat']?.toString() ?? '') ?? greenCenterLat;
    greenBackLng = double.tryParse(_currentHoleData['green_back_lng']?.toString() ?? '') ?? greenCenterLng;

    _markers.add(Marker(markerId: const MarkerId('green_front'), position: LatLng(greenFrontLat, greenFrontLng), icon: _iconFrontFlag ?? BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed)));
    _markers.add(Marker(markerId: const MarkerId('green_center'), position: LatLng(greenCenterLat, greenCenterLng), icon: _iconCenterFlag ?? BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure)));
    _markers.add(Marker(markerId: const MarkerId('green_back'), position: LatLng(greenBackLat, greenBackLng), icon: _iconBackFlag ?? BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueBlue)));

    if (_currentHoleData['hazards_data'] != null) {
      List<dynamic> hazards = _currentHoleData['hazards_data'] is String ? json.decode(_currentHoleData['hazards_data']) : _currentHoleData['hazards_data'];
      for (int i = 0; i < hazards.length; i++) {
        var h = hazards[i];
        if (h['lat'] != null && h['lng'] != null) {
          _markers.add(Marker(
            markerId: MarkerId('hazard_$i'),
            position: LatLng(double.parse(h['lat'].toString()), double.parse(h['lng'].toString())),
            icon: BitmapDescriptor.defaultMarkerWithHue(h['type'] == 'water' ? BitmapDescriptor.hueAzure : BitmapDescriptor.hueOrange),
          ));
        }
      }
    }

    // ✨ INYECTADO: _markers.clear() arriba borraría también el marcador del
    // carrito de alimentos — lo restauramos aquí si ya teníamos su posición.
    _actualizarMarkerCarrito();
  }

  void _actualizarLineasTiro() {
    if (_currentPosition == null) return;
    List<LatLng> points = [LatLng(_currentPosition!.latitude, _currentPosition!.longitude)];
    if (_puntoObjetivo != null) points.add(_puntoObjetivo!); 
    points.add(LatLng(greenCenterLat, greenCenterLng)); 
    
    setState(() {
      _polylines.removeWhere((p) => p.polylineId.value == 'tiro_laser');
      _polylines.add(Polyline(
        polylineId: const PolylineId('tiro_laser'),
        points: points,
        color: Colors.yellowAccent,
        width: 3,
        patterns: [PatternItem.dash(15), PatternItem.gap(8)],
      ));
    });
  }

  // ✨ INYECTADO: posición actual ya suavizada (ver _actualizarPosicionSuavizada).
  // Si todavía no hay suavizado calculado (primer fix), cae de vuelta a la
  // posición cruda más reciente.
  double get _latActual => _smoothLat ?? _currentPosition?.latitude ?? greenCenterLat;
  double get _lngActual => _smoothLng ?? _currentPosition?.longitude ?? greenCenterLng;

  // ✨ INYECTADO: filtra y suaviza cada fix nuevo del GPS antes de usarlo para
  // calcular yardas. Un fix con error horizontal > 50m se descarta del todo
  // (claramente un rebote/multipath, se mantiene la última posición buena).
  // El resto se mezcla con la posición anterior, dándole más peso al fix
  // nuevo cuanto mejor sea su precisión reportada — así un fix puntualmente
  // malo (ej. 25m de error bajo un árbol) no hace saltar la yardada de golpe.
  // ✨ FIX (precisión): el filtro de "accuracy > 50m" no atrapa todos los
  // rebotes — cerca de árboles/edificios el teléfono a veces reporta un
  // accuracy "bueno" (ej. 8m) para un fix que en realidad saltó 40 metros de
  // golpe, algo físicamente imposible para alguien caminando. Ahora se
  // calcula también la velocidad implícita entre el último fix aceptado y
  // este nuevo: si superaría los ~29 km/h sostenidos (por encima de cualquier
  // carrito de golf normal, así que un jugador caminando o en carrito nunca
  // lo alcanza de verdad) en menos de 8 segundos, se descarta igual que un
  // fix de mala precisión — es casi seguro un rebote de señal, no un
  // movimiento real del jugador o del carrito.
  void _actualizarPosicionSuavizada(Position position) {
    _gpsAccuracyM = position.accuracy;
    if (position.accuracy > 50) return;

    final double? baseLat = _smoothLat;
    final double? baseLng = _smoothLng;
    final DateTime ahora = DateTime.now();
    if (baseLat != null && baseLng != null && _ultimoFixAceptado != null) {
      final double segundos = ahora.difference(_ultimoFixAceptado!).inMilliseconds / 1000.0;
      if (segundos > 0 && segundos < 8) {
        final double distanciaM = Geolocator.distanceBetween(baseLat, baseLng, position.latitude, position.longitude);
        final double velocidadMs = distanciaM / segundos;
        if (velocidadMs > 8.0) return; // ~29 km/h — por encima de cualquier carrito de golf, casi seguro rebote de señal
      }
    }

    final double alpha = (1 - (position.accuracy / 30)).clamp(0.15, 0.9);
    _smoothLat = baseLat == null ? position.latitude : baseLat + alpha * (position.latitude - baseLat);
    _smoothLng = baseLng == null ? position.longitude : baseLng + alpha * (position.longitude - baseLng);
    _ultimoFixAceptado = ahora;
  }

  // ✨ INYECTADO: ajuste de viento/temperatura como PORCENTAJE de la distancia
  // real del tiro, no como una cantidad fija de yardas. Antes se sumaba o
  // restaba el mismo número de yardas sin importar si el tiro era de 50 o de
  // 200 yardas (ej.: 15mph de viento le cambiaba 15 yardas por igual a un
  // chip corto que a un drive), por eso la diferencia se sentía exagerada en
  // tiros cortos. Ahora es proporcional, y el viento de frente castiga más
  // de lo que ayuda el viento de cola (como en la realidad).
  // ✨ FIX (#29): los porcentajes por mph eran demasiado altos (1.5%/mph de
  // frente equivalía a ~15% de cambio con solo 10mph de viento — muy por
  // encima de la regla de pulgar real de golf, ~1%/mph de frente y ~0.5%/mph
  // de cola). Se bajan a 1%/mph y 0.5%/mph, y el techo total baja de ±30% a
  // ±25%. Además, si el clima nunca se pudo confirmar (ver _climaDisponible),
  // ya NO se aplica ningún ajuste — antes, con la consulta fallida, el viento
  // quedaba en 0 (sin efecto, correcto) pero la temperatura quedaba en 0.0°C
  // por defecto, lo que metía un sesgo fantasma de +3.6% a TODAS las
  // distancias jugadas sin que hubiera ningún dato real detrás.
  int _ajusteClimaYardas(int distanciaBaseYardas, double bearingGrados) {
    if (distanciaBaseYardas <= 0 || !_climaDisponible) return 0;
    final double bearingRad = bearingGrados * (math.pi / 180);
    final double windRad = _windDirectionDeg * (math.pi / 180);
    final double componenteViento = _windSpeedMph * math.cos(windRad - bearingRad); // + = de frente, - = de cola
    final double pctViento = componenteViento >= 0 ? componenteViento * 0.01 : componenteViento * 0.005;
    final double pctTemp = -(_temperatura - 24.0) * 0.0015; // + calor = la bola vuela más lejos
    final double factor = (pctViento + pctTemp).clamp(-0.25, 0.25);
    return (distanciaBaseYardas * factor).round();
  }

  // ✨ INYECTADO (#29): consulta el clima actual en la posición del jugador.
  // Se llama una vez al abrir el GPS y luego cada 10 minutos (ver _pollClima
  // en initState). Antes no tenía timeout (podía quedar colgada sin avisar)
  // y, si fallaba, dejaba _temperatura en 0.0 por defecto sin que nada lo
  // marcara como "dato no confiable" — eso es lo que arregla _climaDisponible.
  Future<void> _actualizarClima() async {
    if (_currentPosition == null) return;
    try {
      final weatherRes = await http
          .get(Uri.parse(
              'https://api.open-meteo.com/v1/forecast?latitude=${_currentPosition!.latitude}&longitude=${_currentPosition!.longitude}&current=temperature_2m,relative_humidity_2m,wind_speed_10m,wind_direction_10m'))
          .timeout(const Duration(seconds: 8));
      if (weatherRes.statusCode == 200) {
        final weatherData = json.decode(weatherRes.body)['current'];
        _windSpeedMph = weatherData['wind_speed_10m'] * 0.621371;
        _windDirectionDeg = weatherData['wind_direction_10m'] * 1.0;
        _temperatura = weatherData['temperature_2m'] * 1.0;
        _climaDisponible = true;
        // Con clima nuevo, recalculamos ya mismo para que no haya que esperar
        // al próximo fix de GPS para ver el número actualizado.
        if (_currentPosition != null) _recalcularDistanciasTotales(_currentPosition!);
      }
    } catch (_) {
      // Sin señal o el servicio de clima no respondió a tiempo: dejamos
      // _climaDisponible como estaba (si ya teníamos un dato bueno de antes,
      // lo seguimos usando hasta el próximo intento exitoso, en vez de
      // borrarlo de golpe por un fallo puntual de red).
    }
  }

  void _recalcularEstrategiaTiro() {
    if (_currentPosition == null || _puntoObjetivo == null) return;
    _distanciaAlObjetivo = (Geolocator.distanceBetween(_latActual, _lngActual, _puntoObjetivo!.latitude, _puntoObjetivo!.longitude) * 1.09361).round();
    _distanciaObjetivoAlGreen = (Geolocator.distanceBetween(_puntoObjetivo!.latitude, _puntoObjetivo!.longitude, greenCenterLat, greenCenterLng) * 1.09361).round();

    double bearingTarget = Geolocator.bearingBetween(_latActual, _lngActual, _puntoObjetivo!.latitude, _puntoObjetivo!.longitude);
    if (bearingTarget < 0) bearingTarget += 360;
    _distTargetPlaysLike = _distanciaAlObjetivo + _ajusteClimaYardas(_distanciaAlObjetivo, bearingTarget);
    if (_distTargetPlaysLike < 0) _distTargetPlaysLike = 0;
  }

  void _onMapTapped(LatLng point) {
    setState(() {
      _puntoObjetivo = point;
      _markers.removeWhere((m) => m.markerId.value == 'target_point');
      _markers.add(Marker(markerId: const MarkerId('target_point'), position: point, icon: _iconBall ?? BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueMagenta)));
      _actualizarLineasTiro();
      _recalcularEstrategiaTiro();
      _modoBrujula3D = false; 
    });
  }

  Future<void> _obtenerUbicacionYCalcular() async {
    setState(() => _isLoadingLocation = true);

    try {
      // 1. Obtener clima y posición inicial
      Position position = await Geolocator.getCurrentPosition(desiredAccuracy: LocationAccuracy.bestForNavigation);
      _currentPosition = position;
      _actualizarLineasTiro();

      await _actualizarClima();

      _recalcularDistanciasTotales(position);

      // ✨ INYECTADO: vista por defecto = bandera arriba, jugador abajo
      // (en vez del encuadre norte-arriba que traía antes).
      if (!_modoBrujula3D) {
        _centrarCamaraHaciaGreen(position);
      }

      // ✨ INYECTADO: Iniciar el flujo continuo de GPS después de cargar el mapa
      _iniciarGpsContinuo();

    } catch (e) { setState(() => _isLoadingLocation = false); }
  }

  // ✨ INYECTADO: Encuadra el mapa rotado en la dirección jugador → bandera,
  // de modo que el green/bandera siempre quede arriba en la pantalla y la
  // posición actual del jugador abajo (así se acostumbra a leer la yardada).
  void _centrarCamaraHaciaGreen(Position position) {
    if (mapController == null) return;

    // ✨ AJUSTE: usa la posición ya suavizada (_latActual/_lngActual) en vez
    // del fix crudo, para que la cámara no salte con cada lectura ruidosa.
    _ultimaPosCentrada = LatLng(_latActual, _lngActual);
    _ultimoCentrado = DateTime.now();

    double bearingHaciaGreen = Geolocator.bearingBetween(
        _latActual, _lngActual, greenCenterLat, greenCenterLng);
    if (bearingHaciaGreen < 0) bearingHaciaGreen += 360;

    double distanciaMetros = Geolocator.distanceBetween(
        _latActual, _lngActual, greenCenterLat, greenCenterLng);
    double zoom = _calcularZoomParaDistancia(distanciaMetros, _latActual);

    // Punto de la cámara entre jugador y green, recorrido un 35% desde el
    // jugador hacia el green: deja al jugador hacia la parte baja de la
    // pantalla y a la bandera hacia la parte alta.
    double targetLat = _latActual + (greenCenterLat - _latActual) * 0.35;
    double targetLng = _lngActual + (greenCenterLng - _lngActual) * 0.35;

    mapController!.animateCamera(CameraUpdate.newCameraPosition(
      CameraPosition(
        target: LatLng(targetLat, targetLng),
        zoom: zoom,
        bearing: bearingHaciaGreen,
        tilt: 0,
      ),
    ));
  }

  // ✨ INYECTADO: zoom aproximado para que la distancia jugador-green quepa
  // cómodamente en pantalla (más cerrado en hoyos cortos, más abierto en
  // hoyos largos), usando la fórmula estándar de metros/pixel de Web Mercator.
  double _calcularZoomParaDistancia(double distanciaMetros, double latitud) {
    const double pixelesObjetivo = 600 * 0.5;
    double metrosPorPixelNecesarios = distanciaMetros / pixelesObjetivo;
    double zoom = math.log(156543.03392 * math.cos(latitud * math.pi / 180) / metrosPorPixelNecesarios) / math.ln2;
    return zoom.clamp(14.5, 19.5);
  }

  // ✨ INYECTADO: Lógica separada para recalcular rápido sin volver a llamar el clima
  void _recalcularDistanciasTotales(Position position) {
    // ✨ INYECTADO: filtra/suaviza el fix crudo antes de usarlo. A partir de
    // acá, todas las distancias se calculan sobre _latActual/_lngActual
    // (posición suavizada), no sobre el fix crudo que acaba de llegar.
    _actualizarPosicionSuavizada(position);

    List<Map<String, double>> puntosGreen = [
        {'lat': greenFrontLat, 'lng': greenFrontLng},
        {'lat': greenCenterLat, 'lng': greenCenterLng},
        {'lat': greenBackLat, 'lng': greenBackLng},
    ];
    puntosGreen.sort((a, b) => Geolocator.distanceBetween(_latActual, _lngActual, a['lat']!, a['lng']!).compareTo(Geolocator.distanceBetween(_latActual, _lngActual, b['lat']!, b['lng']!)));

    _distFront = (Geolocator.distanceBetween(_latActual, _lngActual, puntosGreen[0]['lat']!, puntosGreen[0]['lng']!) * 1.09361).round();
    _distCenter = (Geolocator.distanceBetween(_latActual, _lngActual, greenCenterLat, greenCenterLng) * 1.09361).round();
    _distBack = (Geolocator.distanceBetween(_latActual, _lngActual, puntosGreen[2]['lat']!, puntosGreen[2]['lng']!) * 1.09361).round();

    // Distancia directa GPS sin ajustes de altitud ni clima —
    // se muestra la yardada real (Haversine) al centro/frente/atrás del green.
    if (mounted) {
      setState(() {
        _playsLike = _distCenter;
        _playsLikeFront = _distFront;
        _playsLikeBack = _distBack;
        _isLoadingLocation = false;
      });
    }
    _actualizarLiveActivity(); // ✨ INYECTADO: refresca la Live Activity (con su propio throttle)
    _recalcularEstrategiaTiro();
    _actualizarLineasTiro();

    // ✨ INYECTADO: re-encuadre automático mientras el jugador camina, para
    // que bandera y posición sigan siempre visibles sin tocar la pantalla
    // (pensado para jugar con guante o lluvia). Se repite solo si el jugador
    // se movió lo suficiente (>10m) o pasó tiempo mínimo (4s), para no pelear
    // con gestos manuales del usuario ni gastar batería recalculando cámara
    // en cada actualización GPS.
    if (!_modoBrujula3D && mapController != null) {
      final ahora = DateTime.now();
      final movioSuficiente = _ultimaPosCentrada == null ||
          Geolocator.distanceBetween(
                _ultimaPosCentrada!.latitude,
                _ultimaPosCentrada!.longitude,
                _latActual,
                _lngActual,
              ) > 10;
      final pasoTiempoMinimo = ahora.difference(_ultimoCentrado).inSeconds >= 4;
      if (movioSuficiente && pasoTiempoMinimo) {
        _centrarCamaraHaciaGreen(position);
      }
    }
  }

  // ✨ INYECTADO: Escuchador del GPS en segundo plano (Camina y se actualiza solo)
  Future<void> _iniciarGpsContinuo() async {
    // ✨ FIX: la Live Activity se quedaba pegada en el primer hoyo/distancia
    // porque, sin permiso "Siempre", iOS congela el GPS continuo en cuanto
    // se bloquea el teléfono o se cambia de app — entonces nunca se vuelve a
    // llamar _actualizarLiveActivity(). Si el permiso actual es "Mientras se
    // usa", le pedimos a iOS el upgrade a "Siempre" (usa la key
    // NSLocationAlwaysAndWhenInUseUsageDescription que ya está en Info.plist).
    try {
      final actual = await Geolocator.checkPermission();
      if (actual == LocationPermission.whileInUse) {
        await Geolocator.requestPermission();
      }
    } catch (_) {
      // Si el upgrade falla seguimos igual: el GPS funciona en primer plano,
      // solo no se actualizará la Live Activity con la pantalla bloqueada.
    }

    // ✨ AJUSTE (precisión vs. batería): el stream CONTINUO se queda en
    // "high" — no en "bestForNavigation" — porque mantener ese nivel máximo
    // de exigencia activo durante toda una ronda (3-4 horas, con la pantalla
    // encendida casi todo el tiempo) sí pega fuerte en batería. La precisión
    // extra se consigue aparte con _pollAnclaPrecision (fix puntual cada 20s
    // en bestForNavigation, ver más abajo) y con el filtro de rebotes en
    // _actualizarPosicionSuavizada — entre los dos se gana precisión real sin
    // pagar el costo de batería del modo navegación sostenido.
    // distanceFilter vuelve a 4m (de los 3m de un ajuste anterior) por la
    // misma razón: menos despertares de radio/CPU por hoyo.
    // pauseLocationUpdatesAutomatically ahora en true: cuando el jugador está
    // quieto (ej. en el green, leyendo el putt) iOS puede dejar descansar el
    // chip GPS sin que se note, porque la distancia no cambia si no hay
    // movimiento — y se reactiva solo apenas detecta que la persona se mueve.
    // ✨ FIX: en iOS hace falta AppleSettings (no el LocationSettings genérico)
    // para que el GPS siga entregando posiciones con la app en segundo plano.
    final LocationSettings locationSettings = Platform.isIOS
        ? AppleSettings(
            accuracy: LocationAccuracy.high,
            distanceFilter: 4,
            activityType: ActivityType.fitness,
            pauseLocationUpdatesAutomatically: true,
            showBackgroundLocationIndicator: true,
            allowBackgroundLocationUpdates: true,
          )
        : const LocationSettings(
            accuracy: LocationAccuracy.high,
            distanceFilter: 4,
          );

    _positionStreamSubscription = Geolocator.getPositionStream(locationSettings: locationSettings)
        .listen((Position position) {
      _currentPosition = position;
      _recalcularDistanciasTotales(position);
    });

    // ✨ INYECTADO: ancla de precisión periódica — un solo fix puntual en
    // bestForNavigation cada 20s, que entra al mismo pipeline de suavizado
    // y filtro de rebotes que el stream continuo. Da el beneficio de la
    // máxima precisión del GPS sin mantenerlo encendido todo el tiempo.
    _pollAnclaPrecision = Timer.periodic(const Duration(seconds: 20), (_) async {
      try {
        // ✨ INYECTADO: modo ahorro automático — con 20% de batería o menos
        // (y sin estar cargando) nos saltamos este ancla de máxima precisión;
        // el stream continuo en "high" sigue dando posición igual, solo sin
        // el plus extra. Así el mismo build se ajusta solo según la batería
        // real de cada equipo (ej. un iPhone 13 con varios años de uso baja
        // de 20% más rápido que un iPhone 17 nuevo) sin tener que detectar
        // el modelo del teléfono ni pedirle nada al usuario.
        final nivel = await _battery.batteryLevel;
        final estado = await _battery.batteryState;
        if (nivel <= 20 && estado != BatteryState.charging) return;

        final pos = await Geolocator.getCurrentPosition(desiredAccuracy: LocationAccuracy.bestForNavigation);
        if (!mounted) return;
        _currentPosition = pos;
        _recalcularDistanciasTotales(pos);
      } catch (_) {
        // si falla un ancla puntual no pasa nada: el stream continuo sigue activo
      }
    });
  }

  // ✨ INYECTADO: cambia de hoyo sin salir de la pantalla de GPS. Reutiliza
  // la posición GPS que ya viene fluyendo por _iniciarGpsContinuo (no abre
  // un segundo stream); si todavía no hay posición, pide una sola lectura.
  // ✨ FIX: autoAvance distingue el auto-avance al anotar (resetea el
  // cronómetro de hoyo y registra el tiempo del hoyo que se deja) de la
  // navegación manual con las flechas (solo cambia qué hoyo se está
  // viendo/midiendo en el mapa, sin tocar el cronómetro ni mandar nada al
  // backend de tiempos — el jugador puede mirar el hoyo siguiente o el
  // anterior sin que eso cuente como "terminé este hoyo").
  void _cambiarHoyo(int delta, {bool autoAvance = false}) {
    final total = widget.totalHoyos;
    if (total <= 0) return;
    // ✨ INYECTADO (#31): da la vuelta entre el primer y el último hoyo en
    // vez de detenerse — como la ronda puede arrancar en cualquier hoyo (no
    // siempre en el 1), del 18 hay que poder seguir al 1, y viceversa.
    int nuevoHoyo = _currentHoleNumber + delta;
    if (nuevoHoyo < 1) nuevoHoyo = total;
    if (nuevoHoyo > total) nuevoHoyo = 1;
    if (nuevoHoyo == _currentHoleNumber) return;

    if (autoAvance) {
      // ✨ INYECTADO (#24): antes de cambiar de hoyo, registramos cuánto
      // duró el hoyo que se está dejando (para análisis futuro de tiempo
      // por hoyo/vuelta/partida). Se calcula con el hoyo VIEJO antes de
      // pisarlo. Solo tiene sentido si de verdad se terminó el hoyo (auto-
      // avance), no si solo se está mirando otro hoyo con las flechas.
      final holeQueSeDeja = _currentHoleNumber;
      final segundosHoleQueSeDeja = DateTime.now().difference(_inicioHoyo).inSeconds;
      _registrarTiempoHoyo(holeQueSeDeja, segundosHoleQueSeDeja);
    }

    setState(() {
      _currentHoleNumber = nuevoHoyo;
      _currentHoleData = (widget.topografiaCancha?[nuevoHoyo] as Map<String, dynamic>?) ?? {
        'hole_number': nuevoHoyo,
        'green_lat': 13.6215,
        'green_lng': -89.2842,
      };
      _puntoObjetivo = null;
      _markers.removeWhere((m) => m.markerId.value == 'target_point');
      _miGolpesPendiente = null; // se recalcula desde los datos del hoyo nuevo
      if (_currentPosition == null) _isLoadingLocation = true;
      // ✨ FIX: el cronómetro de hoyo solo se reinicia en auto-avance (al
      // anotar). Con las flechas manuales se deja intacto — sigue contando
      // el tiempo del hoyo que de verdad se está jugando, aunque el mapa
      // esté mostrando otro hoyo en este momento.
      if (autoAvance) _inicioHoyo = DateTime.now();
    });
    if (autoAvance) _persistirInicioHoyo(nuevoHoyo);

    _procesarDatosDelHoyo();
    _actualizarLineasTiro();

    if (_currentPosition != null) {
      _recalcularDistanciasTotales(_currentPosition!);
      if (!_modoBrujula3D) _centrarCamaraHaciaGreen(_currentPosition!);
    } else {
      Geolocator.getCurrentPosition(desiredAccuracy: LocationAccuracy.bestForNavigation).then((pos) {
        if (!mounted) return;
        _currentPosition = pos;
        _recalcularDistanciasTotales(pos);
        if (!_modoBrujula3D) _centrarCamaraHaciaGreen(pos);
      }).catchError((_) {
        if (mounted) setState(() => _isLoadingLocation = false);
      });
    }
  }

  // ✨ INYECTADO: obtiene el registro de golpes del hoyo actual para un
  // jugador dado (mismo objeto que usa la tarjeta de score, por eso al
  // guardar se refleja también ahí sin pedir nada al servidor de nuevo).
  Map<String, dynamic> _holeScoreDataPara(dynamic player) {
    final holes = (player['holes'] as List?) ?? [];
    return holes.cast<Map<String, dynamic>>().firstWhere(
          (h) => h['hole'] == _currentHoleNumber,
          orElse: () => {'hole': _currentHoleNumber, 'par': 4},
        );
  }

  // ✨ INYECTADO: total de golpes y diferencia vs. par acumulados hasta
  // ahora, de quien tiene el celular en la mano (currentUserId). Si no se
  // pasó currentUserId (pantalla abierta sin ronda activa) o no hay datos
  // todavía, no se muestra nada.
  Map<String, int>? _miTotal() {
    final yo = _miJugador();
    if (yo == null) return null;
    final holes = (yo['holes'] as List?) ?? [];
    int total = 0, par = 0, jugados = 0;
    for (final h in holes) {
      if (h['strokes'] != null) {
        total += (h['strokes'] as num).toInt();
        par += (h['par'] as num?)?.toInt() ?? 4;
        jugados++;
      }
    }
    if (jugados == 0) return null;
    return {'total': total, 'vsPar': total - par, 'jugados': jugados};
  }

  // ✨ INYECTADO: encuentra al jugador que tiene el celular en la mano
  // (currentUserId) dentro de _playersData — usado por _miTotal() y por la
  // cajita de anotación individual (#33).
  dynamic _miJugador() {
    if (_playersData == null || widget.currentUserId == null) return null;
    return _playersData!.cast<dynamic>().firstWhere(
          (p) => (p['user_id'] as num?)?.toInt() == widget.currentUserId,
          orElse: () => null,
        );
  }

  // ✨ INYECTADO: anotar golpes del jugador para el hoyo actual sin salir
  // del GPS. Misma mecánica visual que el diálogo de la tarjeta de score.
  void _mostrarDialogoGolpesGps(dynamic player, Map<String, dynamic> holeData) {
    if (widget.tarjetaYaFirmada) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('🔒 Ya firmaste tu tarjeta — no se puede modificar'), duration: Duration(seconds: 2)),
      );
      return;
    }
    final int par = (holeData['par'] as num?)?.toInt() ?? 4;
    bool hasScore = holeData['strokes'] != null;

    void guardarYCerrar(BuildContext ctx, int? strokes) {
      Navigator.pop(ctx);
      widget.onGuardarGolpe?.call(player, holeData, strokes);
      if (mounted) setState(() {});
    }

    showDialog(
      context: context,
      builder: (context) {
        // ✨ MENOS CLICS: en vez de +/- y luego GUARDAR (varios taps según
        // qué tan lejos del par quedó el hoyo), un solo tap en el resultado
        // guarda y cierra de inmediato. "Otro" abre el stepper de toda la
        // vida solo para los casos raros fuera de este rango.
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text('Hoyo ${holeData['hole'] ?? _currentHoleNumber} - Par $par', textAlign: TextAlign.center),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(player['name']?.toString() ?? '', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF1B5E20))),
              const SizedBox(height: 16),
              _gridDeResultados(par, (strokes) => guardarYCerrar(context, strokes)),
              const SizedBox(height: 4),
              TextButton(
                onPressed: () => _mostrarStepperManual(context, holeData, par, guardarYCerrar),
                child: const Text('Otro número...', style: TextStyle(fontSize: 12)),
              ),
            ],
          ),
          actionsAlignment: hasScore ? MainAxisAlignment.spaceBetween : MainAxisAlignment.end,
          actions: [
            if (hasScore)
              IconButton(
                icon: const Icon(Icons.delete, color: Colors.red),
                onPressed: () => guardarYCerrar(context, null),
              ),
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('CANCELAR', style: TextStyle(color: Colors.grey))),
          ],
        );
      },
    );
  }

  // ✨ INYECTADO: cuadrícula de resultados de 1 tap (de Águila a +4 sobre
  // par), usada por _mostrarDialogoGolpesGps. Cada botón guarda y cierra de
  // inmediato — ya no hace falta un botón "GUARDAR" aparte.
  static const Map<int, String> _kTerminoPorDiferencia = {
    -3: 'Albatros', -2: 'Águila', -1: 'Birdie', 0: 'Par', 1: 'Bogey', 2: 'Doble',
  };

  Widget _gridDeResultados(int par, void Function(int strokes) onPick) {
    final diffs = [-2, -1, 0, 1, 2, 3, 4];
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      alignment: WrapAlignment.center,
      children: diffs.map((d) {
        final strokes = par + d;
        if (strokes < 1) return const SizedBox.shrink();
        final termino = _kTerminoPorDiferencia[d] ?? (d > 0 ? '+$d' : '');
        final esPar = d == 0;
        return InkWell(
          onTap: () => onPick(strokes),
          borderRadius: BorderRadius.circular(12),
          child: Container(
            width: 64, height: 56,
            decoration: BoxDecoration(
              color: esPar ? const Color(0xFF1B5E20) : const Color(0xFF1B5E20).withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF1B5E20).withValues(alpha: 0.3)),
            ),
            alignment: Alignment.center,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text('$strokes', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: esPar ? Colors.white : const Color(0xFF1B5E20))),
                if (termino.isNotEmpty)
                  Text(termino, style: TextStyle(fontSize: 9, color: esPar ? Colors.white70 : Colors.black54)),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  // Fallback con el stepper clásico, por si el hoyo de verdad fue una
  // tragedia que no entra en la cuadrícula de arriba (par + 5 o más).
  void _mostrarStepperManual(BuildContext contextPadre, Map<String, dynamic> holeData, int par, void Function(BuildContext, int?) guardar) {
    Navigator.pop(contextPadre);
    int currentStrokes = holeData['strokes'] ?? par;
    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              title: Text('Hoyo ${holeData['hole']} - Par $par', textAlign: TextAlign.center),
              content: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                IconButton(icon: const Icon(Icons.remove_circle, size: 40, color: Colors.orange), onPressed: () => setModalState(() { if (currentStrokes > 1) currentStrokes--; })),
                const SizedBox(width: 20),
                Text('$currentStrokes', style: const TextStyle(fontSize: 40, fontWeight: FontWeight.bold)),
                const SizedBox(width: 20),
                IconButton(icon: const Icon(Icons.add_circle, size: 40, color: Color(0xFF1B5E20)), onPressed: () => setModalState(() { currentStrokes++; })),
              ]),
              actions: [
                TextButton(onPressed: () => Navigator.pop(context), child: const Text('CANCELAR', style: TextStyle(color: Colors.grey))),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1B5E20), foregroundColor: Colors.white),
                  onPressed: () => guardar(context, currentStrokes),
                  child: const Text('GUARDAR'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  // ✨ INYECTADO: abre el Árbitro Virtual sobre el mapa, sin navegar a otra
  // pantalla — así no se pierde la posición GPS ni el cronómetro del hoyo.
  // Usa una hoja deslizable (DraggableScrollableSheet): se puede arrastrar
  // hacia abajo o tocar fuera para volver al GPS tal como estaba.
  void _abrirArbitroVirtual() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return DraggableScrollableSheet(
          initialChildSize: 0.65,
          minChildSize: 0.35,
          maxChildSize: 0.95,
          expand: false,
          builder: (ctx2, scrollController) {
            // ✨ FIX: el teclado tapaba el chat (mensajes y cuadro de texto)
            // porque la hoja deslizable no se achicaba al aparecer el
            // teclado — el alto de la hoja es un % fijo de la pantalla
            // completa, sin contar el teclado. Empujamos todo el contenido
            // hacia arriba con el alto exacto del teclado (viewInsets.bottom)
            // para que el cuadro de texto quede siempre visible arriba de él.
            return Padding(
              padding: EdgeInsets.only(bottom: MediaQuery.of(ctx2).viewInsets.bottom),
              child: Container(
                decoration: const BoxDecoration(
                  color: Color(0xFFF4F1EA),
                  borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
                ),
                child: Column(
                  children: [
                    const SizedBox(height: 10),
                    Container(
                      width: 40, height: 4,
                      decoration: BoxDecoration(color: Colors.grey.shade400, borderRadius: BorderRadius.circular(2)),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 8, 6),
                      child: Row(
                        children: [
                          const Icon(Icons.smart_toy, color: Color(0xFF1B5E20)),
                          const SizedBox(width: 8),
                          const Expanded(
                            child: Text('Árbitro Virtual', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFF1B5E20))),
                          ),
                          IconButton(
                            icon: const Icon(Icons.close, color: Colors.grey),
                            onPressed: () => Navigator.pop(ctx),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: CaddieChatPanel(userId: widget.currentUserId, scrollController: scrollController),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  // ✨ INYECTADO: lista desplegable con todos los jugadores del grupo para
  // anotar el golpe del hoyo actual — reemplaza la franja horizontal de
  // fichas (no entraban cómodamente los 4 jugadores). Lista vertical, así
  // que da igual cuántos jugadores haya en el grupo.
  // ✨ REDISEÑADO: antes esta lista solo mostraba el estado de cada jugador
  // y, al tocarlo, abría un SEGUNDO diálogo (_mostrarDialogoGolpesGps) para
  // recién ahí elegir los golpes. El usuario pidió ahorrarse ese click: que
  // el +/- esté directo en esta misma lista, con un solo "Aceptar" abajo que
  // guarda a todos los jugadores de una vez.
  void _mostrarListaAnotarGolpes() {
    if (_playersData == null || _playersData!.isEmpty) return;

    // Estado local: golpes por jugador (clave = user_id, o el índice si no
    // hay user_id). Si el jugador ya tiene anotado, arrancamos en ese valor;
    // si no, arrancamos en el par del hoyo (como pidió el usuario).
    final Map<dynamic, int> golpesPorJugador = {};
    final Map<dynamic, dynamic> holeDataPorJugador = {};
    // ✨ INYECTADO (#33): jugadores cuyo +/- el usuario realmente tocó en
    // esta sesión del diálogo. Antes, al tocar ACEPTAR se guardaba a TODOS
    // los jugadores aunque nadie hubiera ajustado su valor — si alguien no
    // tenía score todavía, quedaba "anotado" en par sin que nadie lo
    // confirmara. Ahora solo se guarda a quien se tocó (o a quien ya tenía
    // un score de antes, que es simplemente reconfirmar lo mismo).
    final Set<dynamic> tocados = {};
    for (final p in _playersData!) {
      final key = p['user_id'] ?? p['name'] ?? p;
      final holeScore = _holeScoreDataPara(p);
      holeDataPorJugador[key] = holeScore;
      final strokesActuales = holeScore['strokes'] as int?;
      final par = (holeScore['par'] as num?)?.toInt() ?? 4;
      golpesPorJugador[key] = strokesActuales ?? par;
    }

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              title: Text('📝 Hoyo $_currentHoleNumber — Anotar golpes', textAlign: TextAlign.center),
              content: SizedBox(
                width: 320,
                child: ListView(
                  shrinkWrap: true,
                  children: _playersData!.map((p) {
                    final key = p['user_id'] ?? p['name'] ?? p;
                    final holeScore = _holeScoreDataPara(p);
                    final tieneScore = holeScore['strokes'] != null;
                    final golpes = golpesPorJugador[key]!;
                    // ✨ INYECTADO (#33): si ya tiene score guardado (de antes
                    // o porque alguien lo tocó recién en este diálogo), el
                    // círculo se ve en verde (su número real); si todavía no
                    // anotó, se ve en gris (es solo el par por defecto, nadie
                    // lo confirmó) — así se distingue de un vistazo quién ya
                    // anotó de verdad y a quién le falta.
                    final confirmado = tieneScore || tocados.contains(key);
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(p['name']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                                Text(confirmado ? 'Anotado' : 'Sin anotar', style: TextStyle(fontSize: 11, color: confirmado ? const Color(0xFF1B5E20) : Colors.grey)),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.remove_circle_outline),
                            color: const Color(0xFF1B5E20),
                            onPressed: golpes > 1
                                ? () => setModalState(() { golpesPorJugador[key] = golpes - 1; tocados.add(key); })
                                : null,
                          ),
                          Container(
                            width: 36, height: 36,
                            decoration: BoxDecoration(
                              color: confirmado ? const Color(0xFF1B5E20) : Colors.grey.shade400,
                              shape: BoxShape.circle,
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              '$golpes',
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.add_circle_outline),
                            color: const Color(0xFF1B5E20),
                            onPressed: golpes < 15
                                ? () => setModalState(() { golpesPorJugador[key] = golpes + 1; tocados.add(key); })
                                : null,
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
              ),
              actions: [
                TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1B5E20), foregroundColor: Colors.white),
                  onPressed: () {
                    Navigator.pop(context);
                    for (final p in _playersData!) {
                      final key = p['user_id'] ?? p['name'] ?? p;
                      final yaTenia = holeDataPorJugador[key]['strokes'] != null;
                      // ✨ INYECTADO (#33): solo guardamos a quien se tocó en
                      // este diálogo o ya tenía un score de antes — a quien
                      // nadie tocó y no tenía nada, NO se le "regala" el par.
                      if (tocados.contains(key) || yaTenia) {
                        widget.onGuardarGolpe?.call(p, holeDataPorJugador[key], golpesPorJugador[key]);
                      }
                    }
                    if (mounted) setState(() {});
                    _actualizarLiveActivity(); // ✨ INYECTADO: el total/vs.par cambió
                    _cambiarHoyo(1, autoAvance: true); // ✨ INYECTADO (#31): auto-avance al aceptar
                  },
                  child: const Text('ACEPTAR'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  // ✨ INYECTADO (#33): golpes a mostrar en la cajita de anotación individual
  // — si el jugador ya tocó +/- en este hoyo, ese valor pendiente; si no,
  // su score ya guardado (si tiene) o el par del hoyo.
  int _miGolpesActuales(Map<String, dynamic> holeScore, int par) {
    return _miGolpesPendiente ?? (holeScore['strokes'] as int?) ?? par;
  }

  // ✨ INYECTADO (#33): "modelo mixto" — cajita compacta arriba a la
  // izquierda (junto a "X/Y anotados") para que cada jugador anote SU
  // PROPIO score del hoyo actual sin abrir la lista completa de todo el
  // grupo. El +/- es solo local hasta tocar la flecha: ahí se guarda (solo
  // su propio score, no toca a nadie más) y se avanza automáticamente al
  // siguiente hoyo (#31). Si quiere anotar a los demás, sigue pudiendo usar
  // la tarjeta completa (el botón 📝 / la insignia "X/Y anotados").
  Widget _cajitaAnotacionIndividual() {
    final yo = _miJugador();
    if (yo == null || widget.tarjetaYaFirmada) return const SizedBox.shrink();
    final holeScore = _holeScoreDataPara(yo);
    final par = (holeScore['par'] as num?)?.toInt() ?? 4;
    final golpes = _miGolpesActuales(holeScore, par);
    return Container(
      margin: const EdgeInsets.only(top: 6),
      height: 38,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white24),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Padding(padding: EdgeInsets.only(left: 6, right: 2), child: Text('Tú:', style: TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.bold))),
          IconButton(
            icon: const Icon(Icons.remove_circle_outline, size: 18),
            color: Colors.white,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
            onPressed: golpes > 1 ? () => setState(() => _miGolpesPendiente = golpes - 1) : null,
          ),
          Text('$golpes', style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
          IconButton(
            icon: const Icon(Icons.add_circle_outline, size: 18),
            color: Colors.white,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
            onPressed: golpes < 15 ? () => setState(() => _miGolpesPendiente = golpes + 1) : null,
          ),
          IconButton(
            icon: const Icon(Icons.arrow_circle_right, size: 22),
            color: Colors.greenAccent,
            tooltip: 'Guardar y siguiente hoyo',
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
            onPressed: () {
              widget.onGuardarGolpe?.call(yo, holeScore, golpes);
              if (mounted) setState(() => _miGolpesPendiente = null);
              _actualizarLiveActivity();
              _cambiarHoyo(1, autoAvance: true); // ✨ INYECTADO (#31): auto-avance al guardar
            },
          ),
        ],
      ),
    );
  }

  // ✨ INYECTADO: Match Play (1v1) + Apuestas Nassau (Front 9 / Back 9 /
  // Total 18). Permite a cualquier jugador del grupo (sin pasar por el
  // admin web) cambiar el modo de juego, armar parejas con los jugadores
  // de este horario y ver el resultado en vivo — se recalcula siempre del
  // lado del backend a partir de los golpes ya anotados.
  void _mostrarDialogoMatchPlayApuestas() {
    final teeTimeId = widget.teeTimeId;
    if (teeTimeId == null) return;

    String gameMode = 'stroke';
    List<dynamic> matchData = [];
    bool cargando = true;
    bool cargaIniciada = false;
    // ✨ INYECTADO: una vez que la ronda arrancó (locked_at en el backend),
    // el modo de juego, las parejas y las apuestas quedan fijos — esta
    // pantalla pasa a ser de solo lectura para esa configuración. El armado
    // ahora se hace antes, desde "Mis Reservas".
    bool locked = false;
    String? error;
    int? selA, selB;
    final montoFrontCtrl = TextEditingController();
    final montoBackCtrl = TextEditingController();
    final montoTotalCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            Future<void> cargar() async {
              setModalState(() => cargando = true);
              try {
                final res = await http
                    .get(Uri.parse('$_kApiBaseCarrito/match-play/$teeTimeId'))
                    .timeout(const Duration(seconds: 10));
                final data = json.decode(res.body);
                if (data['success'] == true) {
                  setModalState(() {
                    gameMode = data['game_mode']?.toString() ?? 'stroke';
                    matchData = data['data'] ?? [];
                    locked = data['locked'] == true;
                    cargando = false;
                    error = null;
                  });
                } else {
                  setModalState(() { error = data['error']?.toString() ?? 'Error.'; cargando = false; });
                }
              } catch (e) {
                setModalState(() { error = 'No se pudo cargar.'; cargando = false; });
              }
            }

            if (!cargaIniciada) {
              cargaIniciada = true;
              Future.microtask(cargar);
            }

            final jugadoresUsados = <int>{};
            for (final pj in matchData) {
              final a = pj['jugador_a']?['booking_id'];
              final b = pj['jugador_b']?['booking_id'];
              if (a != null) jugadoresUsados.add((a as num).toInt());
              if (b != null) jugadoresUsados.add((b as num).toInt());
            }
            final disponibles = (_playersData ?? [])
                .where((p) => !jugadoresUsados.contains((p['booking_id'] as num?)?.toInt()))
                .toList();

            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              title: const Text('⚔️ Match Play / Apuestas', textAlign: TextAlign.center),
              content: SizedBox(
                width: 320,
                child: cargando
                    ? const SizedBox(height: 80, child: Center(child: CircularProgressIndicator()))
                    : SingleChildScrollView(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (error != null)
                              Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(error!, style: const TextStyle(color: Colors.red, fontSize: 12))),
                            if (locked)
                              // ✨ INYECTADO: ronda ya en juego — el modo se
                              // configuró antes, desde Mis Reservas, y ya no
                              // se puede tocar acá.
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                margin: const EdgeInsets.only(bottom: 8),
                                decoration: BoxDecoration(color: Colors.grey.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Icon(Icons.lock, size: 14, color: Colors.grey),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        'Modo: ${gameMode == 'match_play' ? 'Match Play' : 'Stroke Play'} (bloqueado, la ronda ya está en juego)',
                                        style: const TextStyle(fontSize: 11, color: Colors.grey),
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            else
                              Row(
                                children: [
                                  const Text('Modo:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                                  const SizedBox(width: 10),
                                  ChoiceChip(
                                    label: const Text('Stroke Play'),
                                    selected: gameMode == 'stroke',
                                    onSelected: (_) async {
                                      await http.put(Uri.parse('$_kApiBaseCarrito/admin/tee-times/$teeTimeId'),
                                          headers: {'Content-Type': 'application/json'}, body: json.encode({'game_mode': 'stroke'}));
                                      await cargar();
                                    },
                                  ),
                                  const SizedBox(width: 6),
                                  ChoiceChip(
                                    label: const Text('Match Play'),
                                    selected: gameMode == 'match_play',
                                    onSelected: (_) async {
                                      await http.put(Uri.parse('$_kApiBaseCarrito/admin/tee-times/$teeTimeId'),
                                          headers: {'Content-Type': 'application/json'}, body: json.encode({'game_mode': 'match_play'}));
                                      await cargar();
                                    },
                                  ),
                                ],
                              ),
                            const SizedBox(height: 12),
                            ...matchData.map<Widget>((pj) => _filaPareja(pj, gameMode, teeTimeId, cargar, locked)),
                            if (matchData.isEmpty)
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 6),
                                child: Text(
                                  locked
                                      ? 'Esta ronda ya está en juego y no se armaron parejas antes de empezar.'
                                      : 'Todavía no hay parejas armadas en este grupo.',
                                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                                ),
                              ),
                            const Divider(),
                            // ✨ INYECTADO: armar parejas/apuestas nuevas ya no se hace
                            // desde acá una vez que la ronda está en juego — eso se
                            // configura antes, desde Mis Reservas.
                            if (!locked && disponibles.length >= 2) ...[
                              const Text('Armar pareja nueva', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                              const SizedBox(height: 6),
                              Row(children: [
                                Expanded(
                                  child: DropdownButton<int>(
                                    isExpanded: true,
                                    value: selA,
                                    hint: const Text('Jugador A', style: TextStyle(fontSize: 12)),
                                    items: disponibles
                                        .map((p) => DropdownMenuItem(
                                              value: (p['booking_id'] as num).toInt(),
                                              child: Text(p['name']?.toString() ?? '', style: const TextStyle(fontSize: 12)),
                                            ))
                                        .toList(),
                                    onChanged: (v) => setModalState(() => selA = v),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: DropdownButton<int>(
                                    isExpanded: true,
                                    value: selB,
                                    hint: const Text('Jugador B', style: TextStyle(fontSize: 12)),
                                    items: disponibles
                                        .where((p) => (p['booking_id'] as num).toInt() != selA)
                                        .map((p) => DropdownMenuItem(
                                              value: (p['booking_id'] as num).toInt(),
                                              child: Text(p['name']?.toString() ?? '', style: const TextStyle(fontSize: 12)),
                                            ))
                                        .toList(),
                                    onChanged: (v) => setModalState(() => selB = v),
                                  ),
                                ),
                              ]),
                              const SizedBox(height: 8),
                              const Text('Apuesta Nassau (opcional, \$ por jugador):', style: TextStyle(fontSize: 11, color: Colors.grey)),
                              const SizedBox(height: 4),
                              Row(children: [
                                Expanded(child: TextField(controller: montoFrontCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Front', isDense: true))),
                                const SizedBox(width: 6),
                                Expanded(child: TextField(controller: montoBackCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Back', isDense: true))),
                                const SizedBox(width: 6),
                                Expanded(child: TextField(controller: montoTotalCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Total', isDense: true))),
                              ]),
                              const SizedBox(height: 8),
                              SizedBox(
                                width: double.infinity,
                                child: ElevatedButton(
                                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1B5E20), foregroundColor: Colors.white),
                                  onPressed: (selA != null && selB != null)
                                      ? () async {
                                          final res = await http.post(
                                            Uri.parse('$_kApiBaseCarrito/tee-times/$teeTimeId/parejas'),
                                            headers: {'Content-Type': 'application/json'},
                                            body: json.encode({'booking_id_a': selA, 'booking_id_b': selB}),
                                          );
                                          final data = json.decode(res.body);
                                          if (data['success'] == true) {
                                            final montoF = double.tryParse(montoFrontCtrl.text) ?? 0;
                                            final montoB = double.tryParse(montoBackCtrl.text) ?? 0;
                                            final montoT = double.tryParse(montoTotalCtrl.text) ?? 0;
                                            if (montoF > 0 || montoB > 0 || montoT > 0) {
                                              await http.put(
                                                Uri.parse('$_kApiBaseCarrito/parejas/${data['pareja_id']}/apuesta'),
                                                headers: {'Content-Type': 'application/json'},
                                                body: json.encode({'monto_front': montoF, 'monto_back': montoB, 'monto_total': montoT}),
                                              );
                                            }
                                            selA = null; selB = null;
                                            montoFrontCtrl.clear(); montoBackCtrl.clear(); montoTotalCtrl.clear();
                                            await cargar();
                                          } else if (mounted) {
                                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(data['error']?.toString() ?? 'No se pudo crear la pareja.')));
                                          }
                                        }
                                      : null,
                                  child: const Text('+ Crear pareja'),
                                ),
                              ),
                            ] else if (matchData.isNotEmpty)
                              const Text('Todos los jugadores ya tienen pareja asignada.', style: TextStyle(fontSize: 11, color: Colors.grey)),
                          ],
                        ),
                      ),
              ),
              actions: [
                TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cerrar')),
              ],
            );
          },
        );
      },
    );
  }

  // Fila de resultado de una pareja (match play y/o apuesta Nassau).
  Widget _filaPareja(dynamic pj, String gameMode, int teeTimeId, Future<void> Function() recargar, bool locked) {
    final nombreA = pj['jugador_a']?['nombre']?.toString() ?? 'A';
    final nombreB = pj['jugador_b']?['nombre']?.toString() ?? 'B';
    final match = pj['match'];
    final apuesta = pj['apuesta'];

    String etiquetaGanador(String? g) {
      if (g == null) return 'pendiente';
      if (g == 'empate') return 'empate';
      return g == 'a' ? nombreA.split(' ').first : nombreB.split(' ').first;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(color: Colors.grey.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(8)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(child: Text('$nombreA  vs  $nombreB', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold))),
              // ✨ INYECTADO: con la ronda en juego ya no se puede deshacer
              // una pareja desde acá — quedó fija desde Mis Reservas.
              if (!locked)
                GestureDetector(
                  onTap: () async {
                    await http.delete(Uri.parse('$_kApiBaseCarrito/parejas/${pj['pareja_id']}'));
                    await recargar();
                  },
                  child: const Icon(Icons.close, color: Colors.redAccent, size: 16),
                ),
            ],
          ),
          if (gameMode == 'match_play' && match != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(match['status']?.toString() ?? '', style: const TextStyle(color: Color(0xFF1B5E20), fontSize: 11, fontWeight: FontWeight.bold)),
            ),
          if (apuesta != null) ...[
            const SizedBox(height: 4),
            Text('Front \$${apuesta['front']['monto']}: ${etiquetaGanador(apuesta['front']['ganador'] as String?)}', style: const TextStyle(fontSize: 11, color: Colors.black54)),
            Text('Back \$${apuesta['back']['monto']}: ${etiquetaGanador(apuesta['back']['ganador'] as String?)}', style: const TextStyle(fontSize: 11, color: Colors.black54)),
            Text('Total \$${apuesta['total']['monto']}: ${etiquetaGanador(apuesta['total']['ganador'] as String?)}', style: const TextStyle(fontSize: 11, color: Colors.black54)),
          ],
        ],
      ),
    );
  }

  // ✨ INYECTADO: Medal Play / Skins — apuestas grupales configuradas antes
  // desde Mis Reservas. Se resuelven solas a partir de los golpes ya
  // anotados; este diálogo solo las muestra de lectura. (Wolf y Bingo Bango
  // Bongo se quitaron de la app: requerían marcar a mano una decisión/evento
  // por hoyo y si nadie lo hacía el resultado quedaba vacío/confuso.)
  void _mostrarDialogoApuestasGrupales() {
    final teeTimeId = widget.teeTimeId;
    if (teeTimeId == null) return;

    List<dynamic> activas = [];
    bool cargando = true;
    bool cargaIniciada = false;
    String? error;
    Map<String, dynamic>? medalData;
    Map<String, dynamic>? skinsData;

    showDialog(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            Future<void> cargar() async {
              setModalState(() => cargando = true);
              try {
                final resConfig = await http
                    .get(Uri.parse('$_kApiBaseCarrito/tee-times/$teeTimeId/apuestas-grupo'))
                    .timeout(const Duration(seconds: 10));
                final dataConfig = json.decode(resConfig.body);
                if (dataConfig['success'] != true) {
                  setModalState(() { error = dataConfig['error']?.toString() ?? 'Error.'; cargando = false; });
                  return;
                }
                final nuevasActivas = dataConfig['data'] ?? [];
                final tipos = (nuevasActivas as List).map((a) => a['tipo'].toString()).toSet();

                Map<String, dynamic>? nuevoMedal, nuevoSkins;
                if (tipos.contains('medal')) {
                  final r = await http.get(Uri.parse('$_kApiBaseCarrito/apuestas-grupo/$teeTimeId/medal')).timeout(const Duration(seconds: 10));
                  nuevoMedal = json.decode(r.body);
                }
                if (tipos.contains('skins')) {
                  final r = await http.get(Uri.parse('$_kApiBaseCarrito/apuestas-grupo/$teeTimeId/skins')).timeout(const Duration(seconds: 10));
                  nuevoSkins = json.decode(r.body);
                }
                setModalState(() {
                  activas = nuevasActivas;
                  medalData = nuevoMedal; skinsData = nuevoSkins;
                  cargando = false; error = null;
                });
              } catch (e) {
                setModalState(() { error = 'No se pudo cargar.'; cargando = false; });
              }
            }

            if (!cargaIniciada) {
              cargaIniciada = true;
              Future.microtask(cargar);
            }

            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              title: const Text('🎲 Apuestas Grupales', textAlign: TextAlign.center),
              content: SizedBox(
                width: 320,
                child: cargando
                    ? const SizedBox(height: 80, child: Center(child: CircularProgressIndicator()))
                    : SingleChildScrollView(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (error != null)
                              Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(error!, style: const TextStyle(color: Colors.red, fontSize: 12))),
                            if (activas.isEmpty && error == null)
                              const Text('No se configuró ninguna apuesta grupal para este horario.', style: TextStyle(fontSize: 12, color: Colors.grey)),

                            // --- MEDAL PLAY: solo lectura, se resuelve con los golpes anotados ---
                            if (medalData != null) ...[
                              const Text('🏅 Medal Play', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                              const SizedBox(height: 4),
                              ...((medalData!['data'] as List?) ?? []).map<Widget>((j) => Padding(
                                    padding: const EdgeInsets.symmetric(vertical: 1),
                                    child: Text(
                                      '${j['name']}: neto ${j['total_net']} (${j['hoyos_jugados']}/18)${j['ganador'] == true ? ' 🏆' : ''}',
                                      style: TextStyle(fontSize: 11, fontWeight: j['ganador'] == true ? FontWeight.bold : FontWeight.normal),
                                    ),
                                  )),
                              const SizedBox(height: 8),
                            ],

                            // --- SKINS: solo lectura, se resuelve con los golpes anotados ---
                            if (skinsData != null) ...[
                              const Text('⛳ Skins', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                              const SizedBox(height: 4),
                              ...((skinsData!['data'] as List?) ?? []).map<Widget>((j) => Padding(
                                    padding: const EdgeInsets.symmetric(vertical: 1),
                                    child: Text('${j['name']}: ${j['skins']} skins (\$${j['monto']})', style: const TextStyle(fontSize: 11)),
                                  )),
                            ],
                          ],
                        ),
                      ),
              ),
              actions: [
                TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cerrar')),
              ],
            );
          },
        );
      },
    );
  }

  // ✨ AJUSTE (#30): ahora acepta opcionalmente la distancia "jugada"
  // (ajustada por viento/elevación) para mostrarla en letras más pequeñas
  // debajo del número principal — igual que ya pasaba con el centro
  // (línea recta chiquita debajo del plays-like grande), pero invertido:
  // aquí el número grande sigue siendo la yarda real al punto (frente/fondo)
  // y el ajustado aparece chiquito abajo, para no reemplazar de golpe el
  // número que el jugador ya conoce.
  Widget _buildDistancia(String titulo, int yardas, Color color, {int? jugada}) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(titulo, style: TextStyle(color: color.withValues(alpha: 0.7), fontSize: 9, fontWeight: FontWeight.bold, letterSpacing: 1)),
        Text('$yardas', style: TextStyle(color: color, fontSize: 24, fontWeight: FontWeight.bold, height: 1.1)),
        // "Jugado" eliminado — la distancia mostrada ya es la distancia real GPS.
      ],
    );
  }

  // ✨ INYECTADO: cronómetro chiquito y simbólico — un icono de reloj y el
  // número de minutos, sin ninguna otra etiqueta. Se usa dos veces: uno a la
  // izquierda del cuadro de clima/brisa (minutos del hoyo actual) y otro a
  // la derecha (minutos de toda la partida).
  // ✨ AJUSTE (#32): nuevo parámetro `alerta` — solo se activa para el
  // cronómetro DE HOYO (no el de partida completa). Pasados los 12 minutos
  // el número se pone amarillo; pasados los 16, rojo y parpadeando (usa
  // _blinkOn, que alterna cada 500ms — ver _blinkTimer en initState).
  Widget _miniCronometro(IconData icono, int minutos, {bool alerta = false}) {
    Color colorIcono = Colors.white70;
    Color colorTexto = Colors.white;
    Color colorFondo = Colors.black.withValues(alpha: 0.8);
    Color colorBorde = Colors.white24;
    if (alerta && minutos >= 16) {
      final prendido = _blinkOn;
      colorIcono = prendido ? Colors.redAccent : Colors.white70;
      colorTexto = prendido ? Colors.redAccent : Colors.white;
      colorFondo = prendido ? Colors.red.withValues(alpha: 0.35) : Colors.black.withValues(alpha: 0.8);
      colorBorde = prendido ? Colors.redAccent : Colors.white24;
    } else if (alerta && minutos >= 12) {
      colorIcono = Colors.amberAccent;
      colorTexto = Colors.amberAccent;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: colorFondo,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colorBorde),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icono, color: colorIcono, size: 13),
          const SizedBox(width: 3),
          Text('$minutos', style: TextStyle(color: colorTexto, fontSize: 11, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    double windRotation = (_windDirectionDeg - _heading + 180) * (math.pi / 180);
    final double topSafe = MediaQuery.of(context).padding.top;

    // Fijar escala de texto a 1.0 en toda la pantalla GPS para que el layout
    // de distancias/hoyos no se rompa si el usuario tiene fuente grande en el sistema.
    return MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: TextScaler.noScaling),
      child: Scaffold(
      body: Stack(
        children: [
          GoogleMap(
            mapType: MapType.satellite, 
            initialCameraPosition: CameraPosition(target: LatLng(greenCenterLat, greenCenterLng), zoom: 17.5),
            myLocationEnabled: true, 
            myLocationButtonEnabled: false,
            compassEnabled: false,
            tiltGesturesEnabled: true,
            markers: _markers, 
            polylines: _polylines, 
            onMapCreated: (controller) {
              mapController = controller;
              // Si la posición ya llegó antes de que el mapa terminara de
              // crearse, encuadramos de inmediato (bandera arriba, jugador abajo).
              if (_currentPosition != null && !_modoBrujula3D) {
                _centrarCamaraHaciaGreen(_currentPosition!);
              }
            },
            onTap: _onMapTapped,
          ),

          // ✨ INYECTADO: botón de volver — ya no existe el AppBar, así que se
          // pone como botón flotante propio, respetando el notch/Dynamic Island.
          Positioned(
            top: topSafe + 6, left: 8,
            child: CircleAvatar(
              backgroundColor: Colors.black.withValues(alpha: 0.6),
              child: IconButton(
                icon: const Icon(Icons.arrow_back, color: Colors.white),
                onPressed: () => Navigator.maybePop(context),
              ),
            ),
          ),

          // ✨ INYECTADO: indicador compacto de progreso del hoyo — antes había
          // una franja horizontal con la ficha de cada jugador, pero con 4
          // jugadores no entraban todas las fichas cómodamente. Ahora es solo
          // un resumen ("X/Y anotados") y la anotación se hace desde el botón
          // 📝 de la columna derecha, que abre una lista vertical con todos
          // los jugadores (sin límite de cuántos entren).
          // ✨ REDISEÑADO (#33): antes acá solo vivía la insignia "X/Y
          // anotados" y, separado más abajo, el total de golpes. Ahora se
          // agrupan en una sola columna junto con la nueva cajita de
          // anotación individual (modelo mixto): tocar la insignia sigue
          // abriendo la lista completa de todo el grupo; la cajita de abajo
          // anota SOLO el golpe propio del hoyo actual.
          if (_playersData != null && _playersData!.isNotEmpty)
            Positioned(
              top: topSafe + 6, left: 56, right: 90,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  // ✨ ELIMINADO: cajita "📝 X/Y anotados" — se quitó a
                  // petición del usuario. La lista completa de jugadores
                  // sigue disponible desde el botón 📝 de la columna derecha
                  // (ver btn_anotar / _mostrarListaAnotarGolpes).
                  _cajitaAnotacionIndividual(),
                  // ✨ INYECTADO: total de golpes acumulado hasta ahora (y vs.
                  // par), para no tener que salir del GPS y abrir la tarjeta
                  // solo para ver cómo va el total.
                  if (_miTotal() != null)
                    Builder(builder: (context) {
                      final t = _miTotal()!;
                      final vsPar = t['vsPar']!;
                      final vsParTexto = vsPar == 0 ? 'E' : (vsPar > 0 ? '+$vsPar' : '$vsPar');
                      final color = vsPar > 0 ? Colors.redAccent : (vsPar < 0 ? Colors.greenAccent : Colors.white);
                      return Container(
                        margin: const EdgeInsets.only(top: 6),
                        height: 30,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.7),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: Colors.white24),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          'Total: ${t['total']} ($vsParTexto) — ${t['jugados']} hoyos',
                          style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.bold),
                        ),
                      );
                    }),
                ],
              ),
            ),

          Positioned(
            right: 15, top: 100,
            child: Column(
              children: [
                FloatingActionButton(
                  mini: true, heroTag: "btn_3d", 
                  backgroundColor: _modoBrujula3D ? Colors.blueAccent : Colors.black87,
                  child: Icon(Icons.explore, color: _modoBrujula3D ? Colors.white : Colors.white70),
                  onPressed: () {
                    setState(() {
                      _puntoObjetivo = null; 
                      _actualizarLineasTiro();
                      _modoBrujula3D = !_modoBrujula3D;
                      
                      if (_modoBrujula3D && _currentPosition != null && mapController != null) {
                        mapController!.animateCamera(CameraUpdate.newCameraPosition(
                          CameraPosition(target: LatLng(_currentPosition!.latitude, _currentPosition!.longitude), bearing: _heading, tilt: 65, zoom: 19.5)
                        ));
                      } else if (_currentPosition != null) {
                        _centrarCamaraHaciaGreen(_currentPosition!);
                      }
                    });
                  },
                ),
                // ✨ INYECTADO: Árbitro Virtual — abre una hoja deslizable
                // sobre el mapa (DraggableScrollableSheet) para preguntar
                // reglas sin salir del GPS. Se puede arrastrar hacia abajo
                // o tocar fuera para volver al mapa tal como estaba.
                const SizedBox(height: 10),
                FloatingActionButton(
                  mini: true, heroTag: "btn_reglas",
                  backgroundColor: Colors.black87,
                  onPressed: _abrirArbitroVirtual,
                  child: const Icon(Icons.gavel, color: Colors.white70, size: 20),
                ),
                // ✨ INYECTADO: anotar golpes — abre la lista vertical de
                // jugadores del grupo (ver _mostrarListaAnotarGolpes).
                if (_playersData != null && _playersData!.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  FloatingActionButton(
                    mini: true, heroTag: "btn_anotar",
                    backgroundColor: Colors.black87,
                    onPressed: _mostrarListaAnotarGolpes,
                    child: const Text('📝', style: TextStyle(fontSize: 18)),
                  ),
                ],
                // ✨ INYECTADO: cronómetro de 180s para buscar pelota. Si ya
                // hay una búsqueda activa, el botón muestra el tiempo restante
                // en vez del ícono y tocarlo la cancela (por si ya la encontraron).
                const SizedBox(height: 10),
                FloatingActionButton(
                  mini: true, heroTag: "btn_buscar_pelota",
                  backgroundColor: _busquedaInicio != null ? Colors.orange[800] : Colors.black87,
                  onPressed: () {
                    if (_busquedaInicio != null) {
                      _cancelarBusquedaPelota();
                    } else {
                      _activarBusquedaPelota();
                    }
                  },
                  child: _busquedaInicio != null
                      ? Text(
                          '${(_busquedaSegundosRestantes ~/ 60).toString().padLeft(1, '0')}:${(_busquedaSegundosRestantes % 60).toString().padLeft(2, '0')}',
                          style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
                        )
                      : const Text('🔍', style: TextStyle(fontSize: 18)),
                ),
                // ✨ INYECTADO: botón único Ubicar/Solicitar carrito — se
                // oculta por completo si el mesero marcó el carrito como "sin
                // servicio" (_carritoDisponible, ver _verificarDisponibilidadCarrito).
                // Se tiñe de rojo si ya hay una solicitud pendiente/en camino,
                // de naranja si solo está "ubicando" en el mapa.
                if (_carritoDisponible) ...[
                  const SizedBox(height: 10),
                  ValueListenableBuilder<Map<String, dynamic>?>(
                    valueListenable: CartRequestService.instance.solicitudActiva,
                    builder: (context, sol, _) {
                      final estado = sol?['estado'];
                      final tieneSolicitud = estado == 'pendiente' || estado == 'en_camino';
                      return FloatingActionButton(
                        mini: true, heroTag: "btn_carrito",
                        backgroundColor: tieneSolicitud
                            ? Colors.redAccent
                            : (_carritoSolicitado ? Colors.orange : Colors.black87),
                        onPressed: _alPresionarBotonCarrito,
                        child: const Text('🛺', style: TextStyle(fontSize: 18)),
                      );
                    },
                  ),
                ],
                // ✨ QUITADO (26/jun): los botones de Match Play (⚔️) y Apuestas
                // Grupales (🎲) volvieron a aparecer en GPS sin aportar valor ahí
                // (el armado de parejas/apuestas vive en "Mis Reservas"). Se quitan
                // los accesos directos de esta pantalla; el código de los diálogos
                // (_mostrarDialogoMatchPlayApuestas / _mostrarDialogoApuestasGrupales)
                // se deja intacto más abajo por si se quiere reconectar desde otra
                // pantalla más adelante.
              ],
            ),
          ),

          Positioned(
            // ✨ INYECTADO (#34): en Android con navegación por botones (no
            // gestos), el sistema reserva una franja inferior fija que antes
            // no se tenía en cuenta acá — el panel de distancia quedaba
            // parcialmente tapado por esos botones. Sumamos el inset inferior
            // del sistema (0 en iPhone y en Android con gestos, >0 con los
            // 3 botones clásicos) al margen fijo de 25.
            bottom: 25 + MediaQuery.of(context).padding.bottom, left: 15, right: 15,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ✨ MOVIDO: cuadro de brisa/temperatura — antes flotaba arriba
                // a la izquierda, ahora se ubica justo encima de la barra de
                // hoyo/distancia, a petición del usuario.
                // ✨ INYECTADO: flanqueado por los dos cronómetros simbólicos
                // (izquierda = minutos del hoyo, derecha = minutos de la
                // partida completa).
                if (!_modoTorneo && !_isLoadingLocation)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    // ✨ INYECTADO: FittedBox para que en pantallas angostas
                    // la fila completa (cronómetro + clima + cronómetro) se
                    // achique en vez de desbordarse.
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        _miniCronometro(Icons.timer_outlined, _minutosHoyo, alerta: true),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.8),
                            borderRadius: BorderRadius.circular(15),
                            border: Border.all(color: Colors.white24),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(Icons.thermostat, color: Colors.orangeAccent, size: 16),
                              const SizedBox(width: 4),
                              Text('${_temperatura.toStringAsFixed(1)}°C', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
                              const SizedBox(width: 16),
                              const Icon(Icons.air, color: Colors.lightBlueAccent, size: 16),
                              const SizedBox(width: 4),
                              Text('${_windSpeedMph.toStringAsFixed(1)} mph', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
                              const SizedBox(width: 8),
                              Transform.rotate(
                                angle: windRotation,
                                child: const Icon(Icons.arrow_upward, color: Colors.amberAccent, size: 18),
                              ),
                              // ✨ INYECTADO (#29): indicador visible de qué tan
                              // confiable es la posición GPS en este momento —
                              // antes _gpsAccuracyM se calculaba pero nunca se
                              // le mostraba nada al jugador, así que un fix
                              // ruidoso (bajo árboles, nublado) se sentía como
                              // "la app está desafinada" sin poder saber que en
                              // realidad era el GPS del teléfono perdiendo
                              // precisión en ese momento puntual.
                              const SizedBox(width: 16),
                              Icon(
                                Icons.gps_fixed,
                                size: 14,
                                color: _gpsAccuracyM <= 8
                                    ? Colors.greenAccent
                                    : (_gpsAccuracyM <= 20 ? Colors.amberAccent : Colors.redAccent),
                              ),
                              const SizedBox(width: 3),
                              Text(
                                '±${_gpsAccuracyM.round()}m',
                                style: TextStyle(
                                  color: _gpsAccuracyM <= 8
                                      ? Colors.greenAccent
                                      : (_gpsAccuracyM <= 20 ? Colors.amberAccent : Colors.redAccent),
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        _miniCronometro(Icons.schedule, _minutosRonda),
                      ],
                      ),
                    ),
                  ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.85),
                    borderRadius: BorderRadius.circular(40),
                    border: Border.all(color: Colors.white24, width: 1),
                    boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 10, offset: Offset(0, 5))]
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                  // ✨ INYECTADO: navegación de hoyo reubicada aquí (antes en el
                  // AppBar de arriba, que tapaba los toques de las fichas de
                  // jugadores). No reemplaza ninguna yardada, solo se agrega
                  // como franja encima de FRENTE/CENTRO/FONDO.
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      IconButton(
                        // ✨ INYECTADO (#31): ya no se deshabilita en el hoyo 1
                        // — con wraparound, "anterior" desde el 1 lleva al
                        // último hoyo (útil si la ronda no arrancó en el 1).
                        icon: const Icon(Icons.chevron_left),
                        color: Colors.white,
                        iconSize: 26,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                        visualDensity: VisualDensity.compact,
                        tooltip: 'Hoyo anterior',
                        onPressed: () => _cambiarHoyo(-1),
                      ),
                      Text(
                        'HOYO $_currentHoleNumber',
                        style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold, letterSpacing: 1),
                      ),
                      IconButton(
                        // ✨ INYECTADO (#31): igual del otro lado — del último
                        // hoyo, "siguiente" da la vuelta al primero.
                        icon: const Icon(Icons.chevron_right),
                        color: Colors.white,
                        iconSize: 26,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                        visualDensity: VisualDensity.compact,
                        tooltip: 'Siguiente hoyo',
                        onPressed: () => _cambiarHoyo(1),
                      ),
                    ],
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 6),
                    child: Divider(color: Colors.white24, height: 1),
                  ),
                  _isLoadingLocation
                    ? const SizedBox(height: 40, child: Center(child: CircularProgressIndicator(color: Colors.greenAccent, strokeWidth: 2)))
                    : _puntoObjetivo != null
                      ? Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            _buildDistancia('TÚ AL PUNTO', _modoTorneo ? _distanciaAlObjetivo : _distTargetPlaysLike, Colors.white),
                            IconButton(icon: const Icon(Icons.cancel, color: Colors.white54), onPressed: () => setState(() { _puntoObjetivo = null; _actualizarLineasTiro(); })),
                            _buildDistancia('PUNTO A GREEN', _distanciaObjetivoAlGreen, Colors.amberAccent),
                          ],
                        )
                      : Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            _buildDistancia('FRENTE', _distFront, Colors.redAccent, jugada: _playsLikeFront),
                            Container(width: 1, height: 30, color: Colors.white24),
                            Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Text('CENTRO', style: TextStyle(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 2)),
                                Text(
                                  _modoTorneo ? '$_distCenter' : '$_playsLike',
                                  style: const TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.bold, height: 1.0)
                                ),
                                if (!_modoTorneo)
                                  Text('Línea Recta: $_distCenter', style: const TextStyle(color: Colors.amberAccent, fontSize: 11, fontWeight: FontWeight.bold)),
                              ],
                            ),
                            Container(width: 1, height: 30, color: Colors.white24),
                            _buildDistancia('FONDO', _distBack, Colors.lightBlueAccent, jugada: _playsLikeBack),
                          ],
                        ),
                ],
                  ),
                ),
              ],
            ),
          )
        ],
      ),
    )); // Scaffold + MediaQuery
  }
}