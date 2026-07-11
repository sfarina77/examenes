import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'main.dart';

const _kVerde = Color(0xFF2C5545);
const _kApiBase = 'https://paragon-api-dev-626760352198.us-central1.run.app';

// Pantalla de autoregistro para socios que reciben una invitación del
// club (por email o SMS) con un código de un solo uso. A diferencia de
// /registro-socio (que requiere que el socio ya conozca su GHIN Number),
// aquí el código identifica al socio directamente, y el GHIN — si
// tiene — se busca por apellido en vez de escribir el número de memoria.
//
// Pasos:
//  1) Código de invitación      → POST /auth/verificar-invitacion
//  2) Foto de perfil (opcional) → se manda junto con el paso 4
//  3) Completar datos de contacto
//  4) Buscar y ligar GHIN (opcional) → GET /auth/buscar-ghin
//  5) Email + contraseña para el login → POST /auth/completar-registro-invitacion
class SocioInvitacionScreen extends StatefulWidget {
  const SocioInvitacionScreen({super.key});
  @override
  State<SocioInvitacionScreen> createState() => _SocioInvitacionScreenState();
}

class _SocioInvitacionScreenState extends State<SocioInvitacionScreen> {
  int _paso = 1; // 1 código, 2 foto, 3 datos, 4 ghin, 5 credenciales
  bool _isLoading = false;

  final FlutterSecureStorage _storage = const FlutterSecureStorage();

  // Paso 1
  final TextEditingController _codigoController = TextEditingController();
  String? _nombreVerificado;
  String? _accionNumero;

  // Paso 2
  Uint8List? _fotoBytes;

  // Paso 3
  final TextEditingController _telefonoController = TextEditingController();
  final TextEditingController _direccionController = TextEditingController();
  final TextEditingController _documentoController = TextEditingController();

  // Paso 4
  final TextEditingController _apellidoGhinController = TextEditingController();
  List<dynamic> _resultadosGhin = [];
  Map<String, dynamic>? _ghinSeleccionado;
  bool _buscandoGhin = false;
  bool _sinGhin = false;

  // Paso 5
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _password2Controller = TextEditingController();
  bool _isPasswordVisible = false;

  void _mostrarError(String mensaje) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(mensaje), backgroundColor: Colors.red[700]),
    );
  }

  Future<void> _verificarCodigo() async {
    final codigo = _codigoController.text.trim();
    if (codigo.isEmpty) {
      _mostrarError('Ingresa el código que te enviamos.');
      return;
    }
    setState(() => _isLoading = true);
    try {
      final response = await http.post(
        Uri.parse('$_kApiBase/auth/verificar-invitacion'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({'codigo': codigo}),
      );
      final data = json.decode(response.body);
      if (response.statusCode == 200 && data['success'] == true) {
        setState(() {
          _nombreVerificado = data['nombre'];
          _accionNumero = data['accion_numero']?.toString();
          _telefonoController.text = data['telefono_sugerido']?.toString() ?? '';
          _emailController.text = data['email_sugerido']?.toString() ?? '';
          _apellidoGhinController.text = data['apellido']?.toString() ?? '';
          _paso = 2;
        });
      } else {
        _mostrarError(data['error'] ?? 'No pudimos validar tu código.');
      }
    } catch (e) {
      _mostrarError('Error de conexión. Intenta de nuevo.');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _elegirFoto(ImageSource fuente) async {
    final picker = ImagePicker();
    final xFile = await picker.pickImage(source: fuente, imageQuality: 60, maxWidth: 600, maxHeight: 600);
    if (xFile == null) return;
    final bytes = await xFile.readAsBytes();
    setState(() => _fotoBytes = bytes);
  }

  void _mostrarOpcionesFoto() {
    showModalBottomSheet(
      context: context,
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(padding: EdgeInsets.all(16), child: Text('Foto de perfil', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16))),
            ListTile(leading: const Icon(Icons.camera_alt, color: _kVerde), title: const Text('Tomar foto'), onTap: () { Navigator.pop(context); _elegirFoto(ImageSource.camera); }),
            ListTile(leading: const Icon(Icons.photo_library, color: _kVerde), title: const Text('Elegir de la galería'), onTap: () { Navigator.pop(context); _elegirFoto(ImageSource.gallery); }),
          ],
        ),
      ),
    );
  }

  Future<void> _buscarGhin() async {
    final apellido = _apellidoGhinController.text.trim();
    if (apellido.length < 2) {
      _mostrarError('Escribe al menos 2 letras del apellido.');
      return;
    }
    setState(() { _buscandoGhin = true; _resultadosGhin = []; });
    try {
      final uri = Uri.parse('$_kApiBase/auth/buscar-ghin').replace(queryParameters: {
        'codigo': _codigoController.text.trim(),
        'apellido': apellido,
      });
      final response = await http.get(uri);
      final data = json.decode(response.body);
      if (response.statusCode == 200 && data['success'] == true) {
        setState(() => _resultadosGhin = data['data'] ?? []);
        if (_resultadosGhin.isEmpty) {
          _mostrarError('No encontramos coincidencias. Puedes intentar con otro apellido o continuar sin GHIN.');
        }
      } else {
        _mostrarError(data['error'] ?? 'No pudimos buscar tu GHIN.');
      }
    } catch (e) {
      _mostrarError('Error de conexión. Intenta de nuevo.');
    } finally {
      if (mounted) setState(() => _buscandoGhin = false);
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
        Uri.parse('$_kApiBase/auth/completar-registro-invitacion'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'codigo': _codigoController.text.trim(),
          'email': email,
          'password': password,
          'telefono': _telefonoController.text.trim().isEmpty ? null : _telefonoController.text.trim(),
          'direccion': _direccionController.text.trim().isEmpty ? null : _direccionController.text.trim(),
          'documento_identidad': _documentoController.text.trim().isEmpty ? null : _documentoController.text.trim(),
          'ghin_number': _ghinSeleccionado?['ghin_number'],
          'foto_base64': _fotoBytes != null ? base64Encode(_fotoBytes!) : null,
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
    final titulos = ['', 'Código de invitación', 'Foto de perfil', 'Tus datos', 'Tu hándicap (GHIN)', 'Crear acceso'];
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: _kVerde,
        iconTheme: const IconThemeData(color: Colors.white),
        title: Text(titulos[_paso], style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
      ),
      body: SafeArea(
        child: Column(
          children: [
            LinearProgressIndicator(value: _paso / 5, color: _kVerde, backgroundColor: Colors.grey[200]),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(28.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_paso == 1) ..._pasoCodigo()
                    else if (_paso == 2) ..._pasoFoto()
                    else if (_paso == 3) ..._pasoDatos()
                    else if (_paso == 4) ..._pasoGhin()
                    else ..._pasoCredenciales(),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _pasoCodigo() {
    return [
      const Icon(Icons.mail_outline, size: 64, color: _kVerde),
      const SizedBox(height: 16),
      const Text('¿Te invitamos a unirte a la app?', textAlign: TextAlign.center, style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: _kVerde)),
      const SizedBox(height: 8),
      const Text('Ingresa el código que te enviamos por correo o SMS.', textAlign: TextAlign.center, style: TextStyle(color: Colors.grey, fontSize: 13)),
      const SizedBox(height: 32),
      TextField(
        controller: _codigoController,
        textCapitalization: TextCapitalization.characters,
        style: const TextStyle(fontSize: 22, letterSpacing: 4, fontWeight: FontWeight.bold),
        decoration: InputDecoration(labelText: 'Código de invitación', prefixIcon: const Icon(Icons.confirmation_number_outlined), border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))),
      ),
      const SizedBox(height: 32),
      SizedBox(width: double.infinity, height: 55, child: ElevatedButton(
        onPressed: _isLoading ? null : _verificarCodigo,
        style: ElevatedButton.styleFrom(backgroundColor: _kVerde, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
        child: _isLoading ? const CircularProgressIndicator(color: Colors.white) : const Text('CONTINUAR', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
      )),
    ];
  }

  List<Widget> _pasoFoto() {
    return [
      Text('¡Hola, ${_nombreVerificado ?? 'socio'}!', textAlign: TextAlign.center, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: _kVerde)),
      const SizedBox(height: 8),
      const Text('Sube una foto de perfil para tu carnet digital. Puedes saltar este paso y agregarla después.', textAlign: TextAlign.center, style: TextStyle(color: Colors.grey, fontSize: 13)),
      const SizedBox(height: 28),
      Center(
        child: GestureDetector(
          onTap: _mostrarOpcionesFoto,
          child: CircleAvatar(
            radius: 64,
            backgroundColor: Colors.grey[200],
            backgroundImage: _fotoBytes != null ? MemoryImage(_fotoBytes!) : null,
            child: _fotoBytes == null ? const Icon(Icons.add_a_photo_outlined, size: 36, color: _kVerde) : null,
          ),
        ),
      ),
      const SizedBox(height: 28),
      SizedBox(width: double.infinity, height: 55, child: ElevatedButton(
        onPressed: () => setState(() => _paso = 3),
        style: ElevatedButton.styleFrom(backgroundColor: _kVerde, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
        child: const Text('CONTINUAR', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
      )),
      const SizedBox(height: 8),
      TextButton(onPressed: () => setState(() => _paso = 1), child: const Text('← Volver', style: TextStyle(color: Colors.grey, fontWeight: FontWeight.bold))),
    ];
  }

  List<Widget> _pasoDatos() {
    return [
      const Text('Completa tus datos', textAlign: TextAlign.center, style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: _kVerde)),
      if (_accionNumero != null) ...[
        const SizedBox(height: 4),
        Text('Acción $_accionNumero', textAlign: TextAlign.center, style: const TextStyle(color: Colors.grey, fontSize: 13)),
      ],
      const SizedBox(height: 28),
      TextField(
        controller: _telefonoController,
        keyboardType: TextInputType.phone,
        decoration: InputDecoration(labelText: 'Teléfono', prefixIcon: const Icon(Icons.phone_outlined), border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))),
      ),
      const SizedBox(height: 20),
      TextField(
        controller: _documentoController,
        decoration: InputDecoration(labelText: 'DUI / documento de identidad (opcional)', prefixIcon: const Icon(Icons.badge_outlined), border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))),
      ),
      const SizedBox(height: 20),
      TextField(
        controller: _direccionController,
        maxLines: 2,
        decoration: InputDecoration(labelText: 'Dirección de correspondencia (opcional)', prefixIcon: const Icon(Icons.home_outlined), border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))),
      ),
      const SizedBox(height: 32),
      SizedBox(width: double.infinity, height: 55, child: ElevatedButton(
        onPressed: () => setState(() => _paso = 4),
        style: ElevatedButton.styleFrom(backgroundColor: _kVerde, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
        child: const Text('CONTINUAR', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
      )),
      const SizedBox(height: 8),
      TextButton(onPressed: () => setState(() => _paso = 2), child: const Text('← Volver', style: TextStyle(color: Colors.grey, fontWeight: FontWeight.bold))),
    ];
  }

  List<Widget> _pasoGhin() {
    return [
      const Text('¿Tienes número de GHIN?', textAlign: TextAlign.center, style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: _kVerde)),
      const SizedBox(height: 8),
      const Text('Busca tu nombre en el roster del club para ligar tu hándicap. Si no tienes GHIN, puedes continuar sin él.', textAlign: TextAlign.center, style: TextStyle(color: Colors.grey, fontSize: 13)),
      const SizedBox(height: 24),
      if (!_sinGhin) ...[
        Row(children: [
          Expanded(
            child: TextField(
              controller: _apellidoGhinController,
              decoration: InputDecoration(labelText: 'Tu apellido', prefixIcon: const Icon(Icons.search), border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            height: 55,
            child: ElevatedButton(
              onPressed: _buscandoGhin ? null : _buscarGhin,
              style: ElevatedButton.styleFrom(backgroundColor: _kVerde, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
              child: _buscandoGhin ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)) : const Text('Buscar'),
            ),
          ),
        ]),
        const SizedBox(height: 16),
        ..._resultadosGhin.map((r) {
          final seleccionado = _ghinSeleccionado != null && _ghinSeleccionado!['ghin_number'] == r['ghin_number'];
          return Card(
            color: seleccionado ? _kVerde.withValues(alpha: 0.08) : null,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: seleccionado ? _kVerde : Colors.grey[300]!)),
            child: ListTile(
              leading: Icon(seleccionado ? Icons.check_circle : Icons.golf_course, color: _kVerde),
              title: Text('${r['first_name'] ?? ''} ${r['last_name'] ?? ''}'.trim()),
              subtitle: Text('Hándicap: ${r['handicap_index'] ?? '—'}'),
              onTap: () => setState(() => _ghinSeleccionado = seleccionado ? null : Map<String, dynamic>.from(r)),
            ),
          );
        }),
      ] else
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: Colors.grey[100], borderRadius: BorderRadius.circular(12)),
          child: const Text('Continuarás sin ligar un número de GHIN. Podrás agregarlo después desde tu perfil.', textAlign: TextAlign.center, style: TextStyle(color: Colors.grey)),
        ),
      const SizedBox(height: 12),
      TextButton(
        onPressed: () => setState(() { _sinGhin = !_sinGhin; if (_sinGhin) _ghinSeleccionado = null; }),
        child: Text(_sinGhin ? 'En realidad sí quiero buscar mi GHIN' : 'No tengo / no encuentro mi GHIN, continuar sin él', style: const TextStyle(color: Colors.grey, fontWeight: FontWeight.bold)),
      ),
      const SizedBox(height: 20),
      SizedBox(width: double.infinity, height: 55, child: ElevatedButton(
        onPressed: () => setState(() => _paso = 5),
        style: ElevatedButton.styleFrom(backgroundColor: _kVerde, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
        child: const Text('CONTINUAR', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
      )),
      const SizedBox(height: 8),
      TextButton(onPressed: () => setState(() => _paso = 3), child: const Text('← Volver', style: TextStyle(color: Colors.grey, fontWeight: FontWeight.bold))),
    ];
  }

  List<Widget> _pasoCredenciales() {
    return [
      const Text('Crea tu acceso', textAlign: TextAlign.center, style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: _kVerde)),
      const SizedBox(height: 8),
      const Text('Elige el email y la contraseña con la que vas a entrar a la app.', textAlign: TextAlign.center, style: TextStyle(color: Colors.grey, fontSize: 13)),
      const SizedBox(height: 28),
      TextField(
        controller: _emailController,
        keyboardType: TextInputType.emailAddress,
        decoration: InputDecoration(labelText: 'Tu email', prefixIcon: const Icon(Icons.email_outlined), border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))),
      ),
      const SizedBox(height: 20),
      TextField(
        controller: _passwordController,
        obscureText: !_isPasswordVisible,
        decoration: InputDecoration(
          labelText: 'Contraseña (mín. 6 caracteres)',
          prefixIcon: const Icon(Icons.lock_outline),
          suffixIcon: IconButton(icon: Icon(_isPasswordVisible ? Icons.visibility_off : Icons.visibility), onPressed: () => setState(() => _isPasswordVisible = !_isPasswordVisible)),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
      const SizedBox(height: 20),
      TextField(
        controller: _password2Controller,
        obscureText: !_isPasswordVisible,
        decoration: InputDecoration(labelText: 'Confirma tu contraseña', prefixIcon: const Icon(Icons.lock_outline), border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))),
      ),
      const SizedBox(height: 32),
      SizedBox(width: double.infinity, height: 55, child: ElevatedButton(
        onPressed: _isLoading ? null : _completarRegistro,
        style: ElevatedButton.styleFrom(backgroundColor: _kVerde, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
        child: _isLoading ? const CircularProgressIndicator(color: Colors.white) : const Text('CREAR MI CUENTA', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
      )),
      const SizedBox(height: 12),
      TextButton(onPressed: _isLoading ? null : () => setState(() => _paso = 4), child: const Text('← Volver', style: TextStyle(color: Colors.grey, fontWeight: FontWeight.bold))),
    ];
  }
}
