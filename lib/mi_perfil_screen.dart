// ═══════════════════════════════════════════════════════════════════════════
// mi_perfil_screen.dart – TeeClub · "Mi Perfil"
//
// Pantalla self-service para que el propio usuario edite su nombre, correo,
// teléfono, número GHIN y su contraseña, sin depender de un admin. Consume:
//   GET  /perfil?user_id=X
//   PUT  /perfil   { user_id, first_name, last_name, email, phone, ghin_number }
//   PUT  /perfil/password  { user_id, current_password?, new_password }
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'dart:convert';
import 'dart:typed_data';

const _kApiBase = 'https://paragon-api-dev-626760352198.us-central1.run.app';
const _kVerde = Color(0xFF2C5545);
const _kFondo = Color(0xFFFAFAFA);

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
  bool _tienePassword = false;
  bool _tieneFoto = false;
  bool _subiendoFoto = false;
  Uint8List? _fotoNuevaBytes;
  int _fotoCacheBuster = DateTime.now().millisecondsSinceEpoch;
  String _versionTexto = '';

  @override
  void initState() {
    super.initState();
    _cargarPerfil();
    _cargarVersion();
  }

  // ✨ INYECTADO: mostrar versión/build instalados en el dispositivo, para
  // poder confirmar a simple vista (ej. parado en la cancha) qué build está
  // corriendo sin tener que conectar el cable a Xcode.
  Future<void> _cargarVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (!mounted) return;
      setState(() => _versionTexto = 'v${info.version} (build ${info.buildNumber})');
    } catch (_) {
      // Si falla (ej. plataforma no soportada), simplemente no se muestra.
    }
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
        // ✨ FIX: Postgres devuelve handicap_index como texto (ej. "0.0"),
        // no como número — asignarlo directo a un campo `num?` revienta con
        // un CastError que terminaba mostrando "Error de conexión".
        final hi = p['handicap_index'];
        _handicapActual = hi == null ? null : (hi is num ? hi : num.tryParse(hi.toString()));
        _tienePassword = p['tiene_password'] == true;
        _tieneFoto = p['tiene_foto'] == true;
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

  void _mostrarOpcionesFoto() {
    showModalBottomSheet(
      context: context,
      builder: (context) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.photo_camera, color: _kVerde),
                title: const Text('Tomar foto'),
                onTap: () {
                  Navigator.pop(context);
                  _seleccionarFoto(ImageSource.camera);
                },
              ),
              ListTile(
                leading: const Icon(Icons.photo_library, color: _kVerde),
                title: const Text('Elegir de la galería'),
                onTap: () {
                  Navigator.pop(context);
                  _seleccionarFoto(ImageSource.gallery);
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _seleccionarFoto(ImageSource source) async {
    try {
      final picker = ImagePicker();
      final xFile = await picker.pickImage(
        source: source,
        imageQuality: 60,
        maxWidth: 600,
        maxHeight: 600,
      );
      if (xFile == null) return;
      final bytes = await xFile.readAsBytes();
      setState(() { _fotoNuevaBytes = bytes; });
      await _subirFoto(bytes);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo acceder a la cámara/galería.'), backgroundColor: Colors.red),
      );
    }
  }

  Future<void> _subirFoto(Uint8List bytes) async {
    setState(() { _subiendoFoto = true; });
    try {
      final res = await http.post(
        Uri.parse('$_kApiBase/socios/foto'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'user_id': widget.userId,
          'foto_base64': base64Encode(bytes),
        }),
      );
      if (res.statusCode == 200) {
        setState(() {
          _tieneFoto = true;
          _fotoNuevaBytes = null;
          _fotoCacheBuster = DateTime.now().millisecondsSinceEpoch;
        });
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Foto actualizada.'), backgroundColor: _kVerde),
        );
      } else if (res.statusCode == 404) {
        setState(() { _fotoNuevaBytes = null; });
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Tu cuenta no tiene un registro de socio asociado, así que no se puede guardar la foto todavía.'),
            backgroundColor: Colors.red,
          ),
        );
      } else {
        setState(() { _fotoNuevaBytes = null; });
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo subir la foto. Intenta de nuevo.'), backgroundColor: Colors.red),
        );
      }
    } catch (e) {
      setState(() { _fotoNuevaBytes = null; });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Error de conexión al subir la foto.'), backgroundColor: Colors.red),
      );
    }
    setState(() { _subiendoFoto = false; });
  }

  Future<void> _enviarCambioPassword({
    required String? actual,
    required String nueva,
    required void Function(String? error) onResultado,
  }) async {
    try {
      final res = await http.put(
        Uri.parse('$_kApiBase/perfil/password'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'user_id': widget.userId,
          if (actual != null && actual.isNotEmpty) 'current_password': actual,
          'new_password': nueva,
        }),
      );
      final body = json.decode(res.body);
      if (res.statusCode == 200 && body['success'] == true) {
        onResultado(null);
      } else {
        onResultado(body['error'] ?? 'No se pudo guardar la contraseña.');
      }
    } catch (e) {
      onResultado('Error de conexión. Intenta de nuevo.');
    }
  }

  void _abrirDialogoPassword() {
    final actualCtrl = TextEditingController();
    final nuevaCtrl = TextEditingController();
    final confirmarCtrl = TextEditingController();
    bool enviando = false;
    String? errorDialogo;

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: Text(_tienePassword ? 'Cambiar contraseña' : 'Crear contraseña'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (errorDialogo != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Text(errorDialogo!, style: const TextStyle(color: Colors.red)),
                      ),
                    if (_tienePassword) ...[
                      TextField(
                        controller: actualCtrl,
                        obscureText: true,
                        decoration: const InputDecoration(labelText: 'Contraseña actual', border: OutlineInputBorder()),
                      ),
                      const SizedBox(height: 14),
                    ],
                    TextField(
                      controller: nuevaCtrl,
                      obscureText: true,
                      decoration: const InputDecoration(labelText: 'Nueva contraseña (mín. 6 caracteres)', border: OutlineInputBorder()),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: confirmarCtrl,
                      obscureText: true,
                      decoration: const InputDecoration(labelText: 'Confirma la nueva contraseña', border: OutlineInputBorder()),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: enviando ? null : () => Navigator.pop(context),
                  child: const Text('Cancelar'),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: _kVerde, foregroundColor: Colors.white),
                  onPressed: enviando
                      ? null
                      : () {
                          if (nuevaCtrl.text.length < 6) {
                            setDialogState(() => errorDialogo = 'La nueva contraseña debe tener al menos 6 caracteres.');
                            return;
                          }
                          if (nuevaCtrl.text != confirmarCtrl.text) {
                            setDialogState(() => errorDialogo = 'Las contraseñas no coinciden.');
                            return;
                          }
                          setDialogState(() { enviando = true; errorDialogo = null; });
                          _enviarCambioPassword(
                            actual: actualCtrl.text,
                            nueva: nuevaCtrl.text,
                            onResultado: (error) {
                              if (error != null) {
                                setDialogState(() { enviando = false; errorDialogo = error; });
                                return;
                              }
                              Navigator.pop(context);
                              setState(() { _tienePassword = true; });
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Contraseña guardada correctamente.'), backgroundColor: _kVerde),
                              );
                            },
                          );
                        },
                  child: enviando
                      ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Text('Guardar'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  // ── Eliminar cuenta (requisito App Store 5.1.1) ────────────────────────
  void _confirmarEliminarCuenta() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminar mi cuenta'),
        content: const Text(
          'Esta acción es permanente. Se eliminarán tu cuenta y tus datos '
          'personales, y no podrás volver a iniciar sesión con ellos.\n\n'
          '¿Deseas continuar?',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          TextButton(
            onPressed: () { Navigator.pop(ctx); _eliminarCuenta(); },
            child: const Text('Eliminar', style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Future<void> _eliminarCuenta() async {
    setState(() { _guardando = true; _error = null; });
    try {
      final res = await http.post(
        Uri.parse('$_kApiBase/perfil/eliminar-cuenta'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({'user_id': widget.userId}),
      );
      final body = json.decode(res.body);
      if (res.statusCode == 200 && body['success'] == true) {
        // Borrar la sesión guardada y volver al login.
        try { await const FlutterSecureStorage().deleteAll(); } catch (_) {}
        if (!mounted) return;
        Navigator.of(context).pushNamedAndRemoveUntil('/', (route) => false);
      } else {
        setState(() { _error = body['error'] ?? 'No se pudo eliminar la cuenta.'; _guardando = false; });
      }
    } catch (e) {
      setState(() { _error = 'Error de conexión. Intenta de nuevo.'; _guardando = false; });
    }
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
                      Center(
                        child: GestureDetector(
                          onTap: _subiendoFoto ? null : _mostrarOpcionesFoto,
                          child: Stack(
                            children: [
                              CircleAvatar(
                                radius: 36,
                                backgroundColor: _kVerde,
                                backgroundImage: _fotoNuevaBytes != null
                                    ? MemoryImage(_fotoNuevaBytes!)
                                    : (_tieneFoto
                                        ? NetworkImage(
                                            '$_kApiBase/socios/foto?user_id=${widget.userId}&v=$_fotoCacheBuster',
                                          )
                                        : null),
                                child: (_fotoNuevaBytes == null && !_tieneFoto)
                                    ? const Icon(Icons.person, size: 40, color: Colors.white)
                                    : null,
                              ),
                              if (_subiendoFoto)
                                const Positioned.fill(
                                  child: CircleAvatar(
                                    radius: 36,
                                    backgroundColor: Colors.black26,
                                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                  ),
                                ),
                              Positioned(
                                bottom: 0,
                                right: 0,
                                child: Container(
                                  padding: const EdgeInsets.all(4),
                                  decoration: const BoxDecoration(
                                    color: _kVerde,
                                    shape: BoxShape.circle,
                                    border: Border.fromBorderSide(BorderSide(color: Colors.white, width: 1.5)),
                                  ),
                                  child: const Icon(Icons.camera_alt, size: 14, color: Colors.white),
                                ),
                              ),
                            ],
                          ),
                        ),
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
                      const Divider(),
                      const SizedBox(height: 12),
                      const Text('Seguridad', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.grey)),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: _abrirDialogoPassword,
                        icon: Icon(_tienePassword ? Icons.lock_reset : Icons.lock_outline, color: _kVerde),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: _kVerde,
                          side: const BorderSide(color: _kVerde),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        label: Text(_tienePassword ? 'Cambiar mi contraseña' : 'Crear mi contraseña'),
                      ),
                      const SizedBox(height: 20),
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
                      const SizedBox(height: 28),
                      const Divider(),
                      const SizedBox(height: 12),
                      const Text('Cuenta', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.grey)),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: _guardando ? null : _confirmarEliminarCuenta,
                        icon: const Icon(Icons.delete_forever, color: Colors.red),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.red,
                          side: const BorderSide(color: Colors.red),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        label: const Text('Eliminar mi cuenta'),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Elimina tu cuenta y tus datos personales de forma permanente.',
                        style: TextStyle(fontSize: 12, color: Colors.grey),
                        textAlign: TextAlign.center,
                      ),
                      if (_versionTexto.isNotEmpty) ...[
                        const SizedBox(height: 18),
                        Center(
                          child: Text(
                            'TeeClub $_versionTexto',
                            style: const TextStyle(fontSize: 12, color: Colors.grey),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}
