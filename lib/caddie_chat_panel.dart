import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'dart:io';

// ✨ INYECTADO: el contenido del chat del Árbitro Virtual se separó de
// caddie_screen.dart (que ahora es solo un Scaffold delgado) para poder
// reusarlo embebido dentro de una hoja deslizable (DraggableScrollableSheet)
// sobre la pantalla de GPS, sin tener que salir de esa pantalla.
//
// El historial ya NO se guarda solo en el teléfono (SharedPreferences,
// recortado a 60 mensajes) — ahora se guarda en el servidor
// (tabla caddie_historial, solo inserciones, nunca se borra) y se carga
// completo cada vez que se abre el chat, sin límite ni recorte. Así no se
// pierde al reinstalar la app o cambiar de equipo.
class CaddieChatPanel extends StatefulWidget {
  final int? userId;
  final String? userName;
  // Si se embebe dentro de una hoja deslizable (showModalBottomSheet +
  // DraggableScrollableSheet), hay que pasarle el ScrollController de esa
  // hoja a la lista de mensajes para que el arrastre funcione bien.
  final ScrollController? scrollController;

  const CaddieChatPanel({super.key, this.userId, this.userName, this.scrollController});

  @override
  State<CaddieChatPanel> createState() => _CaddieChatPanelState();
}

class _CaddieChatPanelState extends State<CaddieChatPanel> {
  final TextEditingController _mensajeController = TextEditingController();
  final List<Map<String, dynamic>> _mensajes = [];
  bool _isTyping = false;
  bool _cargandoHistorial = true;
  final ImagePicker _picker = ImagePicker();
  // La foto queda "en espera" como preview sobre el cuadro de texto, para
  // que el jugador pueda escribir su comentario y mandar foto + texto
  // juntos en un solo mensaje.
  XFile? _imagenPendiente;

  static const String _apiBase = 'https://paragon-api-dev-626760352198.us-central1.run.app';

  @override
  void initState() {
    super.initState();
    _cargarHistorial();
  }

  Future<void> _cargarHistorial() async {
    if (widget.userId == null) {
      // Sin sesión identificada no hay dónde guardar el historial en el
      // servidor — mostramos solo el saludo inicial, sin persistir nada.
      setState(() {
        _mensajes.add({
          'isUser': false,
          'text': '¡Hola! Soy tu Árbitro Virtual de El Encanto. ¿Tienes alguna duda con las reglas o necesitas que analice tu posición en el campo?',
          'image': null,
        });
        _cargandoHistorial = false;
      });
      return;
    }
    try {
      final response = await http.get(
        Uri.parse('$_apiBase/caddie/historial?user_id=${widget.userId}'),
      );
      final data = json.decode(response.body);
      if (data['success'] == true && (data['mensajes'] as List).isNotEmpty) {
        // El servidor devuelve los mensajes en orden cronológico (más
        // viejo primero); la lista en pantalla se muestra con el más
        // reciente en el índice 0 (ListView con reverse:true), así que
        // la invertimos antes de mostrarla.
        final lista = (data['mensajes'] as List).map((m) => {
              'isUser': m['es_usuario'] == true,
              'text': m['mensaje'] ?? '',
              'image': null,
            }).toList().reversed.toList();
        if (mounted) setState(() { _mensajes.addAll(lista); _cargandoHistorial = false; });
        return;
      }
    } catch (_) {}
    // Sin historial previo en el servidor (o error de red): saludo inicial.
    if (mounted) {
      setState(() {
        _mensajes.add({
          'isUser': false,
          'text': '¡Hola! Soy tu Árbitro Virtual de El Encanto. ¿Tienes alguna duda con las reglas o necesitas que analice tu posición en el campo?',
          'image': null,
        });
        _cargandoHistorial = false;
      });
    }
  }

  Future<void> _enviarMensaje() async {
    final texto = _mensajeController.text.trim();
    final imagen = _imagenPendiente;
    if (texto.isEmpty && imagen == null) return;

    _mensajeController.clear();
    String? base64Image;

    setState(() {
      _mensajes.insert(0, {'isUser': true, 'text': texto, 'image': imagen?.path});
      _isTyping = true;
      _imagenPendiente = null;
    });

    if (imagen != null) {
      final bytes = await File(imagen.path).readAsBytes();
      base64Image = base64Encode(bytes);
    }

    try {
      // El backend guarda en el servidor (caddie_historial) tanto la
      // pregunta como la respuesta — el cliente no tiene que hacer una
      // llamada extra para persistir el historial.
      final response = await http.post(
        Uri.parse('$_apiBase/ask_caddie'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'mensaje': texto,
          'imagenBase64': base64Image,
          'user_id': widget.userId,
        }),
      );

      final data = json.decode(response.body);

      setState(() {
        _mensajes.insert(0, {
          'isUser': false,
          'text': data['success']
              ? data['respuesta']
              : '⚠️ ${data['error'] ?? 'No pude procesar esa pregunta. Intenta de nuevo.'}',
          'image': null,
        });
      });
    } catch (e) {
      setState(() {
        _mensajes.insert(0, {'isUser': false, 'text': 'Error de conexión con el club.', 'image': null});
      });
    } finally {
      setState(() { _isTyping = false; });
    }
  }

  void _opcionesImagen() {
    showModalBottomSheet(
      context: context,
      builder: (context) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt, color: Color(0xFF1B5E20)),
              title: const Text('Tomar Foto de la Bola'),
              onTap: () async {
                Navigator.pop(context);
                final XFile? foto = await _picker.pickImage(source: ImageSource.camera, imageQuality: 60);
                if (foto != null && mounted) setState(() => _imagenPendiente = foto);
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library, color: Color(0xFF1B5E20)),
              title: const Text('Elegir de Galería'),
              onTap: () async {
                Navigator.pop(context);
                final XFile? foto = await _picker.pickImage(source: ImageSource.gallery, imageQuality: 60);
                if (foto != null && mounted) setState(() => _imagenPendiente = foto);
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Expanded(
          child: _cargandoHistorial
              ? const Center(child: CircularProgressIndicator(color: Color(0xFF1B5E20)))
              : ListView.builder(
                  controller: widget.scrollController,
                  reverse: true,
                  padding: const EdgeInsets.all(16),
                  itemCount: _mensajes.length,
                  itemBuilder: (context, index) {
                    final msg = _mensajes[index];
                    final isUser = msg['isUser'];
                    return Align(
                      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(12),
                        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.75),
                        decoration: BoxDecoration(
                          color: isUser ? const Color(0xFF1B5E20) : Colors.white,
                          boxShadow: [if (!isUser) BoxShadow(color: Colors.grey.shade300, blurRadius: 4, offset: const Offset(0, 2))],
                          borderRadius: BorderRadius.only(
                            topLeft: const Radius.circular(16),
                            topRight: const Radius.circular(16),
                            bottomLeft: isUser ? const Radius.circular(16) : Radius.zero,
                            bottomRight: isUser ? Radius.zero : const Radius.circular(16),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (msg['image'] != null && File(msg['image']).existsSync())
                              Padding(
                                padding: const EdgeInsets.only(bottom: 8.0),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(8),
                                  child: Image.file(File(msg['image'])),
                                ),
                              )
                            else if (msg['image'] != null)
                              const Padding(
                                padding: EdgeInsets.only(bottom: 6.0),
                                child: Text('📷 (foto ya no disponible)', style: TextStyle(color: Colors.grey, fontSize: 12, fontStyle: FontStyle.italic)),
                              ),
                            if (msg['text'].toString().isNotEmpty)
                              Text(
                                msg['text'],
                                style: TextStyle(color: isUser ? Colors.white : Colors.black87, fontSize: 15),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
        if (_isTyping)
          const Padding(
            padding: EdgeInsets.only(left: 16, bottom: 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text('El Árbitro está pensando...', style: TextStyle(color: Colors.grey, fontStyle: FontStyle.italic)),
            ),
          ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          decoration: BoxDecoration(color: Colors.white, boxShadow: [BoxShadow(color: Colors.grey.shade300, blurRadius: 4, offset: const Offset(0, -1))]),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_imagenPendiente != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                    child: Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Image.file(File(_imagenPendiente!.path), width: 56, height: 56, fit: BoxFit.cover),
                        ),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Text(
                            'Foto adjunta — agrega un comentario (opcional) y envía.',
                            style: TextStyle(color: Colors.grey, fontSize: 12),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close, color: Colors.grey, size: 20),
                          onPressed: () => setState(() => _imagenPendiente = null),
                        ),
                      ],
                    ),
                  ),
                Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.add_a_photo, color: Color(0xFF1B5E20)),
                      onPressed: _opcionesImagen,
                    ),
                    Expanded(
                      child: TextField(
                        controller: _mensajeController,
                        minLines: 1,
                        maxLines: 5,
                        textInputAction: TextInputAction.newline,
                        keyboardType: TextInputType.multiline,
                        decoration: InputDecoration(
                          hintText: 'Describe la situación...',
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                          filled: true,
                          fillColor: Colors.grey.shade100,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    CircleAvatar(
                      backgroundColor: const Color(0xFF1B5E20),
                      child: IconButton(
                        icon: const Icon(Icons.send, color: Colors.white, size: 20),
                        onPressed: () => _enviarMensaje(),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
