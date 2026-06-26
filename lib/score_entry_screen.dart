import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'dart:async';

const String _apiBase = 'https://paragon-api-dev-626760352198.us-central1.run.app';

class ScoreEntryScreen extends StatefulWidget {
  final int userId;
  final String userName;
  final int teeTimeId;
  final String teeTime;
  final int clubId;

  const ScoreEntryScreen({
    super.key,
    required this.userId,
    required this.userName,
    required this.teeTimeId,
    required this.teeTime,
    required this.clubId,
  });

  @override
  State<ScoreEntryScreen> createState() => _ScoreEntryScreenState();
}

class _ScoreEntryScreenState extends State<ScoreEntryScreen> {
  // { hole_number: gross_strokes }
  final Map<int, int> _scores = {};
  List<Map<String, int>> _holes = []; // [{hole_number, par, stroke_index}]
  bool _isLoading = true;
  bool _isSaving = false;
  int _currentHole = 1;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    await Future.wait([_fetchHoles(), _fetchMyScores()]);
    // Ir al primer hoyo sin score
    final nextHole = _findNextHole();
    setState(() {
      _currentHole = nextHole;
      _isLoading = false;
    });
  }

  int _findNextHole() {
    for (int h = 1; h <= 18; h++) {
      if (!_scores.containsKey(h)) return h;
    }
    return 18;
  }

  Future<void> _fetchHoles() async {
    try {
      final res = await http.get(
        Uri.parse('$_apiBase/course-holes?club_id=${widget.clubId}'),
      );
      if (res.statusCode == 200) {
        final data = json.decode(res.body);
        final list = (data['data'] as List).map<Map<String, int>>((h) => {
          'hole_number': (h['hole_number'] as num).toInt(),
          'par': (h['par'] as num).toInt(),
          'stroke_index': (h['stroke_index'] as num).toInt(),
        }).toList();
        if (mounted) setState(() => _holes = list);
      }
    } catch (_) {}
    // Fallback si no hay course_holes todavía
    if (_holes.isEmpty) {
      setState(() {
        _holes = List.generate(18, (i) => {
          'hole_number': i + 1,
          'par': [4,4,3,5,4,3,4,5,4,4,4,3,5,4,3,4,5,4][i],
          'stroke_index': i + 1,
        });
      });
    }
  }

  Future<void> _fetchMyScores() async {
    try {
      final res = await http.get(
        Uri.parse('$_apiBase/scores?user_id=${widget.userId}&tee_time_id=${widget.teeTimeId}'),
      );
      if (res.statusCode == 200) {
        final data = json.decode(res.body);
        final map = <int, int>{};
        for (var s in (data['data'] as List)) {
          map[(s['hole_number'] as num).toInt()] = (s['gross_strokes'] as num).toInt();
        }
        if (mounted) setState(() => _scores.addAll(map));
      }
    } catch (_) {}
  }

  Future<void> _saveScore(int hole, int strokes) async {
    setState(() {
      _scores[hole] = strokes;
      _isSaving = true;
    });
    try {
      await http.post(
        Uri.parse('$_apiBase/scores'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'user_id': widget.userId,
          'tee_time_id': widget.teeTimeId,
          'hole_number': hole,
          'gross_strokes': strokes,
        }),
      );
    } catch (_) {}
    if (mounted) setState(() => _isSaving = false);
    // Avanzar al siguiente hoyo automáticamente
    if (hole < 18) {
      setState(() => _currentHole = hole + 1);
    }
  }

  Map<String, int> _getHoleInfo(int hole) {
    return _holes.firstWhere(
      (h) => h['hole_number'] == hole,
      orElse: () => {'hole_number': hole, 'par': 4, 'stroke_index': hole},
    );
  }

  int get _totalGross => _scores.values.fold(0, (a, b) => a + b);
  int get _totalPar => _holes.fold(0, (a, h) => a + h['par']!);
  int get _holesPlayed => _scores.length;

  Color _scoreColor(int strokes, int par) {
    final diff = strokes - par;
    if (diff <= -2) return const Color(0xFFFFD700);   // Eagle+
    if (diff == -1) return const Color(0xFF1B5E20);   // Birdie
    if (diff == 0)  return Colors.black87;             // Par
    if (diff == 1)  return Colors.orange.shade700;    // Bogey
    return Colors.red.shade700;                        // Double+
  }

  String _scoreName(int strokes, int par) {
    final diff = strokes - par;
    if (diff <= -2) return 'Eagle';
    if (diff == -1) return 'Birdie';
    if (diff == 0)  return 'Par';
    if (diff == 1)  return 'Bogey';
    if (diff == 2)  return 'Doble';
    return '+$diff';
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        backgroundColor: Color(0xFFF4F1EA),
        body: Center(child: CircularProgressIndicator(color: Color(0xFF1B5E20))),
      );
    }

    final holeInfo = _getHoleInfo(_currentHole);
    final par = holeInfo['par']!;
    final si = holeInfo['stroke_index']!;
    final savedScore = _scores[_currentHole];

    return Scaffold(
      backgroundColor: const Color(0xFFF4F1EA),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1B5E20),
        foregroundColor: Colors.white,
        elevation: 0,
        title: Text(widget.userName,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        actions: [
          if (_isSaving)
            const Padding(
              padding: EdgeInsets.only(right: 16),
              child: SizedBox(width: 18, height: 18,
                  child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)),
            )
          else
            IconButton(
              icon: const Icon(Icons.leaderboard),
              tooltip: 'Ver Leaderboard',
              onPressed: () => Navigator.pushNamed(context, '/leaderboard'),
            ),
        ],
      ),
      body: Column(
        children: [
          // ── RESUMEN TOTAL ──────────────────────────────────
          Container(
            color: const Color(0xFF1B5E20),
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _summaryChip('HOYOS', '$_holesPlayed/18', Colors.white),
                _summaryChip('GROSS', _holesPlayed > 0 ? '$_totalGross' : '-', Colors.white),
                _summaryChip(
                  'vs PAR',
                  _holesPlayed > 0
                    ? (_totalGross - _totalPar > 0 ? '+${_totalGross - _totalPar}' : '${_totalGross - _totalPar}')
                    : '-',
                  _holesPlayed > 0 && _totalGross < _totalPar
                    ? Colors.greenAccent
                    : Colors.white,
                ),
              ],
            ),
          ),

          // ── SELECTOR DE HOYOS ──────────────────────────────
          Container(
            color: Colors.white,
            height: 52,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              itemCount: 18,
              itemBuilder: (ctx, i) {
                final h = i + 1;
                final done = _scores.containsKey(h);
                final active = h == _currentHole;
                return GestureDetector(
                  onTap: () => setState(() => _currentHole = h),
                  child: Container(
                    width: 36,
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    decoration: BoxDecoration(
                      color: active
                          ? const Color(0xFF1B5E20)
                          : done ? const Color(0xFF1B5E20).withValues(alpha: 0.12) : Colors.grey.shade100,
                      borderRadius: BorderRadius.circular(8),
                      border: active ? null : Border.all(color: Colors.grey.shade300),
                    ),
                    child: Center(
                      child: Text(
                        '$h',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: active ? Colors.white : done ? const Color(0xFF1B5E20) : Colors.grey.shade600,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),

          const SizedBox(height: 16),

          // ── CARD DEL HOYO ACTUAL ───────────────────────────
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Card(
              elevation: 4,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('HOYO $_currentHole',
                              style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: Color(0xFF1B5E20))),
                          Text('Par $par  ·  SI $si',
                              style: TextStyle(fontSize: 14, color: Colors.grey.shade600)),
                        ]),
                        if (savedScore != null)
                          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                            Text('$savedScore',
                                style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold,
                                    color: _scoreColor(savedScore, par))),
                            Text(_scoreName(savedScore, par),
                                style: TextStyle(fontSize: 12,
                                    color: _scoreColor(savedScore, par),
                                    fontWeight: FontWeight.w600)),
                          ]),
                      ],
                    ),

                    const SizedBox(height: 24),
                    const Text('¿Cuántos golpes?',
                        style: TextStyle(fontSize: 15, color: Colors.grey)),
                    const SizedBox(height: 12),

                    // Botones de strokes
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      alignment: WrapAlignment.center,
                      children: List.generate(10, (i) {
                        final strokes = i + 1;
                        final isSelected = savedScore == strokes;
                        final diff = strokes - par;
                        Color btnColor = Colors.grey.shade200;
                        if (isSelected) btnColor = _scoreColor(strokes, par);

                        return GestureDetector(
                          onTap: () => _saveScore(_currentHole, strokes),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 150),
                            width: 56,
                            height: 56,
                            decoration: BoxDecoration(
                              color: btnColor,
                              borderRadius: BorderRadius.circular(14),
                              boxShadow: isSelected
                                ? [BoxShadow(color: btnColor.withValues(alpha: 0.5), blurRadius: 8, offset: const Offset(0, 3))]
                                : [],
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text('$strokes',
                                    style: TextStyle(
                                      fontSize: 20, fontWeight: FontWeight.bold,
                                      color: isSelected ? Colors.white : Colors.black87,
                                    )),
                                if (diff != 0)
                                  Text(
                                    diff > 0 ? '+$diff' : '$diff',
                                    style: TextStyle(
                                      fontSize: 9,
                                      color: isSelected ? Colors.white70 : Colors.grey,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        );
                      }),
                    ),
                  ],
                ),
              ),
            ),
          ),

          const Spacer(),

          // ── SCORECARD COMPACTA ─────────────────────────────
          if (_holesPlayed > 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Card(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('SCORECARD',
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold,
                              color: Colors.grey, letterSpacing: 1)),
                      const SizedBox(height: 8),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: List.generate(18, (i) {
                            final h = i + 1;
                            final s = _scores[h];
                            final info = _getHoleInfo(h);
                            final p = info['par']!;
                            return Container(
                              width: 30,
                              margin: const EdgeInsets.only(right: 4),
                              child: Column(children: [
                                Text('$h', style: const TextStyle(fontSize: 9, color: Colors.grey)),
                                const SizedBox(height: 2),
                                Container(
                                  height: 28,
                                  decoration: BoxDecoration(
                                    color: s != null ? _scoreColor(s, p).withValues(alpha: 0.15) : Colors.grey.shade100,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Center(
                                    child: Text(
                                      s != null ? '$s' : '·',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.bold,
                                        color: s != null ? _scoreColor(s, p) : Colors.grey.shade300,
                                      ),
                                    ),
                                  ),
                                ),
                              ]),
                            );
                          }),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _summaryChip(String label, String value, Color color) {
    return Column(children: [
      Text(value, style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: color)),
      Text(label, style: TextStyle(fontSize: 9, color: color.withValues(alpha: 0.7), letterSpacing: 1)),
    ]);
  }
}
