// ═══════════════════════════════════════════════════════════════════════════
// club_screen.dart  –  TeeClub · Pantalla del Club
//
// Arquitectura multi-instancia: cambia [config] y [features] para adaptar
// la pantalla a cualquier club sin modificar el UI.
//
// Paleta: Verde corporativo 0xFF2C5545 · Ámbar 0xFFFFA000 · Fondo 0xFFFAFAFA
// ═══════════════════════════════════════════════════════════════════════════

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'dart:convert';
import 'dart:async';
import 'main.dart';
import 'mi_perfil_screen.dart';

// ─── Paleta ─────────────────────────────────────────────────────────────────
const _kVerde      = Color(0xFF2C5545);
const _kVerdeLight = Color(0xFFE8F5E9);
const _kAmbar      = Color(0xFFFFA000);
const _kAmbarLight = Color(0xFFFFF8E1);
const _kFondo      = Color(0xFFFAFAFA);
const _kShadow     = Color(0x1A000000);

// ══════════════════════════════════════════════════════════════════════════════
// ClubConfig — un objeto por club, sin tocar el UI
// ══════════════════════════════════════════════════════════════════════════════
class ClubConfig {
  final String clubId;
  final String clubName;
  final String shortName;
  final String logoAsset;
  final String memberNumPrefix;
  final String address;
  final Color  primaryColor;
  final Color  accentColor;

  const ClubConfig({
    required this.clubId,
    required this.clubName,
    required this.shortName,
    required this.logoAsset,
    this.memberNumPrefix = 'TC-',
    this.address         = '',
    this.primaryColor    = _kVerde,
    this.accentColor     = _kAmbar,
  });
}

/// Instancia: El Encanto Country Club
const kElEncantoConfig = ClubConfig(
  clubId          : 'el_encanto',
  clubName        : 'El Encanto Country Club',
  shortName       : 'El Encanto',
  logoAsset       : 'assets/images/elencantologo.png',
  memberNumPrefix : 'EC-',
  address         : 'San Salvador, El Salvador',
);

// ══════════════════════════════════════════════════════════════════════════════
// ClubFeatures — toggles booleanos: false = "Próximamente"
// ══════════════════════════════════════════════════════════════════════════════
class ClubFeatures {
  final bool isCarnetEnabled;
  final bool isEstadoCuentaEnabled;
  final bool isAccesosEnabled;
  final bool isMulligansEnabled;      // ← Toggle principal
  final bool isRestaurantesEnabled;
  final bool isEventosEnabled;
  final bool isAmenidadesEnabled;

  const ClubFeatures({
    this.isCarnetEnabled       = true,
    this.isEstadoCuentaEnabled = true,
    this.isAccesosEnabled      = true,
    this.isMulligansEnabled    = false,
    this.isRestaurantesEnabled = true,
    this.isEventosEnabled      = true,
    this.isAmenidadesEnabled   = true,
  });
}

const kElEncantoFeatures = ClubFeatures(
  isMulligansEnabled: false, // Activar cuando esté listo el módulo
);

// ══════════════════════════════════════════════════════════════════════════════
// Modelos de datos locales
// ══════════════════════════════════════════════════════════════════════════════
class _RestInfo {
  final String nombre, descripcion;
  final IconData icono;
  final Color color;
  final List<Map<String, String>> menu;
  const _RestInfo({required this.nombre, required this.descripcion, required this.icono, required this.color, required this.menu});
}

class _EventoInfo {
  final String titulo, fecha, descripcion;
  final IconData icono;
  final Color color;
  const _EventoInfo({required this.titulo, required this.fecha, required this.descripcion, required this.icono, required this.color});
}

class _AmenidadInfo {
  final String nombre;
  final IconData icono;
  const _AmenidadInfo(this.nombre, this.icono);
}

// ── Datos: Restaurantes ──────────────────────────────────────────────────────
const _kRestaurantes = [
  _RestInfo(
    nombre: 'El Añil', descripcion: 'Familiar · Piscina',
    icono: Icons.pool, color: Color(0xFF0277BD),
    menu: [
      {'item': 'Ceviche de camarón',   'precio': '\$12.50'},
      {'item': 'Alitas BBQ',           'precio': '\$9.00'},
      {'item': 'Club Sandwich',        'precio': '\$8.50'},
      {'item': 'Nachos con guacamole', 'precio': '\$7.00'},
      {'item': 'Limonada natural',     'precio': '\$3.00'},
    ],
  ),
  _RestInfo(
    nombre: 'Hoyo 19', descripcion: 'Lockers · Bar',
    icono: Icons.sports_bar, color: _kVerde,
    menu: [
      {'item': 'Filete de res',    'precio': '\$22.00'},
      {'item': 'Costillas BBQ',    'precio': '\$18.00'},
      {'item': 'Ensalada César',   'precio': '\$10.00'},
      {'item': 'Tabla de quesos',  'precio': '\$14.00'},
      {'item': 'Cerveza artesanal','precio': '\$5.00'},
    ],
  ),
];

// ── Datos: Eventos ───────────────────────────────────────────────────────────
const _kEventos = [
  _EventoInfo(titulo: 'Torneo de Verano',  fecha: '21 Jun', descripcion: 'Scramble 18 hoyos · Shotgun 7:00 AM', icono: Icons.emoji_events,    color: _kAmbar),
  _EventoInfo(titulo: 'Cata de Vinos',     fecha: '28 Jun', descripcion: 'Viñas de Chile · 7:00 PM · Salón',    icono: Icons.wine_bar,         color: Color(0xFF7B1FA2)),
  _EventoInfo(titulo: 'Clínica de Golf',   fecha: '5 Jul',  descripcion: 'Con el Pro · Cupo limitado · 8 AM',  icono: Icons.golf_course,      color: _kVerde),
  _EventoInfo(titulo: 'Torneo Padres',     fecha: '19 Jul', descripcion: 'Father & Son · Stroke Play',          icono: Icons.family_restroom,  color: Color(0xFF0277BD)),
];

// ── Datos: Amenidades ────────────────────────────────────────────────────────
const _kAmenidades = [
  _AmenidadInfo('Tenis',      Icons.sports_tennis),
  _AmenidadInfo('Pádel',      Icons.sports_handball),
  _AmenidadInfo('Pickleball', Icons.sports_tennis),
  _AmenidadInfo('Gimnasio',   Icons.fitness_center),
  _AmenidadInfo('Peluquería', Icons.content_cut),
  _AmenidadInfo('Masajes',    Icons.spa),
];

// ══════════════════════════════════════════════════════════════════════════════
// ClubScreen — Widget Principal
// ══════════════════════════════════════════════════════════════════════════════
class ClubScreen extends StatefulWidget {
  final ClubConfig   config;
  final ClubFeatures features;
  final String userName;
  final String userId;
  final String memberNumber;
  // ✨ Home v2: el menú principal ahora tiene una categoría "Club" con 4
  // tarjetas (Perfiles, Carnet, Invitaciones, Estado de Cuenta). Las tres
  // últimas abren esta misma pantalla y, si viene seteado, este parámetro
  // hace que se abra automáticamente el modal correspondiente al llegar
  // ('carnet' | 'estado_cuenta' | 'invitar'), en vez de obligar a un tap
  // adicional sobre el botón correcto.
  final String? autoAbrir;

  const ClubScreen({
    super.key,
    this.config       = kElEncantoConfig,
    this.features     = kElEncantoFeatures,
    this.userName     = 'Socio',
    this.userId       = '0',
    this.memberNumber = 'EC-00001',
    this.autoAbrir,
  });

  @override
  State<ClubScreen> createState() => _ClubScreenState();
}

class _ClubScreenState extends State<ClubScreen> {
  final _pinController = TextEditingController();

  @override
  void initState() {
    super.initState();
    if (widget.autoAbrir != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        switch (widget.autoAbrir) {
          case 'carnet':
            _mostrarCarnet();
            break;
          case 'estado_cuenta':
            _mostrarEstadoCuenta();
            break;
          case 'invitar':
            _mostrarInvitarAmigo();
            break;
        }
      });
    }
  }

  @override
  void dispose() { _pinController.dispose(); super.dispose(); }

  // ════════════════════════════════════════════════════════════════════════════
  // MODAL 1 — Carnet Digital con QR dinámico de un solo uso
  // ════════════════════════════════════════════════════════════════════════════
  void _mostrarCarnet() {
    showModalBottomSheet(
      context: context, isScrollControlled: true, backgroundColor: Colors.transparent,
      builder: (_) => _CarnetSheet(
        config: widget.config,
        userId: widget.userId,
        userName: widget.userName,
        memberNumber: widget.memberNumber,
      ),
    ).then((_) {
      // Si entramos aquí desde el acceso directo "Mi Carnet" del home, al
      // cerrar el carnet volvemos directo al inicio en vez de dejar a la
      // vista la pantalla completa de Club detrás del modal.
      if (widget.autoAbrir == 'carnet' && mounted) Navigator.pop(context);
    });
  }

  // ════════════════════════════════════════════════════════════════════════════
  // MODAL 2 — Estado de Cuenta (doble factor PIN)
  // ════════════════════════════════════════════════════════════════════════════
  void _mostrarEstadoCuenta() {
    _pinController.clear();
    showModalBottomSheet(
      context: context, isScrollControlled: true, backgroundColor: Colors.transparent,
      builder: (_) => StatefulBuilder(builder: (ctx, set) => _Sheet(
        child: Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            _Handle(),
            const Icon(Icons.lock_outline, size: 38, color: _kVerde),
            const SizedBox(height: 8),
            Text('Verificación de Seguridad', style: _h2),
            const SizedBox(height: 6),
            Text('Ingresa el PIN de 6 dígitos enviado\na tu correo registrado.',
              textAlign: TextAlign.center, style: TextStyle(color: Colors.grey.shade600, height: 1.5, fontSize: 13)),
            const SizedBox(height: 24),
            _PinRow(controller: _pinController, onChanged: (_) => set(() {})),
            const SizedBox(height: 24),
            SizedBox(width: double.infinity, height: 50,
              child: ElevatedButton(
                onPressed: _pinController.text.length == 6 ? () { Navigator.pop(context); _mostrarCuentaOK(); } : null,
                style: ElevatedButton.styleFrom(backgroundColor: _kVerde, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)), disabledBackgroundColor: Colors.grey.shade300),
                child: const Text('CONFIRMAR', style: TextStyle(fontWeight: FontWeight.bold, letterSpacing: 1)),
              ),
            ),
            TextButton(onPressed: () => ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('PIN reenviado a tu correo.'), backgroundColor: _kVerde)), child: const Text('Reenviar PIN', style: TextStyle(color: _kVerde))),
            const SizedBox(height: 12),
          ]),
        ),
      )),
    );
  }

  void _mostrarCuentaOK() => showDialog(context: context, builder: (_) => AlertDialog(
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    content: Column(mainAxisSize: MainAxisSize.min, children: [
      const Icon(Icons.check_circle, color: _kVerde, size: 56),
      const SizedBox(height: 12),
      const Text('Acceso concedido', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
      const SizedBox(height: 6),
      Text('Abriendo tu estado de cuenta...', style: TextStyle(color: Colors.grey.shade600)),
      const SizedBox(height: 20),
      const LinearProgressIndicator(color: _kVerde, backgroundColor: _kVerdeLight),
    ]),
    actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cerrar', style: TextStyle(color: _kVerde)))],
  ));

  // ════════════════════════════════════════════════════════════════════════════
  // MODAL 3 — Invitar Amigo (QR de acceso)
  // ════════════════════════════════════════════════════════════════════════════
  void _mostrarInvitarAmigo() {
    final nombreCtrl = TextEditingController();
    DateTime? fecha;
    String? qrData;

    showModalBottomSheet(
      context: context, isScrollControlled: true, backgroundColor: Colors.transparent,
      builder: (_) => StatefulBuilder(builder: (ctx, set) => _Sheet(
        child: Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: SingleChildScrollView(child: Column(
            mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Handle(),
              Row(children: [const Icon(Icons.qr_code_2, color: _kVerde, size: 26), const SizedBox(width: 8), Text('Invitar Amigo', style: _h2)]),
              const SizedBox(height: 18),
              if (qrData == null) ...[
                // ── Formulario ──────────────────────────────────────────
                const _Label('Nombre del invitado'),
                const SizedBox(height: 6),
                TextField(controller: nombreCtrl, textCapitalization: TextCapitalization.words, decoration: _inp('Ej. María García'), onChanged: (_) => set(() {})),
                const SizedBox(height: 14),
                const _Label('Fecha de visita'),
                const SizedBox(height: 6),
                GestureDetector(
                  onTap: () async {
                    final p = await showDatePicker(context: ctx, initialDate: DateTime.now().add(const Duration(days: 1)), firstDate: DateTime.now(), lastDate: DateTime.now().add(const Duration(days: 30)),
                      builder: (_, child) => Theme(data: ThemeData.light().copyWith(colorScheme: const ColorScheme.light(primary: _kVerde)), child: child!));
                    if (p != null) set(() => fecha = p);
                  },
                  child: _DateField(value: fecha),
                ),
                const SizedBox(height: 24),
                SizedBox(width: double.infinity, height: 50,
                  child: ElevatedButton.icon(
                    onPressed: (nombreCtrl.text.trim().isNotEmpty && fecha != null)
                        ? () { set(() { qrData = 'INVITADO|${widget.memberNumber}|${nombreCtrl.text.trim()}|${fecha!.day}/${fecha!.month}/${fecha!.year}|24H'; }); }
                        : null,
                    icon: const Icon(Icons.qr_code), label: const Text('GENERAR PASE QR', style: TextStyle(fontWeight: FontWeight.bold)),
                    style: ElevatedButton.styleFrom(backgroundColor: _kVerde, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)), disabledBackgroundColor: Colors.grey.shade300),
                  ),
                ),
              ] else ...[
                // ── QR generado ─────────────────────────────────────────
                Center(child: Column(children: [
                  Container(
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), boxShadow: [BoxShadow(color: _kShadow, blurRadius: 16)]),
                    padding: const EdgeInsets.all(20),
                    child: QrImageView(
                      data: qrData!, version: QrVersions.auto, size: 200,
                      eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: _kVerde),
                      dataModuleStyle: const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.square, color: _kVerde),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(color: _kAmbarLight, borderRadius: BorderRadius.circular(20), border: Border.all(color: _kAmbar)),
                    child: const Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.timer, size: 14, color: _kAmbar),
                      SizedBox(width: 4),
                      Text('Válido por 24 horas', style: TextStyle(color: _kAmbar, fontWeight: FontWeight.bold, fontSize: 12)),
                    ]),
                  ),
                  const SizedBox(height: 8),
                  Text('Invitado: ${nombreCtrl.text.trim()}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                  const SizedBox(height: 20),
                  SizedBox(width: double.infinity, height: 50,
                    child: ElevatedButton.icon(
                      onPressed: () {
                        final msg = Uri.encodeComponent('¡Hola ${nombreCtrl.text.trim()}! Te invito al ${widget.config.clubName}.\nMuestra este mensaje en recepción. Código: $qrData');
                        launchUrl(Uri.parse('https://wa.me/?text=$msg'), mode: LaunchMode.externalApplication);
                      },
                      icon: const Icon(Icons.message),
                      label: const Text('Compartir por WhatsApp', style: TextStyle(fontWeight: FontWeight.bold)),
                      style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF25D366), foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                    ),
                  ),
                  TextButton(onPressed: () => set(() => qrData = null), child: const Text('← Generar otro pase', style: TextStyle(color: _kVerde))),
                ])),
              ],
              const SizedBox(height: 24),
            ],
          )),
        ),
      )),
    ).then((_) {
      // Si venimos del botón "Invitados" del submenú Club, al cerrar el modal
      // regresamos al submenú (no dejamos "Mi Club" detrás).
      if (widget.autoAbrir == 'invitar' && mounted) Navigator.pop(context);
    });
  }

  // ════════════════════════════════════════════════════════════════════════════
  // MODAL 4 — Reserva Mulligans (adultos)
  // ════════════════════════════════════════════════════════════════════════════
  void _mostrarMulligans() {
    DateTime? fecha; TimeOfDay? hora; int personas = 2;
    showModalBottomSheet(
      context: context, isScrollControlled: true, backgroundColor: Colors.transparent,
      builder: (_) => StatefulBuilder(builder: (ctx, set) => _Sheet(
        child: Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            _Handle(),
            Row(children: [const Icon(Icons.local_bar, color: _kVerde, size: 24), const SizedBox(width: 8), Text('Reservar en Mulligans', style: _h2)]),
            const SizedBox(height: 10),
            // Advertencia 18+
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: const Color(0xFFFFF3E0), borderRadius: BorderRadius.circular(10), border: Border.all(color: _kAmbar.withValues(alpha: 0.4))),
              child: const Row(children: [
                Icon(Icons.warning_amber_rounded, color: _kAmbar, size: 20),
                SizedBox(width: 8),
                Expanded(child: Text('Solo para mayores de 18 años. Es responsabilidad del socio verificar la edad de sus acompañantes.', style: TextStyle(fontSize: 12, color: Color(0xFFE65100)))),
              ]),
            ),
            const SizedBox(height: 16),
            const _Label('Fecha'), const SizedBox(height: 6),
            GestureDetector(
              onTap: () async {
                final p = await showDatePicker(context: ctx, initialDate: DateTime.now().add(const Duration(days: 1)), firstDate: DateTime.now(), lastDate: DateTime.now().add(const Duration(days: 60)),
                  builder: (_, child) => Theme(data: ThemeData.light().copyWith(colorScheme: const ColorScheme.light(primary: _kVerde)), child: child!));
                if (p != null) set(() => fecha = p);
              },
              child: _DateField(value: fecha),
            ),
            const SizedBox(height: 12),
            const _Label('Hora'), const SizedBox(height: 6),
            GestureDetector(
              onTap: () async {
                final p = await showTimePicker(context: ctx, initialTime: const TimeOfDay(hour: 19, minute: 0),
                  builder: (_, child) => Theme(data: ThemeData.light().copyWith(colorScheme: const ColorScheme.light(primary: _kVerde)), child: child!));
                if (p != null) set(() => hora = p);
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                decoration: BoxDecoration(color: _kFondo, borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.grey.shade300)),
                child: Row(children: [const Icon(Icons.access_time, color: _kVerde, size: 18), const SizedBox(width: 10), Text(hora != null ? hora!.format(ctx) : 'Selecciona la hora', style: TextStyle(color: hora != null ? Colors.black87 : Colors.grey.shade500))]),
              ),
            ),
            const SizedBox(height: 12),
            const _Label('Personas'), const SizedBox(height: 6),
            Row(children: [
              IconButton(onPressed: personas > 1 ? () => set(() => personas--) : null, icon: const Icon(Icons.remove_circle_outline, color: _kVerde)),
              SizedBox(width: 44, child: Center(child: Text('$personas', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)))),
              IconButton(onPressed: personas < 8 ? () => set(() => personas++) : null, icon: const Icon(Icons.add_circle_outline, color: _kVerde)),
              Text('personas', style: TextStyle(color: Colors.grey.shade600)),
            ]),
            const SizedBox(height: 20),
            SizedBox(width: double.infinity, height: 50,
              child: ElevatedButton(
                onPressed: (fecha != null && hora != null) ? () { Navigator.pop(context); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('✅ Reserva en Mulligans: $personas personas el ${fecha!.day}/${fecha!.month} a las ${hora!.format(context)}.'), backgroundColor: _kVerde, duration: const Duration(seconds: 4))); } : null,
                style: ElevatedButton.styleFrom(backgroundColor: _kVerde, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)), disabledBackgroundColor: Colors.grey.shade300),
                child: const Text('CONFIRMAR RESERVA', style: TextStyle(fontWeight: FontWeight.bold, letterSpacing: 0.5)),
              ),
            ),
            const SizedBox(height: 24),
          ]),
        ),
      )),
    );
  }

  // ════════════════════════════════════════════════════════════════════════════
  // MODAL 5 — Menú de Restaurante
  // ════════════════════════════════════════════════════════════════════════════
  void _mostrarMenu(_RestInfo r) {
    showModalBottomSheet(
      context: context, backgroundColor: Colors.transparent, isScrollControlled: true,
      builder: (_) => _Sheet(child: Column(mainAxisSize: MainAxisSize.min, children: [
        _Handle(),
        Row(children: [Icon(r.icono, color: r.color, size: 26), const SizedBox(width: 10),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(r.nombre, style: _h2), Text(r.descripcion, style: TextStyle(color: Colors.grey.shade500, fontSize: 12))])]),
        const SizedBox(height: 12), const Divider(),
        ...r.menu.map((item) => ListTile(dense: true,
          title: Text(item['item']!, style: const TextStyle(fontWeight: FontWeight.w500)),
          trailing: Text(item['precio']!, style: const TextStyle(color: _kVerde, fontWeight: FontWeight.bold)))),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: _kVerdeLight, borderRadius: BorderRadius.circular(10)),
          child: const Row(children: [Icon(Icons.info_outline, color: _kVerde, size: 16), SizedBox(width: 8), Expanded(child: Text('Para ordenar, acércate al bar o llama al interno 201.', style: TextStyle(color: _kVerde, fontSize: 12)))]),
        ),
        const SizedBox(height: 24),
      ])),
    );
  }

  // ════════════════════════════════════════════════════════════════════════════
  // BUILD PRINCIPAL
  // ════════════════════════════════════════════════════════════════════════════
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kFondo,
      appBar: TeeClubAppBar(titulo: widget.config.shortName, mostrarNotificaciones: false),
      body: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 36),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [

          // ── 1. CARNET DIGITAL ─────────────────────────────────────────
          if (widget.features.isCarnetEnabled)
            _Pad(child: _Btn(label: 'Mi Carnet Digital', icon: Icons.badge_outlined, sub: widget.memberNumber, enabled: true, onTap: _mostrarCarnet)),

          // ── 2. MI PERFIL ───────────────────────────────────────────────
          // ✨ Home v2: "Perfiles" es una de las 4 tarjetas de la categoría
          // Club — vive en su propia pantalla (mi_perfil_screen.dart), no
          // en un modal como Carnet/Estado de Cuenta/Invitar Amigo.
          _Pad(child: _Btn(label: 'Mi Perfil', icon: Icons.person_outline, sub: 'Datos personales y foto', enabled: true,
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => MiPerfilScreen(userId: int.tryParse(widget.userId) ?? 0, userName: widget.userName))))),

          // ── 3. SERVICIOS (fila de dos) ────────────────────────────────
          const _SecTitle('Servicios'),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Row(children: [
              Expanded(child: _Btn(label: 'Estado de Cuenta', icon: Icons.account_balance_wallet_outlined, sub: 'Verificación segura', enabled: widget.features.isEstadoCuentaEnabled, onTap: _mostrarEstadoCuenta)),
              const SizedBox(width: 12),
              Expanded(child: _Btn(label: 'Invitar Amigo', icon: Icons.person_add_alt_1_outlined, sub: 'Pase QR · 24 horas', enabled: widget.features.isAccesosEnabled, onTap: _mostrarInvitarAmigo)),
            ]),
          ),

          // Nota: "Eventos" ya no vive aquí — ahora es un ícono principal en
          // el home (es global, no exclusivo de Club). Ver secciones_menu.dart
          // y main.dart (_buildMenuButton('Eventos', ...)).

        ]),
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════════════════════════
// WIDGETS INTERNOS
// ══════════════════════════════════════════════════════════════════════════════
// Nota: _RestCard/_RestInfo/_kRestaurantes/_mostrarMenu (arriba) y
// _AmenidadInfo/_kAmenidades/_AmenTile (más abajo) quedaron sin usar en este
// archivo — Restaurantes y Amenidades se movieron a sus propias categorías
// del home (ver secciones_menu.dart), que usa una UI más simple. Se dejan
// sin borrar por si se quiere reusar esa versión más elaborada (con menús
// reales y la reserva de Mulligans) más adelante.

/// Tarjeta premium tipo crédito del socio
class _MemberCard extends StatelessWidget {
  final ClubConfig config;
  final String userName, memberNumber;
  final Uint8List? fotoBytes;
  const _MemberCard({required this.config, required this.userName, required this.memberNumber, this.fotoBytes});

  Widget _avatar() {
    if (fotoBytes != null) {
      return ClipOval(child: Image.memory(fotoBytes!, width: 52, height: 52, fit: BoxFit.cover));
    }
    return _inicialAvatar();
  }

  Widget _inicialAvatar() => CircleAvatar(
    radius: 26, backgroundColor: Colors.white.withValues(alpha: 0.25),
    child: Text(userName.isNotEmpty ? userName[0].toUpperCase() : 'S',
        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 20)),
  );

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity, height: 188,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(20),
      gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight,
        colors: [config.primaryColor, config.primaryColor.withValues(alpha: 0.75), const Color(0xFF33691E)]),
      boxShadow: [BoxShadow(color: config.primaryColor.withValues(alpha: 0.45), blurRadius: 20, offset: const Offset(0, 8))],
    ),
    child: Stack(children: [
      // Círculos decorativos
      Positioned(right: -28, top: -28, child: _Orb(115)),
      Positioned(right: 42,  top: 42,  child: _Orb(75)),
      Padding(padding: const EdgeInsets.all(22), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Image.asset(config.logoAsset, height: 34, errorBuilder: (_, _, _) => const Icon(Icons.golf_course, color: Colors.white, size: 34)),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(20), border: Border.all(color: Colors.white.withValues(alpha: 0.3))),
            child: const Text('SOCIO ACTIVO', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 0.5)),
          ),
        ]),
        const Spacer(),
        Row(children: [
          // Foto o inicial
          Container(
            decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white.withValues(alpha: 0.6), width: 2)),
            child: _avatar(),
          ),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(userName, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15), maxLines: 1, overflow: TextOverflow.ellipsis),
            Text(config.clubName, style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 10)),
          ])),
        ]),
        const SizedBox(height: 10),
        Text(memberNumber, style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 13, letterSpacing: 2.5, fontWeight: FontWeight.w300)),
      ])),
    ]),
  );
}

class _Orb extends StatelessWidget {
  final double size;
  const _Orb(this.size);
  @override
  Widget build(BuildContext context) => Container(width: size, height: size, decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: 0.05)));
}

/// Botón de feature (enabled / "Próximamente")
class _Btn extends StatelessWidget {
  final String label, sub;
  final IconData icon;
  final bool enabled, wide;
  final VoidCallback onTap;
  const _Btn({required this.label, required this.icon, required this.sub, required this.enabled, required this.onTap, this.wide = false});

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: enabled ? onTap : null,
    child: AnimatedOpacity(
      opacity: enabled ? 1.0 : 0.55, duration: const Duration(milliseconds: 200),
      child: Container(
        width: wide ? double.infinity : null,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), boxShadow: [BoxShadow(color: _kShadow, blurRadius: 8, offset: const Offset(0, 2))]),
        child: Row(children: [
          Container(padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: enabled ? _kVerdeLight : Colors.grey.shade100, borderRadius: BorderRadius.circular(12)),
            child: Icon(icon, color: enabled ? _kVerde : Colors.grey, size: 22)),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: enabled ? Colors.black87 : Colors.grey)),
            const SizedBox(height: 2),
            Text(enabled ? sub : 'Próximamente', style: TextStyle(fontSize: 11, color: enabled ? Colors.grey.shade500 : _kAmbar, fontWeight: enabled ? FontWeight.normal : FontWeight.bold)),
          ])),
          Icon(enabled ? Icons.chevron_right : Icons.lock_clock, color: enabled ? Colors.grey.shade400 : _kAmbar, size: 18),
        ]),
      ),
    ),
  );
}

/// Tarjeta de restaurante
class _RestCard extends StatelessWidget {
  final _RestInfo info;
  final VoidCallback onTap;
  const _RestCard({required this.info, required this.onTap});

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), boxShadow: [BoxShadow(color: _kShadow, blurRadius: 8, offset: const Offset(0, 2))]),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(info.icono, color: info.color, size: 28),
        const SizedBox(height: 10),
        Text(info.nombre, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
        const SizedBox(height: 2),
        Text(info.descripcion, style: TextStyle(color: Colors.grey.shade500, fontSize: 11)),
        const SizedBox(height: 10),
        Row(children: [Text('Ver menú', style: TextStyle(color: info.color, fontSize: 12, fontWeight: FontWeight.bold)), const SizedBox(width: 2), Icon(Icons.arrow_forward, size: 12, color: info.color)]),
      ]),
    ),
  );
}

/// Tarjeta de evento (carrusel)
class _EventCard extends StatelessWidget {
  final _EventoInfo evento;
  const _EventCard({required this.evento});

  @override
  Widget build(BuildContext context) => Container(
    width: 200, margin: const EdgeInsets.only(right: 12),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), boxShadow: [BoxShadow(color: _kShadow, blurRadius: 8, offset: const Offset(0, 2))]),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Container(padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: evento.color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
        child: Icon(evento.icono, color: evento.color, size: 22)),
      const SizedBox(width: 10),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
        Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2), decoration: BoxDecoration(color: evento.color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(6)),
          child: Text(evento.fecha, style: TextStyle(color: evento.color, fontWeight: FontWeight.bold, fontSize: 10))),
        const SizedBox(height: 5),
        Text(evento.titulo, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12), maxLines: 1, overflow: TextOverflow.ellipsis),
        const SizedBox(height: 3),
        Text(evento.descripcion, style: TextStyle(color: Colors.grey.shade500, fontSize: 10), maxLines: 2, overflow: TextOverflow.ellipsis),
      ])),
    ]),
  );
}

/// Ícono de amenidad
class _AmenTile extends StatelessWidget {
  final _AmenidadInfo a;
  const _AmenTile({required this.a});

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), boxShadow: [BoxShadow(color: _kShadow, blurRadius: 6, offset: const Offset(0, 2))]),
    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
      Container(padding: const EdgeInsets.all(10), decoration: const BoxDecoration(color: _kVerdeLight, shape: BoxShape.circle), child: Icon(a.icono, color: _kVerde, size: 22)),
      const SizedBox(height: 8),
      Text(a.nombre, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600), textAlign: TextAlign.center),
    ]),
  );
}

// ── Widgets utilitarios ──────────────────────────────────────────────────────

class _Sheet extends StatelessWidget {
  final Widget child;
  const _Sheet({required this.child});
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
    decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    child: child,
  );
}

class _Handle extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Center(child: Container(width: 40, height: 4, margin: const EdgeInsets.only(bottom: 14), decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2))));
}

class _SecTitle extends StatelessWidget {
  final String text;
  const _SecTitle(this.text);
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
    child: Text(text, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.black87, letterSpacing: 0.2)),
  );
}

class _Pad extends StatelessWidget {
  final Widget child;
  const _Pad({required this.child});
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.fromLTRB(16, 16, 16, 0), child: child);
}

class _Label extends StatelessWidget {
  final String text;
  const _Label(this.text);
  @override
  Widget build(BuildContext context) => Text(text, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: Colors.black87));
}

class _DateField extends StatelessWidget {
  final DateTime? value;
  const _DateField({required this.value});
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    decoration: BoxDecoration(color: _kFondo, borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.grey.shade300)),
    child: Row(children: [
      const Icon(Icons.calendar_today, color: _kVerde, size: 18), const SizedBox(width: 10),
      Text(value != null ? '${value!.day}/${value!.month}/${value!.year}' : 'Selecciona una fecha', style: TextStyle(color: value != null ? Colors.black87 : Colors.grey.shade500)),
    ]),
  );
}

/// Fila de 6 cajitas para el PIN de seguridad
class _PinRow extends StatelessWidget {
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  const _PinRow({required this.controller, required this.onChanged});

  @override
  Widget build(BuildContext context) => Stack(children: [
    // Input invisible que captura el teclado
    TextField(
      controller: controller, autofocus: true, keyboardType: TextInputType.number,
      maxLength: 6, obscureText: true, onChanged: onChanged,
      style: const TextStyle(color: Colors.transparent, fontSize: 1),
      decoration: const InputDecoration(counterText: '', border: InputBorder.none),
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
    ),
    // Cajitas visuales
    IgnorePointer(child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(6, (i) {
        final filled = i < controller.text.length;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: 44, height: 50, margin: const EdgeInsets.symmetric(horizontal: 5),
          decoration: BoxDecoration(
            color: filled ? _kVerdeLight : _kFondo,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: filled ? _kVerde : Colors.grey.shade300, width: filled ? 2 : 1),
          ),
          child: Center(child: filled ? const Icon(Icons.circle, size: 10, color: _kVerde) : null),
        );
      }),
    )),
  ]);
}

// ── Helpers ──────────────────────────────────────────────────────────────────
// ══════════════════════════════════════════════════════════════════════════════
// _CarnetSheet — Bottom sheet con QR dinámico de un solo uso
// ══════════════════════════════════════════════════════════════════════════════
const _kApiBase = 'https://paragon-api-dev-626760352198.us-central1.run.app';
const _kTokenTTL = 120; // segundos de vigencia del token

class _CarnetSheet extends StatefulWidget {
  final ClubConfig config;
  final String userId, userName, memberNumber;
  const _CarnetSheet({required this.config, required this.userId, required this.userName, required this.memberNumber});

  @override
  State<_CarnetSheet> createState() => _CarnetSheetState();
}

class _CarnetSheetState extends State<_CarnetSheet> {
  // ── Estado ──────────────────────────────────────────────────────────────
  String? _qrUrl;           // URL completa que va en el QR
  String? _errorMsg;
  bool    _loading = true;
  int     _segundos = _kTokenTTL;
  Timer?  _timer;

  // Datos del socio desde la API
  Map<String, dynamic>? _socio;
  Uint8List? _fotoBytes;   // Bytes de la foto descargados en Dart

  @override
  void initState() {
    super.initState();
    _cargarSocioYToken();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  // ── Carga datos del socio y genera token ────────────────────────────────
  Future<void> _cargarSocioYToken() async {
    setState(() { _loading = true; _errorMsg = null; _qrUrl = null; _fotoBytes = null; });
    _timer?.cancel();

    try {
      // 1. Datos del socio
      final socioRes = await http.get(Uri.parse('$_kApiBase/socios/me?user_id=${widget.userId}'));
      if (socioRes.statusCode == 200) {
        final body = json.decode(socioRes.body);
        if (body['success'] == true) _socio = body['data'];
      }

      // 2. Generar token de un solo uso
      final tokenRes = await http.post(
        Uri.parse('$_kApiBase/carnet/token'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({'user_id': int.tryParse(widget.userId) ?? 0}),
      );
      final tokenBody = json.decode(tokenRes.body);
      if (tokenBody['success'] != true) throw Exception(tokenBody['error'] ?? 'Error generando token');

      final token = tokenBody['token'];
      if (mounted) {
        setState(() {
          _qrUrl    = '$_kApiBase/carnet/verify?token=$token';
          _segundos = _kTokenTTL;
          _loading  = false;
        });
        _iniciarCountdown();
        // Descargar foto en segundo plano, sin bloquear el carnet
        _descargarFoto();
      }
    } catch (e) {
      if (mounted) setState(() { _errorMsg = 'No se pudo generar el carnet.\n$e'; _loading = false; });
    }
  }

  // Descarga la foto de forma asíncrona y actualiza el estado cuando llega
  Future<void> _descargarFoto() async {
    final fotoUrl = _socio?['foto_url']?.toString() ?? '';
    if (fotoUrl.isEmpty) return;
    try {
      Uint8List bytes;
      if (fotoUrl.startsWith('data:')) {
        bytes = base64Decode(fotoUrl.split(',').last);
      } else {
        final res = await http.get(Uri.parse(fotoUrl)).timeout(const Duration(seconds: 15));
        if (res.statusCode != 200) return;
        bytes = res.bodyBytes;
      }
      if (mounted) setState(() { _fotoBytes = bytes; });
    } catch (_) {}
  }

  // ── Countdown que refresca el QR automáticamente ─────────────────────────
  void _iniciarCountdown() {
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) { t.cancel(); return; }
      setState(() => _segundos--);
      if (_segundos <= 0) { t.cancel(); _cargarSocioYToken(); }
    });
  }

  // ── Colores del semáforo según tiempo restante ───────────────────────────
  Color get _timerColor {
    if (_segundos > 60) return _kVerde;
    if (_segundos > 20) return _kAmbar;
    return Colors.red;
  }

  @override
  Widget build(BuildContext context) {
    final nombreCompleto = _socio != null
        ? '${_socio!['nombre'] ?? ''} ${_socio!['segundo_nombre'] ?? ''} ${_socio!['apellido'] ?? ''} ${_socio!['segundo_apellido'] ?? ''}'.trim().replaceAll(RegExp(r'\s+'), ' ')
        : widget.userName;
    final accion = _socio?['accion_numero'] ?? widget.memberNumber;
    final fotoUrl = _socio?['foto_url'];
    final tipoSocio = _socio?['tipo_socio'] ?? '';

    return _Sheet(child: SingleChildScrollView(child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _Handle(), const SizedBox(height: 4),
        Text('Carnet Digital', style: _h2),
        const SizedBox(height: 16),

        // ── Tarjeta del socio ──────────────────────────────────────────
        _MemberCard(config: widget.config, userName: nombreCompleto, memberNumber: accion, fotoBytes: _fotoBytes),
        const SizedBox(height: 20),

        // ── QR dinámico ───────────────────────────────────────────────
        if (_loading) ...[
          const SizedBox(height: 20),
          const CircularProgressIndicator(color: _kVerde),
          const SizedBox(height: 12),
          Text('Generando código seguro...', style: TextStyle(color: Colors.grey.shade500, fontSize: 13)),
          const SizedBox(height: 20),
        ] else if (_errorMsg != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: const Color(0xFFFFEBEE), borderRadius: BorderRadius.circular(12)),
            child: Column(children: [
              const Icon(Icons.wifi_off, color: Colors.red, size: 36),
              const SizedBox(height: 8),
              Text(_errorMsg!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.red, fontSize: 13)),
              const SizedBox(height: 12),
              ElevatedButton(onPressed: _cargarSocioYToken, style: ElevatedButton.styleFrom(backgroundColor: _kVerde, foregroundColor: Colors.white), child: const Text('Reintentar')),
            ]),
          ),
        ] else ...[
          // QR con marco y info
          Container(
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), boxShadow: [BoxShadow(color: _kShadow, blurRadius: 14)]),
            padding: const EdgeInsets.all(16),
            child: Column(children: [
              QrImageView(
                data: _qrUrl!, version: QrVersions.auto, size: 190,
                eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: _kVerde),
                dataModuleStyle: const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.square, color: _kVerde),
              ),
              const SizedBox(height: 10),
              // Foto del socio
              if (_fotoBytes != null)
                ClipOval(child: Image.memory(_fotoBytes!, width: 56, height: 56, fit: BoxFit.cover))
              else
                CircleAvatar(radius: 28, backgroundColor: _kVerdeLight, child: Text((nombreCompleto.isNotEmpty ? nombreCompleto[0] : 'S').toUpperCase(), style: const TextStyle(color: _kVerde, fontWeight: FontWeight.bold, fontSize: 22))),
              const SizedBox(height: 6),
              Text(tipoSocio.isNotEmpty ? tipoSocio : 'Socio', style: TextStyle(color: Colors.grey.shade500, fontSize: 11)),
            ]),
          ),
          const SizedBox(height: 12),

          // ── Countdown ─────────────────────────────────────────────
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(Icons.shield_outlined, color: _timerColor, size: 16),
            const SizedBox(width: 6),
            Text('Código válido por ', style: TextStyle(color: Colors.grey.shade600, fontSize: 13)),
            Text('$_segundos s', style: TextStyle(color: _timerColor, fontWeight: FontWeight.bold, fontSize: 13)),
            const SizedBox(width: 6),
            GestureDetector(onTap: _cargarSocioYToken, child: Icon(Icons.refresh, color: _kVerde, size: 18)),
          ]),
          const SizedBox(height: 6),
          Text('Cada escaneo invalida este código · Un solo uso', style: TextStyle(color: Colors.grey.shade400, fontSize: 11)),
          const SizedBox(height: 8),
          // Barra de progreso del tiempo
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: _segundos / _kTokenTTL,
                color: _timerColor,
                backgroundColor: Colors.grey.shade200,
                minHeight: 4,
              ),
            ),
          ),
        ],

        const SizedBox(height: 20),
        // ── Botón Wallet ──────────────────────────────────────────────
        OutlinedButton.icon(
          onPressed: () { Navigator.pop(context); ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Wallet requiere configuración adicional — ver notas del desarrollador'), backgroundColor: _kVerde)); },
          icon: const Icon(Icons.wallet, color: _kVerde),
          label: const Text('Añadir a Apple / Google Wallet', style: TextStyle(color: _kVerde)),
          style: OutlinedButton.styleFrom(side: const BorderSide(color: _kVerde), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)), padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12)),
        ),
        const SizedBox(height: 28),
      ],
    )));
  }
}

TextStyle get _h2 => const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.black87);

// ══════════════════════════════════════════════════════════════════════════════
// _SubirFotoBtn — selecciona foto, la comprime y la sube al socio
// ══════════════════════════════════════════════════════════════════════════════
class _SubirFotoBtn extends StatefulWidget {
  final String userId;
  final VoidCallback onFotoSubida;
  const _SubirFotoBtn({required this.userId, required this.onFotoSubida});

  @override
  State<_SubirFotoBtn> createState() => _SubirFotoBtnState();
}

class _SubirFotoBtnState extends State<_SubirFotoBtn> {
  bool _subiendo = false;

  Future<void> _subirFoto() async {
    // Mostrar opciones: cámara o galería
    final fuente = await showModalBottomSheet<ImageSource>(
      context: context, backgroundColor: Colors.transparent,
      builder: (_) => _Sheet(child: Column(mainAxisSize: MainAxisSize.min, children: [
        _Handle(),
        Text('Seleccionar foto', style: _h2),
        const SizedBox(height: 16),
        ListTile(leading: const Icon(Icons.camera_alt, color: _kVerde), title: const Text('Tomar foto'), onTap: () => Navigator.pop(context, ImageSource.camera)),
        ListTile(leading: const Icon(Icons.photo_library, color: _kVerde), title: const Text('Elegir de galería'), onTap: () => Navigator.pop(context, ImageSource.gallery)),
        const SizedBox(height: 16),
      ])),
    );
    if (fuente == null || !mounted) return;

    final picker = ImagePicker();
    final xFile = await picker.pickImage(source: fuente, imageQuality: 60, maxWidth: 600, maxHeight: 600);
    if (xFile == null || !mounted) return;

    setState(() => _subiendo = true);
    try {
      final bytes = await xFile.readAsBytes();
      final base64Str = base64Encode(bytes);

      final res = await http.post(
        Uri.parse('$_kApiBase/socios/foto'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({'user_id': int.tryParse(widget.userId) ?? 0, 'foto_base64': base64Str}),
      );
      final body = json.decode(res.body);
      if (!mounted) return;
      if (body['success'] == true) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('✅ Foto actualizada'), backgroundColor: _kVerde));
        widget.onFotoSubida(); // Recarga el carnet
      } else {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(body['error'] ?? 'Error'), backgroundColor: Colors.red));
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red));
    } finally {
      if (mounted) setState(() => _subiendo = false);
    }
  }

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    onPressed: _subiendo ? null : _subirFoto,
    icon: _subiendo ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: _kVerde)) : const Icon(Icons.camera_alt_outlined, color: _kVerde),
    label: Text(_subiendo ? 'Subiendo...' : 'Cambiar foto del carnet', style: const TextStyle(color: _kVerde)),
    style: OutlinedButton.styleFrom(side: const BorderSide(color: _kVerde), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)), padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12)),
  );
}

InputDecoration _inp(String hint) => InputDecoration(
  hintText: hint, filled: true, fillColor: _kFondo,
  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Colors.grey.shade300)),
  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Colors.grey.shade300)),
  focusedBorder: const OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(12)), borderSide: BorderSide(color: _kVerde, width: 1.5)),
);
