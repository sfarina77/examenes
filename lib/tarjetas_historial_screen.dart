import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import 'main.dart'; // TeeClubAppBar, ScorecardScreen

const _kApiBase = 'https://paragon-api-dev-626760352198.us-central1.run.app';

// ✨ Pantalla del botón "Tarjetas" del menú principal. Muestra el histórico
// de tarjetas YA FIRMADAS por el socio: una gráfica de barras con el
// progreso de sus últimos puntos Stableford y, debajo, los links a las
// últimas 10 tarjetas para volver a abrirlas / compartir el PDF.
class TarjetasHistorialScreen extends StatefulWidget {
  final int userId;
  final String userName;
  const TarjetasHistorialScreen({super.key, required this.userId, required this.userName});

  @override
  State<TarjetasHistorialScreen> createState() => _TarjetasHistorialScreenState();
}

class _TarjetasHistorialScreenState extends State<TarjetasHistorialScreen> {
  bool _cargando = true;
  String? _error;
  List<dynamic> _tarjetas = []; // más reciente primero (orden del backend)

  @override
  void initState() {
    super.initState();
    _cargarHistorial();
  }

  Future<void> _cargarHistorial() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final res = await http
          .get(Uri.parse('$_kApiBase/scores/historial?user_id=${widget.userId}&limit=10'))
          .timeout(const Duration(seconds: 10));
      final data = json.decode(res.body);
      if (data['success'] == true) {
        if (mounted) setState(() { _tarjetas = data['data']; _cargando = false; });
      } else {
        if (mounted) {
          setState(() {
          _error = data['error']?.toString() ?? 'No se pudo cargar el histórico.';
          _cargando = false;
        });
        }
      }
    } catch (e) {
      if (mounted) setState(() { _error = 'Error de conexión.'; _cargando = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const TeeClubAppBar(titulo: 'Mis Tarjetas'),
      backgroundColor: const Color(0xFFFAFAFA),
      body: RefreshIndicator(
        onRefresh: _cargarHistorial,
        child: _cargando
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? _buildError()
                : _tarjetas.isEmpty
                    ? _buildVacio()
                    : _buildContenido(),
      ),
    );
  }

  Widget _buildError() {
    return ListView(
      children: [
        const SizedBox(height: 80),
        Icon(Icons.error_outline, size: 48, color: Colors.red[300]),
        const SizedBox(height: 12),
        Center(child: Text(_error!, style: TextStyle(color: Colors.grey[600]))),
        const SizedBox(height: 12),
        Center(child: TextButton(onPressed: _cargarHistorial, child: const Text('Reintentar'))),
      ],
    );
  }

  Widget _buildVacio() {
    return ListView(
      children: const [
        SizedBox(height: 100),
        Icon(Icons.history_edu, size: 56, color: Colors.grey),
        SizedBox(height: 12),
        Center(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 32),
            child: Text(
              'Todavía no tienes tarjetas firmadas. Cuando termines y firmes una ronda, aparecerá aquí.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildContenido() {
    // Para la gráfica queremos orden cronológico (más antigua → más reciente).
    final paraGrafica = _tarjetas.reversed.toList();
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text('Progreso (puntos Stableford)',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Color(0xFF2C5545))),
        const SizedBox(height: 12),
        _GraficaBarras(tarjetas: paraGrafica),
        const SizedBox(height: 24),
        Text('Últimas ${_tarjetas.length} tarjeta${_tarjetas.length == 1 ? '' : 's'} firmada${_tarjetas.length == 1 ? '' : 's'}',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Color(0xFF2C5545))),
        const SizedBox(height: 8),
        ..._tarjetas.map((t) => _TarjetaTile(
              tarjeta: t,
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => ScorecardScreen(
                    teeTimeId: (t['tee_time_id'] as num).toInt(),
                    currentUserId: widget.userId,
                    timeString: _formatHoraCorta(t['slots_time']),
                    soloLectura: true,
                  ),
                ),
              ),
            )),
      ],
    );
  }
}

// ✨ Postgres devuelve los agregados (SUM/COUNT/ROUND) como String por el
// driver de node-postgres (para no perder precisión en BIGINT/numeric).
// Si se castea directo con `as num?` sobre un String, explota en runtime
// y deja la pantalla en blanco. Con esto soportamos String o num.
num _asNum(dynamic v) {
  if (v == null) return 0;
  if (v is num) return v;
  return num.tryParse(v.toString()) ?? 0;
}

String _formatHoraCorta(dynamic slotsTime) {
  if (slotsTime == null) return '';
  final s = slotsTime.toString();
  final partes = s.split(':');
  if (partes.length >= 2) return '${partes[0]}:${partes[1]}';
  return s;
}

String _formatFechaCorta(dynamic slotsDate) {
  if (slotsDate == null) return '';
  try {
    final d = DateTime.parse(slotsDate.toString());
    return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';
  } catch (_) {
    return '';
  }
}

String _formatFechaLarga(dynamic slotsDate) {
  if (slotsDate == null) return '-';
  try {
    final d = DateTime.parse(slotsDate.toString());
    return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
  } catch (_) {
    return slotsDate.toString();
  }
}

// ── Gráfica de barras (sin dependencias externas) ────────────────────────
class _GraficaBarras extends StatelessWidget {
  final List<dynamic> tarjetas;
  const _GraficaBarras({required this.tarjetas});

  @override
  Widget build(BuildContext context) {
    if (tarjetas.isEmpty) return const SizedBox.shrink();
    final puntos = tarjetas.map((t) => _asNum(t['total_stableford']).toInt()).toList();
    final maxPts = puntos.fold<int>(1, (a, b) => b > a ? b : a);
    const alturaMax = 110.0;

    return Container(
      height: 170,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 6, offset: const Offset(0, 2))],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: List.generate(tarjetas.length, (i) {
          final t = tarjetas[i];
          final pts = puntos[i];
          final alturaBarra = (pts / maxPts) * alturaMax;
          return Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text('$pts', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF2C5545))),
                  const SizedBox(height: 2),
                  Container(
                    height: alturaBarra.clamp(4.0, alturaMax),
                    decoration: const BoxDecoration(
                      color: Color(0xFF2C5545),
                      borderRadius: BorderRadius.vertical(top: Radius.circular(4)),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(_formatFechaCorta(t['slots_date']),
                      style: TextStyle(fontSize: 8, color: Colors.grey[600]), textAlign: TextAlign.center),
                ],
              ),
            ),
          );
        }),
      ),
    );
  }
}

// ── Fila de tarjeta pasada (link para abrirla) ────────────────────────────
class _TarjetaTile extends StatelessWidget {
  final dynamic tarjeta;
  final VoidCallback onTap;
  const _TarjetaTile({required this.tarjeta, required this.onTap});

  Future<void> _descargarPdf(BuildContext context) async {
    final url = tarjeta['scorecard_pdf_url']?.toString();
    if (url == null || url.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Esta tarjeta es de antes de que guardáramos el PDF — no está disponible para descargar.')),
      );
      return;
    }
    final uri = Uri.parse(url);
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo abrir el PDF.'), backgroundColor: Colors.red),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final fecha = _formatFechaLarga(tarjeta['slots_date']);
    final hora = _formatHoraCorta(tarjeta['slots_time']);
    final gross = tarjeta['total_gross'];
    final net = tarjeta['total_net'];
    final pts = tarjeta['total_stableford'];
    final curso = tarjeta['course_name'] ?? 'El Encanto';
    final tienePdf = (tarjeta['scorecard_pdf_url']?.toString() ?? '').isNotEmpty;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 4, offset: const Offset(0, 1))],
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        leading: const CircleAvatar(backgroundColor: Color(0xFFE8F0E5), child: Icon(Icons.history_edu, color: Color(0xFF2C5545))),
        title: Text('$fecha · $hora hrs', style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text('$curso  ·  Gross $gross  ·  Neto $net  ·  $pts pts'),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              icon: Icon(Icons.download_rounded, color: tienePdf ? const Color(0xFF2C5545) : Colors.grey.shade400),
              tooltip: 'Descargar PDF',
              onPressed: () => _descargarPdf(context),
            ),
            const Icon(Icons.chevron_right, color: Colors.grey),
          ],
        ),
        onTap: onTap,
      ),
    );
  }
}
