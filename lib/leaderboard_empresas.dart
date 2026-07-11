import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'dart:async';

class LeaderboardEmpresasScreen extends StatefulWidget {
  const LeaderboardEmpresasScreen({super.key});

  @override
  State<LeaderboardEmpresasScreen> createState() => _LeaderboardEmpresasScreenState();
}

class _LeaderboardEmpresasScreenState extends State<LeaderboardEmpresasScreen> {
  List<dynamic> individualData = [];
  bool isLoading = true;
  Timer? _refreshTimer;
  DateTime _lastUpdate = DateTime.now();

  @override
  void initState() {
    super.initState();
    _fetchLeaderboard();
    _refreshTimer = Timer.periodic(const Duration(seconds: 15), (timer) {
      _fetchLeaderboard(isSilent: true);
    });
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  Future<void> _fetchLeaderboard({bool isSilent = false}) async {
    if (!isSilent) setState(() => isLoading = true);
    try {
      final response = await http.get(
        Uri.parse('https://paragon-api-dev-626760352198.us-central1.run.app/leaderboard'),
      );
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (mounted) {
          setState(() {
            individualData = data['data'] ?? [];
            isLoading = false;
            _lastUpdate = DateTime.now();
          });
        }
      } else {
        if (mounted) setState(() => isLoading = false);
      }
    } catch (e) {
      if (mounted) setState(() => isLoading = false);
    }
  }

  // Convierte cualquier valor (String o num) a double de forma segura
  double _toDouble(dynamic v) {
    if (v == null) return 0;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString()) ?? 0;
  }

  int _toInt(dynamic v) => _toDouble(v).round();

  // Course Handicap para El Encanto Blancas (Slope 126, Rating 67.8, Par 72)
  int _calcularCourseHcp(dynamic hcpIndex) {
    return (_toDouble(hcpIndex) * (126 / 113) + (67.8 - 72)).round();
  }

  // Formato estilo PGA: score relativo al par de los hoyos jugados.
  String _formatoPar(int toPar) {
    if (toPar == 0) return 'E';
    return toPar > 0 ? '+$toPar' : '$toPar';
  }

  Color _colorPos(int pos) {
    if (pos == 1) return const Color(0xFFFFD700);
    if (pos == 2) return const Color(0xFFB0BEC5);
    if (pos == 3) return const Color(0xFFCD7F32);
    return Colors.grey.shade400;
  }

  @override
  Widget build(BuildContext context) {
    final hora = '${_lastUpdate.hour.toString().padLeft(2, '0')}:${_lastUpdate.minute.toString().padLeft(2, '0')}';

    return Scaffold(
      backgroundColor: const Color(0xFFFAFAFA),
      appBar: Navigator.canPop(context)
          ? AppBar(
              backgroundColor: const Color(0xFF2C5545),
              foregroundColor: Colors.white,
              elevation: 0,
              title: const Text('Leaderboard', style: TextStyle(fontWeight: FontWeight.bold)),
              actions: [
                IconButton(icon: const Icon(Icons.refresh), onPressed: () => _fetchLeaderboard()),
              ],
            )
          : null,
      body: SafeArea(
        child: Column(
          children: [

            // ── CABECERA ─────────────────────────────────────────
            Container(
              width: double.infinity,
              decoration: const BoxDecoration(
                color: Color(0xFF2C5545),
                borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
              ),
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Image.asset('assets/images/elencantologo.png', height: 38,
                          errorBuilder: (c, e, s) => const Icon(Icons.golf_course, color: Colors.white54, size: 32)),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Row(children: [
                            Container(width: 7, height: 7, decoration: const BoxDecoration(color: Colors.greenAccent, shape: BoxShape.circle)),
                            const SizedBox(width: 5),
                            const Text('EN VIVO', style: TextStyle(color: Colors.greenAccent, fontSize: 11, fontWeight: FontWeight.bold, letterSpacing: 1.5)),
                          ]),
                          const SizedBox(height: 2),
                          Text('Actualizado $hora', style: const TextStyle(color: Colors.white38, fontSize: 10)),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  const Text('El Encanto Country Club',
                      style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold)),
                  const Text('Leaderboard del Día · Stableford',
                      style: TextStyle(color: Colors.white60, fontSize: 12)),
                ],
              ),
            ),

            const SizedBox(height: 10),

            // ── ENCABEZADO COLUMNAS ───────────────────────────────
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  const SizedBox(width: 42),
                  const SizedBox(width: 10),
                  const Expanded(child: Text('JUGADOR', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.grey, letterSpacing: 0.8))),
                  _colHeader('HCP', 46),
                  _colHeader('GROSS ▼', 52),
                  _colHeader('NETO', 56),
                ],
              ),
            ),

            const SizedBox(height: 4),

            // ── LISTA ────────────────────────────────────────────
            Expanded(
              child: isLoading && individualData.isEmpty
                  ? const Center(child: CircularProgressIndicator(color: Color(0xFF2C5545)))
                  : individualData.isEmpty
                      ? _emptyState()
                      : ListView.builder(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                          itemCount: individualData.length,
                          itemBuilder: (context, index) => _buildRow(individualData[index], index + 1),
                        ),
            ),

            // ── PATROCINADORES ────────────────────────────────────
            const SponsorCarousel(),
          ],
        ),
      ),
    );
  }

  Widget _colHeader(String text, double width) {
    return SizedBox(
      width: width,
      child: Center(child: Text(text, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.grey, letterSpacing: 0.8))),
    );
  }

  Widget _buildRow(dynamic p, int pos) {
    final bool tieneHcp  = p['handicap_index'] != null && _toDouble(p['handicap_index']) > 0;
    final int courseHcp  = tieneHcp ? _calcularCourseHcp(p['handicap_index']) : 0;
    final int gross      = _toInt(p['total_gross']) > 0 ? _toInt(p['total_gross']) : _toInt(p['score']);
    final int neto       = _toInt(p['total_net'])   > 0 ? _toInt(p['total_net'])   : (gross > 0 && tieneHcp ? gross - courseHcp : 0);
    final int grossToPar = _toInt(p['gross_to_par']);
    final int hoyos      = _toInt(p['holes_played']);
    final String? fotoUrl = p['photo_url'] as String?;
    final bool tieneScore  = gross > 0;
    // ✨ "Finalizado" ahora viene del backend (firmó / ronda cerrada), no de
    // llegar al hoyo 18 — así cubre 9 hoyos y match play terminado antes.
    // Se deja el hoyos>=18 como respaldo por si el backend no manda el flag.
    final bool terminado   = (p['finalizado'] == true) || hoyos >= 18;
    final bool esLider     = pos == 1;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: esLider ? Border.all(color: const Color(0xFFFFD700), width: 1.5) : null,
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 6, offset: const Offset(0, 2))],
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        child: Row(
          children: [
            // Badge posición
            Container(
              width: 34, height: 34,
              decoration: BoxDecoration(
                color: _colorPos(pos),
                shape: BoxShape.circle,
              ),
              child: Center(
                child: Text('$pos',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
              ),
            ),
            const SizedBox(width: 10),

            // Foto del socio (carnet), igual que en live_leaderboard.dart.
            // Si no tiene foto o falla la carga, cae a un ícono de persona.
            CircleAvatar(
              radius: 16,
              backgroundColor: Colors.grey.shade200,
              backgroundImage: (fotoUrl != null && fotoUrl.isNotEmpty) ? NetworkImage(fotoUrl) : null,
              child: (fotoUrl == null || fotoUrl.isEmpty) ? const Icon(Icons.person, size: 16, color: Colors.grey) : null,
            ),
            const SizedBox(width: 10),

            // Nombre + estado
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(p['name'] ?? 'Jugador',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                      overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 2),
                  if (hoyos > 0)
                    Row(children: [
                      Icon(
                        terminado ? Icons.check_circle_rounded : Icons.sports_golf,
                        size: 11,
                        color: terminado ? const Color(0xFF2C5545) : Colors.orange,
                      ),
                      const SizedBox(width: 3),
                      Text(
                        terminado ? 'Finalizado' : 'Hoyo $hoyos / 18',
                        style: TextStyle(fontSize: 11, color: terminado ? const Color(0xFF2C5545) : Colors.orange, fontWeight: FontWeight.w500),
                      ),
                    ]),
                ],
              ),
            ),

            // HCP
            SizedBox(width: 46, child: _stat(tieneHcp ? '$courseHcp' : '-', Colors.blueGrey.shade600)),

            // Gross — estilo PGA: relativo al par de los hoyos jugados
            SizedBox(width: 52, child: _stat(tieneScore ? _formatoPar(grossToPar) : '-', Colors.black87)),

            // Neto — destacado
            SizedBox(
              width: 56,
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 5),
                decoration: BoxDecoration(
                  color: const Color(0xFF2C5545).withValues(alpha: 0.09),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Center(
                  child: Text(
                    tieneScore && tieneHcp ? '$neto' : '-',
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: Color(0xFF2C5545)),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _stat(String value, Color color) {
    return Center(
      child: Text(value, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: color)),
    );
  }

  Widget _emptyState() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.golf_course, size: 64, color: Colors.grey.shade300),
          const SizedBox(height: 16),
          const Text('Sin rondas activas hoy',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.grey)),
          const SizedBox(height: 8),
          const Text('Los scores aparecerán aquí en tiempo real.',
              style: TextStyle(fontSize: 13, color: Colors.grey)),
        ],
      ),
    );
  }
}

// ── CARRUSEL DE PATROCINADORES ────────────────────────────────────────────────
class SponsorCarousel extends StatefulWidget {
  const SponsorCarousel({super.key});
  @override
  State<SponsorCarousel> createState() => _SponsorCarouselState();
}

class _SponsorCarouselState extends State<SponsorCarousel> {
  final ScrollController _scrollController = ScrollController();
  Timer? _timer;

  final List<String> sponsors = [
    'assets/images/s1.png', 'assets/images/s2.png',
    'assets/images/s3.png', 'assets/images/s4.png',
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _startScrolling());
  }

  void _startScrolling() {
    _timer = Timer.periodic(const Duration(milliseconds: 30), (timer) {
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(_scrollController.offset + 1.0);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 64,
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Colors.black12, width: 1)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: const Text('PATROCINAN:', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.grey, fontSize: 10, letterSpacing: 1)),
          ),
          Expanded(
            child: ListView.builder(
              controller: _scrollController,
              scrollDirection: Axis.horizontal,
              physics: const NeverScrollableScrollPhysics(),
              itemBuilder: (context, index) {
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
                  child: Image.asset(sponsors[index % sponsors.length], height: 36,
                      errorBuilder: (c, e, s) => const SizedBox(width: 40)),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
