import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';

// ═══════════════════════════════════════════════════════════════════════════
// solicitudes_eventos_screen.dart — Solicitud de eventos privados del socio.
//
// El socio llena una planilla (tipo de evento, fecha, horario, ambiente,
// invitados, etc.), la guarda como borrador o la envía, la modifica/cancela y
// sigue el avance por un flujo de estados. El admin gestiona desde el panel web.
//
// Pantallas:
//   • MisSolicitudesEventosScreen  → lista de solicitudes + botón "Solicitar".
//   • SolicitudEventoForm          → planilla (crear/editar).
//   • DetalleSolicitudEventoScreen → detalle + timeline + acciones del socio.
//
// Backend (base = Cloud Run paragon-api-dev), módulo solicitudes_eventos.js:
//   GET  /eventos/config?club_id=el_encanto
//   POST /eventos/solicitudes                     { ...campos, enviar }
//   GET  /eventos/solicitudes/mis?user_id=..
//   GET  /eventos/solicitudes/:id?user_id=..
//   PUT  /eventos/solicitudes/:id                 { user_id, ...campos }
//   POST /eventos/solicitudes/:id/enviar          { user_id }
//   POST /eventos/solicitudes/:id/cancelar        { user_id, motivo? }
//   POST /eventos/solicitudes/:id/responder-oferta { user_id, accion, nota? }
//
// Los links de áreas/fotos se copian al portapapeles (sin depender de
// url_launcher). Si prefieres abrirlos directo, cambia _abrirLink por
// launchUrl de url_launcher.
// ═══════════════════════════════════════════════════════════════════════════

const String _kApiBase = 'https://paragon-api-dev-626760352198.us-central1.run.app';
const String _kClubId = 'el_encanto';
const Color _kVerde = Color(0xFF2C5545);
const Color _kFondo = Color(0xFFFAFAFA);

const List<String> kTipoOrden = [
  'boda', 'matrimonio', 'cumpleanos', 'bautizo', 'comunion',
  'aniversario', 'corporativo', 'graduacion', 'quinceanera', 'otro',
];
const Map<String, String> kTipoEvento = {
  'boda': 'Boda', 'matrimonio': 'Matrimonio', 'cumpleanos': 'Cumpleaños',
  'bautizo': 'Bautizo', 'comunion': 'Primera comunión', 'aniversario': 'Aniversario',
  'corporativo': 'Corporativo', 'graduacion': 'Graduación', 'quinceanera': 'Quinceañera', 'otro': 'Otro',
};
const Map<String, String> kAmbiente = {
  'aire_libre': 'Aire libre', 'cerrado': 'Cerrado (techado)', 'mixto': 'Mixto',
};
const Map<String, String> kEstadoLabel = {
  'borrador': 'Borrador', 'recibida': 'Recibida', 'fecha_confirmada': 'Fecha confirmada',
  'propuesta_enviada': 'Propuesta lista', 'en_revision': 'En revisión',
  'oferta_aprobada': 'Aprobada por ti', 'pago_pendiente': 'Pago pendiente',
  'pago_aprobado': 'Pago confirmado', 'confirmado': 'Confirmado',
  'realizado': 'Realizado', 'cancelada': 'Cancelada', 'rechazada': 'Rechazada',
};
const Map<String, Color> kEstadoColor = {
  'borrador': Colors.grey, 'recibida': Colors.blue, 'fecha_confirmada': Colors.teal,
  'propuesta_enviada': Colors.indigo, 'en_revision': Colors.orange,
  'oferta_aprobada': Colors.cyan, 'pago_pendiente': Colors.deepOrange,
  'pago_aprobado': Colors.green, 'confirmado': Colors.green,
  'realizado': Colors.grey, 'cancelada': Colors.red, 'rechazada': Colors.red,
};

String _tipoTexto(Map s) => s['tipo_evento'] == 'otro'
    ? (s['tipo_evento_otro']?.toString().trim().isNotEmpty == true ? s['tipo_evento_otro'].toString() : 'Otro')
    : (kTipoEvento[s['tipo_evento']] ?? s['tipo_evento']?.toString() ?? '');

String _fmtFecha(String? f) {
  if (f == null || f.isEmpty) return '—';
  try {
    return DateFormat('d MMM yyyy', 'es').format(DateTime.parse(f.length > 10 ? f.substring(0, 10) : f));
  } catch (_) { return f; }
}

String _hhmm(String? t) => (t == null || t.isEmpty) ? '' : (t.length >= 5 ? t.substring(0, 5) : t);

double _toDouble(dynamic v) {
  if (v == null) return 0;
  if (v is num) return v.toDouble();
  return double.tryParse(v.toString()) ?? 0;
}

Widget _chipEstadoWidget(String estado) {
  final c = kEstadoColor[estado] ?? Colors.grey;
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(color: c.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(20)),
    child: Text(kEstadoLabel[estado] ?? estado, style: TextStyle(color: c, fontWeight: FontWeight.bold, fontSize: 12)),
  );
}

Widget _mensajeError(String msg, VoidCallback reintentar) {
  return Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(msg, style: const TextStyle(color: Colors.grey)),
        const SizedBox(height: 12),
        ElevatedButton(onPressed: reintentar, child: const Text('Reintentar')),
      ],
    ),
  );
}

// ════════════════════════════════════════════════════════════════════
// PANTALLA 1 — Mis solicitudes de evento
// ════════════════════════════════════════════════════════════════════
class MisSolicitudesEventosScreen extends StatefulWidget {
  final int userId;
  const MisSolicitudesEventosScreen({super.key, required this.userId});

  @override
  State<MisSolicitudesEventosScreen> createState() => _MisSolicitudesEventosScreenState();
}

class _MisSolicitudesEventosScreenState extends State<MisSolicitudesEventosScreen> {
  bool _cargando = true;
  String? _error;
  List<dynamic> _items = [];

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() { _cargando = true; _error = null; });
    try {
      final resp = await http
          .get(Uri.parse('$_kApiBase/eventos/solicitudes/mis?user_id=${widget.userId}'))
          .timeout(const Duration(seconds: 12));
      final body = json.decode(resp.body);
      if (resp.statusCode == 200 && body['success'] == true) {
        setState(() => _items = body['data'] ?? []);
      } else {
        setState(() => _error = body['error']?.toString() ?? 'No se pudieron cargar tus solicitudes.');
      }
    } catch (_) {
      setState(() => _error = 'Sin conexión con el servidor.');
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _nueva() async {
    final creado = await Navigator.push<bool>(context, MaterialPageRoute(
      builder: (_) => SolicitudEventoForm(userId: widget.userId),
    ));
    if (creado == true) _cargar();
  }

  Future<void> _abrir(Map s) async {
    await Navigator.push(context, MaterialPageRoute(
      builder: (_) => DetalleSolicitudEventoScreen(userId: widget.userId, solicitudId: int.tryParse(s['solicitud_id'].toString()) ?? 0),
    ));
    // Al volver del detalle siempre recargamos (pudo cambiar de estado).
    _cargar();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kFondo,
      appBar: AppBar(
        title: const Text('Solicitudes de eventos'),
        backgroundColor: _kVerde,
        foregroundColor: Colors.white,
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: _kVerde,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Solicitar evento'),
        onPressed: _nueva,
      ),
      body: _cargando
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? _mensajeError(_error!, _cargar)
              : _items.isEmpty
                  ? const Center(child: Padding(
                      padding: EdgeInsets.all(32),
                      child: Text('Aún no tienes solicitudes.\nPulsa "Solicitar evento" para crear una.',
                          textAlign: TextAlign.center, style: TextStyle(color: Colors.grey)),
                    ))
                  : RefreshIndicator(
                      onRefresh: _cargar,
                      child: ListView.builder(
                        padding: const EdgeInsets.all(12),
                        itemCount: _items.length,
                        itemBuilder: (context, i) {
                          final s = _items[i] as Map;
                          final estado = s['estado']?.toString() ?? '';
                          return Card(
                            margin: const EdgeInsets.only(bottom: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            child: ListTile(
                              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                              title: Text('${_tipoTexto(s)}  ·  #${s['solicitud_id']}',
                                  style: const TextStyle(fontWeight: FontWeight.bold)),
                              subtitle: Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text('📅 ${_fmtFecha(s['fecha_evento']?.toString())}'
                                    '${_hhmm(s['hora_inicio']?.toString()).isNotEmpty ? '  ${_hhmm(s['hora_inicio']?.toString())}' : ''}'
                                    '  ·  👥 ${s['num_invitados'] ?? '—'}',
                                    style: TextStyle(color: Colors.grey.shade600, fontSize: 13)),
                              ),
                              trailing: _chipEstadoWidget(estado),
                              onTap: () => _abrir(s),
                            ),
                          );
                        },
                      ),
                    ),
    );
  }
}

// ════════════════════════════════════════════════════════════════════
// PANTALLA 2 — Formulario de solicitud (crear / editar)
// ════════════════════════════════════════════════════════════════════
class SolicitudEventoForm extends StatefulWidget {
  final int userId;
  final Map? solicitud; // null = crear; con datos = editar
  const SolicitudEventoForm({super.key, required this.userId, this.solicitud});

  @override
  State<SolicitudEventoForm> createState() => _SolicitudEventoFormState();
}

class _SolicitudEventoFormState extends State<SolicitudEventoForm> {
  String _tipo = 'boda';
  final _tipoOtroCtrl = TextEditingController();
  DateTime? _fecha;
  TimeOfDay? _horaInicio;
  TimeOfDay? _horaFin;
  String _ambiente = 'aire_libre';
  final _invitadosCtrl = TextEditingController();
  final _areaCtrl = TextEditingController();
  final _presupuestoCtrl = TextEditingController();
  final _otrasCtrl = TextEditingController();

  Map _config = {};
  bool _guardando = false;
  String? _error;

  bool get _esEdicion => widget.solicitud != null;

  @override
  void initState() {
    super.initState();
    _cargarConfig();
    final s = widget.solicitud;
    if (s != null) {
      _tipo = (s['tipo_evento']?.toString().isNotEmpty == true) ? s['tipo_evento'].toString() : 'boda';
      _tipoOtroCtrl.text = s['tipo_evento_otro']?.toString() ?? '';
      final f = s['fecha_evento']?.toString();
      if (f != null && f.isNotEmpty) { try { _fecha = DateTime.parse(f.length > 10 ? f.substring(0, 10) : f); } catch (_) {} }
      _horaInicio = _parseHora(s['hora_inicio']?.toString());
      _horaFin = _parseHora(s['hora_fin']?.toString());
      if (kAmbiente.containsKey(s['ambiente'])) _ambiente = s['ambiente'].toString();
      if (s['num_invitados'] != null) _invitadosCtrl.text = s['num_invitados'].toString();
      _areaCtrl.text = s['area_preferida']?.toString() ?? '';
      if (s['presupuesto_estimado'] != null) _presupuestoCtrl.text = _toDouble(s['presupuesto_estimado']).toStringAsFixed(0);
      _otrasCtrl.text = s['otras_solicitudes']?.toString() ?? '';
    }
  }

  @override
  void dispose() {
    _tipoOtroCtrl.dispose(); _invitadosCtrl.dispose(); _areaCtrl.dispose();
    _presupuestoCtrl.dispose(); _otrasCtrl.dispose();
    super.dispose();
  }

  TimeOfDay? _parseHora(String? t) {
    if (t == null || t.length < 4) return null;
    final p = t.split(':');
    if (p.length < 2) return null;
    return TimeOfDay(hour: int.tryParse(p[0]) ?? 0, minute: int.tryParse(p[1]) ?? 0);
  }

  String? _horaStr(TimeOfDay? t) => t == null ? null : '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  Future<void> _cargarConfig() async {
    try {
      final resp = await http.get(Uri.parse('$_kApiBase/eventos/config?club_id=$_kClubId')).timeout(const Duration(seconds: 8));
      if (resp.statusCode == 200) {
        final b = json.decode(resp.body);
        if (b['success'] == true && mounted) setState(() => _config = b['data'] ?? {});
      }
    } catch (_) {}
  }

  Map<String, dynamic> _campos() => {
        'tipo_evento': _tipo,
        'tipo_evento_otro': _tipo == 'otro' ? _tipoOtroCtrl.text.trim() : null,
        'fecha_evento': _fecha != null ? DateFormat('yyyy-MM-dd').format(_fecha!) : null,
        'hora_inicio': _horaStr(_horaInicio),
        'hora_fin': _horaStr(_horaFin),
        'ambiente': _ambiente,
        'num_invitados': int.tryParse(_invitadosCtrl.text.trim()),
        'area_preferida': _areaCtrl.text.trim(),
        'presupuesto_estimado': _presupuestoCtrl.text.trim().isEmpty ? null : double.tryParse(_presupuestoCtrl.text.trim()),
        'otras_solicitudes': _otrasCtrl.text.trim(),
      };

  Future<void> _guardar({required bool enviar}) async {
    if (_tipo == 'otro' && _tipoOtroCtrl.text.trim().isEmpty) {
      setState(() => _error = 'Describe el tipo de evento.');
      return;
    }
    if (enviar && _fecha == null) {
      setState(() => _error = 'Indica la fecha del evento para enviar.');
      return;
    }
    setState(() { _guardando = true; _error = null; });
    try {
      http.Response resp;
      if (_esEdicion) {
        // Editar planilla (mantiene su estado). Si estaba en borrador y se
        // pidió enviar, se envía aparte con /enviar.
        resp = await http.put(
          Uri.parse('$_kApiBase/eventos/solicitudes/${widget.solicitud!['solicitud_id']}'),
          headers: {'Content-Type': 'application/json'},
          body: json.encode({..._campos(), 'user_id': widget.userId}),
        ).timeout(const Duration(seconds: 15));
      } else {
        resp = await http.post(
          Uri.parse('$_kApiBase/eventos/solicitudes'),
          headers: {'Content-Type': 'application/json'},
          body: json.encode({..._campos(), 'user_id': widget.userId, 'club_id': _kClubId, 'enviar': enviar}),
        ).timeout(const Duration(seconds: 15));
      }
      final body = json.decode(resp.body);
      final ok = (resp.statusCode == 200 || resp.statusCode == 201) && body['success'] == true;
      if (!ok) { setState(() => _error = body['error']?.toString() ?? 'No se pudo guardar.'); return; }

      // En edición de un borrador que se quiere enviar: llamar /enviar.
      if (_esEdicion && enviar && widget.solicitud!['estado'] == 'borrador') {
        await http.post(
          Uri.parse('$_kApiBase/eventos/solicitudes/${widget.solicitud!['solicitud_id']}/enviar'),
          headers: {'Content-Type': 'application/json'},
          body: json.encode({'user_id': widget.userId}),
        ).timeout(const Duration(seconds: 12));
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(enviar ? '¡Solicitud enviada!' : 'Guardado.'), backgroundColor: _kVerde));
      Navigator.pop(context, true);
    } catch (_) {
      setState(() => _error = 'Sin conexión con el servidor.');
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _pickFecha() async {
    final hoy = DateTime.now();
    final f = await showDatePicker(
      context: context,
      initialDate: _fecha ?? hoy.add(const Duration(days: 14)),
      firstDate: hoy,
      lastDate: hoy.add(const Duration(days: 730)),
    );
    if (f != null) setState(() => _fecha = f);
  }

  Future<void> _pickHora(bool inicio) async {
    final t = await showTimePicker(context: context, initialTime: (inicio ? _horaInicio : _horaFin) ?? const TimeOfDay(hour: 18, minute: 0));
    if (t != null) setState(() { if (inicio) { _horaInicio = t; } else { _horaFin = t; } });
  }

  void _abrirLink(String? url, String etiqueta) {
    if (url == null || url.trim().isEmpty) return;
    Clipboard.setData(ClipboardData(text: url.trim()));
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Link de $etiqueta copiado. Pégalo en tu navegador.')));
  }

  @override
  Widget build(BuildContext context) {
    final links = [
      {'k': 'areas_url', 'label': 'Áreas del club', 'icon': Icons.place},
      {'k': 'fotos_url', 'label': 'Fotos / galería', 'icon': Icons.photo_library},
      {'k': 'eventos_anteriores_url', 'label': 'Eventos anteriores', 'icon': Icons.celebration},
    ].where((l) => (_config[l['k']]?.toString() ?? '').isNotEmpty).toList();

    return Scaffold(
      backgroundColor: _kFondo,
      appBar: AppBar(
        title: Text(_esEdicion ? 'Editar solicitud' : 'Solicitar evento'),
        backgroundColor: _kVerde,
        foregroundColor: Colors.white,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (links.isNotEmpty) ...[
            Card(
              color: const Color(0xFFEDF3ED),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Conoce nuestros espacios', style: TextStyle(fontWeight: FontWeight.bold, color: _kVerde)),
                    if ((_config['info']?.toString() ?? '').isNotEmpty)
                      Padding(padding: const EdgeInsets.only(top: 4), child: Text(_config['info'].toString(), style: TextStyle(fontSize: 13, color: Colors.grey.shade700))),
                    const SizedBox(height: 6),
                    ...links.map((l) => TextButton.icon(
                          style: TextButton.styleFrom(foregroundColor: _kVerde, padding: EdgeInsets.zero, alignment: Alignment.centerLeft),
                          icon: Icon(l['icon'] as IconData, size: 18),
                          label: Text(l['label'] as String),
                          onPressed: () => _abrirLink(_config[l['k']]?.toString(), l['label'] as String),
                        )),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],

          _label('Tipo de evento'),
          DropdownButtonFormField<String>(
            value: _tipo,
            decoration: _dec(),
            items: kTipoOrden.map((t) => DropdownMenuItem(value: t, child: Text(kTipoEvento[t] ?? t))).toList(),
            onChanged: (v) => setState(() => _tipo = v ?? 'boda'),
          ),
          if (_tipo == 'otro') ...[
            const SizedBox(height: 8),
            TextField(controller: _tipoOtroCtrl, decoration: _dec(hint: 'Describe el tipo de evento')),
          ],

          const SizedBox(height: 14),
          _label('Fecha del evento'),
          InkWell(
            onTap: _pickFecha,
            child: InputDecorator(
              decoration: _dec(),
              child: Row(children: [
                const Icon(Icons.calendar_today, size: 18, color: _kVerde),
                const SizedBox(width: 10),
                Text(_fecha != null ? DateFormat('EEEE d MMM yyyy', 'es').format(_fecha!) : 'Seleccionar fecha',
                    style: TextStyle(color: _fecha != null ? Colors.black87 : Colors.grey)),
              ]),
            ),
          ),

          const SizedBox(height: 14),
          Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _label('Hora inicio'),
              InkWell(onTap: () => _pickHora(true), child: InputDecorator(decoration: _dec(),
                child: Text(_horaInicio?.format(context) ?? '—', style: TextStyle(color: _horaInicio != null ? Colors.black87 : Colors.grey)))),
            ])),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _label('Hora fin'),
              InkWell(onTap: () => _pickHora(false), child: InputDecorator(decoration: _dec(),
                child: Text(_horaFin?.format(context) ?? '—', style: TextStyle(color: _horaFin != null ? Colors.black87 : Colors.grey)))),
            ])),
          ]),

          const SizedBox(height: 14),
          _label('Ambiente'),
          DropdownButtonFormField<String>(
            value: _ambiente,
            decoration: _dec(),
            items: kAmbiente.entries.map((e) => DropdownMenuItem(value: e.key, child: Text(e.value))).toList(),
            onChanged: (v) => setState(() => _ambiente = v ?? 'aire_libre'),
          ),

          const SizedBox(height: 14),
          Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _label('Nº de invitados'),
              TextField(controller: _invitadosCtrl, keyboardType: TextInputType.number, decoration: _dec(hint: 'Ej. 120')),
            ])),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _label('Presupuesto (opcional)'),
              TextField(controller: _presupuestoCtrl, keyboardType: TextInputType.number, decoration: _dec(hint: 'US\$')),
            ])),
          ]),

          const SizedBox(height: 14),
          _label('Área preferida (opcional)'),
          TextField(controller: _areaCtrl, decoration: _dec(hint: 'Ej. Terraza, salón principal')),

          const SizedBox(height: 14),
          _label('Otras solicitudes'),
          TextField(controller: _otrasCtrl, maxLines: 3, decoration: _dec(hint: 'Menú especial, decoración, música, etc.')),

          if (_error != null) ...[
            const SizedBox(height: 14),
            Text(_error!, style: const TextStyle(color: Colors.red)),
          ],

          const SizedBox(height: 20),
          Row(children: [
            Expanded(child: OutlinedButton(
              onPressed: _guardando ? null : () => _guardar(enviar: false),
              style: OutlinedButton.styleFrom(foregroundColor: _kVerde, side: const BorderSide(color: _kVerde), padding: const EdgeInsets.symmetric(vertical: 14)),
              child: Text(_esEdicion ? 'Guardar cambios' : 'Guardar borrador'),
            )),
            const SizedBox(width: 12),
            Expanded(child: ElevatedButton(
              onPressed: _guardando ? null : () => _guardar(enviar: true),
              style: ElevatedButton.styleFrom(backgroundColor: _kVerde, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 14)),
              child: _guardando
                  ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Text('Enviar solicitud'),
            )),
          ]),
          const SizedBox(height: 20),
        ],
      ),
    );
  }

  Widget _label(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(t, style: TextStyle(fontSize: 12, color: Colors.grey.shade700, fontWeight: FontWeight.w600)),
      );

  InputDecoration _dec({String? hint}) => InputDecoration(
        hintText: hint,
        isDense: true,
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: Colors.grey.shade300)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: Colors.grey.shade300)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: _kVerde)),
      );
}

// ════════════════════════════════════════════════════════════════════
// PANTALLA 3 — Detalle de una solicitud + timeline + acciones
// ════════════════════════════════════════════════════════════════════
class DetalleSolicitudEventoScreen extends StatefulWidget {
  final int userId;
  final int solicitudId;
  const DetalleSolicitudEventoScreen({super.key, required this.userId, required this.solicitudId});

  @override
  State<DetalleSolicitudEventoScreen> createState() => _DetalleSolicitudEventoScreenState();
}

class _DetalleSolicitudEventoScreenState extends State<DetalleSolicitudEventoScreen> {
  bool _cargando = true;
  String? _error;
  Map _s = {};
  List<dynamic> _historial = [];

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() { _cargando = true; _error = null; });
    try {
      final resp = await http
          .get(Uri.parse('$_kApiBase/eventos/solicitudes/${widget.solicitudId}?user_id=${widget.userId}'))
          .timeout(const Duration(seconds: 12));
      final body = json.decode(resp.body);
      if (resp.statusCode == 200 && body['success'] == true) {
        setState(() { _s = body['data']?['solicitud'] ?? {}; _historial = body['data']?['historial'] ?? []; });
      } else {
        setState(() => _error = body['error']?.toString() ?? 'No se pudo cargar la solicitud.');
      }
    } catch (_) {
      setState(() => _error = 'Sin conexión con el servidor.');
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _post(String ruta, Map<String, dynamic> cuerpo, String okMsg) async {
    try {
      final resp = await http.post(
        Uri.parse('$_kApiBase/eventos/solicitudes/${widget.solicitudId}/$ruta'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({'user_id': widget.userId, ...cuerpo}),
      ).timeout(const Duration(seconds: 12));
      final b = json.decode(resp.body);
      if (resp.statusCode == 200 && b['success'] == true) {
        if (mounted) { ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(okMsg), backgroundColor: _kVerde)); }
        _cargar();
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(b['error']?.toString() ?? 'No se pudo completar.'), backgroundColor: Colors.red));
      }
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Sin conexión.'), backgroundColor: Colors.red));
    }
  }

  Future<void> _cancelar() async {
    final ok = await showDialog<bool>(context: context, builder: (_) => AlertDialog(
      title: const Text('Cancelar solicitud'),
      content: const Text('¿Seguro que quieres cancelar esta solicitud de evento?'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('No')),
        TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Sí, cancelar', style: TextStyle(color: Colors.red))),
      ],
    ));
    if (ok == true) _post('cancelar', {}, 'Solicitud cancelada.');
  }

  Future<void> _editar() async {
    await Navigator.push<bool>(context, MaterialPageRoute(
      builder: (_) => SolicitudEventoForm(userId: widget.userId, solicitud: _s),
    ));
    _cargar();
  }

  Future<void> _pedirCambios() async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(context: context, builder: (_) => AlertDialog(
      title: const Text('Pedir cambios'),
      content: TextField(controller: ctrl, maxLines: 3, decoration: const InputDecoration(hintText: '¿Qué te gustaría ajustar de la propuesta?')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancelar')),
        ElevatedButton(onPressed: () => Navigator.pop(context, true), child: const Text('Enviar')),
      ],
    ));
    if (ok == true) _post('responder-oferta', {'accion': 'cambios', 'nota': ctrl.text.trim()}, 'Enviamos tus comentarios.');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kFondo,
      appBar: AppBar(
        title: Text(_s.isEmpty ? 'Solicitud' : '${_tipoTexto(_s)} · #${widget.solicitudId}'),
        backgroundColor: _kVerde,
        foregroundColor: Colors.white,
      ),
      body: _cargando
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? _mensajeError(_error!, _cargar)
              : _contenido(),
    );
  }

  Widget _contenido() {
    final estado = _s['estado']?.toString() ?? '';
    final puedeEditar = _s['puede_editar'] == true;
    final puedeCancelar = _s['puede_cancelar'] == true;
    final puedeResponder = _s['puede_responder_oferta'] == true;
    final tieneProp = _s['propuesta_monto'] != null;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Align(alignment: Alignment.centerLeft, child: _chipEstadoWidget(estado)),
        const SizedBox(height: 12),

        _cardDatos(),

        if (tieneProp) ...[
          const SizedBox(height: 12),
          _cardPropuesta(),
        ],

        if (puedeResponder) ...[
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: _kVerde, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 12)),
              icon: const Icon(Icons.check),
              label: const Text('Aprobar propuesta'),
              onPressed: () => _post('responder-oferta', {'accion': 'aprobar'}, '¡Propuesta aprobada!'),
            )),
            const SizedBox(width: 12),
            Expanded(child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(foregroundColor: Colors.orange.shade800, side: BorderSide(color: Colors.orange.shade300), padding: const EdgeInsets.symmetric(vertical: 12)),
              icon: const Icon(Icons.edit),
              label: const Text('Pedir cambios'),
              onPressed: _pedirCambios,
            )),
          ]),
        ],

        const SizedBox(height: 16),
        const Text('Seguimiento', style: TextStyle(fontWeight: FontWeight.bold, color: _kVerde)),
        const SizedBox(height: 8),
        _timeline(),

        const SizedBox(height: 20),
        if (puedeEditar || puedeCancelar)
          Row(children: [
            if (puedeEditar)
              Expanded(child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(foregroundColor: _kVerde, side: const BorderSide(color: _kVerde), padding: const EdgeInsets.symmetric(vertical: 12)),
                icon: const Icon(Icons.edit_note), label: const Text('Editar'), onPressed: _editar)),
            if (puedeEditar && puedeCancelar) const SizedBox(width: 12),
            if (puedeCancelar)
              Expanded(child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(foregroundColor: Colors.red, side: BorderSide(color: Colors.red.shade200), padding: const EdgeInsets.symmetric(vertical: 12)),
                icon: const Icon(Icons.cancel), label: const Text('Cancelar'), onPressed: _cancelar)),
          ]),
        const SizedBox(height: 20),
      ],
    );
  }

  Widget _cardDatos() {
    Widget fila(String k, String v) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 120, child: Text(k, style: TextStyle(color: Colors.grey.shade600, fontSize: 13))),
            Expanded(child: Text(v, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500))),
          ]),
        );
    final horas = '${_hhmm(_s['hora_inicio']?.toString())}${_hhmm(_s['hora_fin']?.toString()).isNotEmpty ? ' - ${_hhmm(_s['hora_fin']?.toString())}' : ''}';
    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          fila('Tipo', _tipoTexto(_s)),
          fila('Fecha', _fmtFecha(_s['fecha_evento']?.toString())),
          if (horas.trim().isNotEmpty) fila('Horario', horas),
          fila('Ambiente', kAmbiente[_s['ambiente']] ?? '—'),
          fila('Invitados', '${_s['num_invitados'] ?? '—'}'),
          if ((_s['area_preferida']?.toString() ?? '').isNotEmpty) fila('Área', _s['area_preferida'].toString()),
          if (_s['presupuesto_estimado'] != null) fila('Presupuesto', '\$${_toDouble(_s['presupuesto_estimado']).toStringAsFixed(2)}'),
          if ((_s['otras_solicitudes']?.toString() ?? '').isNotEmpty) fila('Otras', _s['otras_solicitudes'].toString()),
          if ((_s['motivo_cierre']?.toString() ?? '').isNotEmpty) fila('Motivo', _s['motivo_cierre'].toString()),
        ]),
      ),
    );
  }

  Widget _cardPropuesta() {
    final tienePdf = (_s['propuesta_archivo_base64']?.toString() ?? '').isNotEmpty;
    return Card(
      color: const Color(0xFFEDF3ED),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Propuesta del club', style: TextStyle(fontWeight: FontWeight.bold, color: _kVerde)),
          const SizedBox(height: 6),
          Text('Monto: \$${_toDouble(_s['propuesta_monto']).toStringAsFixed(2)}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          if ((_s['propuesta_notas']?.toString() ?? '').isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(_s['propuesta_notas'].toString(), style: const TextStyle(fontSize: 13)),
          ],
          if (tienePdf) ...[
            const SizedBox(height: 6),
            Row(children: const [Icon(Icons.picture_as_pdf, size: 18, color: _kVerde), SizedBox(width: 6), Text('Propuesta en PDF adjunta', style: TextStyle(fontSize: 13, color: _kVerde))]),
          ],
        ]),
      ),
    );
  }

  Widget _timeline() {
    if (_historial.isEmpty) return const Text('Sin movimientos aún.', style: TextStyle(color: Colors.grey));
    return Column(
      children: _historial.map<Widget>((h) {
        final e = h['estado']?.toString() ?? '';
        final nota = h['nota']?.toString() ?? '';
        String fecha = '';
        try { fecha = DateFormat('d MMM · HH:mm', 'es').format(DateTime.parse(h['created_at'].toString()).toLocal()); } catch (_) {}
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(padding: const EdgeInsets.only(top: 2), child: Icon(Icons.circle, size: 10, color: kEstadoColor[e] ?? Colors.grey)),
            const SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(kEstadoLabel[e] ?? e, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
              if (fecha.isNotEmpty) Text(fecha, style: TextStyle(fontSize: 11, color: Colors.grey.shade500)),
              if (nota.isNotEmpty) Text(nota, style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
            ])),
          ]),
        );
      }).toList(),
    );
  }
}
