import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'main.dart'; // TeeClubAppBar
import 'emergency_request_service.dart';

// ✨ Pantalla del botón "Emergencia" del menú principal. El socio elige qué
// tipo de asistencia necesita, el proshop la atiende desde su propia
// pantalla web (Emergencias.jsx), y aquí el socio ve el estado, el
// historial de mensajes del proshop y — si lo piden — puede compartir un
// número de teléfono de contacto. Mismo patrón que cart_screen.dart.
class EmergencyScreen extends StatefulWidget {
  final int userId;
  final String userName;
  const EmergencyScreen({super.key, required this.userId, required this.userName});

  @override
  State<EmergencyScreen> createState() => _EmergencyScreenState();
}

const Map<String, String> _kTipoLabel = {
  'llanta_pinchada': 'Caucho Pinchado',
  'sin_bateria': 'Sin Batería',
  'lesionado': 'Lesionado',
  'objeto_perdido': 'Perdí un objeto',
  'marshall': 'Solicitar Marshall',
};

const Map<String, IconData> _kTipoIcon = {
  'llanta_pinchada': Icons.car_repair,
  'sin_bateria': Icons.battery_alert,
  'lesionado': Icons.medical_services,
  'objeto_perdido': Icons.search,
  'marshall': Icons.sports,
};

const Map<String, Color> _kTipoColor = {
  'llanta_pinchada': Colors.blueGrey,
  'sin_bateria': Colors.orange,
  'lesionado': Colors.redAccent,
  'objeto_perdido': Colors.deepPurple,
  'marshall': Color(0xFF2C5545),
};

const List<String> _kSubtiposObjeto = ['Palo', 'Laser', 'Funda', 'Otra'];

class _EmergencyScreenState extends State<EmergencyScreen> {
  Position? _miPosicion;
  bool _enviando = false;
  final TextEditingController _telefonoCtrl = TextEditingController();
  bool _enviandoTelefono = false;

  @override
  void initState() {
    super.initState();
    EmergencyRequestService.instance.iniciar(widget.userId, userName: widget.userName);
    _obtenerMiUbicacion();
  }

  @override
  void dispose() {
    _telefonoCtrl.dispose();
    super.dispose();
  }

  Future<void> _obtenerMiUbicacion() async {
    try {
      final pos = await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy: LocationAccuracy.high));
      if (!mounted) return;
      setState(() => _miPosicion = pos);
    } catch (_) {}
  }

  Future<Position?> _asegurarPosicion() async {
    if (_miPosicion != null) return _miPosicion;
    try {
      return await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy: LocationAccuracy.high));
    } catch (_) {
      return null;
    }
  }

  Future<void> _enviarSolicitud({required String tipo, String? subtipo, String? detalle}) async {
    setState(() => _enviando = true);
    final pos = await _asegurarPosicion();
    if (pos == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No pudimos obtener tu ubicación. Activa el GPS e intenta de nuevo.')),
        );
        setState(() => _enviando = false);
      }
      return;
    }

    final r = await EmergencyRequestService.instance.solicitarEmergencia(
      userId: widget.userId,
      tipo: tipo,
      subtipo: subtipo,
      detalle: detalle,
      lat: pos.latitude,
      lng: pos.longitude,
    );

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(r['ok'] == true ? '🆘 Solicitud enviada al proshop' : (r['error'] ?? 'Error de conexión.')),
          duration: const Duration(seconds: 2),
        ),
      );
      setState(() => _enviando = false);
    }
  }

  Future<void> _confirmarYEnviar(String tipo) async {
    final label = _kTipoLabel[tipo] ?? tipo;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(tipo == 'marshall' ? 'Solicitar Marshall' : 'Solicitar asistencia'),
        content: Text(tipo == 'marshall'
            ? '¿Deseas que un Marshall se acerque a tu posición en la cancha?'
            : '¿Confirmas que necesitas ayuda por: $label?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('CANCELAR', style: TextStyle(color: Colors.grey))),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: tipo == 'marshall' ? const Color(0xFF2C5545) : Colors.redAccent),
            child: const Text('Solicitar', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (ok == true) _enviarSolicitud(tipo: tipo);
  }

  Future<void> _abrirDialogoObjetoPerdido() async {
    String subtipoSeleccionado = _kSubtiposObjeto.first;
    final detalleCtrl = TextEditingController();

    final confirmado = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Text('Perdí un objeto'),
          content: RadioGroup<String>(
            groupValue: subtipoSeleccionado,
            onChanged: (v) => setDialogState(() => subtipoSeleccionado = v!),
            child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('¿Qué perdiste?', style: TextStyle(color: Colors.grey)),
              const SizedBox(height: 6),
              ..._kSubtiposObjeto.map((s) => RadioListTile<String>(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    value: s,
                    activeColor: Colors.deepPurple,
                    title: Text(s),
                  )),
              const SizedBox(height: 10),
              TextField(
                controller: detalleCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Detalles (opcional)',
                  hintText: 'Ej: palo de hierro 7, marca Titleist...',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('CANCELAR', style: TextStyle(color: Colors.grey))),
            ElevatedButton(
              onPressed: () => Navigator.pop(context, true),
              style: ElevatedButton.styleFrom(backgroundColor: Colors.deepPurple),
              child: const Text('Solicitar', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      ),
    );

    if (confirmado == true) {
      _enviarSolicitud(tipo: 'objeto_perdido', subtipo: subtipoSeleccionado, detalle: detalleCtrl.text.trim());
    }
  }

  Future<void> _cancelarSolicitud() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Cerrar caso'),
        content: const Text('¿Deseas cerrar/cancelar esta solicitud de asistencia?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('NO', style: TextStyle(color: Colors.grey))),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
            child: const Text('Sí, cerrar', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (ok == true) await EmergencyRequestService.instance.cancelarSolicitud();
  }

  Future<void> _enviarTelefono() async {
    final telefono = _telefonoCtrl.text.trim();
    if (telefono.isEmpty) return;
    setState(() => _enviandoTelefono = true);
    final r = await EmergencyRequestService.instance.responderTelefono(telefono);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(r['ok'] == true ? '📞 Número enviado al proshop' : (r['error'] ?? 'Error de conexión.'))),
      );
      setState(() => _enviandoTelefono = false);
      if (r['ok'] == true) _telefonoCtrl.clear();
    }
  }

  String _formatHora(DateTime hora) {
    final h = hora.hour.toString().padLeft(2, '0');
    final m = hora.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  String _descripcion(Map<String, dynamic> sol) {
    final tipo = sol['tipo'];
    final label = _kTipoLabel[tipo] ?? tipo;
    if (tipo == 'objeto_perdido') {
      final sub = sol['subtipo'];
      final det = (sol['detalle'] ?? '').toString();
      final partes = [?sub, if (det.isNotEmpty) det];
      return partes.isEmpty ? label : '$label: ${partes.join(' — ')}';
    }
    return label;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const TeeClubAppBar(titulo: 'Emergencia / Asistencia'),
      body: ValueListenableBuilder<Map<String, dynamic>?>(
        valueListenable: EmergencyRequestService.instance.solicitudActiva,
        builder: (context, sol, _) {
          final estado = sol?['estado'];
          final activa = estado == 'pendiente' || estado == 'en_camino';

          if (sol == null || !activa) {
            return _buildMenuTipos();
          }
          return _buildSolicitudActiva(sol);
        },
      ),
      floatingActionButton: ValueListenableBuilder<Map<String, dynamic>?>(
        valueListenable: EmergencyRequestService.instance.solicitudActiva,
        builder: (context, sol, _) {
          final estado = sol?['estado'];
          final activa = estado == 'pendiente' || estado == 'en_camino';
          if (!activa) return const SizedBox.shrink();
          return FloatingActionButton.extended(
            backgroundColor: Colors.redAccent,
            foregroundColor: Colors.white,
            icon: const Icon(Icons.close, color: Colors.white),
            label: const Text('Cerrar caso', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            onPressed: _cancelarSolicitud,
          );
        },
      ),
    );
  }

  Widget _buildMenuTipos() {
    final tipos = _kTipoLabel.keys.toList();
    return Padding(
      padding: const EdgeInsets.all(16),
      child: GridView.count(
        crossAxisCount: 2,
        crossAxisSpacing: 14,
        mainAxisSpacing: 14,
        children: tipos.map((tipo) {
          final color = _kTipoColor[tipo]!;
          return Card(
            elevation: 3,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
            child: InkWell(
              borderRadius: BorderRadius.circular(15),
              onTap: _enviando
                  ? null
                  : () => tipo == 'objeto_perdido' ? _abrirDialogoObjetoPerdido() : _confirmarYEnviar(tipo),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(15),
                  gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [color.withValues(alpha: 0.85), color]),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(_kTipoIcon[tipo], size: 38, color: Colors.white),
                    const SizedBox(height: 10),
                    Text(
                      _kTipoLabel[tipo]!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildSolicitudActiva(Map<String, dynamic> sol) {
    final enCamino = sol['estado'] == 'en_camino';
    final solicitaTelefono = sol['solicita_telefono'] == true;
    final telefonoYaEnviado = sol['telefono_contacto'] != null;

    return Column(
      children: [
        Container(
          margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: enCamino ? const Color(0xFFE8F5E9) : Colors.red.shade50,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: enCamino ? const Color(0xFF2C5545) : Colors.redAccent, width: 1.2),
          ),
          child: Row(
            children: [
              Icon(enCamino ? Icons.directions_run : Icons.hourglass_top, color: enCamino ? const Color(0xFF2C5545) : Colors.redAccent),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      enCamino ? 'Ya vamos en camino a ayudarte' : 'Tu solicitud está pendiente',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    Text(_descripcion(sol), style: TextStyle(color: Colors.grey.shade700, fontSize: 12)),
                  ],
                ),
              ),
            ],
          ),
        ),

        if (solicitaTelefono && !telefonoYaEnviado)
          Container(
            margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: Colors.amber.shade50, borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.amber)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('📞 El proshop pidió tu número de teléfono', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _telefonoCtrl,
                        keyboardType: TextInputType.phone,
                        decoration: const InputDecoration(
                          hintText: 'Ej: 7777-7777',
                          border: OutlineInputBorder(),
                          isDense: true,
                          contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      onPressed: _enviandoTelefono ? null : _enviarTelefono,
                      style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2C5545)),
                      child: const Text('Enviar', style: TextStyle(color: Colors.white)),
                    ),
                  ],
                ),
              ],
            ),
          ),

        if (telefonoYaEnviado)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text('📞 Compartiste: ${sol['telefono_contacto']}', style: TextStyle(color: Colors.grey.shade600, fontSize: 12)),
            ),
          ),

        const Padding(
          padding: EdgeInsets.fromLTRB(16, 20, 16, 8),
          child: Row(
            children: [
              Icon(Icons.chat_bubble_outline, size: 18, color: Color(0xFF2C5545)),
              SizedBox(width: 8),
              Text('Mensajes del proshop', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
            ],
          ),
        ),

        Expanded(
          child: ValueListenableBuilder<List<Map<String, dynamic>>>(
            valueListenable: EmergencyRequestService.instance.historialMensajes,
            builder: (context, mensajes, _) {
              if (mensajes.isEmpty) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'Aún no tienes mensajes del proshop.\nEnviamos tu solicitud, aquí verás sus respuestas.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.grey.shade500),
                    ),
                  ),
                );
              }
              return ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                itemCount: mensajes.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, i) {
                  final m = mensajes[i];
                  final hora = m['hora'] as DateTime;
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: Colors.red.shade50,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.red.shade100),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.support_agent, size: 18, color: Colors.redAccent),
                        const SizedBox(width: 10),
                        Expanded(child: Text(m['mensaje']?.toString() ?? '')),
                        const SizedBox(width: 8),
                        Text(_formatHora(hora), style: TextStyle(color: Colors.grey.shade600, fontSize: 11)),
                      ],
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}
