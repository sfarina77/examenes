import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:url_launcher/url_launcher.dart';

const _kApiBase = 'https://paragon-api-dev-626760352198.us-central1.run.app';
const _kVerde = Color(0xFF2C5545);
const _kFondo = Color(0xFFFAFAFA);

// Directorio de contactos del club: nombres, cargos, email y teléfono de
// personas/áreas clave, agrupados por categoría, con botones para llamar
// o enviar correo directo. Los datos vienen de GET /club/contactos.
class DirectorioScreen extends StatefulWidget {
  const DirectorioScreen({super.key});

  @override
  State<DirectorioScreen> createState() => _DirectorioScreenState();
}

class _DirectorioScreenState extends State<DirectorioScreen> {
  List<dynamic> _contactos = [];
  bool _cargando = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _cargarContactos();
  }

  Future<void> _cargarContactos() async {
    setState(() { _cargando = true; _error = null; });
    try {
      final res = await http.get(Uri.parse('$_kApiBase/club/contactos'));
      final body = json.decode(res.body);
      if (res.statusCode == 200 && body['success'] == true) {
        setState(() { _contactos = body['data'] ?? []; _cargando = false; });
      } else {
        setState(() { _error = 'No se pudo cargar el directorio.'; _cargando = false; });
      }
    } catch (_) {
      setState(() { _error = 'Error de conexión. Intenta de nuevo.'; _cargando = false; });
    }
  }

  // Un contacto puede traer VARIOS números en el campo telefono, separados
  // por "/", "," o salto de línea (ej. "+503 2317-7506 / +503 6452-2142").
  // Devuelve [{display, dial}] — display para mostrar, dial ya limpio.
  List<Map<String, String>> _numerosDe(String telefono) {
    return telefono
        .split(RegExp(r'[/,;\n]'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .map((s) => {'display': s, 'dial': s.replaceAll(RegExp(r'[^0-9+]'), '')})
        .where((m) => (m['dial'] ?? '').length >= 7)
        .toList();
  }

  Future<void> _marcar(String dial) async {
    final uri = Uri.parse('tel:$dial');
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo abrir el teléfono.')),
        );
      }
    }
  }

  Future<void> _llamar(String telefono) async {
    final nums = _numerosDe(telefono);
    if (nums.isEmpty) return;
    if (nums.length == 1) {
      await _marcar(nums.first['dial']!);
      return;
    }
    // Varios números → dejar elegir cuál marcar.
    final elegido = await showModalBottomSheet<String>(
      context: context,
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('¿A qué número llamar?', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            ),
            ...nums.map((n) => ListTile(
                  leading: const Icon(Icons.call, color: _kVerde),
                  title: Text(n['display']!),
                  onTap: () => Navigator.pop(context, n['dial']),
                )),
            const Divider(height: 1),
            ListTile(
              title: const Text('Cancelar', textAlign: TextAlign.center),
              onTap: () => Navigator.pop(context),
            ),
          ],
        ),
      ),
    );
    if (elegido != null) await _marcar(elegido);
  }

  Future<void> _enviarCorreo(String email) async {
    final uri = Uri.parse('mailto:$email');
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo abrir el correo.')),
        );
      }
    }
  }

  // Agrupa la lista plana de contactos por su categoría, conservando el
  // orden que ya viene del backend (orden, categoría, nombre).
  Map<String, List<dynamic>> _agrupar() {
    final Map<String, List<dynamic>> grupos = {};
    for (final c in _contactos) {
      final cat = (c['categoria']?.toString().trim().isNotEmpty ?? false)
          ? c['categoria'].toString()
          : 'Otros';
      grupos.putIfAbsent(cat, () => []).add(c);
    }
    return grupos;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kFondo,
      appBar: AppBar(
        title: const Text('Contactos del Club'),
        backgroundColor: _kVerde,
        foregroundColor: Colors.white,
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_cargando) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_error!, style: const TextStyle(color: Colors.red)),
            const SizedBox(height: 12),
            ElevatedButton(onPressed: _cargarContactos, child: const Text('Reintentar')),
          ],
        ),
      );
    }
    if (_contactos.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Text(
            'Aún no hay contactos cargados en el directorio.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey, fontSize: 15),
          ),
        ),
      );
    }

    final grupos = _agrupar();
    return RefreshIndicator(
      onRefresh: _cargarContactos,
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: grupos.entries.map((e) => _seccion(e.key, e.value)).toList(),
      ),
    );
  }

  Widget _seccion(String categoria, List<dynamic> contactos) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 12, 4, 6),
          child: Text(
            categoria.toUpperCase(),
            style: const TextStyle(
              fontSize: 12, fontWeight: FontWeight.bold,
              color: _kVerde, letterSpacing: 1,
            ),
          ),
        ),
        ...contactos.map(_tarjetaContacto),
      ],
    );
  }

  Widget _tarjetaContacto(dynamic c) {
    final nombre = c['nombre']?.toString() ?? '';
    final cargo = c['cargo']?.toString() ?? '';
    final email = c['email']?.toString() ?? '';
    final telefono = c['telefono']?.toString() ?? '';
    final tieneTel = telefono.trim().isNotEmpty;
    final tieneEmail = email.trim().isNotEmpty;

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            CircleAvatar(
              radius: 22,
              backgroundColor: _kVerde.withValues(alpha: 0.12),
              child: Text(
                nombre.isNotEmpty ? nombre[0].toUpperCase() : '?',
                style: const TextStyle(color: _kVerde, fontWeight: FontWeight.bold, fontSize: 18),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(nombre, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                  if (cargo.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(cargo, style: const TextStyle(color: Colors.black54, fontSize: 13)),
                    ),
                  if (tieneEmail)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(email, style: const TextStyle(color: Colors.black45, fontSize: 12)),
                    ),
                ],
              ),
            ),
            if (tieneTel)
              IconButton(
                icon: const Icon(Icons.call, color: _kVerde),
                tooltip: 'Llamar',
                onPressed: () => _llamar(telefono),
              ),
            if (tieneEmail)
              IconButton(
                icon: const Icon(Icons.email_outlined, color: Colors.blueGrey),
                tooltip: 'Enviar correo',
                onPressed: () => _enviarCorreo(email),
              ),
          ],
        ),
      ),
    );
  }
}
