import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'main.dart'; // Para poder usar tu TeeClubAppBar

class HandicapScreen extends StatefulWidget {
  const HandicapScreen({super.key});

  @override
  State<HandicapScreen> createState() => _HandicapScreenState();
}

class _HandicapScreenState extends State<HandicapScreen> {
  List<dynamic> todosLosJugadores = [];
  List<dynamic> jugadoresFiltrados = [];
  bool isLoading = true;
  String? errorMessage;
  TextEditingController searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _fetchHandicaps();
  }

  // Descarga la lista completa desde tu API
  Future<void> _fetchHandicaps() async {
    try {
      // ⚠️ Nota: Asegúrate de crear este endpoint en tu API que haga un SELECT * FROM ghin_handicaps
      final response = await http.get(Uri.parse('https://paragon-api-dev-626760352198.us-central1.run.app/handicaps'));
      
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (mounted) {
          setState(() {
            todosLosJugadores = data['data'] ?? [];
            todosLosJugadores.sort((a, b) => (a['last_name'] ?? '').toString().compareTo((b['last_name'] ?? '').toString()));
            jugadoresFiltrados = todosLosJugadores;
            isLoading = false;
          });
        }
      } else {
        if (mounted) {
          setState(() {
          errorMessage = 'Error ${response.statusCode}: ${response.body}';
          isLoading = false;
        });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
        errorMessage = 'Error de conexión: $e';
        isLoading = false;
      });
      }
    }
  }

  // Filtrado instantáneo sin usar internet
  void _filtrarJugadores(String query) {
    if (query.isEmpty) {
      setState(() => jugadoresFiltrados = todosLosJugadores);
      return;
    }
    
    final lowerQuery = query.toLowerCase();
    setState(() {
      jugadoresFiltrados = todosLosJugadores.where((jugador) {
        final nombreCompleto = '${jugador['first_name'] ?? ''} ${jugador['last_name'] ?? ''}'.toLowerCase();
        final ghin = (jugador['ghin_number'] ?? '').toString().toLowerCase();
        return nombreCompleto.contains(lowerQuery) || ghin.contains(lowerQuery);
      }).toList();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F1EA),
      appBar: const TeeClubAppBar(
        titulo: 'Directorio de Handicaps',
        mostrarNotificaciones: false,
      ),
      body: Column(
        children: [
          // --- BARRA DE BÚSQUEDA ---
          Container(
            color: const Color(0xFF1B5E20),
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: TextField(
              controller: searchController,
              onChanged: _filtrarJugadores,
              decoration: InputDecoration(
                hintText: 'Buscar por nombre, apellido o GHIN...',
                hintStyle: TextStyle(color: Colors.grey.shade600),
                prefixIcon: const Icon(Icons.search, color: Color(0xFF1B5E20)),
                suffixIcon: searchController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear, color: Colors.grey),
                        onPressed: () {
                          searchController.clear();
                          _filtrarJugadores('');
                        },
                      )
                    : null,
                filled: true,
                fillColor: Colors.white,
                contentPadding: const EdgeInsets.symmetric(vertical: 0),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(30),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),

          // --- RESULTADOS DE LA BÚSQUEDA ---
          Expanded(
            child: isLoading
              ? const Center(child: CircularProgressIndicator(color: Color(0xFF1B5E20)))
              : errorMessage != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.error_outline, size: 60, color: Colors.red),
                          const SizedBox(height: 16),
                          Text(errorMessage!, style: const TextStyle(color: Colors.red), textAlign: TextAlign.center),
                          const SizedBox(height: 16),
                          ElevatedButton(onPressed: () { setState(() { isLoading = true; errorMessage = null; }); _fetchHandicaps(); }, child: const Text('Reintentar')),
                        ],
                      ),
                    ),
                  )
              : jugadoresFiltrados.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.person_search, size: 80, color: Colors.grey.shade400),
                        const SizedBox(height: 16),
                        Text('No se encontraron jugadores', style: TextStyle(color: Colors.grey.shade600, fontSize: 16)),
                      ],
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(12),
                    itemCount: jugadoresFiltrados.length,
                    itemBuilder: (context, index) {
                      final p = jugadoresFiltrados[index];
                      // Validamos si es NULL o no tiene handicap numérico
                      final tieneHandicap = p['handicap_index'] != null;
                      
                      return Card(
                        elevation: 1,
                        margin: const EdgeInsets.only(bottom: 8),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                          leading: CircleAvatar(
                            backgroundColor: const Color(0xFF1B5E20).withValues(alpha: 0.1),
                            child: Icon(
                              p['gender'] == 'Female' ? Icons.face_3 : Icons.face, 
                              color: const Color(0xFF1B5E20)
                            ),
                          ),
                          title: Text(
                            '${p['first_name'] ?? ''} ${p['last_name'] ?? ''}'.trim(),
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                          ),
                          subtitle: Padding(
                            padding: const EdgeInsets.only(top: 4.0),
                            child: Text(
                              'GHIN: ${p['ghin_number']} • ${p['club_name'] ?? 'Sin Club'}',
                              style: TextStyle(color: Colors.grey.shade700, fontSize: 12),
                            ),
                          ),
                          trailing: Column(
                            mainAxisSize: MainAxisSize.min,
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                tieneHandicap ? '${p['handicap_index']}' : 'NH',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: tieneHandicap ? const Color(0xFF1B5E20) : Colors.orange,
                                ),
                              ),
                              const Text('H.I.', style: TextStyle(fontSize: 9, color: Colors.grey)),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}