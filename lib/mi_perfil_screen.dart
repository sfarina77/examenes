// ═══════════════════════════════════════════════════════════════════════════
// mi_perfil_screen.dart – TeeClub · "Mi Perfil"
//
// Pantalla self-service para que el propio usuario edite su nombre, correo,
// teléfono y número GHIN, sin depender de un admin. Consume:
//   GET  /perfil?user_id=X
//   PUT  /perfil   { user_id, first_name, last_name, email, phone, ghin_number }
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';

const _kApiBase = 'https://paragon-api-dev-626760352198.us-central1.run.app';
const _kVerde = Color(0xFF1B5E20);
const _kFondo = Color(0xFFF4F1EA);

class MiPerfilScreen extends StatefulWidget {
  final int userId;
  final String userName;

  const MiPerfilScreen({super.key, required this.userId, required this.userName});

  @override
  State<MiPerfilScreen> createState() => _MiPerfilScreenState();
}

class _MiPerfilScreenState extends State<MiPerfilScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nombreCtrl = TextEditingController();
  final _apellidoCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _telefonoCtrl = TextEditingController();
  final _ghinCtrl = TextEditingController();

  bool _cargando = true;
  bool _guardando = false;
  String? _error;
  num? _handicapActual;
  String? _ghinOriginal;

  @override
  void initState() {
    super.initState();
    _cargarPerfil();
  }

  @override
  void dispose() {
    _nombreCtrl.dispose();
    _apellidoCtrl.dispose();
    _emailCtrl.dispose();
    _telefonoCtrl.dispose();
    _ghinCtrl.dispose();
    super.dispose();
  }

  Future<void> _cargarPerfil() async {
    setState(() { _cargando = true; _error = null; });
    try {
      final res = await http.get(Uri.parse('$_kApiBase/perfil?user_id=${widget.userId}'));
      final body = json.decode(res.body);
      if (res.statusCode == 200 && body['success'] == true) {
        final p = body['perfil'];
        _nombreCtrl.text = p['first_name'] ?? '';
        _apellidoCtrl.text = p['last_name'] ?? '';
        _emailCtrl.text = (p['email'] ?? '').toString().endsWith('@sin-cuenta.teeclub.app') ? '' : (p['email'] ?? '');
        _telefonoCtrl.text = p['phone'] ?? '';
        _ghinCtrl.text = p['ghin_number']?.toString() ?? '';
        _ghinOriginal = p['ghin_number']?.toString();
        _handicapActual = p['handicap_index'];
      } else {
        _error = body['error'] ?? 'No se pudo cargar tu perfil.';
      }
    } catch (e) {
      _error = 'Error de conexión. Intenta de nuevo.';
    }
    setState(() { _cargando = false; });
  }

  Future<void> _guardar() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() { _guardando = true; _error = null; });
    try {
      final body = {
        'user_id': widget.userId,
        'first_name': _nombreCtrl.text.trim(),
        'last_name': _apellidoCtrl.text.trim(),
        'email': _emailCtrl.text.trim().isEmpty ? null : _emailCtrl.text.trim(),
        'phone': _telefonoCtrl.text.trim().isEmpty ? null : _telefonoCtrl.text.trim(),
        if (_ghinCtrl.text.trim().isNotEmpty && _ghinCtrl.text.trim() != _ghinOriginal)
          'ghin_number': _ghinCtrl.text.trim(),
      };
      final res = await http.put(
        Uri.parse('$_kApiBase/perfil'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode(body),
      );
      final resBody = json.decode(res.body);
      if (res.statusCode == 200 && resBody['success'] == true) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Perfil actualizado correctamente.'), backgroundColor: _kVerde),
        );
        await _cargarPerfil();
      } else {
        setState(() { _error = resBody['error'] ?? 'No se pudo guardar.'; });
      }
    } catch (e) {
      setState(() { _error = 'Error de conexión. Intenta de nuevo.'; });
    }
    setState(() { _guardando = false; });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kFondo,
      appBar: AppBar(
        title: const Text('Mi Perfil'),
        backgroundColor: _kVerde,
        foregroundColor: Colors.white,
      ),
      body: _cargando
          ? const Center(child: CircularProgressIndicator(color: _kVerde))
          : SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const CircleAvatar(
                        radius: 36,
                        backgroundColor: _kVerde,
                        child: Icon(Icons.person, size: 40, color: Colors.white),
                      ),
                      const SizedBox(height: 8),
                      Center(
                        child: Text(widget.userName,
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                      ),
                      const SizedBox(height: 20),
                      if (_error != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 16),
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.red.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(_error!, style: const TextStyle(color: Colors.red)),
                          ),
                        ),
                      TextFormField(
                        controller: _nombreCtrl,
                        decoration: const InputDecoration(labelText: 'Nombre', border: OutlineInputBorder()),
                        validator: (v) => (v == null || v.trim().isEmpty) ? 'Requerido' : null,
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _apellidoCtrl,
                        decoration: const InputDecoration(labelText: 'Apellido', border: OutlineInputBorder()),
                        validator: (v) => (v == null || v.trim().isEmpty) ? 'Requerido' : null,
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _emailCtrl,
                        keyboardType: TextInputType.emailAddress,
                        decoration: const InputDecoration(labelText: 'Correo electrónico', border: OutlineInputBorder()),
                        validator: (v) {
                          if (v == null || v.trim().isEmpty) return null;
                          if (!v.contains('@') || !v.contains('.')) return 'Correo inválido';
                          return null;
                        },
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _telefonoCtrl,
                        keyboardType: TextInputType.phone,
                        decoration: const InputDecoration(labelText: 'Teléfono', border: OutlineInputBorder()),
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _ghinCtrl,
                        decoration: InputDecoration(
                          labelText: 'Número GHIN',
                          helperText: _handicapActual != null ? 'Handicap actual: $_handicapActual' : 'Opcional — debe coincidir con tu apellido',
                          border: const OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 28),
                      ElevatedButton(
                        onPressed: _guardando ? null : _guardar,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _kVerde,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        child: _guardando
                            ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                            : const Text('Guardar cambios', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}
