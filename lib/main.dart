import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:wakelock_plus/wakelock_plus.dart';
import 'dart:convert';
import 'package:intl/intl.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'dart:async';
import 'package:printing/printing.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'firebase_options.dart';
import 'notifications_service.dart';
import 'global_status_badges.dart';
import 'tv_kiosk.dart';
import 'tv_kiosk720.dart';
import 'live_leaderboard.dart';
import 'leaderboard_empresas.dart';
import 'staff_register.dart';
import 'gps_screen.dart';
import 'login_screen.dart';
import 'handicap_screen.dart';
import 'club_screen.dart';
import 'caddie_screen.dart';
import 'eventos_screen.dart';
import 'directorio_screen.dart';
import 'mi_perfil_screen.dart';
import 'ranking_golf_screen.dart';
import 'tarjetas_historial_screen.dart';
import 'cart_screen.dart';
import 'canchas_screen.dart';
import 'restaurantes_screen.dart';
import 'emergency_screen.dart';
import 'socio_register_screen.dart';
import 'socio_invitacion_screen.dart';
import 'secciones_menu.dart';
import 'solicitudes_eventos_screen.dart';
import 'revista_screen.dart';
import 'notification_bell_badge.dart';

// ✨ INYECTADO: clave global del Navigator — la usan los widgets que viven
// FUERA del árbol normal de pantallas (las insignias flotantes de
// notificaciones/carrito/emergencia en global_status_badges.dart) para poder
// abrir diálogos/bottom sheets o navegar, ya que su propio BuildContext no
// tiene un Navigator ancestro.
final GlobalKey<NavigatorState> rootNavigatorKey = GlobalKey<NavigatorState>();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('es', null);
  // ✨ INYECTADO: esto faltaba — sin esto, la app NUNCA registraba el token
  // de push (FCM) ni recibía pushes en background, y NotificationsService
  // tampoco arrancaba (ver MainTabsContainer más abajo). Va en un try/catch
  // porque si por algo Firebase no está bien configurado en este equipo, la
  // app debe seguir funcionando igual (solo sin push).
  try {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
  } catch (e) {
    debugPrint('No se pudo inicializar Firebase: $e');
  }
  runApp(const ParagonApp());
}

class ParagonApp extends StatelessWidget {
  const ParagonApp({super.key});

  @override
  Widget build(BuildContext context) {
    // 🎨 Marca El Encanto: Montserrat (cuerpo/botones/menús) + Playfair Display (títulos).
    final montserrat = GoogleFonts.montserratTextTheme();
    final brandText = montserrat.copyWith(
      displayLarge: GoogleFonts.playfairDisplay(textStyle: montserrat.displayLarge, fontWeight: FontWeight.w700),
      displayMedium: GoogleFonts.playfairDisplay(textStyle: montserrat.displayMedium, fontWeight: FontWeight.w700),
      displaySmall: GoogleFonts.playfairDisplay(textStyle: montserrat.displaySmall, fontWeight: FontWeight.w700),
      headlineLarge: GoogleFonts.playfairDisplay(textStyle: montserrat.headlineLarge, fontWeight: FontWeight.w700),
      headlineMedium: GoogleFonts.playfairDisplay(textStyle: montserrat.headlineMedium, fontWeight: FontWeight.w600),
      headlineSmall: GoogleFonts.playfairDisplay(textStyle: montserrat.headlineSmall, fontWeight: FontWeight.w600),
      titleLarge: GoogleFonts.playfairDisplay(textStyle: montserrat.titleLarge, fontWeight: FontWeight.w600),
    );
    return MaterialApp(
      title: 'TeeClub',
      debugShowCheckedModeBanner: false,
      navigatorKey: rootNavigatorKey,
      // ⚠️ FIX (28/jun): antes acá había un `builder: (context, child) =>
      // Stack(children: [child, GlobalStatusBadges()])` para montar las
      // insignias flotantes (carrito/emergencia/notificaciones) ENCIMA de
      // cualquier pantalla. Eso las ponía como HERMANAS de todo el Navigator
      // (un Stack aparte, fuera de su Overlay real) — y resultó que esa
      // ubicación es la causa del mapa de GPS "lavado" en blanco: el
      // GoogleMap es una vista nativa (PlatformView en iOS) y, al pedir el
      // carrito, el parpadeo continuo de la insignia en ese Stack separado
      // forzaba recomposiciones que el PlatformView no tolera bien. Antes de
      // que existiera este builder, global_status_badges.dart nunca se
      // montaba en ningún lado, por eso el bug no existía todavía. Ahora las
      // insignias se insertan como OverlayEntry dentro del Overlay propio del
      // Navigator (ver MainTabsContainer más abajo) — el mismo mecanismo que
      // ya usan diálogos/snackbars/rutas y que SIEMPRE convivió bien con el
      // mapa.
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF2C5545),
          primary: const Color(0xFF2C5545),      // Verde Encanto
          secondary: const Color(0xFF2A4B7C),    // Azul Añil (acento)
        ),
        scaffoldBackgroundColor: const Color(0xFFFAFAFA), // Blanco Arquitectónico
        textTheme: brandText,
        useMaterial3: true,
      ),
      initialRoute: '/',
      routes: {
        '/': (context) => const LoginScreen(),
        '/leaderboard': (context) => const LiveLeaderboardScreen(),
        '/torneo': (context) => const LeaderboardEmpresasScreen(),
        '/registro': (context) => const StaffRegisterScreen(),
        // ✨ FIX (26/jun): estas dos rutas se usan desde login_screen.dart pero
        // no estaban registradas acá — al tocar esos botones, Flutter no
        // encontraba la ruta y rompía la navegación (parecía que "ningún botón
        // funcionaba" porque la pantalla quedaba en un estado de error).
        '/registro-socio': (context) => const SocioRegisterScreen(),
        '/registro-invitacion': (context) => const SocioInvitacionScreen(),
        '/tv-kiosco': (context) => const TvKioscoScreen(),
        '/tv-kiosco720': (context) => const TvKiosco720Screen(),
      },
    );
  }
}

// ==========================================
// WIDGET: APP BAR REUTILIZABLE (PLANTILLA)
// ==========================================
class TeeClubAppBar extends StatelessWidget implements PreferredSizeWidget {
  final String titulo;
  final bool mostrarNotificaciones;
  final bool hayNotificacionesSinLeer;
  final VoidCallback? onNotificationTap;
  final List<Widget>? botonesExtra;
  // ✨ Logo del club integrado al AppBar (en vez de un banner aparte arriba
  // del contenido) — chico, redondo, junto al título. Solo se activa donde
  // tiene sentido (home), las demás pantallas siguen sin logo.
  final bool mostrarLogoClub;

  const TeeClubAppBar({
    super.key,
    required this.titulo,
    this.mostrarNotificaciones = false,
    this.hayNotificacionesSinLeer = false,
    this.onNotificationTap,
    this.botonesExtra,
    this.mostrarLogoClub = false,
  });

  @override
  Widget build(BuildContext context) {
    return AppBar(
      backgroundColor: const Color(0xFF2C5545),
      foregroundColor: Colors.white,
      elevation: 0,
      title: Row(
        children: [
          if (mostrarLogoClub) ...[
            Image.asset(
              'assets/images/elencantologo.png',
              height: 32,
              errorBuilder: (c, e, s) => const SizedBox(height: 32),
            ),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Text(
              titulo,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
            ),
          ),
        ],
      ),
      actions: [
        ...?botonesExtra,
        if (mostrarNotificaciones)
          IconButton(
            icon: Icon(
              hayNotificacionesSinLeer ? Icons.notifications_active : Icons.notifications, 
              color: hayNotificacionesSinLeer ? Colors.amber : Colors.white
            ),
            tooltip: 'Alertas',
            onPressed: onNotificationTap ?? () {},
          ),
      ],
    );
  }

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);
}

// ==========================================
// CONTENEDOR PRINCIPAL (TABS INFERIORES)
// ==========================================
class MainTabsContainer extends StatefulWidget {
  final int userId;
  final String userName;
  const MainTabsContainer({super.key, required this.userId, required this.userName});
  @override
  State<MainTabsContainer> createState() => _MainTabsContainerState();
}
class _MainTabsContainerState extends State<MainTabsContainer> {
  // ⚠️ FIX (28/jun): guarda estática para no insertar GlobalStatusBadges más
  // de una vez en el Overlay (por ejemplo si el socio cierra sesión y vuelve
  // a entrar y este widget se vuelve a crear) — el OverlayEntry, una vez
  // insertado, queda visible en TODA la app hasta que la cerremos.
  static OverlayEntry? _globalBadgesEntry;

  @override
  void initState() {
    super.initState();
    // ✨ INYECTADO: este es el único punto al que llegan los 3 caminos de
    // login (biométrico, contraseña, PIN) — login_screen.dart siempre acaba
    // navegando aquí. Antes NotificationsService.instance.iniciar() no se
    // llamaba en ningún lado de la app, así que nunca se registraba el
    // token de push ni se consultaban notificaciones reales del backend.
    NotificationsService.instance.iniciar(widget.userId);

    // ⚠️ FIX (28/jun): insertamos las insignias flotantes (carrito/
    // emergencia/notificaciones) como OverlayEntry DENTRO del Overlay propio
    // del Navigator — no como un Stack aparte a nivel de MaterialApp.builder
    // (eso es lo que causaba el mapa de GPS "lavado" en blanco al pedir el
    // carrito, ver comentario en ParagonApp.build()). Este Overlay es el
    // mismo que usan los diálogos/snackbars/rutas, que nunca tuvieron
    // problema de convivencia con el GoogleMap.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_globalBadgesEntry != null) return;
      final overlay = rootNavigatorKey.currentState?.overlay;
      if (overlay == null) return;
      _globalBadgesEntry = OverlayEntry(builder: (context) => const GlobalStatusBadges());
      overlay.insert(_globalBadgesEntry!);
    });
  }

  @override
  Widget build(BuildContext context) {
    // ✨ Se quitó la barra inferior (Club / Mis Reservas): "Club" ya es una
    // categoría del home y "Mis Reservas" se movió dentro de Golf — tener
    // ambas también acá abajo era contenido duplicado.
    return Scaffold(
      body: DashboardScreen(key: UniqueKey(), userId: widget.userId, userName: widget.userName),
    );
  }
}

// ==========================================
// PANTALLA: DASHBOARD PRINCIPAL 
// ==========================================
class DashboardScreen extends StatefulWidget {
  final int userId;
  final String userName;
  const DashboardScreen({super.key, required this.userId, required this.userName});
  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  // ✨ ELIMINADO: la lista de notificaciones de ejemplo (hardcodeada, siempre
  // las mismas 3) y el bottom sheet local que las mostraba. La campanita
  // real (con datos del backend y push de verdad) ahora es la insignia
  // flotante de NotificationBellBadge, montada globalmente desde main.dart
  // — funciona en todas las pantallas, no solo en el Dashboard, y no se
  // reinicia cada vez que se cambia de pestaña.

  // ✨ En el saludo del home mostramos solo el primer nombre (sin apellido)
  // para que quepa cómodo junto al logo en el AppBar.
  String get _primerNombre => widget.userName.trim().split(RegExp(r'\s+')).first;

  Widget _buildMenuButton(String titulo, IconData icono, Color colorPrimario, VoidCallback onTap) {
    // ✨ Marca El Encanto: tarjeta blanca minimalista, ícono fino en color de
    // marca sobre un chip sage, borde arena. Reemplaza el tile con gradiente.
    return Card(
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFFE6DFD5)),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: const Color(0xFFEAF1EC),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(icono, size: 26, color: colorPrimario),
              ),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4.0),
                child: Text(
                  titulo,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Color(0xFF2C3A34), fontWeight: FontWeight.w600, fontSize: 13),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: TeeClubAppBar(
        titulo: _primerNombre,
        mostrarLogoClub: true,
        botonesExtra: [
          // ✨ Mensajes/notificaciones recibidas (punto rojo si hay sin leer).
          // Reemplaza la copa del leaderboard; el botón de salir se movió a Club.
          ValueListenableBuilder<bool>(
            valueListenable: NotificationsService.instance.hayNoLeidas,
            builder: (context, hayNoLeidas, _) => Stack(
              alignment: Alignment.center,
              children: [
                IconButton(
                  icon: const Icon(Icons.notifications),
                  tooltip: 'Mensajes',
                  onPressed: () => NotificationBellBadge.abrir(context),
                ),
                if (hayNoLeidas)
                  Positioned(
                    right: 10, top: 12,
                    child: Container(
                      width: 9, height: 9,
                      decoration: const BoxDecoration(color: Colors.redAccent, shape: BoxShape.circle),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
      backgroundColor: const Color(0xFFFAFAFA),
      body: SafeArea(
        child: GridView.count(
          crossAxisCount: 2,
          crossAxisSpacing: 14,
          mainAxisSpacing: 14,
          // ✨ Botones un poco más pequeños: celdas más anchas que altas.
          childAspectRatio: 1.25,
          padding: const EdgeInsets.all(16),
          children: [
                  // ✨ Home v2: categorías en vez de 9 botones sueltos. Cada
                  // tarjeta abre un SectionGridScreen con sus items; lo que
                  // ya existe navega a su pantalla real, lo que todavía no
                  // se construyó aparece en gris como "Próximamente".
                  // ✨ Mi Carnet primero: es el acceso más usado a diario
                  // (entrada al club), por eso va al frente del home.
                  _buildMenuButton('Mi Carnet', Icons.badge, const Color(0xFF2C5545), () {
                    Navigator.push(context, MaterialPageRoute(builder: (context) => ClubScreen(userId: widget.userId.toString(), userName: widget.userName, autoAbrir: 'carnet')));
                  }),
                  _buildMenuButton('Eventos', Icons.event_available, const Color(0xFF2A4B7C), () {
                    Navigator.push(context, MaterialPageRoute(builder: (context) => EventosScreen(userId: widget.userId, userName: widget.userName)));
                  }),
                  _buildMenuButton('Golf', Icons.golf_course, const Color(0xFF2C5545), () {
                    Navigator.push(context, MaterialPageRoute(builder: (context) => SectionGridScreen(
                      titulo: 'Golf',
                      items: [
                        SectionItem(label: 'Mis Reservas', icon: Icons.book_online, color: const Color(0xFF2C5545),
                          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => MisReservasScreen(userId: widget.userId, userName: widget.userName)))),
                        SectionItem(label: 'Tee Time', icon: Icons.calendar_month, color: const Color(0xFF2C5545),
                          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => TeeTimesScreen(clubId: 1, clubName: 'El Encanto', userId: widget.userId)))),
                        SectionItem(label: 'Carrito', icon: Icons.restaurant_menu, color: Colors.orange,
                          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => CartScreen(userId: widget.userId, userName: widget.userName)))),
                        SectionItem(label: 'Asistencia en Cancha', icon: Icons.support_agent, color: Colors.redAccent,
                          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => EmergencyScreen(userId: widget.userId, userName: widget.userName)))),
                        SectionItem(label: 'Marshall Virtual', icon: Icons.menu_book, color: Colors.teal,
                          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => const CaddieScreen()))),
                        SectionItem(label: 'Ranking El Encanto', icon: Icons.leaderboard, color: const Color(0xFF2C5545),
                          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => const RankingGolfScreen()))),
                        SectionItem(label: 'Handicap', icon: Icons.trending_up, color: Colors.blueAccent,
                          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => const HandicapScreen()))),
                        SectionItem(label: 'Tarjetas', icon: Icons.history_edu, color: Colors.indigo,
                          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => TarjetasHistorialScreen(userId: widget.userId, userName: widget.userName)))),
                        const SectionItem(label: 'ProShop', icon: Icons.shopping_bag_outlined, color: Colors.blueGrey),
                        const SectionItem(label: 'Clases', icon: Icons.school, color: Colors.deepPurple),
                      ],
                    )));
                  }),
                  _buildMenuButton('Raquetas', Icons.sports_tennis, const Color(0xFF2A4B7C), () {
                    Navigator.push(context, MaterialPageRoute(builder: (ctx) => SectionGridScreen(
                      titulo: 'Raquetas',
                      items: [
                        SectionItem(label: 'Mis Reservas', icon: Icons.book_online, color: Colors.purple,
                          onTap: () => Navigator.push(ctx, MaterialPageRoute(builder: (_) => MisReservasCanchasScreen(userId: widget.userId, userName: widget.userName)))),
                        SectionItem(label: 'Reserva Cancha', icon: Icons.calendar_today, color: Colors.purple,
                          onTap: () => Navigator.push(ctx, MaterialPageRoute(builder: (_) => ReservaCanchasScreen(userId: widget.userId, userName: widget.userName)))),
                        const SectionItem(label: 'Clases', icon: Icons.school, color: Colors.deepPurple),
                        const SectionItem(label: 'Ranking', icon: Icons.leaderboard, color: Colors.indigo),
                      ],
                    )));
                  }),
                  _buildMenuButton('Restaurantes', Icons.restaurant, const Color(0xFF2C5545), () {
                    Navigator.push(context, MaterialPageRoute(builder: (ctx) => SectionGridScreen(
                      titulo: 'Restaurantes',
                      items: [
                        // ✨ Menús reales del backend + pedidos (delivery/pickup).
                        SectionItem(label: 'Menús y pedidos', icon: Icons.restaurant_menu, color: Colors.deepOrange,
                          onTap: () => Navigator.push(ctx, MaterialPageRoute(builder: (_) => RestaurantesListScreen(userId: widget.userId, userName: widget.userName)))),
                        SectionItem(label: 'Mis pedidos', icon: Icons.receipt_long, color: Colors.teal,
                          onTap: () => Navigator.push(ctx, MaterialPageRoute(builder: (_) => MisPedidosScreen(userId: widget.userId)))),
                        // Mulligans es el único con reserva de mesa (se conserva).
                        SectionItem(label: 'Reservar mesa (Mulligans)', icon: Icons.local_bar, color: Colors.brown,
                          onTap: () => mostrarReservaMesaMulligans(ctx)),
                      ],
                    )));
                  }),
                  _buildMenuButton('Locker', Icons.checkroom, const Color(0xFF8C7A6B), () {
                    Navigator.push(context, MaterialPageRoute(builder: (context) => const SectionGridScreen(
                      titulo: 'Locker',
                      items: [
                        SectionItem(label: 'Peluquería (Damas)', icon: Icons.content_cut, color: Colors.pink),
                        SectionItem(label: 'Masajes', icon: Icons.spa, color: Colors.teal),
                        SectionItem(label: 'Turco', icon: Icons.hot_tub, color: Colors.deepOrange),
                        SectionItem(label: 'Jacuzzi', icon: Icons.bathtub, color: Colors.blue),
                        SectionItem(label: 'Otros', icon: Icons.more_horiz, color: Colors.grey),
                      ],
                    )));
                  }),
                  // ✨ Revista: newsletter del club, embebido dentro de la app (WebView).
                  _buildMenuButton('Revista', Icons.auto_stories, const Color(0xFF2C5545), () {
                    Navigator.push(context, MaterialPageRoute(builder: (_) => const RevistaScreen()));
                  }),
                  // ✨ "Cuenta" (antes "Club"): todo lo del socio — perfil y
                  // configuración, estado de cuenta, invitados, notificaciones,
                  // solicitud de eventos privados y contactos.
                  _buildMenuButton('Cuenta', Icons.account_circle, const Color(0xFF2A4B7C), () {
                    Navigator.push(context, MaterialPageRoute(builder: (ctx) => SectionGridScreen(
                      titulo: 'Cuenta',
                      items: [
                        SectionItem(label: 'Perfil', icon: Icons.badge_outlined, color: const Color(0xFF2C5545),
                          onTap: () => Navigator.push(ctx, MaterialPageRoute(builder: (_) => MiPerfilScreen(userId: widget.userId, userName: widget.userName)))),
                        SectionItem(label: 'Estado de cuenta', icon: Icons.account_balance_wallet_outlined, color: const Color(0xFF2C5545),
                          onTap: () => Navigator.push(ctx, MaterialPageRoute(builder: (_) => ClubScreen(userId: widget.userId.toString(), userName: widget.userName, autoAbrir: 'estado_cuenta')))),
                        // ✨ Invitar Amigo como botón propio (reusa autoAbrir).
                        SectionItem(label: 'Invitados', icon: Icons.person_add_alt_1, color: const Color(0xFF2A4B7C),
                          onTap: () => Navigator.push(ctx, MaterialPageRoute(builder: (_) => ClubScreen(userId: widget.userId.toString(), userName: widget.userName, autoAbrir: 'invitar')))),
                        SectionItem(label: 'Notificaciones', icon: Icons.notifications_none, color: const Color(0xFF2A4B7C),
                          onTap: () => NotificationBellBadge.abrir(ctx)),
                        SectionItem(label: 'Solicitar evento', icon: Icons.celebration, color: const Color(0xFF2C5545),
                          onTap: () => Navigator.push(ctx, MaterialPageRoute(builder: (_) => MisSolicitudesEventosScreen(userId: widget.userId)))),
                        SectionItem(label: 'Contactos', icon: Icons.contacts, color: Colors.indigo,
                          onTap: () => Navigator.push(ctx, MaterialPageRoute(builder: (_) => const DirectorioScreen()))),
                        // ✨ Cerrar sesión (ya no en el AppBar).
                        SectionItem(label: 'Cerrar sesión', icon: Icons.logout, color: Colors.red,
                          onTap: () => Navigator.pushReplacementNamed(ctx, '/')),
                      ],
                    )));
                  }),
                ],
        ),
      ),
    );
  }
}

// ==========================================
// DIÁLOGO COMPARTIDO: MODIFICAR/RESERVAR GRUPO
// Usado desde TeeTimesScreen (Agenda) y MisReservasScreen ("Modificar").
// Tarea #37: extraído de _TeeTimesScreenState._mostrarDialogoReserva para
// poder reutilizarse en ambas pantallas.
// ==========================================
void mostrarDialogoModificarGrupo({
  required BuildContext context,
  required int userId,
  required dynamic teeTime,
  required String timeString,
  required bool amIPlaying,
  required VoidCallback onChanged,
}) {
  List<dynamic> currentPlayers = teeTime['booked_players'] ?? [];
  List<int> previousPlayerIds = currentPlayers.map<int>((p) => int.parse(p['user_id'].toString())).toList();
  List<int> selectedPlayerIds = List.from(previousPlayerIds);
  if (!selectedPlayerIds.contains(userId)) { selectedPlayerIds.add(userId); }

  // ✨ RESTAURADO (26/jun): registro manual de invitados sin cuenta (walk-in).
  // El backend (POST /book) ya soporta el array `guests` y
  // `remove_guest_booking_ids` desde antes — esto solo reconecta la parte de
  // la UI que se había perdido.
  List<dynamic> existingGuests = List.from(teeTime['booked_guests'] ?? []);
  List<int> removeGuestIds = [];
  List<Map<String, String>> nuevosInvitados = [];
  final guestNameCtrl = TextEditingController();
  final guestEmailCtrl = TextEditingController();
  bool mostrarFormInvitado = false;

  bool isHost = false;
  if (amIPlaying && currentPlayers.isNotEmpty) {
    final myData = currentPlayers.cast<dynamic>().firstWhere(
      (p) => int.tryParse(p['user_id'].toString()) == userId, orElse: () => null);
    if (myData != null) {
      final hostId = int.tryParse(myData['host_id'].toString());
      if (hostId == userId) isHost = true;
    }
  } else if (!amIPlaying) { isHost = true; }

  String searchQuery = '';
  List<dynamic> membersList = [];
  final searchController = TextEditingController();

  // Cargamos socios frescos antes de abrir el diálogo (esta función puede
  // invocarse desde pantallas que no mantienen membersList cacheado).
  http.get(Uri.parse('https://paragon-api-dev-626760352198.us-central1.run.app/members?user_id=$userId')).then((response) {
    if (response.statusCode == 200) membersList = json.decode(response.body)['data'] ?? [];
  }).catchError((_) {});

  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (BuildContext context) {
      return StatefulBuilder(
        builder: (context, setDialogState) {
          bool isBooking = false;
          const int maxJugadores = 4;
          final guestsActivos = existingGuests.where((g) => !removeGuestIds.contains(int.tryParse(g['booking_id'].toString()))).length;
          final cupoDisponible = maxJugadores - selectedPlayerIds.length - guestsActivos - nuevosInvitados.length;

          // ✨ FIX (26/jun): comparación robusta de tipos (el backend puede
          // devolver user_id como String para columnas BIGINT) — antes
          // `selectedPlayerIds.contains(m['user_id'])` con tipos distintos
          // nunca daba match y dejaba socios duplicados en la búsqueda.
          final availableMembersToSearch = membersList.where((m) => !selectedPlayerIds.contains(int.tryParse(m['user_id'].toString()))).toList();
          final filteredMembers = searchQuery.isEmpty
              ? availableMembersToSearch
              : availableMembersToSearch.where((m) => '${m['first_name']} ${m['last_name']}'.toLowerCase().contains(searchQuery.toLowerCase())).toList();

          Future<void> procesarReserva(List<int> jugadoresFinales) async {
            setDialogState(() { isBooking = true; });
            try {
              final response = await http.post(
                Uri.parse('https://paragon-api-dev-626760352198.us-central1.run.app/book'),
                headers: {'Content-Type': 'application/json'},
                body: json.encode({
                  'tee_time_id': teeTime['tee_time_id'],
                  'player_ids': jugadoresFinales,
                  'host_id': userId,
                  'previous_player_ids': previousPlayerIds,
                  'guests': nuevosInvitados,
                  'remove_guest_booking_ids': removeGuestIds,
                }),
              );
              final responseData = json.decode(response.body);
              if (responseData['success'] == true) {
                if (context.mounted) Navigator.pop(context);
                if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(responseData['message']), backgroundColor: Colors.green[700]));
                onChanged();
              } else {
                setDialogState(() { isBooking = false; });
                if (context.mounted) {
                  showDialog(
                  context: context,
                  builder: (_) => AlertDialog(
                    title: const Row(children: [Icon(Icons.warning_amber, color: Colors.orange), SizedBox(width: 8), Text('No se pudo guardar')]),
                    content: Text(responseData['error'] ?? 'Error desconocido'),
                    actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('OK'))],
                  ),
                );
                }
              }
            } catch (error) {
              setDialogState(() { isBooking = false; });
              if (context.mounted) {
                showDialog(
                context: context,
                builder: (_) => AlertDialog(
                  title: const Row(children: [Icon(Icons.wifi_off, color: Colors.red), SizedBox(width: 8), Text('Error de conexión')]),
                  content: Text('$error'),
                  actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('OK'))],
                ),
              );
              }
            }
          }

          return Container(
            height: MediaQuery.of(context).size.height * 0.92,
            decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
            padding: EdgeInsets.only(top: 24, left: 20, right: 20, bottom: MediaQuery.of(context).viewInsets.bottom + 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(isHost ? (amIPlaying ? 'Modificar Grupo' : 'Nueva Reserva') : 'Detalles de Reserva', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Color(0xFF2C5545))),
                    IconButton(icon: const Icon(Icons.close, color: Colors.grey), onPressed: () => Navigator.pop(context))
                  ],
                ),
                Text('Horario: $timeString hrs | ${teeTime['starting_tee']}', style: const TextStyle(fontSize: 16, color: Colors.grey)),
                const Divider(height: 20),

                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.only(bottom: 20),
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Mi Grupo:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: cupoDisponible > 0 ? Colors.green.shade50 : Colors.red.shade50,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: cupoDisponible > 0 ? Colors.green : Colors.red, width: 1),
                            ),
                            child: Text('${selectedPlayerIds.length + guestsActivos + nuevosInvitados.length}/$maxJugadores jugadores',
                              style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: cupoDisponible > 0 ? Colors.green.shade700 : Colors.red.shade700)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ...selectedPlayerIds.map((id) {
                        // ✨ FIX (26/jun): el nombre real ya viene en `booked_players`
                        // (currentPlayers), que carga junto con el tee time y no
                        // depende de la llamada async a /members. Antes esto buscaba
                        // SOLO en membersList (que tarda en llegar y compara tipos
                        // distintos), por eso casi siempre caía en el placeholder
                        // "Socio Invitado".
                        final playerData = currentPlayers.cast<dynamic>().firstWhere(
                          (p) => int.tryParse(p['user_id'].toString()) == id, orElse: () => null);
                        String displayName;
                        if (playerData != null) {
                          displayName = playerData['name'] ?? 'Socio';
                        } else if (id == userId) {
                          displayName = 'Yo';
                        } else {
                          final member = membersList.firstWhere(
                            (m) => int.tryParse(m['user_id'].toString()) == id, orElse: () => null);
                          displayName = member != null ? '${member['first_name']} ${member['last_name']}' : 'Nuevo jugador';
                        }
                        final isMe = id == userId;
                        return Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          decoration: BoxDecoration(color: Colors.grey.shade100, borderRadius: BorderRadius.circular(12)),
                          child: ListTile(
                            dense: true,
                            leading: Icon(isMe ? Icons.person : Icons.check_circle, color: const Color(0xFF2C5545)),
                            title: Text(displayName, style: TextStyle(fontWeight: isMe ? FontWeight.bold : FontWeight.w500, fontSize: 15)),
                            // ✨ FIX (26/jun): confirmación antes de quitar/salir — un
                            // socio se borró su propia reserva por completo porque,
                            // con el bug de nombres, no podía distinguir su fila de
                            // la de otro jugador y tocó el ícono equivocado. Ahora
                            // pregunta antes de aplicar el cambio, y usa el nombre
                            // real ya corregido en el mensaje de confirmación.
                            trailing: (isHost || isMe) ? IconButton(
                              icon: Icon(isMe ? Icons.exit_to_app : Icons.remove_circle_outline, color: Colors.red),
                              onPressed: () async {
                                final confirmar = await showDialog<bool>(
                                  context: context,
                                  builder: (_) => AlertDialog(
                                    title: const Text('¿Confirmar?'),
                                    content: Text(isMe
                                        ? '¿Seguro que quieres salir de este grupo? Se guardará al tocar "Guardar cambios".'
                                        : '¿Quitar a $displayName del grupo?'),
                                    actions: [
                                      TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancelar')),
                                      TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Sí, quitar', style: TextStyle(color: Colors.red))),
                                    ],
                                  ),
                                );
                                if (confirmar == true) setDialogState(() => selectedPlayerIds.remove(id));
                              },
                            ) : null,
                          ),
                        );
                      }),

                      // ✨ RESTAURADO: invitados sin cuenta ya guardados en esta reserva.
                      ...existingGuests.where((g) => !removeGuestIds.contains(int.tryParse(g['booking_id'].toString()))).map((g) {
                        return Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          decoration: BoxDecoration(color: Colors.orange.shade50, borderRadius: BorderRadius.circular(12)),
                          child: ListTile(
                            dense: true,
                            leading: const Icon(Icons.person_outline, color: Colors.orange),
                            title: Text('${g['name'] ?? 'Invitado'}', style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 15)),
                            subtitle: const Text('Invitado (sin cuenta)', style: TextStyle(fontSize: 11, color: Colors.orange)),
                            trailing: isHost ? IconButton(
                              icon: const Icon(Icons.remove_circle_outline, color: Colors.red),
                              onPressed: () => setDialogState(() => removeGuestIds.add(int.tryParse(g['booking_id'].toString()) ?? -1)),
                            ) : null,
                          ),
                        );
                      }),

                      // ✨ RESTAURADO: invitados nuevos que se van a crear al confirmar.
                      ...nuevosInvitados.map((g) {
                        return Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          decoration: BoxDecoration(color: Colors.orange.shade50, borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.orange.shade200, style: BorderStyle.solid)),
                          child: ListTile(
                            dense: true,
                            leading: const Icon(Icons.person_add_alt_1, color: Colors.orange),
                            title: Text(g['name'] ?? 'Invitado', style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 15)),
                            subtitle: const Text('Invitado nuevo (se guarda al confirmar)', style: TextStyle(fontSize: 11, color: Colors.orange)),
                            trailing: isHost ? IconButton(
                              icon: const Icon(Icons.remove_circle_outline, color: Colors.red),
                              onPressed: () => setDialogState(() => nuevosInvitados.remove(g)),
                            ) : null,
                          ),
                        );
                      }),

                      const SizedBox(height: 16),

                      if (isHost && cupoDisponible > 0) ...[
                        const SizedBox(height: 8),
                        const Text('Agregar jugador:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                        const SizedBox(height: 8),
                        TextField(
                          controller: searchController,
                          decoration: InputDecoration(
                            hintText: 'Buscar socio por nombre...',
                            prefixIcon: const Icon(Icons.search, color: Color(0xFF2C5545)),
                            filled: true, fillColor: Colors.grey.shade100,
                            contentPadding: const EdgeInsets.symmetric(vertical: 14),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(15), borderSide: BorderSide.none),
                          ),
                          onChanged: (value) => setDialogState(() { searchQuery = value; }),
                        ),
                        const SizedBox(height: 8),
                        if (filteredMembers.isEmpty)
                          Padding(padding: const EdgeInsets.all(12.0), child: Text(searchQuery.isEmpty ? 'No hay socios disponibles.' : 'No se encontraron socios.', textAlign: TextAlign.center, style: const TextStyle(color: Colors.grey)))
                        else
                          ...filteredMembers.take(8).map((member) => Card(
                            elevation: 0, margin: const EdgeInsets.only(bottom: 8),
                            shape: RoundedRectangleBorder(side: BorderSide(color: Colors.grey.shade300), borderRadius: BorderRadius.circular(12)),
                            child: ListTile(
                              dense: true,
                              leading: const CircleAvatar(backgroundColor: Color(0xFF2C5545), radius: 16, child: Icon(Icons.person, color: Colors.white, size: 16)),
                              title: Text('${member['first_name']} ${member['last_name']}', style: const TextStyle(fontWeight: FontWeight.bold)),
                              subtitle: member['handicap_index'] != null ? Text('HCP: ${member['handicap_index']}', style: const TextStyle(fontSize: 12)) : null,
                              trailing: ElevatedButton(
                                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2C5545), foregroundColor: Colors.white, minimumSize: const Size(80, 36), padding: const EdgeInsets.symmetric(horizontal: 12), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
                                onPressed: () => setDialogState(() {
                                  selectedPlayerIds.add(int.tryParse(member['user_id'].toString()) ?? -1);
                                  searchQuery = '';
                                  searchController.clear();
                                }),
                                child: const Text('AGREGAR', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                              ),
                            ),
                          )),

                        const SizedBox(height: 16),
                        // ✨ RESTAURADO (26/jun): registrar a alguien que NO es socio
                        // y no tiene cuenta en la app (invitado walk-in), igual que
                        // antes — el backend ya soporta esto, solo faltaba la UI.
                        if (!mostrarFormInvitado)
                          TextButton.icon(
                            onPressed: () => setDialogState(() => mostrarFormInvitado = true),
                            icon: const Icon(Icons.person_add_alt_1, color: Colors.orange),
                            label: const Text('Agregar invitado sin cuenta (escribir nombre)', style: TextStyle(color: Colors.orange, fontWeight: FontWeight.bold, fontSize: 13)),
                          )
                        else
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(color: Colors.orange.shade50, borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.orange.shade200)),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('Invitado sin cuenta', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.orange)),
                                const SizedBox(height: 8),
                                TextField(
                                  controller: guestNameCtrl,
                                  decoration: InputDecoration(hintText: 'Nombre completo *', filled: true, fillColor: Colors.white, contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10), border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none)),
                                ),
                                const SizedBox(height: 8),
                                TextField(
                                  controller: guestEmailCtrl,
                                  keyboardType: TextInputType.emailAddress,
                                  decoration: InputDecoration(hintText: 'Correo (opcional)', filled: true, fillColor: Colors.white, contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10), border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none)),
                                ),
                                const SizedBox(height: 10),
                                Row(
                                  children: [
                                    Expanded(
                                      child: TextButton(
                                        onPressed: () => setDialogState(() { mostrarFormInvitado = false; guestNameCtrl.clear(); guestEmailCtrl.clear(); }),
                                        child: const Text('Cancelar'),
                                      ),
                                    ),
                                    Expanded(
                                      child: ElevatedButton(
                                        style: ElevatedButton.styleFrom(backgroundColor: Colors.orange.shade800, foregroundColor: Colors.white),
                                        onPressed: () {
                                          final nombre = guestNameCtrl.text.trim();
                                          if (nombre.isEmpty) return;
                                          setDialogState(() {
                                            nuevosInvitados.add({'name': nombre, 'email': guestEmailCtrl.text.trim()});
                                            guestNameCtrl.clear();
                                            guestEmailCtrl.clear();
                                            mostrarFormInvitado = false;
                                          });
                                        },
                                        child: const Text('AGREGAR', style: TextStyle(fontWeight: FontWeight.bold)),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                      ] else if (isHost) ...[
                        Center(child: Container(padding: const EdgeInsets.all(16), decoration: BoxDecoration(color: Colors.orange.shade50, borderRadius: BorderRadius.circular(12)), child: const Text('Cupo máximo alcanzado (4/4)', style: TextStyle(color: Colors.orange, fontSize: 14, fontWeight: FontWeight.bold)))),
                      ]
                    ],
                  ),
                ),

                const SizedBox(height: 8),
                if (amIPlaying && isHost)
                  SizedBox(width: double.infinity, child: TextButton.icon(onPressed: isBooking ? null : () => procesarReserva(<int>[]), icon: const Icon(Icons.delete_forever, color: Colors.red), label: const Text('CANCELAR TODO EL GRUPO', style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold)))),
                if (amIPlaying && !isHost)
                  SizedBox(width: double.infinity, child: TextButton.icon(onPressed: isBooking ? null : () { selectedPlayerIds.remove(userId); procesarReserva(selectedPlayerIds); }, icon: const Icon(Icons.exit_to_app, color: Colors.red), label: const Text('SALIR DEL GRUPO', style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold)))),

                if (isHost)
                  SizedBox(
                    width: double.infinity, height: 55,
                    child: ElevatedButton(
                      onPressed: isBooking ? null : () => procesarReserva(selectedPlayerIds),
                      style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2C5545), foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15))),
                      child: isBooking ? const CircularProgressIndicator(color: Colors.white) : Text(amIPlaying ? 'GUARDAR CAMBIOS' : 'CONFIRMAR RESERVA (${selectedPlayerIds.length + guestsActivos + nuevosInvitados.length})', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold))
                    ),
                  ),
              ],
            ),
          );
        }
      );
    }
  );
}

// ==========================================
// PANTALLA: TEE TIMES (AGENDAR)
// ==========================================
class TeeTimesScreen extends StatefulWidget {
  final int clubId;
  final String clubName;
  final int userId;
  const TeeTimesScreen({super.key, required this.clubId, required this.clubName, required this.userId});
  @override
  State<TeeTimesScreen> createState() => _TeeTimesScreenState();
}
class _TeeTimesScreenState extends State<TeeTimesScreen> {
  late Future<List<dynamic>> futureTeeTimes;
  List<dynamic> membersList = []; 
  String searchQuery = '';
  late DateTime selectedDate;
  String selectedTee = 'Hoyo 1';
  
  @override
  void initState() { 
    super.initState(); 
    selectedDate = DateTime.now(); 
    _refreshData();
    _loadMembersData(); 
  }
  
  void _refreshData() {
    String dateStr = DateFormat('yyyy-MM-dd').format(selectedDate);
    setState(() { futureTeeTimes = fetchTeeTimes(dateStr); });
  }
  
  Future<List<dynamic>> fetchTeeTimes(String date) async {
    final response = await http.get(Uri.parse('https://paragon-api-dev-626760352198.us-central1.run.app/tee-times?club_id=${widget.clubId}&user_id=${widget.userId}&date=$date'));
    if (response.statusCode == 200) return json.decode(response.body)['data'];
    throw Exception('Error al cargar horarios');
  }
  
  Future<void> _loadMembersData() async {
    try {
      final response = await http.get(Uri.parse('https://paragon-api-dev-626760352198.us-central1.run.app/members?user_id=${widget.userId}'));
      if (response.statusCode == 200) setState(() { membersList = json.decode(response.body)['data']; });
    } catch (e) { debugPrint('$e'); }
  }
  
  @override
  Widget build(BuildContext context) {
    List<DateTime> weekDates = List.generate(7, (index) => DateTime.now().add(Duration(days: index)));
    return Scaffold(
      appBar: TeeClubAppBar(titulo: widget.clubName),
      backgroundColor: Colors.grey[100],
      body: Column(
        children: [
          Container(
            color: const Color(0xFF2C5545), height: 80,
            child: ListView.builder(
              scrollDirection: Axis.horizontal, itemCount: weekDates.length,
              itemBuilder: (context, index) {
                DateTime date = weekDates[index];
                bool isSelected = date.day == selectedDate.day && date.month == selectedDate.month;
                return GestureDetector(
                  onTap: () { setState(() => selectedDate = date); _refreshData(); },
                  child: Container(
                    width: 70, margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                    decoration: BoxDecoration(color: isSelected ? Colors.white : Colors.transparent, borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.white24)),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center, 
                      children: [
                        Text(DateFormat('E', 'es').format(date).toUpperCase(), style: TextStyle(color: isSelected ? const Color(0xFF2C5545) : Colors.white70, fontSize: 12, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 4),
                        Text('${date.day}', style: TextStyle(color: isSelected ? const Color(0xFF2C5545) : Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          Container(
            color: Colors.white, padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [_buildTeeButton('Hoyo 1'), _buildTeeButton('Hoyo 10')]),
          ),
          Expanded(
            child: FutureBuilder(
              future: futureTeeTimes,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
                final allTeeTimes = snapshot.data ?? [];
                final teeTimes = allTeeTimes.where((t) => t['starting_tee'] == selectedTee).toList();
                if (teeTimes.isEmpty) return const Center(child: Text("No hay horarios disponibles para esta selección.", style: TextStyle(color: Colors.grey)));
                return ListView.builder(
                  padding: const EdgeInsets.all(16), itemCount: teeTimes.length,
                  itemBuilder: (context, index) {
                    final teeTime = teeTimes[index];
                    final timeString = teeTime['slots_time']?.toString().substring(0, 5) ?? '00:00';
                    final availableSlots = teeTime['available_slots'] ?? 0;
                    final bool amIPlaying = teeTime['am_i_playing'] ?? false;
                    List<dynamic> playersRaw = teeTime['booked_players'] ?? [];
                    
                    // Determinar si el tee time ya pasó
                    final now = DateTime.now();
                    final timeParts = timeString.split(':');
                    final teeDateTime = DateTime(
                      selectedDate.year, selectedDate.month, selectedDate.day,
                      int.parse(timeParts[0]), int.parse(timeParts[1]),
                    );
                    final bool isPast = teeDateTime.isBefore(now);

                    Color bgColor;
                    Color textColor;
                    if (isPast) { bgColor = Colors.grey.shade100; textColor = Colors.grey.shade400; }
                    else if (availableSlots == 4) { bgColor = Colors.green.shade50; textColor = Colors.green.shade800; }
                    else if (availableSlots > 0) { bgColor = Colors.amber.shade50; textColor = Colors.amber.shade900; }
                    else { bgColor = Colors.red.shade50; textColor = Colors.red.shade800; }

                    return Card(
                      margin: const EdgeInsets.only(bottom: 12), color: bgColor, elevation: 0,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: textColor.withValues(alpha: 0.4), width: 1.5)),
                      child: Padding(
                        padding: const EdgeInsets.all(12.0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Row(
                                  children: [
                                    Text('$timeString hrs', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: textColor)),
                                    if (amIPlaying && !isPast)
                                      Padding(padding: const EdgeInsets.only(left: 12), child: Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2), decoration: BoxDecoration(color: const Color(0xFF2C5545), borderRadius: BorderRadius.circular(6)), child: const Text('MI JUEGO', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold))))
                                  ]
                                ),
                                ElevatedButton(
                                  onPressed: isPast ? null : ((availableSlots > 0 || amIPlaying) ? () => mostrarDialogoModificarGrupo(context: context, userId: widget.userId, teeTime: teeTime, timeString: timeString, amIPlaying: amIPlaying, onChanged: _refreshData) : null),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: isPast ? Colors.grey.shade300 : ((availableSlots == 0 && !amIPlaying) ? Colors.grey : const Color(0xFF2C5545)),
                                    foregroundColor: isPast ? Colors.grey.shade500 : Colors.white,
                                    padding: const EdgeInsets.symmetric(horizontal: 16),
                                  ),
                                  child: Text(isPast ? 'PASADO' : (amIPlaying ? 'MODIFICAR' : (availableSlots == 0 ? 'LLENO' : 'RESERVAR')))
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Row(children: [Icon(Icons.group, size: 16, color: textColor), const SizedBox(width: 4), Text('Disponibles: $availableSlots', style: TextStyle(color: textColor, fontWeight: FontWeight.bold))]),
                            if (playersRaw.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 8.0),
                                child: Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  children: playersRaw.map<Widget>((p) {
                                    final String? fotoUrl = p['photo_url'] as String?;
                                    final bool pendiente = p['status'] == 'pending';
                                    return Container(
                                      padding: const EdgeInsets.only(left: 2, right: 8, top: 2, bottom: 2),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(20),
                                        border: Border.all(color: (isPast ? Colors.grey.shade300 : textColor).withValues(alpha: 0.4)),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          // ✨ INYECTADO: foto de perfil del jugador, mismo
                                          // patrón que en el leaderboard (CircleAvatar +
                                          // NetworkImage(photo_url), fallback a ícono).
                                          CircleAvatar(
                                            radius: 11,
                                            backgroundColor: Colors.grey.shade200,
                                            backgroundImage: (fotoUrl != null && fotoUrl.isNotEmpty) ? NetworkImage(fotoUrl) : null,
                                            child: (fotoUrl == null || fotoUrl.isEmpty) ? const Icon(Icons.person, size: 12, color: Colors.grey) : null,
                                          ),
                                          const SizedBox(width: 6),
                                          Text(
                                            '${p['name'] ?? 'Jugador'} ${pendiente ? '🕒' : '✅'}',
                                            style: TextStyle(
                                              color: isPast ? Colors.grey.shade400 : Colors.black87,
                                              fontSize: 13,
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                        ],
                                      ),
                                    );
                                  }).toList(),
                                ),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
  Widget _buildTeeButton(String teeName) {
    bool isSelected = selectedTee == teeName;
    return GestureDetector(
      onTap: () => setState(() => selectedTee = teeName),
      child: Container(padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 10), decoration: BoxDecoration(color: isSelected ? const Color(0xFF2C5545) : Colors.grey[200], borderRadius: BorderRadius.circular(20)), child: Text(teeName, style: TextStyle(color: isSelected ? Colors.white : Colors.grey[800], fontWeight: FontWeight.bold))),
    );
  }
}

// ==========================================
// PANTALLA: MIS RESERVAS
// ==========================================
class MisReservasScreen extends StatefulWidget {
  final int userId;
  final String userName;
  const MisReservasScreen({super.key, required this.userId, required this.userName});
  @override
  State<MisReservasScreen> createState() => _MisReservasScreenState();
}
// Datos de tees de El Encanto Country Club
const Map<String, Map<String, dynamic>> kTeesElEncanto = {
  'Doradas': {'color': Color(0xFFFFD700), 'rating': 75.4, 'slope': 141, 'par': 72},
  'Negras':  {'color': Color(0xFF212121), 'rating': 73.1, 'slope': 137, 'par': 72},
  'Azules':  {'color': Color(0xFF1565C0), 'rating': 70.9, 'slope': 132, 'par': 72},
  'Blancas': {'color': Color(0xFFFFFFFF), 'rating': 67.8, 'slope': 126, 'par': 72},
  'Grises':  {'color': Color(0xFF9E9E9E), 'rating': 65.9, 'slope': 123, 'par': 72},
  'Verdes':  {'color': Color(0xFF2E7D32), 'rating': 64.6, 'slope': 122, 'par': 72},
};

// Yardajes por hoyo de El Encanto Country Club
// Extraídos de la tarjeta oficial tether
const Map<int, Map<String, int>> kYardasElEncanto = {
  1:  {'Doradas': 440, 'Negras': 412, 'Azules': 371, 'Blancas': 328, 'Grises': 303, 'Verdes': 303},
  2:  {'Doradas': 287, 'Negras': 266, 'Azules': 249, 'Blancas': 215, 'Grises': 215, 'Verdes': 190},
  3:  {'Doradas': 212, 'Negras': 193, 'Azules': 180, 'Blancas': 167, 'Grises': 99,  'Verdes': 99},
  4:  {'Doradas': 606, 'Negras': 592, 'Azules': 534, 'Blancas': 468, 'Grises': 468, 'Verdes': 425},
  5:  {'Doradas': 213, 'Negras': 184, 'Azules': 142, 'Blancas': 125, 'Grises': 125, 'Verdes': 107},
  6:  {'Doradas': 368, 'Negras': 354, 'Azules': 342, 'Blancas': 271, 'Grises': 245, 'Verdes': 245},
  7:  {'Doradas': 637, 'Negras': 604, 'Azules': 572, 'Blancas': 519, 'Grises': 484, 'Verdes': 484},
  8:  {'Doradas': 350, 'Negras': 326, 'Azules': 302, 'Blancas': 284, 'Grises': 284, 'Verdes': 214},
  9:  {'Doradas': 387, 'Negras': 377, 'Azules': 337, 'Blancas': 313, 'Grises': 271, 'Verdes': 271},
  10: {'Doradas': 453, 'Negras': 370, 'Azules': 367, 'Blancas': 350, 'Grises': 320, 'Verdes': 320},
  11: {'Doradas': 515, 'Negras': 483, 'Azules': 456, 'Blancas': 422, 'Grises': 394, 'Verdes': 394},
  12: {'Doradas': 331, 'Negras': 316, 'Azules': 305, 'Blancas': 283, 'Grises': 217, 'Verdes': 217},
  13: {'Doradas': 568, 'Negras': 504, 'Azules': 507, 'Blancas': 447, 'Grises': 427, 'Verdes': 427},
  14: {'Doradas': 122, 'Negras': 122, 'Azules': 110, 'Blancas': 100, 'Grises': 100, 'Verdes': 79},
  15: {'Doradas': 470, 'Negras': 459, 'Azules': 429, 'Blancas': 361, 'Grises': 361, 'Verdes': 307},
  16: {'Doradas': 155, 'Negras': 140, 'Azules': 125, 'Blancas': 100, 'Grises': 100, 'Verdes': 79},
  17: {'Doradas': 480, 'Negras': 456, 'Azules': 465, 'Blancas': 430, 'Grises': 290, 'Verdes': 200},
  18: {'Doradas': 480, 'Negras': 430, 'Azules': 406, 'Blancas': 360, 'Grises': 307, 'Verdes': 307},
};

// Persistencia de tee por jugador durante la sesión (clave: "teeTimeId_userId")
final Map<String, String> _globalTeesPartida = {};

int calcularCourseHcp(double handicapIndex, String tee) {
  final data = kTeesElEncanto[tee] ?? kTeesElEncanto['Blancas']!;
  final slope  = (data['slope']  as int).toDouble();
  final rating = data['rating']  as double;
  final par    = (data['par']    as int).toDouble();
  return (handicapIndex * (slope / 113) + (rating - par)).truncate();
}

class _MisReservasScreenState extends State<MisReservasScreen> {
  bool isLoading = true;
  List<dynamic> pendingInvitations = [];
  List<dynamic> confirmedBookings = [];
  final Map<int, String> _teeSeleccionado = {}; // tee_time_id -> nombre del tee
  Map<String, dynamic>? _condiciones; // condiciones de cancha publicadas por el proshop
  @override
  void initState() { super.initState(); _fetchMyBookings(); _fetchCondiciones(); }

  Future<void> _fetchCondiciones() async {
    try {
      final res = await http
          .get(Uri.parse('https://paragon-api-dev-626760352198.us-central1.run.app/club-conditions?club_id=1'))
          .timeout(const Duration(seconds: 8));
      final data = json.decode(res.body);
      if (res.statusCode == 200 && data['success'] == true && mounted) {
        setState(() => _condiciones = Map<String, dynamic>.from(data['data'] ?? {}));
      }
    } catch (_) {}
  }

  String _teeInfoTxt(String tee) {
    final d = kTeesElEncanto[tee] ?? kTeesElEncanto['Blancas']!;
    return 'Par ${d['par']} · Rating ${d['rating']} · Slope ${d['slope']}';
  }

  // Bloque compacto con las condiciones de cancha del día (proshop).
  Widget _bloqueCondiciones() {
    final c = _condiciones;
    if (c == null) return const SizedBox.shrink();
    final bandera = (c['banderas'] as num?)?.toInt() ?? 1;
    final banderaTxt = {1: 'Banderas normales', 2: 'Banderas: precaución', 3: 'Cancha cerrada'}[bandera] ?? 'Banderas normales';
    final banderaColor = {1: Colors.green, 2: Colors.orange, 3: Colors.red}[bandera] ?? Colors.green;
    final greens = (c['velocidad_greens'] ?? '').toString().trim();
    final carritos = (c['condiciones_carritos'] ?? '').toString().trim();
    final nota = (c['nota'] ?? '').toString().trim();
    Widget item(IconData ic, String txt, Color col) => Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(ic, size: 15, color: col),
          const SizedBox(width: 4),
          Text(txt, style: const TextStyle(fontSize: 12)),
        ]);
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: const Color(0xFFF1F5F0), borderRadius: BorderRadius.circular(12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Información de la cancha', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF2C5545), letterSpacing: 0.5)),
          const SizedBox(height: 8),
          Wrap(spacing: 16, runSpacing: 8, children: [
            item(Icons.flag, banderaTxt, banderaColor),
            if (greens.isNotEmpty) item(Icons.speed, 'Greens: $greens', Colors.teal),
            if (carritos.isNotEmpty) item(Icons.directions_car, carritos, Colors.blueGrey),
          ]),
          if (nota.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(nota, style: TextStyle(fontSize: 12, color: Colors.grey.shade700, fontStyle: FontStyle.italic)),
            ),
        ],
      ),
    );
  }
  Future<void> _fetchMyBookings() async {
    setState(() => isLoading = true);
    try {
      final response = await http.get(Uri.parse('https://paragon-api-dev-626760352198.us-central1.run.app/my-bookings?user_id=${widget.userId}'));
      final data = json.decode(response.body);
      if (response.statusCode == 200 && data['success'] == true) {
        if (mounted) { setState(() { pendingInvitations = data['pending'] ?? []; confirmedBookings = data['confirmed'] ?? []; isLoading = false; }); }
      } else { if (mounted) { setState(() => isLoading = false); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error del Servidor: ${data['error']}'), backgroundColor: Colors.red[800])); } }
    } catch (e) { if (mounted) { setState(() => isLoading = false); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error de conexión: $e'), backgroundColor: Colors.red[800])); } }
  }
  Future<void> _respondToInvitation(int teeTimeId, String action) async {
    try {
      final response = await http.post(Uri.parse('https://paragon-api-dev-626760352198.us-central1.run.app/invitations/respond'), headers: {'Content-Type': 'application/json'}, body: json.encode({'tee_time_id': teeTimeId, 'user_id': widget.userId, 'action': action}));
      final data = json.decode(response.body);
      if (mounted) { ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(data['message'] ?? (action == 'accept' ? 'Aceptado' : 'Rechazado')), backgroundColor: action == 'accept' ? Colors.green[700] : Colors.red[700], behavior: SnackBarBehavior.floating)); }
      _fetchMyBookings();
    } catch (e) { debugPrint('$e'); }
  }

  // ✨ RESTAURADO: "Descartar" una reserva que al final no se pudo jugar
  // (DELETE /my-bookings/:bookingId). El backend ya bloquea borrar tarjetas
  // ya firmadas, así que solo se puede descartar mientras siga pendiente.
  // Tarea #38: botón "Modificar" en la tarjeta de reserva confirmada.
  // Mis Reservas solo tiene tee_time_id (no booked_players/starting_tee),
  // así que primero pedimos el roster completo del horario (tarea #36:
  // GET /tee-times/:id) y luego abrimos el mismo diálogo compartido que
  // usa la Agenda de TeeTimes (tarea #37).
  Future<void> _abrirModificarGrupo(int teeTimeId, String timeString) async {
    try {
      final res = await http.get(Uri.parse('https://paragon-api-dev-626760352198.us-central1.run.app/tee-times/$teeTimeId?user_id=${widget.userId}'));
      final data = json.decode(res.body);
      if (data['success'] != true || data['data'] == null) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(data['error'] ?? 'No se pudo cargar el horario.'), backgroundColor: Colors.red[800]));
        return;
      }
      final teeTime = data['data'];
      final bool amIPlaying = teeTime['am_i_playing'] ?? true;
      if (mounted) {
        mostrarDialogoModificarGrupo(
          context: context,
          userId: widget.userId,
          teeTime: teeTime,
          timeString: timeString,
          amIPlaying: amIPlaying,
          onChanged: _fetchMyBookings,
        );
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error de conexión: $e'), backgroundColor: Colors.red[800]));
    }
  }

  Future<void> _confirmarDescartarReserva(int bookingId) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('¿Descartar esta reserva?'),
        content: const Text('Se eliminará de Mis Reservas porque no se pudo jugar. Esta acción no se puede deshacer.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('DESCARTAR', style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold))),
        ],
      ),
    );
    if (confirmar != true) return;
    try {
      final res = await http.delete(Uri.parse('https://paragon-api-dev-626760352198.us-central1.run.app/my-bookings/$bookingId?user_id=${widget.userId}'));
      final data = json.decode(res.body);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(data['message'] ?? data['error'] ?? 'Listo'),
          backgroundColor: data['success'] == true ? Colors.green[700] : Colors.red[800],
        ));
      }
      if (data['success'] == true) _fetchMyBookings();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error de conexión: $e'), backgroundColor: Colors.red[800]));
    }
  }
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: TeeClubAppBar(
        titulo: 'Mis Reservas',
        botonesExtra: [IconButton(icon: const Icon(Icons.exit_to_app), onPressed: () => Navigator.pushReplacementNamed(context, '/'))],
      ),
      body: RefreshIndicator(
        onRefresh: _fetchMyBookings,
        child: isLoading ? const Center(child: CircularProgressIndicator()) : ListView(
                physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(16.0),
                children: [
                  if (pendingInvitations.isNotEmpty) ...[
                    const Text('Invitaciones Pendientes', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.orange)),
                    const SizedBox(height: 12),
                    ListView.builder(
                      shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), itemCount: pendingInvitations.length,
                      itemBuilder: (context, index) {
                        final invite = pendingInvitations[index]; final time = invite['slots_time']?.toString().substring(0, 5) ?? '';
                        return Card(
                          color: Colors.orange[50], margin: const EdgeInsets.only(bottom: 12),
                          child: Padding(
                            padding: const EdgeInsets.all(16.0),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Hola ${widget.userName}, ${invite['host_name']} te invitó a jugar el día ${invite['slots_date'].toString().substring(0,10)} a las $time hrs en ${invite['club_name']}. ¿Aceptas la invitación?', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500, height: 1.4)),
                                const SizedBox(height: 16),
                                Row(children: [Expanded(child: OutlinedButton(onPressed: () => _respondToInvitation(invite['tee_time_id'], 'reject'), style: OutlinedButton.styleFrom(side: const BorderSide(color: Colors.red)), child: const Text('NO, RECHAZAR', style: TextStyle(color: Colors.red)))), const SizedBox(width: 12), Expanded(child: ElevatedButton(onPressed: () => _respondToInvitation(invite['tee_time_id'], 'accept'), style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2C5545), foregroundColor: Colors.white), child: const Text('SÍ, ASISTIR')))])
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                  const SizedBox(height: 16),
                  const Text('Mis Próximos Juegos', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF2C5545))),
                  const SizedBox(height: 12),
                  if (confirmedBookings.isEmpty) const Center(child: Padding(padding: EdgeInsets.all(32.0), child: Text('No tienes juegos programados.')))
                  else ListView.builder(
                    shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), itemCount: confirmedBookings.length,
                    itemBuilder: (context, index) {
                      final b = confirmedBookings[index];
                      final timeString = b['slots_time'].toString().substring(0, 5);
                      final teeTimeId = b['tee_time_id'] as int;
                      final esTorneo = b['is_tournament'] == true;
                      // Tee: si el proshop ya lo confirmó, se usa ese (solo lectura);
                      // si no, el socio lo elige.
                      final teeConfirmado = (b['confirmed_tee']?.toString().isNotEmpty == true) ? b['confirmed_tee'].toString() : null;
                      final teeActual = teeConfirmado ?? _teeSeleccionado[teeTimeId] ?? 'Blancas';
                      return Card(
                        margin: const EdgeInsets.only(bottom: 12), elevation: 2, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        child: Column(
                          children: [
                            ListTile(
                              leading: const Icon(Icons.check_circle, color: Color(0xFF2C5545)),
                              title: Text(b['club_name']?.toString() ?? 'El Encanto', style: const TextStyle(fontWeight: FontWeight.bold)),
                              subtitle: Text('${b['slots_date'].toString().substring(0, 10)} • $timeString hrs'),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    icon: const Icon(Icons.edit_outlined, color: Color(0xFF2C5545)),
                                    tooltip: 'Modificar grupo',
                                    onPressed: () => _abrirModificarGrupo(teeTimeId, timeString),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.delete_outline, color: Colors.red),
                                    tooltip: 'Descartar reserva',
                                    onPressed: () => _confirmarDescartarReserva(b['booking_id'] as int),
                                  ),
                                ],
                              ),
                            ),
                            // ✨ Información de la cancha (condiciones publicadas por el proshop).
                            _bloqueCondiciones(),
                            // Tee de salida: si el proshop ya lo confirmó, solo se muestra;
                            // si no, el socio lo elige (compacto).
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                              child: teeConfirmado != null
                                  ? Row(children: [
                                      Container(width: 12, height: 12, decoration: BoxDecoration(color: (kTeesElEncanto[teeActual]?['color'] as Color?) ?? Colors.grey, shape: BoxShape.circle, border: Border.all(color: Colors.grey.shade400, width: 0.5))),
                                      const SizedBox(width: 8),
                                      Text('Tee $teeActual', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                                      const SizedBox(width: 8),
                                      Expanded(child: Text(_teeInfoTxt(teeActual), style: const TextStyle(fontSize: 11, color: Colors.grey))),
                                    ])
                                  : Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        const Text('Elige tu tee de salida', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.grey)),
                                        const SizedBox(height: 6),
                                        Wrap(
                                          spacing: 6, runSpacing: 6,
                                          children: kTeesElEncanto.entries.map((entry) {
                                            final nombre = entry.key;
                                            final data = entry.value;
                                            final sel = teeActual == nombre;
                                            return GestureDetector(
                                              onTap: () => setState(() => _teeSeleccionado[teeTimeId] = nombre),
                                              child: Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                                decoration: BoxDecoration(
                                                  color: sel ? const Color(0xFF2C5545).withValues(alpha: 0.1) : Colors.transparent,
                                                  border: Border.all(color: sel ? const Color(0xFF2C5545) : Colors.grey.shade300),
                                                  borderRadius: BorderRadius.circular(16),
                                                ),
                                                child: Row(mainAxisSize: MainAxisSize.min, children: [
                                                  Container(width: 9, height: 9, decoration: BoxDecoration(color: data['color'] as Color, shape: BoxShape.circle, border: Border.all(color: Colors.grey.shade400, width: 0.5))),
                                                  const SizedBox(width: 5),
                                                  Text(nombre, style: TextStyle(fontSize: 11, fontWeight: sel ? FontWeight.bold : FontWeight.normal, color: sel ? const Color(0xFF2C5545) : Colors.black87)),
                                                ]),
                                              ),
                                            );
                                          }).toList(),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(_teeInfoTxt(teeActual), style: const TextStyle(fontSize: 11, color: Colors.grey)),
                                      ],
                                    ),
                            ),
                            const Divider(height: 1, indent: 16, endIndent: 16),
                            Padding(
                              padding: const EdgeInsets.only(left: 16, right: 16, bottom: 16, top: 12),
                              child: SizedBox(width: double.infinity, child: ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(backgroundColor: Colors.blue[800], foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 12), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
                                icon: const Icon(Icons.edit_document),
                                label: const Text('ABRIR TARJETA DE SCORE', style: TextStyle(fontWeight: FontWeight.bold, letterSpacing: 1)),
                                onPressed: () { Navigator.push(context, MaterialPageRoute(builder: (context) => ScorecardScreen(teeTimeId: teeTimeId, currentUserId: widget.userId, timeString: timeString, modoTorneo: esTorneo, teeSeleccionado: teeActual))); },
                              )),
                            ),
                          ],
                        )
                      );
                    },
                  )
                ],
              ),
      ),
    );
  }
}

// ==========================================
// SERVICIO DE CLIMA
// ==========================================
class WeatherService {
  Future<Map<String, dynamic>?> getGolfWeather() async {
    final url = Uri.parse('https://api.open-meteo.com/v1/forecast?latitude=13.67&longitude=-89.28&current_weather=true');
    try {
      final response = await http.get(url);
      if (response.statusCode == 200) {
        final data = json.decode(response.body); final current = data['current_weather'];
        return { 'temp': (current['temperature'] as num).round(), 'wind_speed': current['windspeed'], 'wind_direction': _getWindDirection((current['winddirection'] as num).toDouble()), 'icon': _getWeatherIcon((current['weathercode'] as num).toInt()) };
      }
    } catch (e) { debugPrint("Error clima: $e"); }
    return null;
  }
  String _getWindDirection(double degrees) {
    if (degrees >= 337.5 || degrees < 22.5) return 'N ⬆️'; if (degrees >= 22.5 && degrees < 67.5) return 'NE ↗️'; if (degrees >= 67.5 && degrees < 112.5) return 'E ➡️'; if (degrees >= 112.5 && degrees < 157.5) return 'SE ↘️'; if (degrees >= 157.5 && degrees < 202.5) return 'S ⬇️'; if (degrees >= 202.5 && degrees < 247.5) return 'SO ↙️'; if (degrees >= 247.5 && degrees < 292.5) return 'O ⬅️'; if (degrees >= 292.5 && degrees < 337.5) return 'NO ↖️'; return '';
  }
  String _getWeatherIcon(int code) {
    if (code == 0) return "☀️"; if (code >= 1 && code <= 3) return "⛅"; if (code >= 45 && code <= 48) return "🌫️"; if (code >= 51 && code <= 67) return "🌧️"; if (code >= 71) return "⛈️"; return "🌤️";
  }
}

// ==========================================
// PANTALLA: SCORECARD INTERACTIVA
// ==========================================
class ScorecardScreen extends StatefulWidget {
  final int teeTimeId;
  final int currentUserId;
  final String timeString;
  final bool modoTorneo;
  final String teeSeleccionado;
  // Tarjetas Historial abre rondas ya firmadas en este modo: deshabilita
  // firma, captura de golpes y cambio de tee. Solo permite consultar.
  final bool soloLectura;

  const ScorecardScreen({
    super.key,
    required this.teeTimeId,
    required this.currentUserId,
    required this.timeString,
    this.modoTorneo = false,
    this.teeSeleccionado = 'Blancas',
    this.soloLectura = false,
  });

  @override
  State<ScorecardScreen> createState() => _ScorecardScreenState();
}

class _ScorecardScreenState extends State<ScorecardScreen> {
  bool isLoading = true;
  String courseName = '';
  List<dynamic> playersData = [];
  Timer? _refreshTimer;
  Future<Map<String, dynamic>?>? _weatherFuture;
  final Map<int, dynamic> _topografiaCancha = {};
  bool _teeConfirmacionMostrada = false; // para no mostrar el diálogo más de una vez
  bool _gpsAutoAbierto = false; // ✨ al entrar al partido se salta una sola vez al GPS

  // ✨ Estado de rechazo de la tarjeta (ver POST /scores/rechazar) — si no es
  // null, alguien del grupo marcó un error y el Proshop debe corregir antes
  // de que se pueda volver a firmar.
  String? _rechazadaAt;
  String? _rechazoMotivo;
  String? _closedAt; // ronda cerrada → partido finalizado (aunque falte firma)

  // ✨ LA COLA DE GOLPES PENDIENTES DE ENVÍO
  final List<Map<String, dynamic>> _golpesPendientes = [];

  @override
  void initState() {
    super.initState();
    _weatherFuture = WeatherService().getGolfWeather();
    _fetchScorecard();
    _fetchTopografia();
    // Actualizamos la tabla de los demás cada 15 segs
    _refreshTimer = Timer.periodic(const Duration(seconds: 15), (timer) { _fetchScorecard(isSilent: true); });
    // Mantener la pantalla encendida durante la ronda (no aplica en solo lectura)
    if (!widget.soloLectura) WakelockPlus.enable();
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    if (!widget.soloLectura) WakelockPlus.disable();
    super.dispose();
  }

  Future<void> _fetchTopografia() async {
    try {
      final response = await http.get(Uri.parse('https://paragon-api-dev-626760352198.us-central1.run.app/topografia?course_id=1'));
      final data = json.decode(response.body);
      if (data['success']) {
        setState(() {
          for (var hole in data['data']) {
            // ✨ LA CORRECCIÓN: Forzamos a que el número de hoyo sea un Entero sí o sí
            int holeNum = int.parse(hole['hole_number'].toString());
            _topografiaCancha[holeNum] = hole;
          }
        });
        _maybeAutoAbrirGps(); // ✨ por si la topografía llega después de la tarjeta
      }
    } catch (e) {
      debugPrint("Error cargando topografía: $e");
    }
  }

  // ✨ Al entrar al partido saltamos automáticamente al GPS (Opción A): la
  // tarjeta queda cargada por detrás y el botón "Ver tarjeta" del GPS regresa
  // a ella; desde la tarjeta, el ícono GPS de cada hoyo vuelve al mapa. Se
  // dispara UNA sola vez, solo en ronda en vivo y cuando ya hay datos.
  void _maybeAutoAbrirGps() {
    if (_gpsAutoAbierto || widget.soloLectura) return;
    if (playersData.isEmpty || _topografiaCancha.isEmpty) return;
    _gpsAutoAbierto = true;

    // Hoyo destino: primer hoyo sin anotar del usuario; si no, el 1.
    int hole = 1;
    dynamic yo;
    try {
      yo = playersData.cast<dynamic>().firstWhere(
        (p) => (p['user_id'] as num?)?.toInt() == widget.currentUserId,
        orElse: () => null,
      );
      if (yo != null) {
        final holes = (yo['holes'] as List?) ?? [];
        final pend = holes.cast<Map>().firstWhere(
          (h) => h['strokes'] == null,
          orElse: () => const {},
        );
        if (pend['hole'] != null) hole = (pend['hole'] as num).toInt();
      }
    } catch (_) {}

    final holeData = _topografiaCancha[hole] ??
        {'hole_number': hole, 'green_lat': 13.6215, 'green_lng': -89.2842};
    final yaFirmo = yo != null && yo['signed_at'] != null;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Navigator.push(context, MaterialPageRoute(
        builder: (context) => HoleGpsScreen(
          holeNumber: hole,
          holeData: holeData,
          topografiaCancha: _topografiaCancha,
          playersData: playersData,
          totalHoyos: 18,
          tarjetaYaFirmada: yaFirmo,
          onGuardarGolpe: _guardarGolpeOptimista,
          teeTimeId: widget.teeTimeId,
          currentUserId: widget.currentUserId,
        ),
      ));
    });
  }


  Future<void> _fetchScorecard({bool isSilent = false}) async {
    if (!isSilent) setState(() => isLoading = true);
    try {
      final response = await http.get(Uri.parse('https://paragon-api-dev-626760352198.us-central1.run.app/scores/card?tee_time_id=${widget.teeTimeId}'));
      final data = json.decode(response.body);
      if (data['success']) {
        if (mounted) {
          setState(() {
            courseName = data['course_name'];
            playersData = data['data'];
            _rechazadaAt = data['rechazada_at']?.toString();
            _rechazoMotivo = data['rechazo_motivo']?.toString();
            _closedAt = data['closed_at']?.toString();
            isLoading = false;
            // Restaurar tees: confirmed_tee (backend) tiene prioridad
            for (final p in playersData) {
              final uid = (p['user_id'] as num?)?.toInt() ?? 0;
              if (p['confirmed_tee'] != null) {
                _teePorJugador[uid] = p['confirmed_tee'];
                _teesConfirmados.add(uid);
              } else {
                // Si no confirmado, restaurar desde el mapa global de sesión
                final key = '${widget.teeTimeId}_$uid';
                if (_globalTeesPartida.containsKey(key)) {
                  _teePorJugador[uid] = _globalTeesPartida[key]!;
                }
              }
            }
          });
          _maybeAutoAbrirGps(); // ✨ al entrar al partido, saltar al GPS (una vez)
          // Auto-confirmar el tee que el jugador ya eligió en la pantalla anterior
          // (Mis Reservas), sin volver a preguntarlo dentro de la tarjeta.
          if (!isSilent && !_teeConfirmacionMostrada) {
            _teeConfirmacionMostrada = true;
            final currentPlayer = playersData.cast<dynamic>().firstWhere(
              (p) => (p['user_id'] as num?)?.toInt() == widget.currentUserId,
              orElse: () => null,
            );
            if (currentPlayer != null && currentPlayer['confirmed_tee'] == null) {
              final uid = (currentPlayer['user_id'] as num?)?.toInt() ?? 0;
              final teeAuto = widget.teeSeleccionado;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (!mounted) return;
                setState(() {
                  _teePorJugador[uid] = teeAuto;
                  _globalTeesPartida['${widget.teeTimeId}_$uid'] = teeAuto;
                  _teesConfirmados.add(uid);
                });
                _confirmarTeeEnBackend(uid, teeAuto);
              });
            }
          }
        }
      }
    } catch (e) { debugPrint("Error cargando tarjeta: $e"); }
  }

  Future<void> _confirmarTeeEnBackend(int uid, String tee) async {
    try {
      await http.post(
        Uri.parse('https://paragon-api-dev-626760352198.us-central1.run.app/scores/confirm-tee'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({'tee_time_id': widget.teeTimeId, 'user_id': uid, 'tee': tee}),
      );
    } catch (e) { debugPrint('Error confirmando tee: $e'); }
  }

  void _mostrarDialogoConfirmarTee(dynamic player) {
    final uid = (player['user_id'] as num?)?.toInt() ?? 0;
    String teeSeleccionado = _teePorJugador[uid] ?? 'Blancas';
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: const Column(
            children: [
              Text('⛳ Confirma tu tee de salida', textAlign: TextAlign.center,
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
              SizedBox(height: 4),
              Text('Este tee quedará bloqueado para la ronda.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: Colors.grey, fontWeight: FontWeight.normal)),
            ],
          ),
          content: Wrap(
            spacing: 16, runSpacing: 12, alignment: WrapAlignment.center,
            children: kTeesElEncanto.entries.map((entry) {
              final nombre = entry.key;
              final color = entry.value['color'] as Color;
              final seleccionado = teeSeleccionado == nombre;
              final hi = player['handicap_index'] != null ? (player['handicap_index'] as num).toDouble() : 0.0;
              final hcp = calcularCourseHcp(hi, nombre);
              return GestureDetector(
                onTap: () => setDialogState(() => teeSeleccionado = nombre),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      width: seleccionado ? 48 : 38, height: seleccionado ? 48 : 38,
                      decoration: BoxDecoration(
                        color: color, shape: BoxShape.circle,
                        border: Border.all(
                          color: seleccionado ? const Color(0xFF2C5545) : Colors.grey.shade300,
                          width: seleccionado ? 3 : 1.5),
                        boxShadow: seleccionado ? [BoxShadow(color: color.withValues(alpha: 0.5), blurRadius: 8)] : [],
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(nombre, style: TextStyle(fontSize: 10,
                        fontWeight: seleccionado ? FontWeight.bold : FontWeight.normal,
                        color: seleccionado ? const Color(0xFF2C5545) : Colors.grey)),
                    Text('Hcp $hcp', style: TextStyle(fontSize: 9,
                        color: seleccionado ? const Color(0xFF2C5545) : Colors.grey)),
                  ],
                ),
              );
            }).toList(),
          ),
          actions: [
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                icon: const Icon(Icons.lock, size: 16),
                label: const Text('CONFIRMAR TEE'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF2C5545), foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: () async {
                  Navigator.pop(ctx);
                  setState(() {
                    _teePorJugador[uid] = teeSeleccionado;
                    _globalTeesPartida['${widget.teeTimeId}_$uid'] = teeSeleccionado;
                    _teesConfirmados.add(uid);
                  });
                  await _confirmarTeeEnBackend(uid, teeSeleccionado);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ✨ SISTEMA OPTIMISTA: Anota de inmediato y sincroniza sin bloquear la app
  void _guardarGolpeOptimista(dynamic player, dynamic holeData, int? strokes) {
    // 1. Actualización instantánea en tu pantalla
    setState(() {
      holeData['strokes'] = strokes;
    });

    // 2. Disparar el envío por detrás (silenciosamente)
    _sincronizarGolpeBackground(player['booking_id'], holeData['hole'], strokes ?? 0);
  }

  Future<void> _sincronizarGolpeBackground(int bookingId, int holeNumber, int strokes) async {
    try {
      final url = Uri.parse('https://paragon-api-dev-626760352198.us-central1.run.app/scores/save');
      // No bloqueamos con 'await' pesados, usamos un timeout para no colgar el hilo
      final response = await http.post(
        url, 
        headers: {'Content-Type': 'application/json'}, 
        body: json.encode({'booking_id': bookingId, 'hole_number': holeNumber, 'strokes': strokes})
      ).timeout(const Duration(seconds: 4));

      if (response.statusCode == 200) {
        _reintentarPendientes(); // Si hubo éxito, enviamos los que estaban atorados
      } else {
        _guardarEnPendientes(bookingId, holeNumber, strokes);
      }
    } catch (e) {
      // Se perdió la señal en el campo, lo guardamos para después
      _guardarEnPendientes(bookingId, holeNumber, strokes);
    }
  }

  void _guardarEnPendientes(int bookingId, int holeNumber, int strokes) {
    _golpesPendientes.add({'booking_id': bookingId, 'hole_number': holeNumber, 'strokes': strokes});
  }

  void _reintentarPendientes() {
    if (_golpesPendientes.isEmpty) return;
    final pendientes = List<Map<String, dynamic>>.from(_golpesPendientes);
    _golpesPendientes.clear();
    for (var p in pendientes) {
      _sincronizarGolpeBackground(p['booking_id'], p['hole_number'], p['strokes']);
    }
  }

  // ✨ RESTAURADO (28/jun): volvemos al modelo de tarjeta "clásico" de una
  // sola página — el que se usaba antes de que creciera a 2 páginas con
  // yardajes por tee, rating/slope y puntos Stableford por hoyo. Este es
  // más simple y legible: dos tablas (ida/vuelta) con insignia de tee y
  // hándicap por jugador, totales, y firmas — igual que la tarjeta de
  // referencia que el club ya venía usando.

  // Colores PDF de la insignia de tee de cada jugador
  static const Map<String, PdfColor> _kPdfTeeColors = {
    'Doradas': PdfColors.amber,
    'Negras':  PdfColor.fromInt(0xFF212121),
    'Azules':  PdfColors.blue800,
    'Blancas': PdfColors.grey300,
    'Grises':  PdfColors.grey500,
    'Verdes':  PdfColors.green800,
  };
  static const Map<String, PdfColor> _kPdfTeeTxtColors = {
    'Doradas': PdfColors.black,
    'Negras':  PdfColors.white,
    'Azules':  PdfColors.white,
    'Blancas': PdfColors.black,
    'Grises':  PdfColors.white,
    'Verdes':  PdfColors.white,
  };

  // Anchos de columna compartidos por las dos tablas (puntos PDF)
  static const double _kPdfWLabel1 = 90;  // Hoyo / Par / Hcp / nombre (tabla IDA)
  static const double _kPdfWTee    = 70;  // insignia de tee
  static const double _kPdfWHcp    = 50;  // hándicap de juego / índice de hándicap del hoyo
  static const double _kPdfWHole   = 40;  // cada columna de hoyo (1 a 18)
  static const double _kPdfWSum    = 60;  // IDA / VTA / Total / Neto
  static const double _kPdfWLabel2 =
      _kPdfWLabel1 + _kPdfWTee + _kPdfWHcp; // 210 — mismo ancho que las 3 primeras columnas de la tabla IDA, para que ambas tablas queden alineadas a la izquierda

  pw.Widget _pdfCelda(String texto, double w, {
    PdfColor? bg,
    PdfColor? color,
    bool bold = false,
    double fontSize = 9,
    double h = 20,
    pw.Border? border,
  }) {
    return pw.Container(
      width: w, height: h,
      alignment: pw.Alignment.center,
      decoration: pw.BoxDecoration(color: bg, border: border),
      child: pw.Text(texto, style: pw.TextStyle(
        fontSize: fontSize,
        fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
        color: color ?? PdfColors.black,
      )),
    );
  }

  Map<String, dynamic> _pdfHoleInfo(int holeNum) {
    final p0holes = playersData.isNotEmpty ? playersData[0]['holes'] as List : [];
    return p0holes.isNotEmpty
        ? Map<String, dynamic>.from(p0holes.firstWhere((h) => h['hole'] == holeNum, orElse: () => {'par': 4, 'stroke_index': holeNum}))
        : {'par': 4, 'stroke_index': holeNum};
  }

  int _pdfGrossJugador(dynamic p, List<int> holes) {
    int suma = 0;
    for (final h in holes) {
      final hd = (p['holes'] as List).firstWhere((hh) => hh['hole'] == h, orElse: () => {});
      if (hd['strokes'] != null) suma += hd['strokes'] as int;
    }
    return suma;
  }

  Future<pw.Document> _generarPDFScorecard() async {
    final doc = pw.Document();
    final fecha = DateTime.now();
    final fechaStr = '${fecha.day.toString().padLeft(2,'0')}/${fecha.month.toString().padLeft(2,'0')}/${fecha.year}';
    const borderIzq = pw.Border(left: pw.BorderSide(color: PdfColors.grey400, width: 0.5));
    const borderNeto = pw.Border(left: pw.BorderSide(color: PdfColors.black, width: 1.2), right: pw.BorderSide(color: PdfColors.black, width: 1.2));

    // ✨ Logo del club en el PDF: package:pdf no puede usar Image.asset
    // directo (eso es widget de Flutter) — hay que cargar los bytes del
    // asset con rootBundle y envolverlos en pw.MemoryImage.
    pw.MemoryImage? logoPdf;
    try {
      final logoBytes = await rootBundle.load('assets/images/elencantologo.png');
      logoPdf = pw.MemoryImage(logoBytes.buffer.asUint8List());
    } catch (_) {
      logoPdf = null; // si falla la carga, el encabezado se ve sin logo
    }

    // ── ENCABEZADO ───────────────────────────────────────────
    pw.Widget buildHeader() {
      return pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.center, children: [
          if (logoPdf != null) ...[
            pw.Image(logoPdf, height: 40),
            pw.SizedBox(width: 12),
          ],
          pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text('El Encanto Country Club',
              style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold, color: PdfColors.black)),
            pw.Text('Tarjeta de Score Oficial  ·  MEDAL PLAY  ·  $fechaStr  ·  ${widget.timeString} hrs',
              style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
          ]),
        ]),
        pw.SizedBox(height: 10),
      ]);
    }

    // ── TABLA IDA (hoyos 1-9) ────────────────────────────────
    pw.Widget buildTablaIda() {
      final holes = List.generate(9, (i) => i + 1);
      final filas = <pw.Widget>[];

      // Cabecera
      filas.add(pw.Row(children: [
        _pdfCelda('Hoyo', _kPdfWLabel1, bg: PdfColors.green300, bold: true),
        _pdfCelda('Tee', _kPdfWTee, bg: PdfColors.green300, bold: true),
        _pdfCelda('HCP', _kPdfWHcp, bg: PdfColors.green300, bold: true),
        ...holes.map((h) => _pdfCelda('$h', _kPdfWHole, bg: PdfColors.green300, bold: true)),
        _pdfCelda('IDA', _kPdfWSum, bg: PdfColors.green300, bold: true),
      ]));

      // Par
      final parSum = holes.fold<int>(0, (s, h) => s + (_pdfHoleInfo(h)['par'] as int? ?? 4));
      filas.add(pw.Row(children: [
        _pdfCelda('Par', _kPdfWLabel1, bold: true),
        _pdfCelda('', _kPdfWTee),
        _pdfCelda('', _kPdfWHcp),
        ...holes.map((h) => _pdfCelda('${_pdfHoleInfo(h)['par'] ?? 4}', _kPdfWHole, bold: true, color: PdfColors.green900)),
        _pdfCelda('$parSum', _kPdfWSum, bg: PdfColors.green100, bold: true, color: PdfColors.green900),
      ]));

      // Hcp (índice de dificultad del hoyo)
      filas.add(pw.Row(children: [
        _pdfCelda('Hcp', _kPdfWLabel1, bg: PdfColors.amber100, bold: true),
        _pdfCelda('', _kPdfWTee, bg: PdfColors.amber100),
        _pdfCelda('', _kPdfWHcp, bg: PdfColors.amber100),
        ...holes.map((h) => _pdfCelda('${_pdfHoleInfo(h)['stroke_index'] ?? h}', _kPdfWHole, bg: PdfColors.amber100, color: PdfColors.orange900)),
        _pdfCelda('-', _kPdfWSum, bg: PdfColors.amber100),
      ]));

      // Una fila por jugador
      for (final p in playersData) {
        final uid = (p['user_id'] as num?)?.toInt() ?? 0;
        final sinHcp = _sinHandicapJugador.contains(uid);
        final tee = _teeDeJugador(p);
        final teeBg = _kPdfTeeColors[tee] ?? PdfColors.grey300;
        final teeTxt = _kPdfTeeTxtColors[tee] ?? PdfColors.black;
        final gross = _pdfGrossJugador(p, holes);
        filas.add(pw.Row(children: [
          _pdfCelda(p['name'] ?? '', _kPdfWLabel1, bold: true),
          pw.Container(
            width: _kPdfWTee, height: 20, alignment: pw.Alignment.center,
            child: pw.Container(
              padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: pw.BoxDecoration(color: teeBg, borderRadius: const pw.BorderRadius.all(pw.Radius.circular(3))),
              child: pw.Text(tee, style: pw.TextStyle(fontSize: 7, fontWeight: pw.FontWeight.bold, color: teeTxt)),
            ),
          ),
          _pdfCelda(sinHcp ? 'GROSS' : '${_hcpParaJugador(p)}', _kPdfWHcp, bold: true, fontSize: sinHcp ? 6.5 : 9),
          ...holes.map((h) {
            final hd = (p['holes'] as List).firstWhere((hh) => hh['hole'] == h, orElse: () => {});
            final strokes = hd['strokes'];
            return _pdfCelda(strokes != null ? '$strokes' : '-', _kPdfWHole, border: borderIzq);
          }),
          _pdfCelda(gross > 0 ? '$gross' : '-', _kPdfWSum, bg: PdfColors.green100, bold: true),
        ]));
      }

      return pw.Column(children: filas);
    }

    // ── TABLA VUELTA (hoyos 10-18) + TOTALES ────────────────
    pw.Widget buildTablaVuelta() {
      final holes = List.generate(9, (i) => i + 10);
      final allHoles = List.generate(18, (i) => i + 1);
      final filas = <pw.Widget>[];

      // Cabecera
      filas.add(pw.Row(children: [
        _pdfCelda('Hoyo', _kPdfWLabel2, bg: PdfColors.green300, bold: true),
        ...holes.map((h) => _pdfCelda('$h', _kPdfWHole, bg: PdfColors.green300, bold: true)),
        _pdfCelda('VTA', _kPdfWSum, bg: PdfColors.green300, bold: true),
        _pdfCelda('Total', _kPdfWSum, bg: PdfColors.green300, bold: true),
        _pdfCelda('Neto', _kPdfWSum, bg: PdfColors.black, bold: true, color: PdfColors.white, border: borderNeto),
      ]));

      // Par
      final parVta = holes.fold<int>(0, (s, h) => s + (_pdfHoleInfo(h)['par'] as int? ?? 4));
      final parTotal = allHoles.fold<int>(0, (s, h) => s + (_pdfHoleInfo(h)['par'] as int? ?? 4));
      filas.add(pw.Row(children: [
        _pdfCelda('Par', _kPdfWLabel2, bold: true),
        ...holes.map((h) => _pdfCelda('${_pdfHoleInfo(h)['par'] ?? 4}', _kPdfWHole, bold: true, color: PdfColors.green900)),
        _pdfCelda('$parVta', _kPdfWSum, bg: PdfColors.green100, bold: true, color: PdfColors.green900),
        _pdfCelda('$parTotal', _kPdfWSum, bold: true, color: PdfColors.green900),
        _pdfCelda('-', _kPdfWSum, border: borderNeto),
      ]));

      // Hcp (índice de dificultad del hoyo)
      filas.add(pw.Row(children: [
        _pdfCelda('Hcp', _kPdfWLabel2, bg: PdfColors.amber100, bold: true),
        ...holes.map((h) => _pdfCelda('${_pdfHoleInfo(h)['stroke_index'] ?? h}', _kPdfWHole, bg: PdfColors.amber100, color: PdfColors.orange900)),
        _pdfCelda('-', _kPdfWSum, bg: PdfColors.amber100),
        _pdfCelda('-', _kPdfWSum, bg: PdfColors.amber100),
        _pdfCelda('-', _kPdfWSum, bg: PdfColors.amber100, border: borderNeto),
      ]));

      // Una fila por jugador
      for (final p in playersData) {
        final vta = _pdfGrossJugador(p, holes);
        final total = _pdfGrossJugador(p, allHoles);
        // ✨ Neto = suma de los netos por hoyo (según stroke index) SOLO de los
        // hoyos jugados — así en 9 hoyos solo baja los golpes que tocan en esos
        // hoyos, no el course handicap completo de 18.
        final ch = _hcpParaJugador(p);
        int neto = 0;
        for (final hh in (p['holes'] as List)) {
          final st = hh['strokes'];
          if (st != null) {
            final si = (hh['stroke_index'] ?? hh['hole'] ?? 1) as int;
            neto += _calcularNeto(st as int, ch, si);
          }
        }
        filas.add(pw.Row(children: [
          _pdfCelda(p['name'] ?? '', _kPdfWLabel2, bold: true),
          ...holes.map((h) {
            final hd = (p['holes'] as List).firstWhere((hh) => hh['hole'] == h, orElse: () => {});
            final strokes = hd['strokes'];
            return _pdfCelda(strokes != null ? '$strokes' : '-', _kPdfWHole, border: borderIzq);
          }),
          _pdfCelda(vta > 0 ? '$vta' : '-', _kPdfWSum, bg: PdfColors.green100, bold: true),
          _pdfCelda(total > 0 ? '$total' : '-', _kPdfWSum, bold: true),
          _pdfCelda(total > 0 ? '$neto' : '-', _kPdfWSum, bold: true, border: borderNeto),
        ]));
      }

      return pw.Column(children: filas);
    }

    // ── FIRMAS ───────────────────────────────────────────────
    pw.Widget buildFirmas() {
      return pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.SizedBox(height: 18),
        pw.Text('FIRMADO DIGITALMENTE POR:', style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: PdfColors.green900)),
        pw.SizedBox(height: 8),
        pw.Row(children: playersData.map((p) {
          final signedRaw = p['signed_at'];
          String? firmaLabel;
          if (signedRaw != null) {
            final dt = DateTime.tryParse(signedRaw.toString())?.toLocal();
            firmaLabel = dt != null
                ? 'Firmado por ${p['name'] ?? ''}\nel ${dt.day.toString().padLeft(2,'0')}/${dt.month.toString().padLeft(2,'0')}/${dt.year} ${dt.hour.toString().padLeft(2,'0')}:${dt.minute.toString().padLeft(2,'0')}'
                : 'Firmado por ${p['name'] ?? ''}';
          }
          return pw.Expanded(
            child: pw.Padding(
              padding: const pw.EdgeInsets.symmetric(horizontal: 6),
              child: pw.Container(
                width: double.infinity,
                padding: const pw.EdgeInsets.all(8),
                decoration: pw.BoxDecoration(
                  border: pw.Border.all(color: firmaLabel != null ? PdfColors.green800 : PdfColors.grey400, width: 1),
                  borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
                ),
                child: firmaLabel != null
                  ? pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.center, children: [
                      pw.Text('✓', style: pw.TextStyle(fontSize: 14, color: PdfColors.green800, fontWeight: pw.FontWeight.bold)),
                      pw.SizedBox(height: 2),
                      pw.Text(firmaLabel, style: const pw.TextStyle(fontSize: 8, color: PdfColors.green900), textAlign: pw.TextAlign.center),
                    ])
                  : pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.center, children: [
                      pw.Text(p['name'] ?? '', style: const pw.TextStyle(fontSize: 9), textAlign: pw.TextAlign.center),
                      pw.Text('Pendiente de firma', style: const pw.TextStyle(fontSize: 7, color: PdfColors.grey600), textAlign: pw.TextAlign.center),
                    ]),
              ),
            ),
          );
        }).toList()),
        pw.SizedBox(height: 10),
        pw.Text('Fecha de Registro: $fechaStr', style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600)),
      ]);
    }

    // ── PÁGINA ÚNICA: ida + vuelta + totales + firmas ───────
    doc.addPage(pw.Page(
      pageFormat: PdfPageFormat.a4.landscape,
      margin: const pw.EdgeInsets.all(24),
      build: (ctx) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        buildHeader(),
        buildTablaIda(),
        pw.SizedBox(height: 14),
        buildTablaVuelta(),
        buildFirmas(),
      ]),
    ));

    return doc;
  }

  // El partido está "finalizado" si la ronda se cerró (closed_at) o si todos
  // los jugadores ya firmaron. No depende de llegar al hoyo 18 — cubre 9
  // hoyos o match play terminado antes.
  bool _partidoFinalizado() {
    if (_closedAt != null) return true;
    if (playersData.isEmpty) return false;
    return playersData.every((p) => p['signed_at'] != null || p['finalizado'] == true);
  }

  // Recordatorio de firma: avisa por push a quien todavía no firmó. Cualquier
  // jugador del grupo puede dispararlo. Si targetUserId es null, recuerda a
  // todos los que falten.
  Future<void> _recordarFirma({int? targetUserId, String? nombre}) async {
    try {
      final Map<String, dynamic> body = {
        'tee_time_id': widget.teeTimeId,
        'from_user_id': widget.currentUserId,
      };
      if (targetUserId != null) body['target_user_id'] = targetUserId;
      final resp = await http.post(
        Uri.parse('https://paragon-api-dev-626760352198.us-central1.run.app/scores/recordar-firma'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode(body),
      );
      final data = json.decode(resp.body);
      if (!mounted) return;
      if (resp.statusCode == 200 && data['success'] == true) {
        final n = (data['notificados'] as num?)?.toInt() ?? 0;
        final pend = (data['pendientes'] as List?)?.length ?? 0;
        final msg = pend == 0
            ? 'Ya firmaron todos. 🎉'
            : (n > 0
                ? (targetUserId != null
                    ? 'Le recordamos a ${nombre ?? 'ese jugador'} que firme. 📲'
                    : 'Recordatorio enviado a $n jugador(es). 📲')
                : 'No se pudo avisar (el jugador no tiene notificaciones activas).');
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(data['error'] ?? 'No se pudo enviar el recordatorio.')));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Error de conexión al enviar el recordatorio.')));
      }
    }
  }

  Future<void> _firmarTarjeta() async {
    showDialog(context: context, barrierDismissible: false,
        builder: (context) => const Center(child: CircularProgressIndicator(color: Colors.white)));
    try {
      final response = await http.post(
        Uri.parse('https://paragon-api-dev-626760352198.us-central1.run.app/scores/sign'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({'tee_time_id': widget.teeTimeId, 'user_id': widget.currentUserId}),
      );
      final responseData = json.decode(response.body);
      if (mounted) Navigator.pop(context);
      if (response.statusCode == 200 && responseData['success']) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('✅ ¡Firmado! Compartiendo tarjeta...'), backgroundColor: Colors.green));
        }
        // Refrescar para obtener el signed_at actualizado
        await _fetchScorecard(isSilent: true);
        // Generar el PDF con todas las firmas hasta ahora
        final pdfDoc = await _generarPDFScorecard();
        final pdfBytes = await pdfDoc.save();
        // ✨ Subir el PDF al backend: antes solo se compartía por el share
        // sheet del teléfono y se perdía si no lo enviabas a mano — ahora
        // queda guardado (se puede descargar después desde Tarjetas) y, si
        // ya firmaron todos, el backend manda el correo final con el PDF
        // real adjunto.
        _subirPdfTarjeta(pdfBytes);
        await Printing.sharePdf(bytes: pdfBytes, filename: 'Scorecard_ElEncanto_${widget.teeTimeId}.pdf');
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(responseData['error'] ?? 'Error firmando'), backgroundColor: Colors.red));
        }
      }
    } catch (e) {
      if (mounted) Navigator.pop(context);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red));
      }
    }
  }

  // ✨ Sube el PDF ya generado al backend (silencioso, no bloquea la UI si
  // falla — el share sheet nativo sigue funcionando igual como respaldo).
  Future<void> _subirPdfTarjeta(List<int> pdfBytes) async {
    try {
      final base64Pdf = 'data:application/pdf;base64,${base64Encode(pdfBytes)}';
      await http.post(
        Uri.parse('https://paragon-api-dev-626760352198.us-central1.run.app/tee-times/${widget.teeTimeId}/scorecard-pdf/subir'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({'pdf_base64': base64Pdf, 'user_id': widget.currentUserId}),
      ).timeout(const Duration(seconds: 20));
    } catch (e) {
      debugPrint('Error subiendo PDF de tarjeta: $e');
    }
  }

  // ✨ Reportar un error ANTES de firmar (ver POST /scores/rechazar). Borra
  // las firmas existentes y avisa al Proshop + al grupo; nadie puede firmar
  // hasta que el Proshop corrija.
  Future<void> _rechazarTarjeta(String motivo) async {
    try {
      final response = await http.post(
        Uri.parse('https://paragon-api-dev-626760352198.us-central1.run.app/scores/rechazar'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({'tee_time_id': widget.teeTimeId, 'user_id': widget.currentUserId, 'motivo': motivo}),
      );
      final data = json.decode(response.body);
      if (response.statusCode == 200 && data['success'] == true) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('⚠️ Tarjeta marcada como rechazada. Se avisó al Proshop.'), backgroundColor: Colors.orange),
          );
        }
        await _fetchScorecard(isSilent: true);
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(data['error'] ?? 'No se pudo rechazar la tarjeta.'), backgroundColor: Colors.red),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red));
      }
    }
  }

  void _mostrarDialogoRechazar() {
    final motivoCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('⚠️ Reportar un error', textAlign: TextAlign.center,
            style: TextStyle(color: Colors.deepOrange, fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Se borrarán las firmas existentes y nadie podrá firmar hasta que el Proshop corrija la tarjeta.\n',
                textAlign: TextAlign.justify),
            TextField(
              controller: motivoCtrl,
              maxLines: 2,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                hintText: 'Ej: el hoyo 7 de Juan está mal anotado',
                labelText: 'Motivo (opcional)',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('CANCELAR', style: TextStyle(color: Colors.grey))),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.deepOrange, foregroundColor: Colors.white),
            icon: const Icon(Icons.flag, size: 16),
            label: const Text('RECHAZAR'),
            onPressed: () {
              Navigator.pop(context);
              _rechazarTarjeta(motivoCtrl.text.trim());
            },
          ),
        ],
      ),
    );
  }

  void _mostrarDialogoFirma() {
    bool aceptoTerminos = false;
    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(builder: (context, setStateModal) {
          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: const Text('Firmar mi Tarjeta', textAlign: TextAlign.center,
                style: TextStyle(color: Color(0xFF2C5545), fontWeight: FontWeight.bold)),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Al firmar confirmas que tus scores son correctos. Se enviará la tarjeta por email a todo el grupo con tu firma.\n',
                    textAlign: TextAlign.justify),
                Container(
                  decoration: BoxDecoration(
                      color: aceptoTerminos ? Colors.green[50] : Colors.orange[50],
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: aceptoTerminos ? Colors.green.shade300 : Colors.orange.shade300)),
                  child: Material(
                    color: Colors.transparent,
                    borderRadius: BorderRadius.circular(8),
                    child: CheckboxListTile(
                      activeColor: const Color(0xFF2C5545),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                      title: const Text('Confirmo que mis scores son correctos y completos.',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                      value: aceptoTerminos,
                      onChanged: (v) => setStateModal(() => aceptoTerminos = v ?? false),
                    ),
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context),
                  child: const Text('CANCELAR', style: TextStyle(color: Colors.grey))),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                    backgroundColor: aceptoTerminos ? const Color(0xFF2C5545) : Colors.grey,
                    foregroundColor: Colors.white),
                icon: const Icon(Icons.draw, size: 16),
                label: const Text('FIRMAR'),
                onPressed: aceptoTerminos ? () { Navigator.pop(context); _firmarTarjeta(); } : null,
              ),
            ],
          );
        });
      },
    );
  }

  // Mapa de tee por jugador (userId -> nombre del tee)
  final Map<int, String> _teePorJugador = {};
  // Set de userIds cuyo tee ya fue confirmado (bloqueado)
  final Set<int> _teesConfirmados = {};
  // Set de userIds que juegan "sin hándicap" (gross puro, 0 golpes en todos los hoyos)
  final Set<int> _sinHandicapJugador = {};

  String _teeDeJugador(dynamic player) {
    final uid = (player['user_id'] as num?)?.toInt() ?? 0;
    return _teePorJugador[uid] ?? 'Blancas';
  }

  int _hcpParaJugador(dynamic player) {
    final uid = (player['user_id'] as num?)?.toInt() ?? 0;
    if (_sinHandicapJugador.contains(uid)) return 0; // gross puro, forzado por el usuario
    if (player['handicap_index'] == null) return 0;
    final hi = (player['handicap_index'] as num).toDouble();
    return calcularCourseHcp(hi, _teeDeJugador(player));
  }

  void _toggleSinHandicap(dynamic player) {
    if (widget.soloLectura) return;
    final uid = (player['user_id'] as num?)?.toInt() ?? 0;
    if (_teesConfirmados.contains(uid)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('🔒 Tee confirmado — no se puede cambiar el hándicap'), duration: Duration(seconds: 2)),
      );
      return;
    }
    setState(() {
      if (_sinHandicapJugador.contains(uid)) {
        _sinHandicapJugador.remove(uid);
      } else {
        _sinHandicapJugador.add(uid);
      }
    });
  }

  void _mostrarSelectorTeeJugador(dynamic player) {
    if (widget.soloLectura) return;
    final uid = (player['user_id'] as num?)?.toInt() ?? 0;
    // Si el tee ya fue confirmado, no permitir cambio
    if (_teesConfirmados.contains(uid)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('🔒 Tee confirmado — no se puede cambiar'), duration: Duration(seconds: 2)),
      );
      return;
    }
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('Tee de ${player['name']}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
        content: Wrap(
          spacing: 16, runSpacing: 12,
          alignment: WrapAlignment.center,
          children: kTeesElEncanto.entries.map((entry) {
            final nombre = entry.key;
            final color  = entry.value['color'] as Color;
            final seleccionado = (_teePorJugador[uid] ?? 'Blancas') == nombre;
            final hi = player['handicap_index'] != null ? (player['handicap_index'] as num).toDouble() : 0.0;
            final hcp = calcularCourseHcp(hi, nombre);
            return GestureDetector(
              onTap: () {
                setState(() => _teePorJugador[uid] = nombre);
                _globalTeesPartida['${widget.teeTimeId}_$uid'] = nombre;
                Navigator.pop(context);
              },
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    width: seleccionado ? 44 : 36, height: seleccionado ? 44 : 36,
                    decoration: BoxDecoration(
                      color: color, shape: BoxShape.circle,
                      border: Border.all(color: seleccionado ? const Color(0xFF2C5545) : Colors.grey.shade300, width: seleccionado ? 3 : 1.5),
                      boxShadow: seleccionado ? [BoxShadow(color: color.withValues(alpha: 0.5), blurRadius: 8)] : [],
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(nombre, style: TextStyle(fontSize: 10, fontWeight: seleccionado ? FontWeight.bold : FontWeight.normal, color: seleccionado ? const Color(0xFF2C5545) : Colors.grey)),
                  Text('Hcp $hcp', style: TextStyle(fontSize: 9, color: seleccionado ? const Color(0xFF2C5545) : Colors.grey)),
                ],
              ),
            );
          }).toList(),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('CANCELAR', style: TextStyle(color: Colors.grey)))],
      ),
    );
  }

  int _calcularNeto(int gross, int courseHandicap, int strokeIndex) { final ch = courseHandicap < 0 ? 0 : courseHandicap; int baseStrokes = ch ~/ 18; int extraStrokes = ch % 18; int strokesReceived = baseStrokes + (strokeIndex <= extraStrokes ? 1 : 0); return gross - strokesReceived; }
  int _calcularStableford(int net, int par) { int puntos = 2 - (net - par); return puntos < 0 ? 0 : puntos; }

  void _mostrarDialogoGolpes(dynamic player, dynamic holeData) {
    if (widget.soloLectura) return;
    int currentStrokes = holeData['strokes'] ?? holeData['par']; bool hasScore = holeData['strokes'] != null;
    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)), title: Text('Hoyo ${holeData['hole']} - Par ${holeData['par']}', textAlign: TextAlign.center),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [Text(player['name'], style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF2C5545))), const SizedBox(height: 20), Row(mainAxisAlignment: MainAxisAlignment.center, children: [IconButton(icon: const Icon(Icons.remove_circle, size: 40, color: Colors.orange), onPressed: () => setModalState(() { if (currentStrokes > 1) currentStrokes--; })), const SizedBox(width: 20), Text('$currentStrokes', style: const TextStyle(fontSize: 40, fontWeight: FontWeight.bold)), const SizedBox(width: 20), IconButton(icon: const Icon(Icons.add_circle, size: 40, color: Color(0xFF2C5545)), onPressed: () => setModalState(() { currentStrokes++; }))])],
              ),
              actionsAlignment: hasScore ? MainAxisAlignment.spaceBetween : MainAxisAlignment.end,
              actions: [
                if (hasScore) 
                  IconButton(
                    icon: const Icon(Icons.delete, color: Colors.red), 
                    onPressed: () { 
                      Navigator.pop(context); 
                      _guardarGolpeOptimista(player, holeData, null); // Enviamos null para borrar
                    }
                  ),
                Row(
                  mainAxisSize: MainAxisSize.min, 
                  children: [
                    TextButton(onPressed: () => Navigator.pop(context), child: const Text('CANCELAR', style: TextStyle(color: Colors.grey))), 
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2C5545), foregroundColor: Colors.white), 
                      onPressed: () { 
                        Navigator.pop(context); 
                        _guardarGolpeOptimista(player, holeData, currentStrokes); 
                      }, 
                      child: const Text('GUARDAR')
                    )
                  ]
                )
              ],
            );
          }
        );
      }
    );
  }
  
  @override
  Widget build(BuildContext context) {
    return MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: TextScaler.noScaling),
      child: Scaffold(
      appBar: TeeClubAppBar(
        titulo: 'Score: ${widget.timeString} hrs',
        botonesExtra: [
          IconButton(icon: const Icon(Icons.leaderboard), tooltip: 'Ver Leaderboard', onPressed: () => Navigator.pushNamed(context, '/torneo')),
          IconButton(icon: const Icon(Icons.refresh), onPressed: () => _fetchScorecard(isSilent: false))
        ],
      ),
      body: isLoading ? const Center(child: CircularProgressIndicator()) : Column(
            children: [
              FutureBuilder<Map<String, dynamic>?>(
                future: _weatherFuture,
                builder: (context, snapshot) {
                  if (!snapshot.hasData || snapshot.data == null) return const SizedBox.shrink();
                  final w = snapshot.data!;
                  return Container(padding: const EdgeInsets.symmetric(vertical: 6), color: Colors.lightBlue[50], child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [Text('${w['icon']} ${w['temp']}°C', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)), const SizedBox(width: 16), const Icon(Icons.air, size: 14, color: Colors.blueGrey), const SizedBox(width: 4), Text('Viento: ${w['wind_speed']} km/h ${w['wind_direction']}', style: TextStyle(color: Colors.blueGrey[800], fontWeight: FontWeight.w500, fontSize: 13))]));
                },
              ),
              Expanded(
                child: InteractiveViewer(
                  minScale: 1.0, maxScale: 3.5, panEnabled: true, 
                  child: Column(
                    children: [
                      Container(
                        color: const Color(0xFFE8F5E9), padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(
                          children: [
                            const SizedBox(width: 45, child: Text('Hoyo', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13))), const SizedBox(width: 30, child: Text('Par', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13))), const SizedBox(width: 30, child: Text('Hcp', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13))),
                            ...playersData.map((p) {
                              final uid = (p['user_id'] as num?)?.toInt() ?? 0;
                              final confirmado = _teesConfirmados.contains(uid);
                              final sinHcp = _sinHandicapJugador.contains(uid);
                              return Expanded(
                                child: GestureDetector(
                                  onTap: () => _mostrarSelectorTeeJugador(p),
                                  onLongPress: () => _toggleSinHandicap(p),
                                  child: Column(children: [
                                    Padding(padding: const EdgeInsets.symmetric(horizontal: 2.0), child: FittedBox(fit: BoxFit.scaleDown, child: Text(p['name'], style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF2C5545))))),
                                    Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                                      Container(width: 8, height: 8, decoration: BoxDecoration(color: kTeesElEncanto[_teeDeJugador(p)]?['color'] ?? Colors.grey, shape: BoxShape.circle, border: Border.all(color: Colors.grey.shade400, width: 0.5))),
                                      const SizedBox(width: 3),
                                      GestureDetector(
                                        onTap: () => _toggleSinHandicap(p),
                                        child: Text(
                                          sinHcp ? 'GROSS' : 'Hcp: ${_hcpParaJugador(p)}',
                                          style: TextStyle(fontSize: 10, color: sinHcp ? Colors.orange[800] : Colors.grey, fontWeight: sinHcp ? FontWeight.bold : FontWeight.normal),
                                        ),
                                      ),
                                      if (confirmado) ...[
                                        const SizedBox(width: 3),
                                        const Icon(Icons.lock, size: 9, color: Color(0xFF2C5545)),
                                      ],
                                    ]),
                                  ]),
                                ),
                              );
                            }),
                          ]
                        )
                      ),
                      Expanded(
                        child: SingleChildScrollView(
                          child: Column(
                            children: [
                              ...List.generate(18, (index) {
                                int holeNumber = index + 1; 
                                int par = playersData.isNotEmpty ? (playersData[0]['holes'].firstWhere((h) => h['hole'] == holeNumber)['par'] ?? 4) : 4; 
                                int strokeIndex = playersData.isNotEmpty ? (playersData[0]['holes'].firstWhere((h) => h['hole'] == holeNumber)['stroke_index'] ?? holeNumber) : holeNumber;
                                
                                return Container(
                                  decoration: BoxDecoration(border: Border(bottom: BorderSide(color: Colors.grey.shade300))),
                                  child: Row(
                                    children: [
                                      SizedBox(
                                        width: 45, 
                                        child: InkWell(
                                          onTap: () {
                                            if (widget.soloLectura) return;
                                            // Intentamos sacar los datos de la nube, si fallan, inyectamos los de rescate
                                            final holeData = _topografiaCancha[holeNumber] ?? {
                                              'hole_number': holeNumber,
                                              'green_lat': 13.6215,
                                              'green_lng': -89.2842
                                            };

                                            final currentP = playersData.cast<dynamic>().firstWhere(
                                              (p) => (p['user_id'] as num?)?.toInt() == widget.currentUserId,
                                              orElse: () => null,
                                            );
                                            final yaFirmoActual = currentP != null && currentP['signed_at'] != null;
                                            Navigator.push(context, MaterialPageRoute(
                                              builder: (context) => HoleGpsScreen(
                                                holeNumber: holeNumber,
                                                holeData: holeData,
                                                topografiaCancha: _topografiaCancha,
                                                playersData: playersData,
                                                totalHoyos: 18,
                                                tarjetaYaFirmada: yaFirmoActual,
                                                onGuardarGolpe: _guardarGolpeOptimista,
                                                teeTimeId: widget.teeTimeId,
                                                currentUserId: widget.currentUserId,
                                              )
                                            ));
                                          },
                                          child: Container(
                                            margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 3),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFF2C5545).withValues(alpha: 0.10),
                                              borderRadius: BorderRadius.circular(8),
                                            ),
                                            padding: const EdgeInsets.symmetric(vertical: 6),
                                            child: Column(
                                              mainAxisAlignment: MainAxisAlignment.center,
                                              children: [
                                                Text('$holeNumber', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Color(0xFF2C5545))),
                                                const SizedBox(height: 2),
                                                Icon(
                                                  Icons.gps_fixed,
                                                  size: 15,
                                                  color: _topografiaCancha.containsKey(holeNumber)
                                                      ? const Color(0xFF2C5545)
                                                      : Colors.orange,
                                                ),
                                              ],
                                            ),
                                          ),
                                        )
                                      ), 
                                      SizedBox(width: 30, child: Text('$par', textAlign: TextAlign.center, style: const TextStyle(color: Colors.grey))), 
                                      SizedBox(width: 30, child: Text('$strokeIndex', textAlign: TextAlign.center, style: const TextStyle(color: Colors.orange, fontSize: 12, fontWeight: FontWeight.bold))),
                                      
                                      ...playersData.map((p) {
                                        final holeData = p['holes'].firstWhere((h) => h['hole'] == holeNumber); final hasScore = holeData['strokes'] != null;
                                        int? neto; int? pts;
                                        if (hasScore) { int ch = _hcpParaJugador(p); int currentStrokeIndex = holeData['stroke_index'] ?? holeNumber; neto = _calcularNeto(holeData['strokes'], ch, currentStrokeIndex); pts = _calcularStableford(neto, holeData['par'] ?? 4); }
                                        return Expanded(
                                          child: InkWell(
                                            onTap: () => _mostrarDialogoGolpes(p, holeData),
                                            child: Container(
                                              alignment: Alignment.center, margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 6), padding: const EdgeInsets.symmetric(vertical: 4),
                                              decoration: BoxDecoration(color: hasScore ? Colors.white : Colors.grey[100], borderRadius: BorderRadius.circular(8), border: Border.all(color: hasScore ? const Color(0xFF2C5545) : Colors.transparent)),
                                              child: hasScore ? Column(mainAxisAlignment: MainAxisAlignment.center, children: [Text('${holeData['strokes']}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)), FittedBox(fit: BoxFit.scaleDown, child: Text('N:$neto | ${pts}pts', style: const TextStyle(fontSize: 10, color: Colors.grey)))]) : const Text('-', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.grey, fontSize: 16)),
                                            ),
                                          ),
                                        );
                                      }),
                                    ],
                                  ),
                                );
                              }),
                              Container(
                                color: Colors.grey[200], padding: const EdgeInsets.symmetric(vertical: 12),
                                child: Row(
                                  children: [
                                    const SizedBox(width: 45, child: Text('TOT', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12))), const SizedBox(width: 30, child: Text('72', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12))), const SizedBox(width: 30, child: Text('-', textAlign: TextAlign.center, style: TextStyle(color: Colors.grey, fontSize: 12))),
                                    ...playersData.map((p) {
                                      int totalGross = 0; int totalNet = 0; int totalPts = 0; int ch = _hcpParaJugador(p);
                                      for (var hole in p['holes']) { if (hole['strokes'] != null) { int gross = hole['strokes']; int par = hole['par'] ?? 4; int currentStrokeIndex = hole['stroke_index'] ?? hole['hole']; int neto = _calcularNeto(gross, ch, currentStrokeIndex); totalGross += gross; totalNet += neto; totalPts += _calcularStableford(neto, par); } }
                                      return Expanded(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [FittedBox(fit: BoxFit.scaleDown, child: Text('G:$totalGross', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13))), FittedBox(fit: BoxFit.scaleDown, child: Text('N:$totalNet', style: const TextStyle(color: Colors.blue, fontSize: 11))), FittedBox(fit: BoxFit.scaleDown, child: Text('P:$totalPts', style: const TextStyle(color: Colors.orange, fontSize: 11, fontWeight: FontWeight.bold)))]));
                                    }),
                                  ]
                                )
                              )
                            ],
                          ),
                        )
                      ),
                    ],
                  ),
                ),
              ),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.1), blurRadius: 4, offset: const Offset(0, -2))],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // ✨ Banner "Partido finalizado" — cuando la ronda se cerró
                    // o firmaron todos (cubre 9 hoyos / match play temprano).
                    if (_partidoFinalizado())
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: const Color(0xFF2C5545).withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFF2C5545)),
                        ),
                        child: const Row(children: [
                          Icon(Icons.flag_rounded, color: Color(0xFF2C5545), size: 18),
                          SizedBox(width: 8),
                          Text('Partido finalizado', style: TextStyle(color: Color(0xFF2C5545), fontWeight: FontWeight.bold, fontSize: 14)),
                        ]),
                      ),
                    // Estado de firmas de cada jugador
                    ...playersData.map((p) {
                      final signedRaw = p['signed_at'];
                      final name = p['name'] ?? '';
                      if (signedRaw != null) {
                        final dt = DateTime.tryParse(signedRaw.toString())?.toLocal();
                        final label = dt != null
                          ? 'Firmado por $name el ${dt.day.toString().padLeft(2,'0')}/${dt.month.toString().padLeft(2,'0')}/${dt.year} ${dt.hour.toString().padLeft(2,'0')}:${dt.minute.toString().padLeft(2,'0')}'
                          : 'Firmado por $name';
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 3),
                          child: Row(children: [
                            const Icon(Icons.verified, size: 13, color: Color(0xFF2C5545)),
                            const SizedBox(width: 5),
                            Expanded(child: Text(label, style: const TextStyle(fontSize: 11, color: Color(0xFF2C5545), fontWeight: FontWeight.w500))),
                          ]),
                        );
                      } else {
                        final int? uid = (p['user_id'] as num?)?.toInt();
                        final bool esYo = uid == widget.currentUserId;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 3),
                          child: Row(children: [
                            Icon(Icons.edit_outlined, size: 13, color: Colors.grey.shade400),
                            const SizedBox(width: 5),
                            Expanded(child: Text('$name — pendiente de firma', style: TextStyle(fontSize: 11, color: Colors.grey.shade400))),
                            // Cualquier jugador del grupo puede recordarle a otro
                            // que firme (no a sí mismo). Oculto en solo lectura.
                            if (!widget.soloLectura && !esYo && uid != null)
                              TextButton.icon(
                                onPressed: () => _recordarFirma(targetUserId: uid, nombre: name),
                                icon: const Icon(Icons.notifications_active_outlined, size: 14),
                                label: const Text('Recordar', style: TextStyle(fontSize: 11)),
                                style: TextButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(horizontal: 6),
                                  minimumSize: Size.zero,
                                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                  foregroundColor: Colors.blue.shade700,
                                ),
                              ),
                          ]),
                        );
                      }
                    }),
                    const SizedBox(height: 8),
                    // ⚠️ Tarjeta rechazada (ver POST /scores/rechazar): nadie
                    // puede firmar hasta que el Proshop corrija.
                    if (!widget.soloLectura && _rechazadaAt != null)
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.orange.shade50,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.orange.shade300),
                        ),
                        child: Row(children: [
                          const Icon(Icons.report_gmailerrorred, color: Colors.deepOrange, size: 20),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Tarjeta rechazada${(_rechazoMotivo?.isNotEmpty ?? false) ? ': $_rechazoMotivo' : ''} — esperando corrección del Proshop.',
                              style: const TextStyle(color: Colors.deepOrange, fontWeight: FontWeight.w600, fontSize: 12.5),
                            ),
                          ),
                        ]),
                      ),
                    // Botón solo para el usuario actual si no ha firmado
                    // (oculto en modo solo lectura: Tarjetas Historial solo consulta)
                    if (!widget.soloLectura)
                    Builder(builder: (ctx) {
                      final currentP = playersData.cast<dynamic>().firstWhere(
                        (p) => (p['user_id'] as num?)?.toInt() == widget.currentUserId,
                        orElse: () => null,
                      );
                      if (currentP == null) return const SizedBox.shrink();
                      final yaFirmo = currentP['signed_at'] != null;
                      if (yaFirmo) {
                        return Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          decoration: BoxDecoration(
                            color: Colors.green.shade50,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.green.shade300),
                          ),
                          child: const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                            Icon(Icons.verified_user, color: Color(0xFF2C5545), size: 18),
                            SizedBox(width: 8),
                            Text('Tu firma está registrada', style: TextStyle(color: Color(0xFF2C5545), fontWeight: FontWeight.bold, fontSize: 14)),
                          ]),
                        );
                      }
                      return Column(children: [
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: _rechazadaAt != null ? Colors.grey : Colors.blue[800],
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            icon: const Icon(Icons.draw),
                            label: const Text('✍️  FIRMAR MI TARJETA', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, letterSpacing: 0.5)),
                            onPressed: _rechazadaAt != null ? null : _mostrarDialogoFirma,
                          ),
                        ),
                        if (_rechazadaAt == null)
                          TextButton.icon(
                            icon: const Icon(Icons.flag_outlined, size: 15, color: Colors.deepOrange),
                            label: const Text('Reportar un error en la tarjeta', style: TextStyle(color: Colors.deepOrange, fontSize: 12.5)),
                            onPressed: _mostrarDialogoRechazar,
                          ),
                      ]);
                    }),
                  ],
                ),
              ),
            ],
          ),
      ), // Scaffold
    ); // MediaQuery
  }
}