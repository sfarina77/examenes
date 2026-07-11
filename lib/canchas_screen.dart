import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';

// ═══════════════════════════════════════════════════════════════════════════
// canchas_screen.dart — Reserva de canchas de raqueta (tenis / squash / pádel).
//
// Fase 3 del feature de canchas: el backend (canchas.js) y el panel admin ya
// existían; esto conecta la APP Flutter a esos endpoints. Dos pantallas:
//   • ReservaCanchasScreen  → agenda del día por cancha + reservar.
//   • MisReservasCanchasScreen → mis reservas próximas + cancelar.
//
// Reglas de negocio (las valida el backend, acá solo se guía al usuario):
//   • Bloques de 45 min. Una reserva toma la cancha completa.
//   • 1 bloque solo, o 2 seguidos (90 min) SOLO si registras ≥1 socio
//     acompañante. Máx 2 consecutivos.
//
// Endpoints (base = Cloud Run paragon-api-dev):
//   GET  /canchas/agenda?club_id=1&fecha=YYYY-MM-DD[&deporte=]
//   POST /canchas/reservar  { club_id, cancha_id, fecha, hora_inicio, bloques, titular_id, acompanantes:[] }
//   GET  /canchas/mis-reservas?user_id=..
//   POST /canchas/cancelar  { user_id, reserva_id | grupo_id }
//   GET  /members?user_id=..  (picker de socios acompañantes)
// ═══════════════════════════════════════════════════════════════════════════

const String _kApiBase = 'https://paragon-api-dev-626760352198.us-central1.run.app';
const int _kClubId = 1;

const Color _kVerde = Color(0xFF2C5545);
const Color _kMorado = Color(0xFF6A1B9A);

IconData _iconoDeporte(String? deporte) {
  switch (deporte) {
    case 'tenis':
      return Icons.sports_tennis;
    case 'padel':
      return Icons.sports_tennis;
    case 'squash':
      return Icons.sports_handball;
    case 'pickleball':
      return Icons.sports_tennis;
    default:
      return Icons.sports_tennis;
  }
}

String _nombreDeporte(String? deporte) {
  switch (deporte) {
    case 'tenis':
      return 'Tenis';
    case 'padel':
      return 'Pádel';
    case 'squash':
      return 'Squash';
    case 'pickleball':
      return 'Pickleball';
    default:
      return deporte ?? '';
  }
}

// ════════════════════════════════════════════════════════════════════
// PANTALLA 1 — Reservar cancha
// ════════════════════════════════════════════════════════════════════
class ReservaCanchasScreen extends StatefulWidget {
  final int userId;
  final String userName;
  const ReservaCanchasScreen({super.key, required this.userId, required this.userName});

  @override
  State<ReservaCanchasScreen> createState() => _ReservaCanchasScreenState();
}

class _ReservaCanchasScreenState extends State<ReservaCanchasScreen> {
  DateTime _fecha = DateTime.now();
  String? _deporte; // null = todas
  bool _cargando = true;
  String? _error;
  List<dynamic> _canchas = [];

  static const _deportes = [
    {'label': 'Todas', 'val': null},
    {'label': 'Tenis', 'val': 'tenis'},
    {'label': 'Squash', 'val': 'squash'},
    {'label': 'Pádel', 'val': 'padel'},
    {'label': 'Pickleball', 'val': 'pickleball'},
  ];

  @override
  void initState() {
    super.initState();
    _cargarAgenda();
  }

  String get _fechaStr => DateFormat('yyyy-MM-dd').format(_fecha);

  Future<void> _cargarAgenda() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final q = StringBuffer('$_kApiBase/canchas/agenda?club_id=$_kClubId&fecha=$_fechaStr');
      if (_deporte != null) q.write('&deporte=$_deporte');
      final resp = await http.get(Uri.parse(q.toString())).timeout(const Duration(seconds: 12));
      final body = json.decode(resp.body);
      if (resp.statusCode == 200 && body['success'] == true) {
        setState(() => _canchas = body['data'] ?? []);
      } else {
        setState(() => _error = body['error']?.toString() ?? 'No se pudo cargar la agenda.');
      }
    } catch (e) {
      setState(() => _error = 'Sin conexión con el servidor.');
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFAFAFA),
      appBar: AppBar(
        title: const Text('Reservar cancha'),
        backgroundColor: _kMorado,
        foregroundColor: Colors.white,
      ),
      body: Column(
        children: [
          _selectorFecha(),
          _selectorDeporte(),
          const Divider(height: 1),
          Expanded(child: _cuerpo()),
        ],
      ),
    );
  }

  Widget _selectorFecha() {
    // Próximos 14 días como chips horizontales.
    final dias = List.generate(14, (i) => DateTime.now().add(Duration(days: i)));
    return SizedBox(
      height: 84,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        itemCount: dias.length,
        itemBuilder: (context, i) {
          final d = dias[i];
          final sel = DateFormat('yyyy-MM-dd').format(d) == _fechaStr;
          return GestureDetector(
            onTap: () {
              setState(() => _fecha = d);
              _cargarAgenda();
            },
            child: Container(
              width: 56,
              margin: const EdgeInsets.symmetric(horizontal: 4),
              decoration: BoxDecoration(
                color: sel ? _kMorado : Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: sel ? _kMorado : Colors.grey.shade300),
              ),
              // FittedBox: la columna se escala para caber siempre, sin
              // importar el tamaño de texto del sistema (evita el overflow).
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      DateFormat('EEE', 'es').format(d).toUpperCase(),
                      style: TextStyle(fontSize: 11, color: sel ? Colors.white70 : Colors.grey),
                    ),
                    Text(
                      DateFormat('d').format(d),
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: sel ? Colors.white : Colors.black87),
                    ),
                    Text(
                      DateFormat('MMM', 'es').format(d),
                      style: TextStyle(fontSize: 10, color: sel ? Colors.white70 : Colors.grey),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _selectorDeporte() {
    return SizedBox(
      height: 46,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        children: _deportes.map((d) {
          final sel = _deporte == d['val'];
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: Text(d['label'] as String),
              selected: sel,
              selectedColor: _kMorado.withValues(alpha: 0.15),
              onSelected: (_) {
                setState(() => _deporte = d['val']);
                _cargarAgenda();
              },
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _cuerpo() {
    if (_cargando) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_error!, style: const TextStyle(color: Colors.grey)),
            const SizedBox(height: 12),
            ElevatedButton(onPressed: _cargarAgenda, child: const Text('Reintentar')),
          ],
        ),
      );
    }
    if (_canchas.isEmpty) {
      return const Center(child: Text('No hay canchas para mostrar.', style: TextStyle(color: Colors.grey)));
    }
    return RefreshIndicator(
      onRefresh: _cargarAgenda,
      child: ListView.builder(
        padding: const EdgeInsets.all(12),
        itemCount: _canchas.length,
        itemBuilder: (context, i) => _cardCancha(_canchas[i]),
      ),
    );
  }

  Widget _cardCancha(Map<String, dynamic> cancha) {
    final slots = (cancha['slots'] as List?) ?? [];
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(_iconoDeporte(cancha['deporte']), color: _kMorado),
                const SizedBox(width: 8),
                Text(cancha['nombre']?.toString() ?? '', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                const SizedBox(width: 8),
                Text(_nombreDeporte(cancha['deporte']), style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: slots.map<Widget>((s) => _chipSlot(cancha, s)).toList(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _chipSlot(Map<String, dynamic> cancha, Map<String, dynamic> slot) {
    final estado = slot['estado']?.toString() ?? 'libre';
    final hora = slot['inicio']?.toString() ?? '';
    if (estado == 'libre') {
      return ActionChip(
        label: Text(hora, style: const TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: const Color(0xFFE8F5E9),
        side: const BorderSide(color: _kVerde),
        labelStyle: const TextStyle(color: _kVerde),
        onPressed: () => _abrirReserva(cancha, slot),
      );
    }
    if (estado == 'confirmada') {
      final titular = slot['titular_nombre']?.toString() ?? 'Reservado';
      return Chip(
        avatar: const Icon(Icons.person, size: 16, color: Colors.white),
        label: Text('$hora · $titular', style: const TextStyle(fontSize: 11, color: Colors.white)),
        backgroundColor: Colors.grey.shade500,
      );
    }
    if (estado == 'bloqueada') {
      return Chip(
        avatar: const Icon(Icons.block, size: 16, color: Colors.white),
        label: Text('$hora · ${slot['bloqueo_motivo'] ?? 'Bloqueado'}', style: const TextStyle(fontSize: 11, color: Colors.white)),
        backgroundColor: const Color(0xFFEF6C00),
      );
    }
    // pasado
    return Chip(
      label: Text(hora, style: TextStyle(fontSize: 11, color: Colors.grey.shade500)),
      backgroundColor: Colors.grey.shade200,
    );
  }

  void _abrirReserva(Map<String, dynamic> cancha, Map<String, dynamic> slot) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => _HojaReserva(
        userId: widget.userId,
        cancha: cancha,
        slot: slot,
        fecha: _fechaStr,
        fechaLinda: DateFormat("EEEE d 'de' MMMM", 'es').format(_fecha),
        onReservado: () {
          Navigator.pop(context);
          _cargarAgenda();
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('¡Reserva confirmada!'), backgroundColor: _kVerde),
          );
        },
      ),
    );
  }
}

// ── Hoja inferior de reserva (elegir bloques + acompañantes) ──────────
class _HojaReserva extends StatefulWidget {
  final int userId;
  final Map<String, dynamic> cancha;
  final Map<String, dynamic> slot;
  final String fecha;
  final String fechaLinda;
  final VoidCallback onReservado;
  const _HojaReserva({
    required this.userId,
    required this.cancha,
    required this.slot,
    required this.fecha,
    required this.fechaLinda,
    required this.onReservado,
  });

  @override
  State<_HojaReserva> createState() => _HojaReservaState();
}

class _HojaReservaState extends State<_HojaReserva> {
  int _bloques = 1;
  bool _enviando = false;
  String? _error;

  // Acompañantes seleccionados: [{user_id, nombre}]
  final List<Map<String, dynamic>> _acompanantes = [];

  Future<void> _agregarAcompanante() async {
    final elegido = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => _PickerSocios(
        userId: widget.userId,
        excluir: [widget.userId, ..._acompanantes.map((a) => a['user_id'] as int)],
      ),
    );
    if (elegido != null) {
      setState(() => _acompanantes.add(elegido));
    }
  }

  Future<void> _reservar() async {
    if (_bloques >= 2 && _acompanantes.isEmpty) {
      setState(() => _error = 'Para 90 minutos (2 bloques) necesitas al menos un socio acompañante.');
      return;
    }
    setState(() {
      _enviando = true;
      _error = null;
    });
    try {
      final resp = await http
          .post(
            Uri.parse('$_kApiBase/canchas/reservar'),
            headers: {'Content-Type': 'application/json'},
            body: json.encode({
              'club_id': _kClubId,
              'cancha_id': widget.cancha['cancha_id'],
              'fecha': widget.fecha,
              'hora_inicio': widget.slot['inicio'],
              'bloques': _bloques,
              'titular_id': widget.userId,
              'acompanantes': _acompanantes.map((a) => a['user_id']).toList(),
            }),
          )
          .timeout(const Duration(seconds: 12));
      final body = json.decode(resp.body);
      if ((resp.statusCode == 200 || resp.statusCode == 201) && body['success'] == true) {
        widget.onReservado();
      } else {
        setState(() => _error = body['error']?.toString() ?? 'No se pudo reservar.');
      }
    } catch (e) {
      setState(() => _error = 'Sin conexión con el servidor.');
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hora = widget.slot['inicio']?.toString() ?? '';
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(_iconoDeporte(widget.cancha['deporte']), color: _kMorado),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  widget.cancha['nombre']?.toString() ?? '',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text('${widget.fechaLinda} · $hora', style: TextStyle(color: Colors.grey.shade700)),
          const SizedBox(height: 20),
          const Text('Duración', style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Row(
            children: [
              _botonBloques(1, '45 min', '1 bloque'),
              const SizedBox(width: 10),
              _botonBloques(2, '90 min', '2 bloques'),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Acompañantes', style: TextStyle(fontWeight: FontWeight.bold)),
              TextButton.icon(
                onPressed: _agregarAcompanante,
                icon: const Icon(Icons.person_add, size: 18),
                label: const Text('Agregar'),
              ),
            ],
          ),
          if (_bloques >= 2 && _acompanantes.isEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                'Obligatorio ≥1 socio para 90 minutos.',
                style: TextStyle(fontSize: 12, color: Colors.orange.shade800),
              ),
            ),
          if (_acompanantes.isEmpty)
            Text('Ninguno.', style: TextStyle(color: Colors.grey.shade500))
          else
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: _acompanantes
                  .map((a) => Chip(
                        label: Text(a['nombre']?.toString() ?? ''),
                        onDeleted: () => setState(() => _acompanantes.remove(a)),
                      ))
                  .toList(),
            ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: const TextStyle(color: Colors.red)),
          ],
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _enviando ? null : _reservar,
              style: ElevatedButton.styleFrom(
                backgroundColor: _kVerde,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              child: _enviando
                  ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Text('Confirmar reserva', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _botonBloques(int n, String titulo, String sub) {
    final sel = _bloques == n;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() {
          _bloques = n;
          _error = null;
        }),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: sel ? _kMorado.withValues(alpha: 0.12) : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: sel ? _kMorado : Colors.grey.shade300, width: sel ? 2 : 1),
          ),
          child: Column(
            children: [
              Text(titulo, style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: sel ? _kMorado : Colors.black87)),
              Text(sub, style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Picker de socios acompañantes (busca en /members) ────────────────
class _PickerSocios extends StatefulWidget {
  final int userId;
  final List<int> excluir;
  const _PickerSocios({required this.userId, required this.excluir});

  @override
  State<_PickerSocios> createState() => _PickerSociosState();
}

class _PickerSociosState extends State<_PickerSocios> {
  bool _cargando = true;
  List<dynamic> _socios = [];
  String _busqueda = '';

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final resp = await http
          .get(Uri.parse('$_kApiBase/members?user_id=${widget.userId}'))
          .timeout(const Duration(seconds: 12));
      if (resp.statusCode == 200) {
        final data = json.decode(resp.body)['data'] ?? [];
        setState(() => _socios = data);
      }
    } catch (_) {
      // deja la lista vacía
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final filtrados = _socios.where((m) {
      final id = int.tryParse(m['user_id'].toString());
      if (id == null || widget.excluir.contains(id)) return false;
      if (_busqueda.isEmpty) return true;
      final nombre = '${m['first_name'] ?? ''} ${m['last_name'] ?? ''}'.toLowerCase();
      return nombre.contains(_busqueda.toLowerCase());
    }).toList();

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.7,
        child: Column(
          children: [
            const SizedBox(height: 12),
            Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2))),
            Padding(
              padding: const EdgeInsets.all(12),
              child: TextField(
                autofocus: true,
                decoration: InputDecoration(
                  hintText: 'Buscar socio…',
                  prefixIcon: const Icon(Icons.search),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  isDense: true,
                ),
                onChanged: (v) => setState(() => _busqueda = v),
              ),
            ),
            Expanded(
              child: _cargando
                  ? const Center(child: CircularProgressIndicator())
                  : filtrados.isEmpty
                      ? Center(child: Text(_busqueda.isEmpty ? 'No hay socios disponibles.' : 'Sin resultados.', style: const TextStyle(color: Colors.grey)))
                      : ListView.builder(
                          itemCount: filtrados.length,
                          itemBuilder: (context, i) {
                            final m = filtrados[i];
                            final nombre = '${m['first_name'] ?? ''} ${m['last_name'] ?? ''}'.trim();
                            return ListTile(
                              leading: const CircleAvatar(child: Icon(Icons.person)),
                              title: Text(nombre),
                              onTap: () => Navigator.pop(context, {
                                'user_id': int.tryParse(m['user_id'].toString()),
                                'nombre': nombre,
                              }),
                            );
                          },
                        ),
            ),
          ],
        ),
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════════
// PANTALLA 2 — Mis reservas
// ════════════════════════════════════════════════════════════════════
class MisReservasCanchasScreen extends StatefulWidget {
  final int userId;
  final String userName;
  const MisReservasCanchasScreen({super.key, required this.userId, required this.userName});

  @override
  State<MisReservasCanchasScreen> createState() => _MisReservasCanchasScreenState();
}

class _MisReservasCanchasScreenState extends State<MisReservasCanchasScreen> {
  bool _cargando = true;
  String? _error;
  List<dynamic> _reservas = [];

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final resp = await http
          .get(Uri.parse('$_kApiBase/canchas/mis-reservas?user_id=${widget.userId}'))
          .timeout(const Duration(seconds: 12));
      final body = json.decode(resp.body);
      if (resp.statusCode == 200 && body['success'] == true) {
        setState(() => _reservas = body['data'] ?? []);
      } else {
        setState(() => _error = body['error']?.toString() ?? 'No se pudieron cargar tus reservas.');
      }
    } catch (e) {
      setState(() => _error = 'Sin conexión con el servidor.');
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  // Agrupa por grupo_id para no mostrar los 2 bloques de 90 min como filas
  // separadas (misma reserva). Los de 1 bloque (grupo_id null) van sueltos.
  List<Map<String, dynamic>> get _agrupadas {
    final Map<String, Map<String, dynamic>> porGrupo = {};
    final List<Map<String, dynamic>> sueltas = [];
    for (final r in _reservas) {
      final gid = r['grupo_id']?.toString();
      if (gid == null || gid.isEmpty) {
        sueltas.add(Map<String, dynamic>.from(r));
      } else if (porGrupo.containsKey(gid)) {
        // extiende la hora_fin al bloque más tardío
        porGrupo[gid]!['hora_fin'] = r['hora_fin'];
      } else {
        porGrupo[gid] = Map<String, dynamic>.from(r);
      }
    }
    return [...porGrupo.values, ...sueltas]
      ..sort((a, b) {
        final c = (a['fecha']?.toString() ?? '').compareTo(b['fecha']?.toString() ?? '');
        return c != 0 ? c : (a['hora_inicio']?.toString() ?? '').compareTo(b['hora_inicio']?.toString() ?? '');
      });
  }

  Future<void> _cancelar(Map<String, dynamic> r) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Cancelar reserva'),
        content: Text('¿Cancelar tu reserva en ${r['cancha']} el ${r['fecha']} a las ${r['hora_inicio']}?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('No')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Sí, cancelar', style: TextStyle(color: Colors.red))),
        ],
      ),
    );
    if (confirmar != true) return;

    try {
      final gid = r['grupo_id']?.toString();
      final resp = await http.post(
        Uri.parse('$_kApiBase/canchas/cancelar'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'user_id': widget.userId,
          if (gid != null && gid.isNotEmpty) 'grupo_id': gid else 'reserva_id': r['reserva_id'],
        }),
      ).timeout(const Duration(seconds: 12));
      final body = json.decode(resp.body);
      if (resp.statusCode == 200 && body['success'] == true) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Reserva cancelada.'), backgroundColor: Colors.grey),
          );
        }
        _cargar();
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(body['error']?.toString() ?? 'No se pudo cancelar.'), backgroundColor: Colors.red),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Sin conexión con el servidor.'), backgroundColor: Colors.red),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFAFAFA),
      appBar: AppBar(
        title: const Text('Mis reservas'),
        backgroundColor: _kMorado,
        foregroundColor: Colors.white,
      ),
      body: _cargando
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_error!, style: const TextStyle(color: Colors.grey)),
                      const SizedBox(height: 12),
                      ElevatedButton(onPressed: _cargar, child: const Text('Reintentar')),
                    ],
                  ),
                )
              : _agrupadas.isEmpty
                  ? const Center(child: Text('No tienes reservas próximas.', style: TextStyle(color: Colors.grey)))
                  : RefreshIndicator(
                      onRefresh: _cargar,
                      child: ListView.builder(
                        padding: const EdgeInsets.all(12),
                        itemCount: _agrupadas.length,
                        itemBuilder: (context, i) => _cardReserva(_agrupadas[i]),
                      ),
                    ),
    );
  }

  Widget _cardReserva(Map<String, dynamic> r) {
    final acompanantes = (r['acompanantes'] as List?) ?? [];
    DateTime? f;
    try {
      f = DateTime.parse(r['fecha'].toString());
    } catch (_) {}
    final fechaLinda = f != null ? DateFormat("EEEE d 'de' MMMM", 'es').format(f) : r['fecha']?.toString() ?? '';
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Icon(_iconoDeporte(r['deporte']), color: _kMorado, size: 32),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(r['cancha']?.toString() ?? '', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  Text(fechaLinda, style: TextStyle(color: Colors.grey.shade700, fontSize: 13)),
                  Text('${r['hora_inicio']} – ${r['hora_fin']}', style: const TextStyle(fontWeight: FontWeight.w600)),
                  if (acompanantes.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text('Con: ${acompanantes.join(', ')}', style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                    ),
                ],
              ),
            ),
            IconButton(
              icon: const Icon(Icons.cancel, color: Colors.red),
              tooltip: 'Cancelar',
              onPressed: () => _cancelar(r),
            ),
          ],
        ),
      ),
    );
  }
}
