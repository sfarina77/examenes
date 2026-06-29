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
  const SectionItem({required this.label, required this.icon, this.color = const Color(0xFF1B5E20), this.onTap});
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
      backgroundColor: const Color(0xFFF4F1EA),
      appBar: TeeClubAppBar(titulo: titulo),
      body: GridView.count(
        crossAxisCount: 3,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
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
    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(15),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(15),
            gradient: LinearGradient(
              colors: disponible ? [item.color.withValues(alpha: 0.7), item.color] : [Colors.grey.shade400, Colors.grey.shade500],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: Stack(alignment: Alignment.center, children: [
            Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Icon(item.icon, size: 32, color: Colors.white),
                const SizedBox(height: 8),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4.0),
                  child: Text(
                    item.label,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
                  ),
                ),
              ],
            ),
            if (!disponible) const Positioned(top: 6, right: 6, child: Icon(Icons.lock_clock, size: 14, color: Colors.white)),
          ]),
        ),
      ),
    );
  }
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
          Text(nombre, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: Color(0xFF1B5E20))),
          const SizedBox(height: 8),
          const Divider(),
          ...menu.map((item) => ListTile(
                dense: true,
                title: Text(item['item']!, style: const TextStyle(fontWeight: FontWeight.w500)),
                trailing: Text(item['precio']!, style: const TextStyle(color: Color(0xFF1B5E20), fontWeight: FontWeight.bold)),
              )),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: const Color(0xFFE8F5E9), borderRadius: BorderRadius.circular(10)),
            child: const Row(children: [
              Icon(Icons.info_outline, color: Color(0xFF1B5E20), size: 16),
              SizedBox(width: 8),
              Expanded(child: Text('Para ordenar, acércate al bar o llama al interno 201.', style: TextStyle(color: Color(0xFF1B5E20), fontSize: 12))),
            ]),
          ),
        ],
      ),
    ),
  );
}
