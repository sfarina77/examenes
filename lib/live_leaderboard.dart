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

  // Calcula el Course Handicap para El Encanto (Blancas)
  int _calcularCourseHandicap(dynamic hcpIndex) {
    if (hcpIndex == null) return 0;
    final hi = (hcpIndex as num).toDouble();
    return (hi * (126 / 113) + (67.8 - 72)).round();
  }

  // Formato estilo PGA: score relativo al par de los hoyos jugados.
  // 0 -> "E" (even), positivo -> "+n", negativo -> "-n" (el signo ya viene
  // incluido en el número negativo, solo agregamos el "+" si es positivo).
  String _formatoPar(int toPar) {
    if (toPar == 0) return 'E';
    return toPar > 0 ? '+$toPar' : '$toPar';
  }

  Color _colorPosicion(int pos) {
    if (pos == 1) return const Color(0xFFFFD700); // Oro
    if (pos == 2) return const Color(0xFFC0C0C0); // Plata
    if (pos == 3) return const Color(0xFFCD7F32); // Bronce
    return const Color(0xFF1B5E20);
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

  Widget _buildStatBox(String label, String value, Color valueColor) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(value, style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: valueColor)),
        const SizedBox(height: 2),
        Text(label, style: const TextStyle(fontSize: 9, color: Colors.grey, letterSpacing: 0.5)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final hora = '${_lastUpdate.hour.toString().padLeft(2, '0')}:${_lastUpdate.minute.toString().padLeft(2, '0')}';

    return Scaffold(
      backgroundColor: const Color(0xFFF4F1EA),
      appBar: Navigator.canPop(context)
          ? AppBar(
              backgroundColor: const Color(0xFF1B5E20),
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
                color: Color(0xFF1B5E20),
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

            // ── ENCABEZADO DE COLUMNAS ────────────────────────────
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Row(
                children: [
                  const SizedBox(width: 44), // espacio posición
                  const SizedBox(width: 8),
                  const Expanded(child: Text('JUGADOR', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.grey, letterSpacing: 1))),
                  SizedBox(width: 48, child: Center(child: const Text('HCP', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.grey, letterSpacing: 1)))),
                  SizedBox(width: 48, child: Center(child: const Text('GRS', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.grey, letterSpacing: 1)))),
                  SizedBox(width: 48, child: Center(child: const Text('NETO', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.grey, letterSpacing: 1)))),
                  SizedBox(width: 44, child: Center(child: const Text('PTS', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.grey, letterSpacing: 1)))),
                ],
              ),
            ),

            // ── LISTA ─────────────────────────────────────────────
            Expanded(
              child: isLoading && leaderboardData.isEmpty
                  ? const Center(child: CircularProgressIndicator(color: Color(0xFF1B5E20)))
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
                            final int pos = index + 1;
                            final int courseHcp = (p['course_handicap'] as num?)?.toInt()
                                ?? _calcularCourseHandicap(p['handicap_index']);
                            final int gross    = (p['total_gross'] as num?)?.toInt() ?? 0;
                            final int neto     = (p['total_net'] as num?)?.toInt() ?? (gross - courseHcp);
                            final int grossToPar = (p['gross_to_par'] as num?)?.toInt() ?? 0;
                            final int pts      = (p['total_stableford'] as num?)?.toInt() ?? 0;
                            final int hoyos    = (p['holes_played'] as num?)?.toInt() ?? 0;
                            final int hoyoActual = (p['current_hole'] as num?)?.toInt() ?? 1;
                            final int startTee   = (p['starting_tee'] as num?)?.toInt() ?? 1;
                            final bool terminado = hoyos >= 18;

                            // Etiqueta de progreso
                            String progreso;
                            if (terminado) {
                              progreso = 'Finalizado';
                            } else if (hoyos == 0) {
                              progreso = 'Sale del T$startTee';
                            } else {
                              progreso = 'En hoyo $hoyoActual  ($hoyos/18)';
                            }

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
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                child: Row(
                                  children: [
                                    // Posición
                                    _buildBadgePosicion(pos),
                                    const SizedBox(width: 8),

                                    // ✨ INYECTADO: foto pequeña del socio (carnet), a la
                                    // izquierda del nombre. Si no tiene foto o falla la
                                    // carga, cae a un ícono de persona.
                                    CircleAvatar(
                                      radius: 16,
                                      backgroundColor: Colors.grey.shade200,
                                      backgroundImage: (p['photo_url'] != null && (p['photo_url'] as String).isNotEmpty)
                                          ? NetworkImage(p['photo_url'])
                                          : null,
                                      child: (p['photo_url'] == null || (p['photo_url'] as String).isEmpty)
                                          ? const Icon(Icons.person, size: 16, color: Colors.grey)
                                          : null,
                                    ),
                                    const SizedBox(width: 10),

                                    // Nombre y progreso
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            p['name'] ?? 'Jugador',
                                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          const SizedBox(height: 2),
                                          Row(
                                            children: [
                                              Icon(
                                                terminado
                                                    ? Icons.check_circle
                                                    : hoyos == 0
                                                        ? Icons.flag_outlined
                                                        : Icons.golf_course,
                                                size: 12,
                                                color: terminado
                                                    ? const Color(0xFF1B5E20)
                                                    : hoyos == 0
                                                        ? Colors.grey
                                                        : Colors.orange,
                                              ),
                                              const SizedBox(width: 4),
                                              Text(
                                                progreso,
                                                style: TextStyle(
                                                    fontSize: 11,
                                                    color: terminado
                                                        ? const Color(0xFF1B5E20)
                                                        : hoyos == 0
                                                            ? Colors.grey
                                                            : Colors.orange,
                                                    fontWeight: FontWeight.w500),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),

                                    // HCP cancha
                                    SizedBox(width: 44, child: Center(child: _buildStatBox('HCP', '$courseHcp', Colors.blueGrey))),

                                    // Gross — estilo PGA: relativo al par de los hoyos jugados
                                    SizedBox(width: 44, child: Center(child: _buildStatBox('GROSS', hoyos > 0 ? _formatoPar(grossToPar) : '-', Colors.black87))),

                                    // Neto
                                    SizedBox(width: 44, child: Center(child: _buildStatBox('NETO', gross > 0 ? '$neto' : '-', Colors.blue.shade700))),

                                    // Puntos Stableford (destacado)
                                    SizedBox(
                                      width: 44,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF1B5E20).withValues(alpha: 0.08),
                                          borderRadius: BorderRadius.circular(8),
                                        ),
                                        child: Column(
                                          children: [
                                            Text('$pts', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: Color(0xFF1B5E20))),
                                            const Text('PTS', style: TextStyle(fontSize: 9, color: Colors.grey, letterSpacing: 0.5)),
                                          ],
                                        ),
                                      ),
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
