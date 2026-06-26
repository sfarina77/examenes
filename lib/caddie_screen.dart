import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'dart:io';

class CaddieScreen extends StatefulWidget {
  final int? userId;
  final String? userName;
  const CaddieScreen({super.key, this.userId, this.userName});

  @override
  State<CaddieScreen> createState() => _CaddieScreenState();
}

class _CaddieScreenState extends State<CaddieScreen> {
  final TextEditingController _mensajeController = TextEditingController();
  final List<Map<String, dynamic>> _mensajes = [];
  bool _isTyping = false;
  final ImagePicker _picker = ImagePicker();

  @override
  void initState() {
    super.initState();
    // Mensaje inicial del Caddie
    _mensajes.add({
      'isUser': false,
      'text': '¡Hola! Soy tu Caddie Virtual de El Encanto. ¿Tienes alguna duda con las reglas o necesitas que analice tu posición en el campo?',
      'image': null
    });
  }

  Future<void> _enviarMensaje({XFile? imagen}) async {
    final texto = _mensajeController.text.trim();
    if (texto.isEmpty && imagen == null) return;

    _mensajeController.clear();
    String? base64Image;

    // 1. Mostramos el mensaje del usuario inmediatamente en la pantalla
    setState(() {
      _mensajes.insert(0, {'isUser': true, 'text': texto, 'image': imagen?.path});
      _isTyping = true;
    });

    // 2. Convertimos la imagen a Base64 si el usuario subió una
    if (imagen != null) {
      final bytes = await File(imagen.path).readAsBytes();
      base64Image = base64Encode(bytes);
    }

    try {
      // 3. Enviamos la consulta a tu API en Google Cloud
      final response = await http.post(
        Uri.parse('https://paragon-api-dev-626760352198.us-central1.run.app/ask_caddie'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'mensaje': texto,
          'imagenBase64': base64Image,
          'user_id': widget.userId,
        }),
      );

      final data = json.decode(response.body);
      
      // 4. Mostramos la respuesta inteligente del Caddie
      setState(() {
        _mensajes.insert(0, {
          'isUser': false,
          'text': data['success'] ? data['respuesta'] : 'Disculpa, no pude entender eso.',
          'image': null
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
                if (foto != null) _enviarMensaje(imagen: foto);
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library, color: Color(0xFF1B5E20)),
              title: const Text('Elegir de Galería'),
              onTap: () async {
                Navigator.pop(context);
                final XFile? foto = await _picker.pickImage(source: ImageSource.gallery, imageQuality: 60);
                if (foto != null) _enviarMensaje(imagen: foto);
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F1EA),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1B5E20),
        title: const Row(
          children: [
            Icon(Icons.smart_toy, color: Colors.white),
            SizedBox(width: 8),
            Text('Árbitro Virtual', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18)),
          ],
        ),
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView.builder(
              reverse: true, // Para que el chat suba naturalmente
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
                        if (msg['image'] != null)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8.0),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: Image.file(File(msg['image'])),
                            ),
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
                child: Text('El Caddie está pensando...', style: TextStyle(color: Colors.grey, fontStyle: FontStyle.italic)),
              ),
            ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            decoration: BoxDecoration(color: Colors.white, boxShadow: [BoxShadow(color: Colors.grey.shade300, blurRadius: 4, offset: const Offset(0, -1))]),
            child: SafeArea(
              child: Row(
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
            ),
          ),
        ],
      ),
    );
  }
}