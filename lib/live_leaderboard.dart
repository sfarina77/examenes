import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'dart:async';

class LiveLeaderboardScreen extends StatefulWidget {
  const LiveLeaderboardScreen({super.key});

  @override
  State<LiveLeaderboardScreen> createState() => _LiveLeaderboardScreenState();
}

class _LiveLeaderboardScreenState extends State<LiveLeaderboardScreen> {
  List<dynamic> leaderboardData = [];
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
      // ✨ INYECTADO: antes no se mandaban club_id/date y se dependía del
      // default del backend. Los mandamos explícitos (fecha del celular,
      // que ya está en hora de El Salvador) para que SIEMPRE se pida el
      // leaderboard de HOY y nunca dependa de un default implícito.
      final hoy = DateTime.now();
      final fecha = '${hoy.year.toString().padLeft(4, '0')}-${hoy.month.toString().padLeft(2, '0')}-${hoy.day.toString().padLeft(2, '0')}';
      final response = await http.get(
        Uri.parse('https://paragon-api-dev-626760352198.us-central1.run.app/leaderboard?club_id=1&date=$fecha'),
      );
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (mounted) {
          setState(() {
            leaderboardData = data['data'] ?? [];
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

  Color _colorPosicion(int pos) {
    if (pos == 1) return const Color(0xFFFFD700); // Oro
    if (pos == 2) return const Color(0xFFC0C0C0); // Plata
    if (pos == 3) return const Color(0xFFCD7F32); // Bronce
    return const Color(0xFF2C5545);
  }

  Widget _buildBadgePosicion(int pos) {
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: _colorPosicion(pos),
        shape: BoxShape.circle,
        boxShadow: [BoxShadow(color: _colorPosicion(pos).withValues(alpha: 0.4), blurRadius: 6, offset: const Offset(0, 2))],
      ),
      child: Center(
        child: Text('$pos', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
      ),
    );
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
                IconButton(
                  icon: const Icon(Icons.refresh),
                  onPressed: () => _fetchLeaderboard(),
                )
              ],
            )
          : null,
      body: SafeArea(
        child: Column(
          children: [
            // ── CABECERA ──────────────────────────────────────────
            Container(
              width: double.infinity,
              decoration: const BoxDecoration(
                color: Color(0xFF2C5545),
                borderRadius: BorderRadius.vertical(bottom: Radius.circular(24)),
              ),
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Image.asset('assets/images/elencantologo.png', height: 40,
                          errorBuilder: (c, e, s) => const Icon(Icons.golf_course, color: Colors.white, size: 36)),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          const Text('EN VIVO', style: TextStyle(color: Colors.greenAccent, fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 2)),
                          Text('Actualizado $hora', style: const TextStyle(color: Colors.white54, fontSize: 11)),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Text('El Encanto Country Club',
                      style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                  const Text('Leaderboard del Día',
                      style: TextStyle(color: Colors.white70, fontSize: 13)),
                ],
              ),
            ),

            const SizedBox(height: 8),

            // ── LISTA ─────────────────────────────────────────────
            Expanded(
              child: isLoading && leaderboardData.isEmpty
                  ? const Center(child: CircularProgressIndicator(color: Color(0xFF2C5545)))
                  : leaderboardData.isEmpty
                      ? Center(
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
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                          itemCount: leaderboardData.length,
                          itemBuilder: (context, index) {
                            final p = leaderboardData[index];
                            final int pos      = index + 1;
                            final int gross    = (p['total_gross'] as num?)?.toInt() ?? 0;
                            final int hoyos    = (p['holes_played'] as num?)?.toInt() ?? 0;
                            final int hoyoActual = (p['current_hole'] as num?)?.toInt() ?? 1;
                            // ✨ "Finalizado" desde el backend (firmó / ronda cerrada),
                            // no por llegar al hoyo 18 — cubre 9 hoyos / match play.
                            final bool terminado = (p['finalizado'] == true) || hoyos >= 18;

                            final String hoyoLabel = terminado
                                ? 'Finalizado'
                                : hoyos == 0
                                    ? 'Por salir'
                                    : 'Hoyo $hoyoActual';

                            final Color hoyoColor = terminado
                                ? const Color(0xFF2C5545)
                                : hoyos == 0
                                    ? Colors.grey
                                    : Colors.orange;

                            return Container(
                              margin: const EdgeInsets.only(bottom: 8),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(14),
                                border: pos == 1
                                    ? Border.all(color: const Color(0xFFFFD700), width: 1.5)
                                    : null,
                                boxShadow: [
                                  BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 8, offset: const Offset(0, 2))
                                ],
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                                child: Row(
                                  children: [
                                    // Posición
                                    _buildBadgePosicion(pos),
                                    const SizedBox(width: 10),

                                    // Foto
                                    CircleAvatar(
                                      radius: 20,
                                      backgroundColor: Colors.grey.shade200,
                                      backgroundImage: (p['photo_url'] != null && (p['photo_url'] as String).isNotEmpty)
                                          ? NetworkImage(p['photo_url'])
                                          : null,
                                      child: (p['photo_url'] == null || (p['photo_url'] as String).isEmpty)
                                          ? const Icon(Icons.person, size: 20, color: Colors.grey)
                                          : null,
                                    ),
                                    const SizedBox(width: 12),

                                    // Nombre + hoyo
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            p['name'] ?? 'Jugador',
                                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          const SizedBox(height: 3),
                                          Row(
                                            children: [
                                              Icon(
                                                terminado ? Icons.check_circle : Icons.golf_course,
                                                size: 13, color: hoyoColor,
                                              ),
                                              const SizedBox(width: 4),
                                              Text(hoyoLabel,
                                                  style: TextStyle(fontSize: 12, color: hoyoColor, fontWeight: FontWeight.w500)),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),

                                    // Gross total — número de golpes
                                    Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          gross > 0 ? '$gross' : '-',
                                          style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: Colors.black87, height: 1.0),
                                        ),
                                        const Text('GROSS', style: TextStyle(fontSize: 9, color: Colors.grey, letterSpacing: 0.8)),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
            ),

            // ── PIE ───────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text('By FESAGOLF · TeeClub',
                  style: TextStyle(fontSize: 11, color: Colors.grey.shade400, letterSpacing: 1)),
            ),
          ],
        ),
      ),
    );
  }
}
