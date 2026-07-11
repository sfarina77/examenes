import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:webview_flutter/webview_flutter.dart';

// ═══════════════════════════════════════════════════════════════════════════
// revista_screen.dart — Muestra la revista/newsletter del club EMBEBIDA dentro
// de la app (WebView), sin salir a Safari. El link se lee del backend
// (GET /revista), así que el admin lo puede cambiar cada mes desde el panel
// sin recompilar la app.
// ═══════════════════════════════════════════════════════════════════════════

const String _kApiBase = 'https://paragon-api-dev-626760352198.us-central1.run.app';
const String _kClubId = 'el_encanto';
const Color _kVerde = Color(0xFF2C5545);

class RevistaScreen extends StatefulWidget {
  const RevistaScreen({super.key});

  @override
  State<RevistaScreen> createState() => _RevistaScreenState();
}

class _RevistaScreenState extends State<RevistaScreen> {
  WebViewController? _controller;
  bool _cargando = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final resp = await http
          .get(Uri.parse('$_kApiBase/revista?club_id=$_kClubId'))
          .timeout(const Duration(seconds: 12));
      final body = json.decode(resp.body);
      final url = body['data']?['url']?.toString();
      if (url == null || url.isEmpty) {
        setState(() { _error = 'Aún no hay una revista publicada.'; _cargando = false; });
        return;
      }
      final c = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(const Color(0xFFFAFAFA))
        ..setNavigationDelegate(NavigationDelegate(
          onPageFinished: (_) { if (mounted) setState(() => _cargando = false); },
          onWebResourceError: (_) { if (mounted) setState(() => _cargando = false); },
        ))
        ..loadRequest(Uri.parse(url));
      setState(() => _controller = c);
    } catch (_) {
      setState(() { _error = 'Sin conexión con el servidor.'; _cargando = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFAFAFA),
      appBar: AppBar(
        title: const Text('Revista'),
        backgroundColor: _kVerde,
        foregroundColor: Colors.white,
      ),
      body: _error != null
          ? Center(child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.grey)),
            ))
          : Stack(
              children: [
                if (_controller != null) WebViewWidget(controller: _controller!),
                if (_cargando) const Center(child: CircularProgressIndicator()),
              ],
            ),
    );
  }
}
