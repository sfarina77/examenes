import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';

// Registro de jugador/invitado sin GHIN: crea una cuenta de acceso a TeeClub
// con nombre, apellido, documento de identidad y un correo y/o teléfono (con
// eso se le manda el PIN para entrar). Si la persona ya es socio, puede
// indicar su # de acción para que su carnet quede vinculado a esta cuenta.
class StaffRegisterScreen extends StatefulWidget {
  const StaffRegisterScreen({super.key});

  @override
  State<StaffRegisterScreen> createState() => _StaffRegisterScreenState();
}

class _StaffRegisterScreenState extends State<StaffRegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nombre = TextEditingController();
  final _apellido = TextEditingController();
  final _documento = TextEditingController();
  final _correo = TextEditingController();
  final _telefono = TextEditingController();
  final _accionNumero = TextEditingController();
  bool _isLoading = false;

  @override
  void dispose() {
    _nombre.dispose();
    _apellido.dispose();
    _documento.dispose();
    _correo.dispose();
    _telefono.dispose();
    _accionNumero.dispose();
    super.dispose();
  }

  Future<void> _registrarJugador() async {
    if (!_formKey.currentState!.validate()) return;

    if (_correo.text.trim().isEmpty && _telefono.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ingresa al menos un correo o un teléfono.'), backgroundColor: Colors.red),
      );
      return;
    }

    setState(() => _isLoading = true);
    try {
      final response = await http.post(
        Uri.parse('https://paragon-api-dev-626760352198.us-central1.run.app/register-player'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'first_name': _nombre.text.trim(),
          'last_name': _apellido.text.trim(),
          'documento_identidad': _documento.text.trim(),
          'email': _correo.text.trim().isEmpty ? null : _correo.text.trim(),
          'phone': _telefono.text.trim().isEmpty ? null : _telefono.text.trim(),
          'accion_numero': _accionNumero.text.trim().isEmpty ? null : _accionNumero.text.trim(),
        }),
      );

      final data = json.decode(response.body);
      if (response.statusCode == 200 && data['success']) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('¡Registro exitoso! Ingresa con tu correo o teléfono para recibir tu PIN de acceso.'),
            backgroundColor: Colors.green,
          ));
          Navigator.pop(context);
        }
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(data['error'] ?? 'Error de registro'), backgroundColor: Colors.red),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error de conexión: $e'), backgroundColor: Colors.red),
        );
      }
    }
    if (mounted) setState(() => _isLoading = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: const Text('Registro', style: TextStyle(color: Colors.white, fontSize: 16)),
        backgroundColor: const Color(0xFF2C5545),
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: Container(
            constraints: const BoxConstraints(maxWidth: 500),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Crea tu acceso',
                    style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: Color(0xFF2C5545)),
                  ),
                  const Text(
                    'Completa tus datos para registrarte en TeeClub.',
                    style: TextStyle(color: Colors.grey, fontSize: 14),
                  ),
                  const SizedBox(height: 24),

                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _nombre,
                          decoration: InputDecoration(
                            labelText: 'Nombre',
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          validator: (v) => (v == null || v.trim().isEmpty) ? 'Requerido' : null,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: TextFormField(
                          controller: _apellido,
                          decoration: InputDecoration(
                            labelText: 'Apellido',
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          validator: (v) => (v == null || v.trim().isEmpty) ? 'Requerido' : null,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  TextFormField(
                    controller: _documento,
                    decoration: InputDecoration(
                      labelText: 'Documento de identidad (cédula o pasaporte)',
                      prefixIcon: const Icon(Icons.badge_outlined),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    validator: (v) => (v == null || v.trim().isEmpty) ? 'Requerido' : null,
                  ),
                  const SizedBox(height: 16),

                  TextFormField(
                    controller: _correo,
                    keyboardType: TextInputType.emailAddress,
                    decoration: InputDecoration(
                      labelText: 'Correo electrónico',
                      prefixIcon: const Icon(Icons.email_outlined),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                  const SizedBox(height: 16),

                  TextFormField(
                    controller: _telefono,
                    keyboardType: TextInputType.phone,
                    decoration: InputDecoration(
                      labelText: 'Teléfono',
                      prefixIcon: const Icon(Icons.phone_outlined),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.only(top: 6, left: 4),
                    child: Text(
                      'Ingresa al menos uno de los dos: con eso te enviaremos el PIN para entrar a la app.',
                      style: TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                  ),
                  const SizedBox(height: 16),

                  TextFormField(
                    controller: _accionNumero,
                    decoration: InputDecoration(
                      labelText: 'Número de acción (opcional, si ya eres socio)',
                      prefixIcon: const Icon(Icons.golf_course_outlined),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),

                  const SizedBox(height: 32),
                  SizedBox(
                    width: double.infinity,
                    height: 55,
                    child: ElevatedButton(
                      onPressed: _isLoading ? null : _registrarJugador,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF2C5545),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      child: _isLoading
                          ? const CircularProgressIndicator(color: Colors.white)
                          : const Text('REGISTRARME', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
