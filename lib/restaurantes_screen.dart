import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';

// ═══════════════════════════════════════════════════════════════════════════
// restaurantes_screen.dart — Menús del backend + pedidos (delivery/pickup).
//
// Fase 2 del módulo de menús: antes la app mostraba menús HARDCODEADOS; ahora
// lee los reales del backend (restaurantes/categorias/platos) y deja hacer
// pedidos. Pantallas:
//   • RestaurantesListScreen  → lista de restaurantes (logo + nombre).
//   • MenuRestauranteScreen    → menú por categorías + carrito.
//   • CheckoutPedidoScreen     → recoger o entrega a residencia + enviar.
//   • MisPedidosScreen         → mis pedidos + estado + cancelar.
//
// Pago: al recibir/recoger (la app NO cobra). El backend calcula el total.
//
// Endpoints (base = Cloud Run paragon-api-dev):
//   GET  /menu/restaurantes?club_id=el_encanto
//   GET  /menu/restaurantes/:id
//   POST /pedidos  { club_id, restaurante_id, user_id, tipo_entrega, direccion_entrega, notas, items:[{plato_id, cantidad, notas}] }
//   GET  /pedidos/mis?user_id=..
//   POST /pedidos/:id/cancelar { user_id }
//   GET  /socios/me?user_id=..   (prefijar dirección de entrega)
// ═══════════════════════════════════════════════════════════════════════════

const String _kApiBase = 'https://paragon-api-dev-626760352198.us-central1.run.app';
const String _kClubId = 'el_encanto';
const Color _kNaranja = Color(0xFFE65100);

String _dinero(num n) => '\$${n.toStringAsFixed(2)}';

// Postgres devuelve los NUMERIC (precio, total) como STRING vía node-postgres,
// así que hay que parsear con cuidado (no castear `as num`).
double _toDouble(dynamic v) {
  if (v == null) return 0;
  if (v is num) return v.toDouble();
  return double.tryParse(v.toString()) ?? 0;
}

// Decodifica un "data:image/...;base64,...." a bytes para Image.memory.
Widget? _imgBase64(String? dataUri, {double size = 48}) {
  if (dataUri == null || !dataUri.contains('base64,')) return null;
  try {
    final bytes = base64Decode(dataUri.split('base64,').last);
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Image.memory(bytes, width: size, height: size, fit: BoxFit.cover),
    );
  } catch (_) {
    return null;
  }
}

// Ítem del carrito (en memoria, por restaurante). Público porque lo usan
// pantallas públicas (CheckoutPedidoScreen).
class LineaCarrito {
  final int platoId;
  final String nombre;
  final double precio;
  int cantidad = 1;
  String notas = ''; // ej. "sin queso", "sin azúcar"
  LineaCarrito({required this.platoId, required this.nombre, required this.precio});
}

// ════════════════════════════════════════════════════════════════════
// PANTALLA 1 — Lista de restaurantes
// ════════════════════════════════════════════════════════════════════
class RestaurantesListScreen extends StatefulWidget {
  final int userId;
  final String userName;
  const RestaurantesListScreen({super.key, required this.userId, required this.userName});

  @override
  State<RestaurantesListScreen> createState() => _RestaurantesListScreenState();
}

class _RestaurantesListScreenState extends State<RestaurantesListScreen> {
  bool _cargando = true;
  String? _error;
  List<dynamic> _restaurantes = [];

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final resp = await http
          .get(Uri.parse('$_kApiBase/menu/restaurantes?club_id=$_kClubId'))
          .timeout(const Duration(seconds: 12));
      final body = json.decode(resp.body);
      if (resp.statusCode == 200 && body['success'] == true) {
        setState(() => _restaurantes = body['data'] ?? []);
      } else {
        setState(() => _error = body['error']?.toString() ?? 'No se pudieron cargar los restaurantes.');
      }
    } catch (e) {
      setState(() => _error = 'Sin conexión con el servidor.');
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFAFAFA),
      appBar: AppBar(
        title: const Text('Restaurantes'),
        backgroundColor: _kNaranja,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.receipt_long),
            tooltip: 'Mis pedidos',
            onPressed: () => Navigator.push(context, MaterialPageRoute(
              builder: (_) => MisPedidosScreen(userId: widget.userId),
            )),
          ),
        ],
      ),
      body: _cargando
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? _mensajeError(_error!, _cargar)
              : _restaurantes.isEmpty
                  ? const Center(child: Text('No hay restaurantes disponibles.', style: TextStyle(color: Colors.grey)))
                  : RefreshIndicator(
                      onRefresh: _cargar,
                      child: ListView.builder(
                        padding: const EdgeInsets.all(12),
                        itemCount: _restaurantes.length,
                        itemBuilder: (context, i) {
                          final r = _restaurantes[i];
                          final logo = _imgBase64(r['logo_base64']?.toString(), size: 52);
                          return Card(
                            margin: const EdgeInsets.only(bottom: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            child: ListTile(
                              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                              leading: logo ?? const CircleAvatar(backgroundColor: _kNaranja, child: Icon(Icons.restaurant, color: Colors.white)),
                              title: Text(r['nombre']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () => Navigator.push(context, MaterialPageRoute(
                                builder: (_) => MenuRestauranteScreen(
                                  userId: widget.userId,
                                  restauranteId: int.tryParse(r['restaurante_id'].toString()) ?? 0,
                                  restauranteNombre: r['nombre']?.toString() ?? '',
                                ),
                              )),
                            ),
                          );
                        },
                      ),
                    ),
    );
  }
}

// ════════════════════════════════════════════════════════════════════
// PANTALLA 2 — Menú de un restaurante + carrito
// ════════════════════════════════════════════════════════════════════
class MenuRestauranteScreen extends StatefulWidget {
  final int userId;
  final int restauranteId;
  final String restauranteNombre;
  const MenuRestauranteScreen({
    super.key,
    required this.userId,
    required this.restauranteId,
    required this.restauranteNombre,
  });

  @override
  State<MenuRestauranteScreen> createState() => _MenuRestauranteScreenState();
}

class _MenuRestauranteScreenState extends State<MenuRestauranteScreen> {
  bool _cargando = true;
  String? _error;
  List<dynamic> _categorias = [];

  // Carrito en memoria: plato_id → línea.
  final Map<int, LineaCarrito> _carrito = {};

  int get _totalItems => _carrito.values.fold(0, (s, l) => s + l.cantidad);
  double get _totalPrecio => _carrito.values.fold(0.0, (s, l) => s + l.precio * l.cantidad);

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final resp = await http
          .get(Uri.parse('$_kApiBase/menu/restaurantes/${widget.restauranteId}'))
          .timeout(const Duration(seconds: 12));
      final body = json.decode(resp.body);
      if (resp.statusCode == 200 && body['success'] == true) {
        setState(() => _categorias = body['data']?['categorias'] ?? []);
      } else {
        setState(() => _error = body['error']?.toString() ?? 'No se pudo cargar el menú.');
      }
    } catch (e) {
      setState(() => _error = 'Sin conexión con el servidor.');
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  void _sumar(Map<String, dynamic> plato) {
    final id = int.tryParse(plato['plato_id'].toString()) ?? 0;
    setState(() {
      if (_carrito.containsKey(id)) {
        _carrito[id]!.cantidad++;
      } else {
        _carrito[id] = LineaCarrito(
          platoId: id,
          nombre: plato['nombre']?.toString() ?? '',
          precio: _toDouble(plato['precio']),
        );
      }
    });
  }

  void _restar(int platoId) {
    setState(() {
      final l = _carrito[platoId];
      if (l == null) return;
      l.cantidad--;
      if (l.cantidad <= 0) _carrito.remove(platoId);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFAFAFA),
      appBar: AppBar(
        title: Text(widget.restauranteNombre),
        backgroundColor: _kNaranja,
        foregroundColor: Colors.white,
      ),
      body: _cargando
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? _mensajeError(_error!, _cargar)
              : _categorias.isEmpty
                  ? const Center(child: Text('Este restaurante aún no tiene platos.', style: TextStyle(color: Colors.grey)))
                  : ListView(
                      padding: const EdgeInsets.only(bottom: 100),
                      children: _categorias.map<Widget>((c) => _seccionCategoria(c)).toList(),
                    ),
      bottomSheet: _totalItems == 0 ? null : _barraCarrito(),
    );
  }

  Widget _seccionCategoria(Map<String, dynamic> cat) {
    final platos = (cat['platos'] as List?) ?? [];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
          child: Text(
            cat['nombre']?.toString() ?? '',
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: _kNaranja),
          ),
        ),
        ...platos.map<Widget>((p) => _filaPlato(p)),
      ],
    );
  }

  Widget _filaPlato(Map<String, dynamic> plato) {
    final id = int.tryParse(plato['plato_id'].toString()) ?? 0;
    final enCarrito = _carrito[id]?.cantidad ?? 0;
    final foto = _imgBase64(plato['foto_base64']?.toString(), size: 56);
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (foto != null) ...[foto, const SizedBox(width: 10)],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(plato['nombre']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
                  if ((plato['descripcion']?.toString() ?? '').isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(plato['descripcion'].toString(), style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                    ),
                  const SizedBox(height: 4),
                  Text(_dinero(_toDouble(plato['precio'])), style: const TextStyle(fontWeight: FontWeight.w600, color: _kNaranja)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            enCarrito == 0
                ? IconButton(
                    icon: const Icon(Icons.add_circle, color: _kNaranja, size: 30),
                    onPressed: () => _sumar(plato),
                  )
                : Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.remove_circle_outline, color: _kNaranja),
                        onPressed: () => _restar(id),
                      ),
                      Text('$enCarrito', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                      IconButton(
                        icon: const Icon(Icons.add_circle, color: _kNaranja),
                        onPressed: () => _sumar(plato),
                      ),
                    ],
                  ),
          ],
        ),
      ),
    );
  }

  Widget _barraCarrito() {
    return SafeArea(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        color: Colors.white,
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('$_totalItems ${_totalItems == 1 ? 'ítem' : 'ítems'}', style: TextStyle(color: Colors.grey.shade600, fontSize: 12)),
                  Text(_dinero(_totalPrecio), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
                ],
              ),
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: _kNaranja,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              ),
              icon: const Icon(Icons.shopping_cart_checkout),
              label: const Text('Ver pedido'),
              onPressed: () async {
                final ok = await Navigator.push<bool>(context, MaterialPageRoute(
                  builder: (_) => CheckoutPedidoScreen(
                    userId: widget.userId,
                    restauranteId: widget.restauranteId,
                    restauranteNombre: widget.restauranteNombre,
                    items: _carrito.values.toList(),
                  ),
                ));
                if (ok == true) {
                  setState(() => _carrito.clear());
                }
              },
            ),
          ],
        ),
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════════
// PANTALLA 3 — Checkout (recoger / residencia + enviar)
// ════════════════════════════════════════════════════════════════════
class CheckoutPedidoScreen extends StatefulWidget {
  final int userId;
  final int restauranteId;
  final String restauranteNombre;
  final List<LineaCarrito> items;
  const CheckoutPedidoScreen({
    super.key,
    required this.userId,
    required this.restauranteId,
    required this.restauranteNombre,
    required this.items,
  });

  @override
  State<CheckoutPedidoScreen> createState() => _CheckoutPedidoScreenState();
}

class _CheckoutPedidoScreenState extends State<CheckoutPedidoScreen> {
  String _tipoEntrega = 'pickup'; // 'pickup' | 'residencia'
  final _direccionCtrl = TextEditingController();
  final _notasCtrl = TextEditingController();
  bool _enviando = false;
  String? _error;

  double get _total => widget.items.fold(0.0, (s, l) => s + l.precio * l.cantidad);

  @override
  void initState() {
    super.initState();
    _prefijarDireccion();
  }

  @override
  void dispose() {
    _direccionCtrl.dispose();
    _notasCtrl.dispose();
    super.dispose();
  }

  Future<void> _prefijarDireccion() async {
    try {
      final resp = await http
          .get(Uri.parse('$_kApiBase/socios/me?user_id=${widget.userId}'))
          .timeout(const Duration(seconds: 8));
      if (resp.statusCode == 200) {
        final d = json.decode(resp.body)['data'];
        final dir = d?['direccion_correspondencia']?.toString() ?? '';
        if (dir.isNotEmpty && _direccionCtrl.text.isEmpty) _direccionCtrl.text = dir;
      }
    } catch (_) {
      // sin prefill, el socio la escribe a mano
    }
  }

  Future<void> _enviar() async {
    if (_tipoEntrega == 'residencia' && _direccionCtrl.text.trim().isEmpty) {
      setState(() => _error = 'Indica la dirección de entrega dentro del club.');
      return;
    }
    setState(() {
      _enviando = true;
      _error = null;
    });
    try {
      final resp = await http.post(
        Uri.parse('$_kApiBase/pedidos'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'club_id': _kClubId,
          'restaurante_id': widget.restauranteId,
          'user_id': widget.userId,
          'tipo_entrega': _tipoEntrega,
          'direccion_entrega': _tipoEntrega == 'residencia' ? _direccionCtrl.text.trim() : null,
          'notas': _notasCtrl.text.trim(),
          'items': widget.items.map((l) => {
                'plato_id': l.platoId,
                'cantidad': l.cantidad,
                if (l.notas.trim().isNotEmpty) 'notas': l.notas.trim(),
              }).toList(),
        }),
      ).timeout(const Duration(seconds: 15));
      final body = json.decode(resp.body);
      if ((resp.statusCode == 200 || resp.statusCode == 201) && body['success'] == true) {
        if (!mounted) return;
        final pedidoId = int.tryParse(body['data']?['pedido_id'].toString() ?? '') ?? 0;
        final pinDebug = body['data']?['pin_debug']?.toString();
        // El pedido nace 'pendiente'; se confirma con el PIN que llega por push.
        final confirmado = await _confirmarPedidoConPin(context, widget.userId, pedidoId, pinDebug: pinDebug);
        if (!mounted) return;
        if (confirmado) {
          await showDialog(
            context: context,
            builder: (_) => AlertDialog(
              title: const Text('¡Pedido confirmado! 🍽️'),
              content: Text(
                'Tu pedido #$pedidoId en ${widget.restauranteNombre} fue confirmado.\n\n'
                '${_tipoEntrega == 'residencia' ? 'Te lo llevan a la dirección indicada.' : 'Puedes pasar a recogerlo.'} '
                'El pago es al recibir/recoger.',
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.pop(context);
                    Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => MisPedidosScreen(userId: widget.userId)));
                  },
                  child: const Text('Ver mis pedidos'),
                ),
                TextButton(
                  onPressed: () {
                    Navigator.pop(context);
                    Navigator.pop(context, true); // vuelve al menú, limpia carrito
                  },
                  child: const Text('Listo'),
                ),
              ],
            ),
          );
        } else {
          // Se creó pero no se confirmó: queda pendiente, se confirma luego.
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Tu pedido quedó pendiente. Confírmalo desde "Mis pedidos".'), backgroundColor: Colors.orange),
          );
          Navigator.pop(context, true);
        }
      } else {
        setState(() => _error = body['error']?.toString() ?? 'No se pudo enviar el pedido.');
      }
    } catch (e) {
      setState(() => _error = 'Sin conexión con el servidor.');
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFAFAFA),
      appBar: AppBar(
        title: const Text('Confirmar pedido'),
        backgroundColor: _kNaranja,
        foregroundColor: Colors.white,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(widget.restauranteNombre, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          Card(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  ...widget.items.map((l) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text('${l.cantidad}×', style: const TextStyle(fontWeight: FontWeight.bold)),
                                const SizedBox(width: 8),
                                Expanded(child: Text(l.nombre)),
                                Text(_dinero(l.precio * l.cantidad)),
                              ],
                            ),
                            Padding(
                              padding: const EdgeInsets.only(left: 24, top: 2),
                              child: TextField(
                                onChanged: (v) => l.notas = v,
                                style: const TextStyle(fontSize: 13),
                                decoration: const InputDecoration(
                                  isDense: true,
                                  hintText: 'Nota: sin queso, sin azúcar…',
                                  hintStyle: TextStyle(fontSize: 12, color: Colors.grey),
                                  border: InputBorder.none,
                                  contentPadding: EdgeInsets.zero,
                                  prefixIcon: Icon(Icons.edit_note, size: 18, color: Colors.grey),
                                  prefixIconConstraints: BoxConstraints(minWidth: 24),
                                ),
                              ),
                            ),
                          ],
                        ),
                      )),
                  const Divider(),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Total', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                      Text(_dinero(_total), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: _kNaranja)),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          const Text('¿Cómo lo quieres?', style: TextStyle(fontWeight: FontWeight.bold)),
          RadioListTile<String>(
            value: 'pickup',
            groupValue: _tipoEntrega,
            activeColor: _kNaranja,
            contentPadding: EdgeInsets.zero,
            title: const Text('Recoger en el restaurante'),
            onChanged: (v) => setState(() => _tipoEntrega = v!),
          ),
          RadioListTile<String>(
            value: 'residencia',
            groupValue: _tipoEntrega,
            activeColor: _kNaranja,
            contentPadding: EdgeInsets.zero,
            title: const Text('Entrega a residencia (dentro del club)'),
            onChanged: (v) => setState(() => _tipoEntrega = v!),
          ),
          if (_tipoEntrega == 'residencia')
            Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 8),
              child: TextField(
                controller: _direccionCtrl,
                decoration: InputDecoration(
                  labelText: 'Dirección / casa dentro del club',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  isDense: true,
                ),
                maxLines: 2,
              ),
            ),
          const SizedBox(height: 8),
          TextField(
            controller: _notasCtrl,
            decoration: InputDecoration(
              labelText: 'Notas (opcional): sin cebolla, término, etc.',
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              isDense: true,
            ),
            maxLines: 2,
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: const TextStyle(color: Colors.red)),
          ],
          const SizedBox(height: 20),
          const Text('El pago es al recibir/recoger.', style: TextStyle(color: Colors.grey, fontSize: 13), textAlign: TextAlign.center),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _enviando ? null : _enviar,
              style: ElevatedButton.styleFrom(
                backgroundColor: _kNaranja,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              child: _enviando
                  ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : Text('Enviar pedido · ${_dinero(_total)}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            ),
          ),
        ],
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════════
// PANTALLA 4 — Mis pedidos
// ════════════════════════════════════════════════════════════════════
class MisPedidosScreen extends StatefulWidget {
  final int userId;
  const MisPedidosScreen({super.key, required this.userId});

  @override
  State<MisPedidosScreen> createState() => _MisPedidosScreenState();
}

class _MisPedidosScreenState extends State<MisPedidosScreen> {
  bool _cargando = true;
  String? _error;
  List<dynamic> _pedidos = [];

  static const _estadoColor = {
    'pendiente': Colors.amber,
    'confirmado': Colors.teal,
    'recibido': Colors.blue,
    'preparando': Colors.orange,
    'listo': Colors.green,
    'entregado': Colors.grey,
    'cancelado': Colors.red,
  };
  static const _estadoLabel = {
    'pendiente': 'Pendiente de confirmar',
    'confirmado': 'Enviado al restaurante',
    'recibido': 'Recibido',
    'preparando': 'En preparación',
    'listo': 'Listo',
    'entregado': 'Entregado',
    'cancelado': 'Cancelado',
  };

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final resp = await http
          .get(Uri.parse('$_kApiBase/pedidos/mis?user_id=${widget.userId}'))
          .timeout(const Duration(seconds: 12));
      final body = json.decode(resp.body);
      if (resp.statusCode == 200 && body['success'] == true) {
        setState(() => _pedidos = body['data'] ?? []);
      } else {
        setState(() => _error = body['error']?.toString() ?? 'No se pudieron cargar tus pedidos.');
      }
    } catch (e) {
      setState(() => _error = 'Sin conexión con el servidor.');
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _cancelar(Map<String, dynamic> pedido) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Cancelar pedido'),
        content: Text('¿Cancelar tu pedido #${pedido['pedido_id']} en ${pedido['restaurante']}?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('No')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Sí, cancelar', style: TextStyle(color: Colors.red))),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final resp = await http.post(
        Uri.parse('$_kApiBase/pedidos/${pedido['pedido_id']}/cancelar'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({'user_id': widget.userId}),
      ).timeout(const Duration(seconds: 12));
      final body = json.decode(resp.body);
      if (resp.statusCode == 200 && body['success'] == true) {
        _cargar();
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(body['error']?.toString() ?? 'No se pudo cancelar.'), backgroundColor: Colors.red),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Sin conexión con el servidor.'), backgroundColor: Colors.red),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFAFAFA),
      appBar: AppBar(
        title: const Text('Mis pedidos'),
        backgroundColor: _kNaranja,
        foregroundColor: Colors.white,
      ),
      body: _cargando
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? _mensajeError(_error!, _cargar)
              : _pedidos.isEmpty
                  ? const Center(child: Text('No tienes pedidos todavía.', style: TextStyle(color: Colors.grey)))
                  : RefreshIndicator(
                      onRefresh: _cargar,
                      child: ListView.builder(
                        padding: const EdgeInsets.all(12),
                        itemCount: _pedidos.length,
                        itemBuilder: (context, i) => _cardPedido(_pedidos[i]),
                      ),
                    ),
    );
  }

  Widget _cardPedido(Map<String, dynamic> pe) {
    final estado = pe['estado']?.toString() ?? 'recibido';
    final items = (pe['items'] as List?) ?? [];
    DateTime? f;
    try {
      f = DateTime.parse(pe['created_at'].toString()).toLocal();
    } catch (_) {}
    final fecha = f != null ? DateFormat("d MMM · HH:mm", 'es').format(f) : '';
    // El socio puede cancelar solo si está pendiente, o confirmado y dentro
    // de los 5 min (una vez el restaurante lo toma, ya no se puede).
    bool cancelable = estado == 'pendiente';
    if (estado == 'confirmado' && f != null && DateTime.now().difference(f).inMinutes < 5) {
      cancelable = true;
    }
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text('${pe['restaurante']}  ·  #${pe['pedido_id']}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: (_estadoColor[estado] ?? Colors.grey).withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    _estadoLabel[estado] ?? estado,
                    style: TextStyle(color: _estadoColor[estado] ?? Colors.grey, fontWeight: FontWeight.bold, fontSize: 12),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              '$fecha  ·  ${pe['tipo_entrega'] == 'residencia' ? 'Entrega' : 'Recoge'}',
              style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
            ),
            const SizedBox(height: 8),
            ...items.map<Widget>((it) {
              final n = (it['notas']?.toString() ?? '').trim();
              return Text('${it['cantidad']}× ${it['nombre']}${n.isNotEmpty ? '  — $n' : ''}', style: const TextStyle(fontSize: 13));
            }),
            const SizedBox(height: 8),
            Text('Total: ${_dinero(_toDouble(pe['total']))}', style: const TextStyle(fontWeight: FontWeight.bold)),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (estado == 'pendiente')
                  TextButton.icon(
                    icon: const Icon(Icons.check_circle, color: _kNaranja, size: 18),
                    label: const Text('Confirmar', style: TextStyle(color: _kNaranja)),
                    onPressed: () async {
                      final ok = await _confirmarPedidoConPin(context, widget.userId, int.tryParse(pe['pedido_id'].toString()) ?? 0);
                      if (ok) _cargar();
                    },
                  ),
                if (cancelable)
                  TextButton.icon(
                    icon: const Icon(Icons.cancel, color: Colors.red, size: 18),
                    label: const Text('Cancelar', style: TextStyle(color: Colors.red)),
                    onPressed: () => _cancelar(pe),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════════════
// PANTALLA 5 — Staff / Cocina: cola de pedidos confirmados
// ════════════════════════════════════════════════════════════════════
class StaffPedidosScreen extends StatefulWidget {
  final int userId;
  const StaffPedidosScreen({super.key, required this.userId});

  @override
  State<StaffPedidosScreen> createState() => _StaffPedidosScreenState();
}

class _StaffPedidosScreenState extends State<StaffPedidosScreen> {
  bool _cargando = true;
  String? _error;
  List<dynamic> _pedidos = [];

  static const _estadoColor = {
    'confirmado': Colors.teal,
    'recibido': Colors.blue,
    'preparando': Colors.orange,
    'listo': Colors.green,
    'entregado': Colors.grey,
    'cancelado': Colors.red,
  };
  static const _siguiente = {
    'confirmado': 'recibido',
    'recibido': 'preparando',
    'preparando': 'listo',
    'listo': 'entregado',
  };
  static const _siguienteLabel = {
    'confirmado': 'Recibir',
    'recibido': 'Preparar',
    'preparando': 'Marcar listo',
    'listo': 'Marcar entregado',
  };

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final resp = await http
          .get(Uri.parse('$_kApiBase/admin/pedidos?user_id=${widget.userId}&club_id=$_kClubId'))
          .timeout(const Duration(seconds: 12));
      final body = json.decode(resp.body);
      if (resp.statusCode == 200 && body['success'] == true) {
        setState(() => _pedidos = body['data'] ?? []);
      } else if (resp.statusCode == 403) {
        setState(() => _error = 'Esta pantalla es solo para staff del club.');
      } else {
        setState(() => _error = body['error']?.toString() ?? 'No se pudo cargar la cola.');
      }
    } catch (e) {
      setState(() => _error = 'Sin conexión con el servidor.');
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _avanzar(int pedidoId, String estado) async {
    try {
      final resp = await http.post(
        Uri.parse('$_kApiBase/admin/pedidos/$pedidoId/estado'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({'user_id': widget.userId, 'estado': estado}),
      ).timeout(const Duration(seconds: 12));
      final b = json.decode(resp.body);
      if (resp.statusCode == 200 && b['success'] == true) {
        _cargar();
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(b['error']?.toString() ?? 'No se pudo actualizar.'), backgroundColor: Colors.red),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Sin conexión con el servidor.'), backgroundColor: Colors.red),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFAFAFA),
      appBar: AppBar(
        title: const Text('Cocina — pedidos'),
        backgroundColor: _kNaranja,
        foregroundColor: Colors.white,
        actions: [IconButton(icon: const Icon(Icons.refresh), onPressed: _cargar)],
      ),
      body: _cargando
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? _mensajeError(_error!, _cargar)
              : _pedidos.isEmpty
                  ? const Center(child: Text('No hay pedidos en la cola.', style: TextStyle(color: Colors.grey)))
                  : RefreshIndicator(
                      onRefresh: _cargar,
                      child: ListView.builder(
                        padding: const EdgeInsets.all(12),
                        itemCount: _pedidos.length,
                        itemBuilder: (c, i) => _card(_pedidos[i]),
                      ),
                    ),
    );
  }

  Widget _card(Map<String, dynamic> pe) {
    final estado = pe['estado']?.toString() ?? 'recibido';
    final items = (pe['items'] as List?) ?? [];
    final sig = _siguiente[estado];
    DateTime? f;
    try {
      f = DateTime.parse(pe['created_at'].toString()).toLocal();
    } catch (_) {}
    final fecha = f != null ? DateFormat('d MMM · HH:mm', 'es').format(f) : '';
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Expanded(child: Text('#${pe['pedido_id']} · ${pe['restaurante']}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15))),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: (_estadoColor[estado] ?? Colors.grey).withValues(alpha: 0.15), borderRadius: BorderRadius.circular(20)),
                child: Text(estado, style: TextStyle(color: _estadoColor[estado] ?? Colors.grey, fontWeight: FontWeight.bold, fontSize: 12)),
              ),
            ]),
            const SizedBox(height: 2),
            Text('${pe['socio'] ?? ''}  ·  $fecha', style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
            Text(pe['tipo_entrega'] == 'residencia' ? '🏠 ${pe['direccion_entrega'] ?? 'Entrega'}' : '🏃 Recoge en el restaurante', style: const TextStyle(fontSize: 12)),
            if ((pe['notas']?.toString() ?? '').isNotEmpty)
              Text('Notas: ${pe['notas']}', style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
            const SizedBox(height: 8),
            ...items.map<Widget>((it) {
              final n = (it['notas']?.toString() ?? '').trim();
              return Text('${it['cantidad']}× ${it['nombre']}${n.isNotEmpty ? '  — $n' : ''}',
                  style: TextStyle(fontSize: 13, color: n.isNotEmpty ? Colors.red.shade700 : null, fontWeight: n.isNotEmpty ? FontWeight.w600 : null));
            }),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Total: ${_dinero(_toDouble(pe['total']))}', style: const TextStyle(fontWeight: FontWeight.bold)),
                if (sig != null)
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(backgroundColor: _kNaranja, foregroundColor: Colors.white),
                    onPressed: () => _avanzar(int.tryParse(pe['pedido_id'].toString()) ?? 0, sig),
                    child: Text(_siguienteLabel[estado] ?? 'Avanzar'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ── Diálogo de PIN para confirmar un pedido ───────────────────────────
// El pedido nace 'pendiente'; el PIN llega al socio por notificación push.
// Devuelve true si se confirmó. pinDebug (solo en modo debug del backend)
// prefija el PIN para poder probar sin push.
Future<bool> _confirmarPedidoConPin(BuildContext context, int userId, int pedidoId, {String? pinDebug}) async {
  final pinCtrl = TextEditingController(text: pinDebug ?? '');
  bool enviando = false;
  String? error;
  final ok = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (dctx) => StatefulBuilder(
      builder: (dctx, setD) => AlertDialog(
        title: Text('Confirma tu pedido #$pedidoId'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Te enviamos un PIN por notificación al teléfono. Ingrésalo para confirmar el pedido.'),
            const SizedBox(height: 12),
            TextField(
              controller: pinCtrl,
              keyboardType: TextInputType.number,
              maxLength: 6,
              decoration: const InputDecoration(labelText: 'PIN de 6 dígitos', counterText: ''),
            ),
            if (pinDebug != null)
              Text('(debug: $pinDebug)', style: const TextStyle(fontSize: 11, color: Colors.grey)),
            if (error != null)
              Padding(padding: const EdgeInsets.only(top: 8), child: Text(error!, style: const TextStyle(color: Colors.red))),
          ],
        ),
        actions: [
          TextButton(
            onPressed: enviando ? null : () => Navigator.pop(dctx, false),
            child: const Text('Ahora no'),
          ),
          ElevatedButton(
            onPressed: enviando
                ? null
                : () async {
                    final pin = pinCtrl.text.trim();
                    if (pin.length < 6) {
                      setD(() => error = 'Ingresa los 6 dígitos.');
                      return;
                    }
                    setD(() {
                      enviando = true;
                      error = null;
                    });
                    try {
                      final resp = await http.post(
                        Uri.parse('$_kApiBase/pedidos/$pedidoId/confirmar'),
                        headers: {'Content-Type': 'application/json'},
                        body: json.encode({'user_id': userId, 'pin': pin}),
                      ).timeout(const Duration(seconds: 12));
                      final b = json.decode(resp.body);
                      if (resp.statusCode == 200 && b['success'] == true) {
                        if (dctx.mounted) Navigator.pop(dctx, true);
                      } else {
                        setD(() {
                          enviando = false;
                          error = b['error']?.toString() ?? 'No se pudo confirmar.';
                        });
                      }
                    } catch (_) {
                      setD(() {
                        enviando = false;
                        error = 'Sin conexión con el servidor.';
                      });
                    }
                  },
            child: enviando
                ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('Confirmar'),
          ),
        ],
      ),
    ),
  );
  return ok == true;
}

// ── Widget de error reutilizable ──────────────────────────────────────
Widget _mensajeError(String msg, VoidCallback reintentar) {
  return Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(msg, style: const TextStyle(color: Colors.grey)),
        const SizedBox(height: 12),
        ElevatedButton(onPressed: reintentar, child: const Text('Reintentar')),
      ],
    ),
  );
}
