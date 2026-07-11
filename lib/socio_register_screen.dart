import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'main.dart';

const _kVerde = Color(0xFF2C5545);
const _kApiBase = 'https://paragon-api-dev-626760352198.us-central1.run.app';

// Pantalla de auto-registro para socios que ya están en el club (tienen
// GHIN Number) pero todavía no tienen un login (email + password) en la
// app. Se verifican con GHIN Number + Apellido (datos que el club ya
// tiene de todos los socios) y ahí mismo eligen su email y contraseña.
//
// Flujo en 2 pasos:
//  1) Verificar identidad → POST /auth/verificar-ghin
//  2) Elegir email + password → POST /auth/completar-registro
class SocioRegisterScreen extends StatefulWidget {
  const SocioRegisterScreen({super.key});
  @override
  State<SocioRegisterScreen> createState() => _SocioRegisterScreenState();
}

class _SocioRegisterScreenState extends State<SocioRegisterScreen> {
  int _paso = 1;
  bool _isLoading = false;

  final TextEditingController _ghinController = TextEditingController();
  final TextEditingController _apellidoController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _password2Controller = TextEditingController();
  bool _isPasswordVisible = false;

  String? _nombreVerificado;
  String? _handicapVerificado;

  final FlutterSecureStorage _storage = const FlutterSecureStorage();

  void _mostrarError(String mensaje) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(mensaje), backgroundColor: Colors.red[700]),
    );
  }

  Future<void> _verificarIdentidad() async {
    final ghin = _ghinController.text.trim();
    final apellido = _apellidoController.text.trim();
    if (ghin.isEmpty || apellido.isEmpty) {
      _mostrarError('Ingresa tu número GHIN y tu apellido.');
      return;
    }
    setState(() => _isLoading = true);
    try {
      final response = await http.post(
        Uri.parse('$_kApiBase/auth/verificar-ghin'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({'ghin_number': ghin, 'apellido': apellido}),
      );
      final data = json.decode(response.body);
      if (response.statusCode == 200 && data['success'] == true) {
        setState(() {
          _nombreVerificado = data['nombre'];
          _handicapVerificado = data['handicap_index']?.toString();
          _paso = 2;
        });
      } else {
        _mostrarError(data['error'] ?? 'No pudimos verificar tu identidad.');
      }
    } catch (e) {
      _mostrarError('Error de conexión. Intenta de nuevo.');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _completarRegistro() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    final password2 = _password2Controller.text;
    if (email.isEmpty || password.isEmpty) {
      _mostrarError('Completa tu email y contraseña.');
      return;
    }
    if (password.length < 6) {
      _mostrarError('La contraseña debe tener al menos 6 caracteres.');
      return;
    }
    if (password != password2) {
      _mostrarError('Las contraseñas no coinciden.');
      return;
    }
    setState(() => _isLoading = true);
    try {
      final response = await http.post(
        Uri.parse('$_kApiBase/auth/completar-registro'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'ghin_number': _ghinController.text.trim(),
          'apellido': _apellidoController.text.trim(),
          'email': email,
          'password': password,
        }),
      );
      final data = json.decode(response.body);
      if (response.statusCode == 200 && data['success'] == true) {
        final userData = data['user'];
        await _storage.write(key: 'user_id', value: userData['user_id'].toString());
        await _storage.write(key: 'user_name', value: userData['name']);
        if (!mounted) return;
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (context) => MainTabsContainer(userId: userData['user_id'], userName: userData['name']),
          ),
        );
      } else {
        _mostrarError(data['error'] ?? 'No pudimos crear tu cuenta.');
      }
    } catch (e) {
      _mostrarError('Error de conexión. Intenta de nuevo.');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: _kVerde,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text('Crear mi acceso', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(32.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Icon(Icons.badge_outlined, size: 64, color: _kVerde),
                const SizedBox(height: 16),
                if (_paso == 1) ..._pasoVerificacion() else ..._pasoCredenciales(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _pasoVerificacion() {
    return [
      const Text(
        'Verifica tu identidad',
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: _kVerde),
      ),
      const SizedBox(height: 8),
      const Text(
        'Usamos tu número GHIN y apellido (los mismos que tiene el club registrados) para confirmar que eres socio.',
        textAlign: TextAlign.center,
        style: TextStyle(color: Colors.grey, fontSize: 13),
      ),
      const SizedBox(height: 32),
      TextField(
        controller: _ghinController,
        keyboardType: TextInputType.number,
        decoration: InputDecoration(
          labelText: 'Número GHIN',
          prefixIcon: const Icon(Icons.numbers),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
      const SizedBox(height: 20),
      TextField(
        controller: _apellidoController,
        decoration: InputDecoration(
          labelText: 'Apellido',
          prefixIcon: const Icon(Icons.person_outline),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
      const SizedBox(height: 32),
      SizedBox(
        width: double.infinity,
        height: 55,
        child: ElevatedButton(
          onPressed: _isLoading ? null : _verificarIdentidad,
          style: ElevatedButton.styleFrom(
            backgroundColor: _kVerde,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          child: _isLoading
              ? const CircularProgressIndicator(color: Colors.white)
              : const Text('VERIFICAR', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        ),
      ),
    ];
  }

  List<Widget> _pasoCredenciales() {
    return [
      Text(
        '¡Hola, ${_nombreVerificado ?? 'socio'}!',
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: _kVerde),
      ),
      if (_handicapVerificado != null) ...[
        const SizedBox(height: 4),
        Text(
          'Hándicap registrado: $_handicapVerificado',
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.grey, fontSize: 13),
        ),
      ],
      const SizedBox(height: 8),
      const Text(
        'Ahora elige el email y la contraseña con la que vas a entrar a la app.',
        textAlign: TextAlign.center,
        style: TextStyle(color: Colors.grey, fontSize: 13),
      ),
      const SizedBox(height: 32),
      TextField(
        controller: _emailController,
        keyboardType: TextInputType.emailAddress,
        decoration: InputDecoration(
          labelText: 'Tu email',
          prefixIcon: const Icon(Icons.email_outlined),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
      const SizedBox(height: 20),
      TextField(
        controller: _passwordController,
        obscureText: !_isPasswordVisible,
        decoration: InputDecoration(
          labelText: 'Contraseña (mín. 6 caracteres)',
          prefixIcon: const Icon(Icons.lock_outline),
          suffixIcon: IconButton(
            icon: Icon(_isPasswordVisible ? Icons.visibility_off : Icons.visibility),
            onPressed: () => setState(() => _isPasswordVisible = !_isPasswordVisible),
          ),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
      const SizedBox(height: 20),
      TextField(
        controller: _password2Controller,
        obscureText: !_isPasswordVisible,
        decoration: InputDecoration(
          labelText: 'Confirma tu contraseña',
          prefixIcon: const Icon(Icons.lock_outline),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
      const SizedBox(height: 32),
      SizedBox(
        width: double.infinity,
        height: 55,
        child: ElevatedButton(
          onPressed: _isLoading ? null : _completarRegistro,
          style: ElevatedButton.styleFrom(
            backgroundColor: _kVerde,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          child: _isLoading
              ? const CircularProgressIndicator(color: Colors.white)
              : const Text('CREAR MI CUENTA', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        ),
      ),
      const SizedBox(height: 12),
      TextButton(
        onPressed: _isLoading ? null : () => setState(() => _paso = 1),
        child: const Text('← Volver', style: TextStyle(color: Colors.grey, fontWeight: FontWeight.bold)),
      ),
    ];
  }
}
