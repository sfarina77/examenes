import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:printing/printing.dart';
import 'package:image_picker/image_picker.dart';
import 'main.dart'; // TeeClubAppBar

const _kApiBase = 'https://paragon-api-dev-626760352198.us-central1.run.app';
const _kVerde = Color(0xFF1B5E20);

// ✨ Pantalla del botón "Eventos" del menú principal. Muestra todos los
// eventos vigentes hoy (el backend ya filtra por fecha_inicio/fecha_fin),
// con scroll porque puede haber varios al mismo tiempo. Cada tarjeta tiene
// imagen + texto principal, un link de descarga (si aplica) y un botón
// para ir a la planilla dinámica del evento (si tiene una).
class EventosScreen extends StatefulWidget {
  final int userId;
  final String userName;
  const EventosScreen({super.key, required this.userId, required this.userName});

  @override
  State<EventosScreen> createState() => _EventosScreenState();
}

class _EventosScreenState extends State<EventosScreen> {
  bool _cargando = true;
  String? _error;
  List<dynamic> _eventos = [];

  @override
  void initState() {
    super.initState();
    _cargarEventos();
  }

  Future<void> _cargarEventos() async {
    setState(() { _cargando = true; _error = null; });
    try {
      final res = await http
          .get(Uri.parse('$_kApiBase/eventos/activos?club_id=el_encanto&user_id=${widget.userId}'))
          .timeout(const Duration(seconds: 10));
      final data = json.decode(res.body);
      if (data['success'] == true) {
        if (mounted) setState(() { _eventos = data['data']; _cargando = false; });
      } else {
        if (mounted) {
          setState(() {
          _error = data['error']?.toString() ?? 'No se pudieron cargar los eventos.';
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
      appBar: const TeeClubAppBar(titulo: 'Eventos'),
      backgroundColor: const Color(0xFFF4F1EA),
      body: RefreshIndicator(
        onRefresh: _cargarEventos,
        child: _cargando
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? _buildError()
                : _eventos.isEmpty
                    ? _buildVacio()
                    : ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: _eventos.length,
                        itemBuilder: (context, i) => _EventoCard(
                          evento: _eventos[i],
                          userId: widget.userId,
                          onRespuestaEnviada: (respuesta) {
                            setState(() => _eventos[i]['mi_respuesta'] = respuesta);
                          },
                        ),
                      ),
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
        Center(child: TextButton(onPressed: _cargarEventos, child: const Text('Reintentar'))),
      ],
    );
  }

  Widget _buildVacio() {
    return ListView(
      children: const [
        SizedBox(height: 100),
        Icon(Icons.event_available, size: 56, color: Colors.grey),
        SizedBox(height: 12),
        Center(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 32),
            child: Text(
              'No hay eventos publicados por ahora. Vuelve a revisar más adelante.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey),
            ),
          ),
        ),
      ],
    );
  }
}

// ✨ Helpers compartidos para decodificar imágenes/archivos base64 de un
// evento (los usan tanto la tarjeta de la lista como la pantalla de detalle).
Uint8List? _decodeDataUrl(String? dataUrl) {
  if (dataUrl == null || dataUrl.isEmpty || !dataUrl.contains(',')) return null;
  try {
    return base64Decode(dataUrl.split(',').last);
  } catch (_) {
    return null;
  }
}

Future<void> _descargarArchivoEvento(dynamic evento) async {
  final bytes = _decodeDataUrl(evento['archivo_base64']);
  if (bytes == null) return;
  final nombre = (evento['archivo_nombre'] as String?)?.trim();
  // El share sheet usa la extensión del nombre de archivo para decidir
  // cómo mostrarlo/abrirlo; si no viene nombre, lo inferimos del header
  // data:<mime>;base64,... que mandó el backend.
  String filename = nombre != null && nombre.isNotEmpty ? nombre : 'archivo_evento';
  if (!filename.contains('.')) {
    final mime = (evento['archivo_base64'] as String?) ?? '';
    final ext = mime.contains('pdf') ? 'pdf' : (mime.contains('png') ? 'png' : 'jpg');
    filename = '$filename.$ext';
  }
  await Printing.sharePdf(bytes: bytes, filename: filename);
}

// ── Tarjeta de un evento (vista resumida en la lista) ──────────────────────
// ✨ Muestra el flyer recortado como un banner (igual que antes) para que
// quepan varios eventos en la lista. Al tocar la tarjeta se abre el detalle
// con el flyer completo, la descripción, el archivo descargable y el botón
// de la planilla.
class _EventoCard extends StatelessWidget {
  final dynamic evento;
  final int userId;
  final void Function(Map<String, dynamic> respuesta) onRespuestaEnviada;
  const _EventoCard({required this.evento, required this.userId, required this.onRespuestaEnviada});

  @override
  Widget build(BuildContext context) {
    // ✨ Para la lista usamos el banner recortado (si el admin subió uno);
    // si no hay banner, hacemos respaldo al flyer completo recortado con
    // BoxFit.cover (mejor eso que no mostrar nada).
    final bannerBytes = _decodeDataUrl(evento['imagen_banner_base64']) ?? _decodeDataUrl(evento['imagen_base64']);
    final nombrePlanilla = (evento['nombre_planilla'] as String?)?.trim();
    final tienePlanilla = nombrePlanilla != null && nombrePlanilla.isNotEmpty;
    final yaRespondio = evento['mi_respuesta'] != null;

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 8, offset: const Offset(0, 3))],
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () async {
            final respuesta = await Navigator.push<Map<String, dynamic>>(
              context,
              MaterialPageRoute(
                builder: (_) => _EventoDetalleScreen(evento: evento, userId: userId),
              ),
            );
            if (respuesta != null) onRespuestaEnviada(respuesta);
          },
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (bannerBytes != null)
                Image.memory(bannerBytes, width: double.infinity, height: 180, fit: BoxFit.cover),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(evento['titulo']?.toString() ?? '',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17, color: _kVerde)),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        if (tienePlanilla)
                          Padding(
                            padding: const EdgeInsets.only(right: 10),
                            child: Icon(yaRespondio ? Icons.check_circle : Icons.assignment_outlined,
                                size: 15, color: yaRespondio ? Colors.green[600] : Colors.grey[500]),
                          ),
                        if (tienePlanilla)
                          Text(yaRespondio ? 'Planilla enviada' : 'Tiene planilla por responder',
                              style: TextStyle(fontSize: 12.5, color: yaRespondio ? Colors.green[700] : Colors.grey[600])),
                        const Spacer(),
                        const Text('Ver detalles', style: TextStyle(fontSize: 12.5, color: _kVerde, fontWeight: FontWeight.w600)),
                        const SizedBox(width: 2),
                        const Icon(Icons.chevron_right, size: 16, color: _kVerde),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Pantalla de detalle de un evento ────────────────────────────────────────
// ✨ Aquí se ve el flyer completo (sin recortar, con zoom), la descripción,
// el botón de descargar archivo y el botón para ir a la planilla.
class _EventoDetalleScreen extends StatelessWidget {
  final dynamic evento;
  final int userId;
  const _EventoDetalleScreen({required this.evento, required this.userId});

  @override
  Widget build(BuildContext context) {
    final imagenBytes = _decodeDataUrl(evento['imagen_base64']);
    final tieneArchivo = (evento['archivo_base64'] as String?)?.isNotEmpty == true;
    final nombrePlanilla = (evento['nombre_planilla'] as String?)?.trim();
    final tienePlanilla = nombrePlanilla != null && nombrePlanilla.isNotEmpty;
    final yaRespondio = evento['mi_respuesta'] != null;

    return Scaffold(
      appBar: TeeClubAppBar(titulo: evento['titulo']?.toString() ?? 'Evento'),
      backgroundColor: const Color(0xFFF4F1EA),
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          if (imagenBytes != null)
            // El flyer completo, sin recortar — con zoom porque suele tener
            // fecha/precio/inscripción escritos dentro de la imagen.
            InteractiveViewer(
              maxScale: 4,
              child: Image.memory(imagenBytes, width: double.infinity, fit: BoxFit.fitWidth),
            ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(evento['titulo']?.toString() ?? '',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: _kVerde)),
                const SizedBox(height: 8),
                Text(evento['descripcion']?.toString() ?? '', style: const TextStyle(fontSize: 14, height: 1.4)),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    if (tieneArchivo)
                      OutlinedButton.icon(
                        onPressed: () => _descargarArchivoEvento(evento),
                        icon: const Icon(Icons.download, size: 18),
                        label: const Text('Descargar archivo'),
                        style: OutlinedButton.styleFrom(foregroundColor: _kVerde, side: const BorderSide(color: _kVerde)),
                      ),
                    if (tienePlanilla)
                      ElevatedButton.icon(
                        onPressed: () async {
                          final respuesta = await Navigator.push<Map<String, dynamic>>(
                            context,
                            MaterialPageRoute(
                              builder: (_) => _EventoPlanillaScreen(
                                evento: evento,
                                userId: userId,
                              ),
                            ),
                          );
                          if (respuesta != null && context.mounted) Navigator.pop(context, respuesta);
                        },
                        icon: Icon(yaRespondio ? Icons.edit_note : Icons.assignment_outlined, size: 18),
                        label: Text(yaRespondio ? 'Editar planilla' : 'Ir a $nombrePlanilla'),
                        style: ElevatedButton.styleFrom(backgroundColor: _kVerde, foregroundColor: Colors.white),
                      ),
                  ],
                ),
                if (tienePlanilla && yaRespondio)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Row(
                      children: [
                        Icon(Icons.check_circle, size: 16, color: Colors.green[600]),
                        const SizedBox(width: 6),
                        Text('Planilla enviada', style: TextStyle(fontSize: 12, color: Colors.green[700])),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Pantalla de la planilla dinámica de un evento ──────────────────────────
class _EventoPlanillaScreen extends StatefulWidget {
  final dynamic evento;
  final int userId;
  const _EventoPlanillaScreen({required this.evento, required this.userId});

  @override
  State<_EventoPlanillaScreen> createState() => _EventoPlanillaScreenState();
}

class _EventoPlanillaScreenState extends State<_EventoPlanillaScreen> {
  final _formKey = GlobalKey<FormState>();
  final Map<String, TextEditingController> _controllers = {};
  final Map<String, String?> _seleccionValores = {};
  final Map<String, String?> _imagenesB64 = {}; // clave -> data URI (data:image/...;base64,...)
  final Map<String, bool> _subiendoImagen = {};
  bool _enviando = false;

  List<dynamic> get _campos => (widget.evento['campos'] as List<dynamic>?) ?? [];

  @override
  void initState() {
    super.initState();
    final previas = widget.evento['mi_respuesta'] as Map<String, dynamic>?;
    for (final c in _campos) {
      final clave = c['clave'].toString();
      final valorPrevio = previas?[clave]?.toString() ?? '';
      if (c['tipo'] == 'seleccion') {
        _seleccionValores[clave] = valorPrevio.isNotEmpty ? valorPrevio : null;
      } else if (c['tipo'] == 'imagen') {
        _imagenesB64[clave] = valorPrevio.isNotEmpty ? valorPrevio : null;
      } else {
        _controllers[clave] = TextEditingController(text: valorPrevio);
      }
    }
  }

  Future<void> _elegirImagen(String clave, ImageSource fuente) async {
    try {
      final picker = ImagePicker();
      final xFile = await picker.pickImage(source: fuente, imageQuality: 60, maxWidth: 1000, maxHeight: 1000);
      if (xFile == null) return;
      setState(() => _subiendoImagen[clave] = true);
      final bytes = await xFile.readAsBytes();
      final ext = xFile.path.toLowerCase().endsWith('.png') ? 'png' : 'jpeg';
      final dataUri = 'data:image/$ext;base64,${base64Encode(bytes)}';
      if (mounted) setState(() { _imagenesB64[clave] = dataUri; _subiendoImagen[clave] = false; });
    } catch (e) {
      if (mounted) {
        setState(() => _subiendoImagen[clave] = false);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No se pudo cargar la imagen.')));
      }
    }
  }

  void _elegirFuenteImagen(String clave) {
    showModalBottomSheet(
      context: context,
      builder: (_) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera, color: _kVerde),
              title: const Text('Tomar foto'),
              onTap: () { Navigator.pop(context); _elegirImagen(clave, ImageSource.camera); },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library, color: _kVerde),
              title: const Text('Elegir de la galería'),
              onTap: () { Navigator.pop(context); _elegirImagen(clave, ImageSource.gallery); },
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _enviar() async {
    if (!_formKey.currentState!.validate()) return;

    // Las imágenes no se validan con el Form (no hay un TextFormField detrás),
    // así que revisamos aparte los campos tipo "imagen" marcados como obligatorios.
    for (final c in _campos) {
      if (c['tipo'] == 'imagen' && c['requerido'] == true) {
        final clave = c['clave'].toString();
        if ((_imagenesB64[clave] ?? '').isEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Debes adjuntar: ${c['etiqueta']}')),
          );
          return;
        }
      }
    }

    setState(() => _enviando = true);

    final respuestas = <String, dynamic>{};
    for (final c in _campos) {
      final clave = c['clave'].toString();
      if (c['tipo'] == 'seleccion') {
        respuestas[clave] = _seleccionValores[clave] ?? '';
      } else if (c['tipo'] == 'imagen') {
        respuestas[clave] = _imagenesB64[clave] ?? '';
      } else {
        respuestas[clave] = _controllers[clave]!.text.trim();
      }
    }

    try {
      final res = await http
          .post(
            Uri.parse('$_kApiBase/eventos/respuesta'),
            headers: {'Content-Type': 'application/json'},
            body: json.encode({
              'evento_id': widget.evento['evento_id'],
              'user_id': widget.userId,
              'respuestas': respuestas,
            }),
          )
          .timeout(const Duration(seconds: 10));
      final data = json.decode(res.body);
      if (data['success'] == true) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('¡Planilla enviada correctamente!'), backgroundColor: _kVerde),
          );
          Navigator.pop(context, respuestas);
        }
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(data['error']?.toString() ?? 'No se pudo enviar la planilla.')),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Error de conexión.')));
      }
    }
    if (mounted) setState(() => _enviando = false);
  }

  Widget _buildCampo(dynamic c) {
    final clave = c['clave'].toString();
    final etiqueta = c['etiqueta']?.toString() ?? '';
    final tipo = c['tipo']?.toString() ?? 'texto';
    final requerido = c['requerido'] == true;
    final label = requerido ? '$etiqueta *' : etiqueta;

    String? validator(String? v) {
      if (requerido && (v == null || v.trim().isEmpty)) return 'Este campo es obligatorio.';
      if (tipo == 'email' && v != null && v.isNotEmpty && !v.contains('@')) return 'Email no válido.';
      return null;
    }

    if (tipo == 'imagen') {
      final dataUri = _imagenesB64[clave];
      final bytes = _decodeDataUrl(dataUri);
      final subiendo = _subiendoImagen[clave] == true;
      return Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: TextStyle(fontSize: 12.5, color: Colors.grey[600], fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            if (bytes != null)
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Image.memory(bytes, height: 140, fit: BoxFit.cover),
              ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: subiendo ? null : () => _elegirFuenteImagen(clave),
              icon: subiendo
                  ? const SizedBox(height: 14, width: 14, child: CircularProgressIndicator(strokeWidth: 2))
                  : Icon(bytes != null ? Icons.edit : Icons.add_photo_alternate_outlined, size: 18),
              label: Text(bytes != null ? 'Cambiar imagen' : 'Adjuntar imagen'),
              style: OutlinedButton.styleFrom(foregroundColor: _kVerde, side: const BorderSide(color: _kVerde)),
            ),
          ],
        ),
      );
    }

    if (tipo == 'seleccion') {
      List<dynamic> opciones = [];
      try {
        final raw = c['opciones'];
        opciones = raw is String ? (json.decode(raw) as List<dynamic>) : (raw as List<dynamic>? ?? []);
      } catch (_) {}
      return Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: DropdownButtonFormField<String>(
          initialValue: _seleccionValores[clave],
          decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
          items: opciones.map((o) => DropdownMenuItem(value: o.toString(), child: Text(o.toString()))).toList(),
          onChanged: (v) => setState(() => _seleccionValores[clave] = v),
          validator: (v) => requerido && (v == null || v.isEmpty) ? 'Este campo es obligatorio.' : null,
        ),
      );
    }

    TextInputType keyboardType = TextInputType.text;
    if (tipo == 'numero') keyboardType = TextInputType.number;
    if (tipo == 'telefono') keyboardType = TextInputType.phone;
    if (tipo == 'email') keyboardType = TextInputType.emailAddress;

    if (tipo == 'fecha') {
      return Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: TextFormField(
          controller: _controllers[clave],
          readOnly: true,
          decoration: InputDecoration(labelText: label, border: const OutlineInputBorder(), suffixIcon: const Icon(Icons.calendar_today, size: 18)),
          validator: validator,
          onTap: () async {
            final fecha = await showDatePicker(
              context: context,
              initialDate: DateTime.now(),
              firstDate: DateTime(1930),
              lastDate: DateTime(2100),
            );
            if (fecha != null) {
              _controllers[clave]!.text = '${fecha.day.toString().padLeft(2, '0')}/${fecha.month.toString().padLeft(2, '0')}/${fecha.year}';
            }
          },
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: TextFormField(
        controller: _controllers[clave],
        keyboardType: keyboardType,
        maxLines: tipo == 'texto_largo' ? 4 : 1,
        decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
        validator: validator,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final nombrePlanilla = widget.evento['nombre_planilla']?.toString() ?? 'Planilla';
    return Scaffold(
      appBar: TeeClubAppBar(titulo: nombrePlanilla),
      backgroundColor: const Color(0xFFF4F1EA),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(widget.evento['titulo']?.toString() ?? '',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: _kVerde)),
              const SizedBox(height: 16),
              ..._campos.map(_buildCampo),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _enviando ? null : _enviar,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _kVerde,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  child: _enviando
                      ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Text('Aceptar', style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}
