import 'package:flutter/material.dart';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'main.dart'; // TeeClubAppBar

// ═══════════════════════════════════════════════════════════════════════════
// ranking_golf_screen.dart — Ranking anual del Torneo El Encanto.
// Muestra los datos oficiales (GET /golf/ranking): categorías (Campeonato, A,
// B, C, Senior, Super Senior, Damas A/B) con puntos por mes + sumatoria.
// Filtro por categoría (chips) y desglose mensual expandible por jugador.
// ═══════════════════════════════════════════════════════════════════════════

const _kApiBase = 'https://paragon-api-dev-626760352198.us-central1.run.app';
const _kVerde = Color(0xFF2C5545);
const _kArena = Color(0xFFD9C5B2);
const _kTierra = Color(0xFF8C7A6B);
const _kBordeArena = Color(0xFFE6DFD5);
const _kSage = Color(0xFFEAF1EC);

class RankingGolfScreen extends StatefulWidget {
  const RankingGolfScreen({super.key});
  @override
  State<RankingGolfScreen> createState() => _RankingGolfScreenState();
}

class _RankingGolfScreenState extends State<RankingGolfScreen> {
  bool _cargando = true;
  String? _error;
  String _titulo = 'Torneo Ranking El Encanto 2026';
  String _actualizado = '';
  List<String> _meses = [];
  List<dynamic> _categorias = [];
  int _catSel = 0;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() { _cargando = true; _error = null; });
    try {
      final r = await http.get(Uri.parse('$_kApiBase/golf/ranking'));
      final j = jsonDecode(r.body);
      if (r.statusCode == 200 && j['success'] == true) {
        setState(() {
          _titulo = j['titulo'] ?? _titulo;
          _actualizado = (j['actualizado'] ?? '').toString();
          _meses = List<String>.from(j['meses'] ?? []);
          _categorias = j['categorias'] ?? [];
          _cargando = false;
        });
      } else {
        setState(() { _error = 'No se pudo cargar el ranking.'; _cargando = false; });
      }
    } catch (_) {
      setState(() { _error = 'Error de conexión. Revisa tu internet e intenta de nuevo.'; _cargando = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFAFAFA),
      appBar: const TeeClubAppBar(titulo: 'Ranking El Encanto'),
      body: _cargando
          ? const Center(child: CircularProgressIndicator(color: _kVerde))
          : _error != null
              ? Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: _kTierra)),
                    const SizedBox(height: 12),
                    ElevatedButton(
                      onPressed: _cargar,
                      style: ElevatedButton.styleFrom(backgroundColor: _kVerde, foregroundColor: Colors.white),
                      child: const Text('Reintentar'),
                    ),
                  ]),
                )
              : _contenido(),
    );
  }

  Widget _contenido() {
    if (_categorias.isEmpty) return const Center(child: Text('Sin datos de ranking.'));
    final cat = _categorias[_catSel];
    final jugadores = (cat['jugadores'] as List?) ?? [];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 2),
          child: Text(_titulo, style: Theme.of(context).textTheme.headlineSmall?.copyWith(color: _kVerde, fontWeight: FontWeight.w700)),
        ),
        if (_actualizado.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text('Actualizado: ${_mesActualizado(_actualizado)}  ·  Toca un jugador para ver el detalle por mes',
                style: const TextStyle(color: _kTierra, fontSize: 12)),
          ),
        SizedBox(
          height: 46,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            itemCount: _categorias.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (ctx, i) {
              final sel = i == _catSel;
              return Center(
                child: ChoiceChip(
                  label: Text('${_categorias[i]['categoria']}'),
                  selected: sel,
                  onSelected: (_) => setState(() => _catSel = i),
                  selectedColor: _kVerde,
                  backgroundColor: Colors.white,
                  labelStyle: TextStyle(color: sel ? Colors.white : _kTierra, fontWeight: FontWeight.w600, fontSize: 13),
                  shape: StadiumBorder(side: BorderSide(color: sel ? _kVerde : _kArena)),
                  showCheckmark: false,
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 4),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 20),
            itemCount: jugadores.length,
            itemBuilder: (ctx, i) => _filaJugador(jugadores[i]),
          ),
        ),
      ],
    );
  }

  Widget _filaJugador(dynamic j) {
    final pos = j['pos'] ?? 0;
    final total = j['total'];
    final mensual = (j['mensual'] as List?) ?? [];
    final top3 = pos is int && pos <= 3;
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _kBordeArena),
      ),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
          leading: Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: top3 ? _kVerde : _kSage,
              borderRadius: BorderRadius.circular(9),
            ),
            child: Text('$pos', style: TextStyle(color: top3 ? Colors.white : _kVerde, fontWeight: FontWeight.bold, fontSize: 14)),
          ),
          title: Text(_fmtNombre(j['nombre']), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15, color: Color(0xFF2C3A34))),
          trailing: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(_fmt(total), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: _kVerde)),
              const Text('pts', style: TextStyle(fontSize: 10, color: _kTierra)),
            ],
          ),
          childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (int m = 0; m < _meses.length; m++) _chipMes(_meses[m], m < mensual.length ? mensual[m] : null),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _chipMes(String mes, dynamic val) {
    final has = val is num && val > 0;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: has ? _kSage : const Color(0xFFF3F1EC),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text('$mes  ${val == null ? '—' : _fmt(val)}',
          style: TextStyle(fontSize: 12, color: has ? _kVerde : _kTierra, fontWeight: has ? FontWeight.w600 : FontWeight.w400)),
    );
  }

  String _fmt(dynamic v) {
    if (v == null) return '—';
    if (v is int) return '$v';
    if (v is num) {
      return v == v.roundToDouble() ? '${v.toInt()}' : v.toString().replaceAll('.', ',');
    }
    return '$v';
  }

  String _fmtNombre(String? n) => (n ?? '')
      .split(' ')
      .map((w) => w.isEmpty ? w : w[0] + w.substring(1).toLowerCase())
      .join(' ');

  String _mesActualizado(String yyyymm) {
    const nombres = ['', 'Enero', 'Febrero', 'Marzo', 'Abril', 'Mayo', 'Junio', 'Julio', 'Agosto', 'Septiembre', 'Octubre', 'Noviembre', 'Diciembre'];
    final partes = yyyymm.split('-');
    if (partes.length == 2) {
      final m = int.tryParse(partes[1]) ?? 0;
      if (m >= 1 && m <= 12) return '${nombres[m]} ${partes[0]}';
    }
    return yyyymm;
  }
}
