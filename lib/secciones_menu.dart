import 'package:flutter/material.dart';
import 'main.dart'; // TeeClubAppBar

// ═══════════════════════════════════════════════════════════════════════════
// secciones_menu.dart — Home v2: el menú principal pasó de un grid plano de
// 9 botones a 6 categorías (Golf · Club · Restaurantes · Raqueta · GYM ·
// Locker). Cada categoría abre un SectionGridScreen genérico con sus items;
// los que ya tienen pantalla navegan a ella, los que todavía no existen
// muestran "Próximamente" (gris + candado) en vez de desaparecer del menú,
// para que el socio vea todo lo que el club ofrece desde ya.
// ═══════════════════════════════════════════════════════════════════════════

class SectionItem {
  final String label;
  final IconData icon;
  final Color color;
  // null = todavía no tiene pantalla → se muestra en gris con "Próximamente".
  final VoidCallback? onTap;
  const SectionItem({required this.label, required this.icon, this.color = const Color(0xFF2C5545), this.onTap});
}

class SectionGridScreen extends StatelessWidget {
  final String titulo;
  final List<SectionItem> items;
  const SectionGridScreen({super.key, required this.titulo, required this.items});

  void _proximamente(BuildContext context, String label) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$label — Próximamente'), backgroundColor: const Color(0xFFFFA000)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFAFAFA),
      appBar: TeeClubAppBar(titulo: titulo),
      body: GridView.count(
        crossAxisCount: 2,
        crossAxisSpacing: 14,
        mainAxisSpacing: 14,
        // ✨ Mismo tamaño que los botones del home.
        childAspectRatio: 1.25,
        padding: const EdgeInsets.all(16),
        children: items.map((it) {
          final disponible = it.onTap != null;
          return _SectionTile(item: it, onTap: disponible ? it.onTap! : () => _proximamente(context, it.label));
        }).toList(),
      ),
    );
  }
}

class _SectionTile extends StatelessWidget {
  final SectionItem item;
  final VoidCallback onTap;
  const _SectionTile({required this.item, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final disponible = item.onTap != null;
    // ✨ Marca El Encanto: tarjetas blancas minimalistas con ícono fino en
    // Verde Encanto sobre chip sage. Deshabilitado → neutral arena + candado.
    final accent = disponible ? const Color(0xFF2C5545) : const Color(0xFFB0A896);
    return Card(
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFFE6DFD5)),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Stack(alignment: Alignment.center, children: [
          Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: disponible ? const Color(0xFFEAF1EC) : const Color(0xFFF0EEE9),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(item.icon, size: 26, color: accent),
              ),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6.0),
                child: Text(
                  item.label,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: disponible ? const Color(0xFF2C3A34) : Colors.grey.shade500, fontWeight: FontWeight.w600, fontSize: 13),
                ),
              ),
            ],
          ),
          if (!disponible) Positioned(top: 8, right: 8, child: Icon(Icons.lock_clock, size: 14, color: Colors.grey.shade400)),
        ]),
      ),
    );
  }
}

// ── Reserva de mesa (solo Mulligans — los demás restaurantes del club son
// de paso/bar, sin reserva) ──────────────────────────────────────────────────
void mostrarReservaMesaMulligans(BuildContext context) {
  DateTime fecha = DateTime.now().add(const Duration(days: 1));
  TimeOfDay hora = const TimeOfDay(hour: 19, minute: 0);
  int personas = 2;

  showModalBottomSheet(
    context: context,
    backgroundColor: Colors.white,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (sheetCtx) => StatefulBuilder(
      builder: (ctx, setStateSheet) => Padding(
        padding: EdgeInsets.fromLTRB(20, 14, 20, 24 + MediaQuery.of(ctx).viewInsets.bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2)))),
          const SizedBox(height: 14),
          const Row(children: [
            Icon(Icons.local_bar, color: Color(0xFF2C5545)),
            SizedBox(width: 8),
            Text('Reservar Mesa · Mulligans', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: Color(0xFF2C5545))),
          ]),
          const SizedBox(height: 8),
          const Divider(),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.calendar_today, color: Color(0xFF2C5545)),
            title: const Text('Fecha'),
            subtitle: Text('${fecha.day.toString().padLeft(2, '0')}/${fecha.month.toString().padLeft(2, '0')}/${fecha.year}'),
            onTap: () async {
              final picked = await showDatePicker(context: ctx, initialDate: fecha, firstDate: DateTime.now(), lastDate: DateTime.now().add(const Duration(days: 60)));
              if (picked != null) setStateSheet(() => fecha = picked);
            },
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.access_time, color: Color(0xFF2C5545)),
            title: const Text('Hora'),
            subtitle: Text(hora.format(ctx)),
            onTap: () async {
              final picked = await showTimePicker(context: ctx, initialTime: hora);
              if (picked != null) setStateSheet(() => hora = picked);
            },
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.people_outline, color: Color(0xFF2C5545)),
            title: const Text('Personas'),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              IconButton(icon: const Icon(Icons.remove_circle_outline), onPressed: personas > 1 ? () => setStateSheet(() => personas--) : null),
              Text('$personas', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              IconButton(icon: const Icon(Icons.add_circle_outline), onPressed: personas < 12 ? () => setStateSheet(() => personas++) : null),
            ]),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2C5545), foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
              onPressed: () {
                final horaTxt = hora.format(ctx);
                Navigator.pop(sheetCtx);
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Text('Reserva enviada: $personas personas · ${fecha.day.toString().padLeft(2, '0')}/${fecha.month.toString().padLeft(2, '0')} a las $horaTxt.'),
                  backgroundColor: const Color(0xFF2C5545),
                ));
              },
              child: const Text('Confirmar Reserva', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ),
        ]),
      ),
    ),
  );
}

// ── Menú simple de restaurante (bottom sheet liviano, sin depender de
// los widgets privados de club_screen.dart) ─────────────────────────────────
void mostrarMenuRestauranteSimple(BuildContext context, String nombre, List<Map<String, String>> menu) {
  showModalBottomSheet(
    context: context,
    backgroundColor: Colors.white,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (_) => Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2)))),
          const SizedBox(height: 14),
          Text(nombre, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: Color(0xFF2C5545))),
          const SizedBox(height: 8),
          const Divider(),
          ...menu.map((item) => ListTile(
                dense: true,
                title: Text(item['item']!, style: const TextStyle(fontWeight: FontWeight.w500)),
                trailing: Text(item['precio']!, style: const TextStyle(color: Color(0xFF2C5545), fontWeight: FontWeight.bold)),
              )),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: const Color(0xFFE8F5E9), borderRadius: BorderRadius.circular(10)),
            child: const Row(children: [
              Icon(Icons.info_outline, color: Color(0xFF2C5545), size: 16),
              SizedBox(width: 8),
              Expanded(child: Text('Para ordenar, acércate al bar o llama al interno 201.', style: TextStyle(color: Color(0xFF2C5545), fontSize: 12))),
            ]),
          ),
        ],
      ),
    ),
  );
}
