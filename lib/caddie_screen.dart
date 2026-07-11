import 'package:flutter/material.dart';
import 'caddie_chat_panel.dart';

// ✨ AJUSTE: esta pantalla quedó como un Scaffold delgado — toda la lógica
// del chat (mensajes, historial en el servidor, foto, envío) vive ahora en
// CaddieChatPanel (lib/caddie_chat_panel.dart), reusado también desde el
// botón flotante de la pantalla de GPS (hoja deslizable, sin salir del mapa).
class CaddieScreen extends StatelessWidget {
  final int? userId;
  final String? userName;
  const CaddieScreen({super.key, this.userId, this.userName});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFAFAFA),
      appBar: AppBar(
        backgroundColor: const Color(0xFF2C5545),
        title: const Row(
          children: [
            Icon(Icons.smart_toy, color: Colors.white),
            SizedBox(width: 8),
            Text('Árbitro Virtual', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18)),
          ],
        ),
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: CaddieChatPanel(userId: userId, userName: userName),
    );
  }
}
