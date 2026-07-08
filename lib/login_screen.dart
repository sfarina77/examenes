import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart'; // ✨ IMPORTANTE para el Autocompletado Nativo
import 'main.dart'; 

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  bool _isPasswordVisible = false;
  bool _isLoading = false;
  bool _isOtpMode = false;
  bool _otpSent = false;

  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _otpController = TextEditingController();

  final FlutterSecureStorage _storage = const FlutterSecureStorage();
  final LocalAuthentication _auth = LocalAuthentication();

  @override
  void initState() {
    super.initState();
    _intentarAutoLogin();
  }

  Future<void> _intentarAutoLogin() async {
    setState(() => _isLoading = true);

    try {
      String? savedUserId = await _storage.read(key: 'user_id');
      String? savedUserName = await _storage.read(key: 'user_name');

      if (savedUserId != null && savedUserName != null) {
        
        if (kIsWeb) {
          Map<String, dynamic> userData = {
            'user_id': int.parse(savedUserId),
            'name': savedUserName
          };
          _navegarAMain(userData, guardarEnBoveda: false);
          return;
        }

        bool authenticated = false;
        try {
          authenticated = await _auth.authenticate(
            localizedReason: 'Usa Face ID o tu huella para entrar a TeeClub',
          );
        } catch (e) {
          debugPrint("Error de biometría: $e");
        }

        if (authenticated) {
          Map<String, dynamic> userData = {
            'user_id': int.parse(savedUserId),
            'name': savedUserName
          };
          _navegarAMain(userData, guardarEnBoveda: false);
          return; 
        }
      }
    } catch (e) {
      debugPrint("Error leyendo la bóveda: $e");
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _navegarAMain(dynamic userData, {bool guardarEnBoveda = true}) async {
    if (guardarEnBoveda) {
      try {
        await _storage.write(key: 'user_id', value: userData['user_id'].toString());
        await _storage.write(key: 'user_name', value: userData['name']);
      } catch (e) {
        debugPrint("Error guardando credenciales: $e");
      }
    }

    if (mounted) {
      Navigator.pushReplacement(context, MaterialPageRoute(
        builder: (context) => MainTabsContainer(userId: userData['user_id'], userName: userData['name'])
      ));
    }
  }

  void _iniciarSesion() async {
    if (_emailController.text.isEmpty || _passwordController.text.isEmpty) return;
    setState(() { _isLoading = true; });
    try {
      final response = await http.post(
        Uri.parse('https://paragon-api-dev-626760352198.us-central1.run.app/login'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({'email': _emailController.text.trim(), 'password': _passwordController.text}),
      );
      final responseData = json.decode(response.body);
      setState(() { _isLoading = false; });
      if (response.statusCode == 200 && responseData['success']) {
        // ✨ Le decimos al teléfono que guarde las credenciales nativamente
        TextInput.finishAutofillContext(); 
        _navegarAMain(responseData['user']); 
      } else {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(responseData['error'] ?? 'Acceso denegado'), backgroundColor: Colors.red[700]));
      }
    } catch (e) { setState(() { _isLoading = false; }); }
  }

  void _solicitarPin() async {
    if (_emailController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: const Text('Por favor, ingresa tu correo primero.'), backgroundColor: Colors.orange[800]));
      return;
    }
    if (!_emailController.text.contains('@')) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: const Text('Por ahora el PIN solo se envía por correo. Ingresa tu correo electrónico.'), backgroundColor: Colors.orange[800]));
      return;
    }
    setState(() { _isLoading = true; });
    try {
      final response = await http.post(
        Uri.parse('https://paragon-api-dev-626760352198.us-central1.run.app/request-otp'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({'email': _emailController.text.trim()}),
      );
      final responseData = json.decode(response.body);
      setState(() { _isLoading = false; });
      
      if (response.statusCode == 200 && responseData['success']) {
        setState(() { _otpSent = true; });
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('¡PIN enviado!'), backgroundColor: Colors.green));
      } else {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(responseData['error'] ?? 'Error al solicitar PIN'), backgroundColor: Colors.red[700]));
      }
    } catch (e) { setState(() { _isLoading = false; }); }
  }

  void _verificarPin() async {
    if (_emailController.text.isEmpty || _otpController.text.isEmpty) return;
    setState(() { _isLoading = true; });
    try {
      final response = await http.post(
        Uri.parse('https://paragon-api-dev-626760352198.us-central1.run.app/verify-otp'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({'email': _emailController.text.trim(), 'otp': _otpController.text.trim()}),
      );
      final responseData = json.decode(response.body);
      setState(() { _isLoading = false; });
      
      if (response.statusCode == 200 && responseData['success']) {
        _navegarAMain(responseData['user']); 
      } else {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(responseData['error'] ?? 'PIN Incorrecto'), backgroundColor: Colors.red[700]));
      }
    } catch (e) { setState(() { _isLoading = false; }); }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(32.0),
            // ✨ Envolvemos todo el formulario en un AutofillGroup
            child: AutofillGroup(
              child: Column(
                children: [
                  const Icon(Icons.sports_golf, size: 80, color: Color(0xFF1B5E20)),
                  const SizedBox(height: 16),
                  const Text('TEECLUB', style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold, letterSpacing: 3, color: Color(0xFF1B5E20))),
                  const SizedBox(height: 48),
                  
                  TextField(
                    controller: _emailController,
                    enabled: !_otpSent,
                    keyboardType: TextInputType.emailAddress, // Ayuda al teclado nativo
                    autofillHints: const [AutofillHints.username, AutofillHints.email], // ✨ Etiqueta para el llavero
                    decoration: InputDecoration(
                      labelText: _isOtpMode ? 'Correo electrónico' : 'Correo o Teléfono',
                      prefixIcon: const Icon(Icons.person_outline),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      filled: _otpSent, fillColor: Colors.grey[100]
                    )
                  ),
                  const SizedBox(height: 20),

                  if (!_isOtpMode) ...[
                    TextField(
                      controller: _passwordController, 
                      obscureText: !_isPasswordVisible, 
                      autofillHints: const [AutofillHints.password], // ✨ Etiqueta de contraseña
                      decoration: InputDecoration(
                        labelText: 'Contraseña', 
                        prefixIcon: const Icon(Icons.lock_outline), 
                        suffixIcon: IconButton(
                          icon: Icon(_isPasswordVisible ? Icons.visibility_off : Icons.visibility), 
                          onPressed: () => setState(() => _isPasswordVisible = !_isPasswordVisible)
                        ), 
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))
                      )
                    ),
                    const SizedBox(height: 32),
                    SizedBox(width: double.infinity, height: 55, child: ElevatedButton(onPressed: _isLoading ? null : _iniciarSesion, style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1B5E20), foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))), child: _isLoading ? const CircularProgressIndicator(color: Colors.white) : const Text('INICIAR SESIÓN', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)))),
                    const SizedBox(height: 16),
                    // ✨ SIMPLIFICADO (26/jun): un solo botón claro para "olvidé mi
                    // contraseña", usando el PIN por correo que ya existe en el
                    // backend (no hay todavía un flujo de "reset password" real;
                    // ver nota al usuario).
                    TextButton(
                      onPressed: () => setState(() { _isOtpMode = true; _otpSent = false; }),
                      child: const Text('¿Olvidaste tu contraseña?\nIngresa con PIN', textAlign: TextAlign.center, style: TextStyle(color: Color(0xFF1B5E20), fontWeight: FontWeight.bold))
                    )
                  ]
                  else ...[
                    if (_otpSent) ...[
                      TextField(
                        controller: _otpController, 
                        keyboardType: TextInputType.number,
                        maxLength: 6,
                        textAlign: TextAlign.center,
                        autofillHints: const [AutofillHints.oneTimeCode], // ✨ Extra: Detecta códigos SMS automáticos
                        style: const TextStyle(fontSize: 24, letterSpacing: 10, fontWeight: FontWeight.bold),
                        decoration: InputDecoration(labelText: 'PIN de 6 dígitos', border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)))
                      ),
                      const SizedBox(height: 16),
                      SizedBox(width: double.infinity, height: 55, child: ElevatedButton(onPressed: _isLoading ? null : _verificarPin, style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1B5E20), foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))), child: _isLoading ? const CircularProgressIndicator(color: Colors.white) : const Text('VERIFICAR Y ENTRAR', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)))),
                    ] else ...[
                      SizedBox(width: double.infinity, height: 55, child: ElevatedButton.icon(onPressed: _isLoading ? null : _solicitarPin, icon: const Icon(Icons.send), style: ElevatedButton.styleFrom(backgroundColor: Colors.orange[800], foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))), label: _isLoading ? const CircularProgressIndicator(color: Colors.white) : const Text('ENVIAR PIN POR CORREO', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)))),
                    ],
                    const SizedBox(height: 16),
                    TextButton(
                      onPressed: () => setState(() { _isOtpMode = false; _otpSent = false; }), 
                      child: const Text('Volver a inicio con contraseña', style: TextStyle(color: Colors.grey, fontWeight: FontWeight.bold))
                    )
                  ],

                  const SizedBox(height: 40),
                  const Divider(),
                  const SizedBox(height: 10),

                  TextButton.icon(
                    onPressed: () => Navigator.pushNamed(context, '/leaderboard'),
                    icon: const Icon(Icons.tv, color: Colors.blueGrey),
                    label: const Text('PANTALLA: LEADERBOARD DIARIO', style: TextStyle(color: Colors.blueGrey, fontWeight: FontWeight.bold, fontSize: 13)),
                  ),
                  const SizedBox(height: 6),

                  // ✨ SIMPLIFICADO (26/jun): un solo botón principal de "invitado"
                  // (pedido explícito: usuario+password, invitado, y recuperar
                  // contraseña/PIN — nada más en esta pantalla).
                  TextButton.icon(
                    onPressed: () => Navigator.pushNamed(context, '/registro'),
                    icon: const Icon(Icons.person_add_alt_1, color: Colors.orange),
                    label: const Text('¿ERES INVITADO? REGÍSTRATE AQUÍ', style: TextStyle(color: Colors.orange, fontWeight: FontWeight.bold, fontSize: 13)),
                  ),

                  const SizedBox(height: 4),
                  // ✨ Flujos de socio (código de invitación / GHIN sin password)
                  // se dejan disponibles pero discretos, no como botones grandes.
                  TextButton(
                    onPressed: () => Navigator.pushNamed(context, '/registro-socio'),
                    child: const Text('¿Eres socio y no tienes contraseña?', style: TextStyle(color: Colors.grey, fontSize: 12)),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pushNamed(context, '/registro-invitacion'),
                    child: const Text('¿Tienes un código de invitación del club?', style: TextStyle(color: Colors.grey, fontSize: 12)),
                  ),
                  const SizedBox(height: 20),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}