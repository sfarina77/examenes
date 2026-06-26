import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'dart:async';
import 'package:video_player/video_player.dart';

class TvKiosco720Screen extends StatefulWidget {
  const TvKiosco720Screen({super.key});

  @override
  State<TvKiosco720Screen> createState() => _TvKiosco720ScreenState();
}

class _TvKiosco720ScreenState extends State<TvKiosco720Screen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final PageController _topBannerController = PageController();
  final PageController _bottomBannerController = PageController();
  
  Timer? _leaderboardTimer;
  Timer? _dataTimer;
  Timer? _topBannerTimer;
  Timer? _bottomBannerTimer;
  
  List<dynamic> _individualData = [];
  List<dynamic> _equiposData = [];
  bool _isLoadingData = true;

  // 📝 VIDEOS
  final List<String> _videosMusica = [
    'https://firebasestorage.googleapis.com/v0/b/paragon-golf-dev.firebasestorage.app/o/tv-videos%2F22.%20Hasta%20el%20Amanecer%20-%20Nicky%20Jam%20_%20Video%20Oficial.mp4?alt=media&token=6cd2d73d-8653-48df-a828-d40809cca98b',
    'https://firebasestorage.googleapis.com/v0/b/paragon-golf-dev.firebasestorage.app/o/tv-videos%2F1920x1080%20RN%2004.mp4?alt=media&token=0eb608e1-5eed-4d01-a1a1-6cf4456c6af5',
    'https://firebasestorage.googleapis.com/v0/b/paragon-golf-dev.firebasestorage.app/o/tv-videos%2FBruno%20Mars%2C%20Shakira%2C%20Ed%20Sheeran%2C%20Maroon5%2C%20Taylor%20Swift%20%F0%9F%8C%8D%20Top%20Hits%202026%20%20%E2%99%AB_%20Today%E2%80%99s%20Summer%20Hits%20Mix.mp4?alt=media&token=f7a8d631-3305-4a18-a0e9-ae3f42eb21b0',
    'https://firebasestorage.googleapis.com/v0/b/paragon-golf-dev.firebasestorage.app/o/tv-videos%2FJustin%20Bieber%2C%20Avicii%2C%20Coldplay%2C%20Martin%20Garrix%20%26%20Kygo%2C%20The%20Chainsmokers%20Style%20-%20Summer%20Vibes%20%231.mp4?alt=media&token=32c1dbd8-fda6-4c76-9394-c41418c30432',
    'https://firebasestorage.googleapis.com/v0/b/paragon-golf-dev.firebasestorage.app/o/tv-videos%2F1920x1080%20RN%2004.mp4?alt=media&token=0eb608e1-5eed-4d01-a1a1-6cf4456c6af5',
    'https://firebasestorage.googleapis.com/v0/b/paragon-golf-dev.firebasestorage.app/o/tv-videos%2FBad%20Bunny%20-%20Un%20Verano%20Sin%20Ti%20(360%C2%B0%20Visualizer)%20_%20Un%20Verano%20Sin%20Ti.mp4?alt=media&token=dcbc75a1-a239-4b11-8c7c-e85182fda5ad',
    'https://firebasestorage.googleapis.com/v0/b/paragon-golf-dev.firebasestorage.app/o/tv-videos%2F21.%20El%20Perdo%CC%81n%20-%20Nicky%20Jam%20y%20Enrique%20Iglesias%20%20(Official%20Music%20Video%20YTMAs).mp4?alt=media&token=28545249-ae32-41be-a560-9094cb61448b',
    'https://firebasestorage.googleapis.com/v0/b/paragon-golf-dev.firebasestorage.app/o/tv-videos%2F%5BFree%20Cover%5D%20Lena%20Burke%20%20(Hasta%20El%20Final).mp4?alt=media&token=06639f4e-1107-4fe7-845b-8295f056e7a6',
    'https://firebasestorage.googleapis.com/v0/b/paragon-golf-dev.firebasestorage.app/o/tv-videos%2F1920x1080%20RN%2004.mp4?alt=media&token=0eb608e1-5eed-4d01-a1a1-6cf4456c6af5',
    'https://firebasestorage.googleapis.com/v0/b/paragon-golf-dev.firebasestorage.app/o/tv-videos%2FBad%20Bunny%20ft.%20Chencho%20Corleone%20-%20Me%20Porto%20Bonito%20(Video%20Oficial)%20_%20Un%20Verano%20Sin%20Ti.mp4?alt=media&token=4228af6e-3df5-4ae3-9c55-caaf5d9bc66f',
    'https://firebasestorage.googleapis.com/v0/b/paragon-golf-dev.firebasestorage.app/o/tv-videos%2F21.%20El%20Perdo%CC%81n%20-%20Nicky%20Jam%20y%20Enrique%20Iglesias%20%20(Official%20Music%20Video%20YTMAs).mp4?alt=media&token=28545249-ae32-41be-a560-9094cb61448b',
    'https://firebasestorage.googleapis.com/v0/b/paragon-golf-dev.firebasestorage.app/o/tv-videos%2F%5BFree%20Cover%5D%20Rafael%20Santos%20y%20Jimmy%20Zambrano%20(Mi%20Muchacho).mp4?alt=media&token=6ca0d7f9-3f9f-49f2-add4-8955fe13cf9e',
    'https://firebasestorage.googleapis.com/v0/b/paragon-golf-dev.firebasestorage.app/o/tv-videos%2F1920x1080%20RN%2004.mp4?alt=media&token=0eb608e1-5eed-4d01-a1a1-6cf4456c6af5',
  ];

  final List<String> _videosPublicidad = [];

  // 📝 BANNERS SUPERIORES
  final List<String> _topAdsImages = [
    'https://firebasestorage.googleapis.com/v0/b/paragon-golf-dev.firebasestorage.app/o/tv-videos%2Fbanner%20teeclub.png?alt=media&token=8dd55354-22b1-4771-aace-d1cde901426f', 
    'https://firebasestorage.googleapis.com/v0/b/paragon-golf-dev.firebasestorage.app/o/tv-videos%2Fecos-banner.png?alt=media&token=d69eff0f-8f25-4813-b0fd-f276cc6576fd', 
    'https://firebasestorage.googleapis.com/v0/b/paragon-golf-dev.firebasestorage.app/o/tv-videos%2Ffesagolf_banner.png?alt=media&token=8989c746-d4fb-4784-b082-75c761188b98', 
    'https://firebasestorage.googleapis.com/v0/b/paragon-golf-dev.firebasestorage.app/o/tv-videos%2FgolfySurfbanner.png?alt=media&token=c39462ee-bf6c-4e64-bc7d-8562acd3dc80',
  ];

  // 📝 SPONSORS INFERIORES
  final List<Map<String, String>> _bottomSponsors = [
    {'logo': 'https://firebasestorage.googleapis.com/v0/b/paragon-golf-dev.firebasestorage.app/o/tv-videos%2Fgolf%26SurfLogo2.png?alt=media&token=405d22c7-219a-4de3-accf-34e3c9d778db', 'mensaje': 'Golf & Surf | Ministerio de Turismo de El Salvador'},
    {'logo': 'https://firebasestorage.googleapis.com/v0/b/paragon-golf-dev.firebasestorage.app/o/tv-videos%2Fteeclublogo.png?alt=media&token=e338d95f-b6aa-44b6-9fa4-9ce8cc198c98', 'mensaje': 'T E E C L U B | La app oficial del torneo.   ---    www.teeclub.net'},
    {'logo': 'https://firebasestorage.googleapis.com/v0/b/paragon-golf-dev.firebasestorage.app/o/tv-videos%2Flogo_rapidnet.png?alt=media&token=39713be7-42e1-49ac-bc97-1826f11591f0', 'mensaje': 'RAPID NET | Digitalizamos Espacios para el sector Industrial, Comercial y Corporativo. Ecosistemas Digitales de última generación'},
    {'logo': 'https://firebasestorage.googleapis.com/v0/b/paragon-golf-dev.firebasestorage.app/o/tv-videos%2Fcoyalogo.png?alt=media&token=9b5e0f70-95d8-4024-9240-7577701464e6', 'mensaje': 'C O Y A *  |   G o l f   &   B u s i n e s s'},
    {'logo': 'https://firebasestorage.googleapis.com/v0/b/paragon-golf-dev.firebasestorage.app/o/tv-videos%2Felencantologo.png?alt=media&token=ff9a881b-bdb3-4d9c-8945-b64f168ab6c5', 'mensaje': 'El Encanto  |   Un estilo de vida en armonía con la naturalez'},
    
  ];
  VideoPlayerController? _videoController;
  int _musicaIndex = 0;
  int _publicidadIndex = 0;
  int _conteoMusicaSeguidas = 0;
  bool _reproducirPublicidadAhora = false;
  int _currentTopPage = 0;
  int _currentBottomPage = 0;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _fetchLeaderboardData();
    _inicializarSiguienteVideo();

    _leaderboardTimer = Timer.periodic(const Duration(seconds: 12), (timer) {
      if (mounted) _tabController.animateTo(_tabController.index == 0 ? 1 : 0);
    });

    _dataTimer = Timer.periodic(const Duration(seconds: 30), (timer) {
      _fetchLeaderboardData();
    });

    _topBannerTimer = Timer.periodic(const Duration(seconds: 7), (timer) {
      if (mounted && _topBannerController.hasClients) {
        _currentTopPage = (_currentTopPage + 1) % _topAdsImages.length;
        _topBannerController.animateToPage(_currentTopPage, duration: const Duration(milliseconds: 900), curve: Curves.easeInOut);
      }
    });

    _bottomBannerTimer = Timer.periodic(const Duration(seconds: 10), (timer) {
      if (mounted && _bottomBannerController.hasClients) {
        _currentBottomPage = (_currentBottomPage + 1) % _bottomSponsors.length;
        _bottomBannerController.animateToPage(_currentBottomPage, duration: const Duration(milliseconds: 800), curve: Curves.easeInOut);
      }
    });
  }

  void _inicializarSiguienteVideo() {
    if (_videosMusica.isEmpty && _videosPublicidad.isEmpty) return;

    String videoUrl = '';
    if (_reproducirPublicidadAhora && _videosPublicidad.isEmpty) _reproducirPublicidadAhora = false;
    if (!_reproducirPublicidadAhora && _videosMusica.isEmpty) _reproducirPublicidadAhora = true;

    if (_reproducirPublicidadAhora) {
      videoUrl = _videosPublicidad[_publicidadIndex];
      _publicidadIndex = (_publicidadIndex + 1) % _videosPublicidad.length;
      _reproducirPublicidadAhora = false; 
      _conteoMusicaSeguidas = 0;
    } else {
      videoUrl = _videosMusica[_musicaIndex];
      _musicaIndex = (_musicaIndex + 1) % _videosMusica.length;
      _conteoMusicaSeguidas++;
      if (_conteoMusicaSeguidas >= 2 && _videosPublicidad.isNotEmpty) _reproducirPublicidadAhora = true;
    }

    _videoController?.dispose();
    _videoController = VideoPlayerController.networkUrl(Uri.parse(videoUrl));
    _videoController!.initialize().then((_) {
      if (!mounted) return;
      setState(() {}); 
      _videoController!.setVolume(1.0); 
      _videoController!.play().then((_) { setState(() {}); }).catchError((e) { setState(() {}); });
      _videoController!.addListener(() {
        if (_videoController!.value.position == _videoController!.value.duration) {
          _videoController!.removeListener(() {}); 
          _inicializarSiguienteVideo();
        }
      });
    }).catchError((e) => debugPrint("Error video: $e"));
  }

  Future<void> _fetchLeaderboardData() async {
    try {
      final response = await http.get(Uri.parse('https://paragon-api-dev-626760352198.us-central1.run.app/leaderboard-empresas'));
      final data = json.decode(response.body);
      if (data['success'] && mounted) {
        setState(() { 
          _individualData = data['individual'] ?? []; 
          _equiposData = data['equipos'] ?? []; 
          _isLoadingData = false; 
        });
      }
    } catch (e) { debugPrint("Error: $e"); }
  }

  @override
  void dispose() {
    _leaderboardTimer?.cancel(); _dataTimer?.cancel(); _topBannerTimer?.cancel(); _bottomBannerTimer?.cancel();
    _tabController.dispose(); _topBannerController.dispose(); _bottomBannerController.dispose(); _videoController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF121212),
      body: Column(
        children: [
          _buildTopAdReel(),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ✨ El sidebar ahora toma 30% en 720p para no apretar los textos
                Container(
                  width: MediaQuery.of(context).size.width * 0.20,
                  decoration: BoxDecoration(border: Border(right: BorderSide(color: Colors.grey.shade900))),
                  child: _buildLeaderboardSidebar(),
                ),
                Expanded(child: _buildVideoMainArea()),
              ],
            ),
          ),
          _buildBottomTicker(),
        ],
      ),
    );
  }

  // ✨ ALTURA REDUCIDA PARA 720p: 75px (Antes 110)
  Widget _buildTopAdReel() {
    return Container(
      height: 150, // ✨ 1. SUBIMOS LA ALTURA A 150
      width: double.infinity,
      color: Colors.black, // Fondo negro por si la pantalla es más ancha
      child: PageView.builder(
        controller: _topBannerController,
        itemCount: _topAdsImages.length,
        itemBuilder: (context, index) => Image.network(
          _topAdsImages[index], 
          fit: BoxFit.contain, // ✨ 2. 'contain' AJUSTA LA IMAGEN SIN CORTARLA
        ),
      ),
    );
  }

  Widget _buildLeaderboardSidebar() {
    return Container(
      color: const Color(0xFF1E1E1E),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(vertical: 8), // ✨ Reducido
            color: const Color(0xFF1B5E20),
            child: const Center(child: Text('LIVE SCORES | NETO', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12, letterSpacing: 1.2))), // ✨ Texto reducido
          ),
          SizedBox(
            height: 35, // ✨ TabBar más delgada
            child: TabBar(
              controller: _tabController,
              labelColor: Colors.white,
              unselectedLabelColor: Colors.grey.shade600,
              indicatorColor: const Color(0xFF1B5E20),
              labelStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold), // ✨ Letra reducida
              tabs: const [Tab(text: 'EQUIPOS'), Tab(text: 'INDIV.')],
            ),
          ),
          Expanded(
            child: _isLoadingData 
              ? const Center(child: CircularProgressIndicator(color: Color(0xFF1B5E20))) 
              : TabBarView(
                  controller: _tabController, 
                  children: [_buildListaEquipos(), _buildListaIndividual()]
                ),
          ),
        ],
      ),
    );
  }

  Widget _buildVideoMainArea() {
    return Container(
      color: const Color(0xFF121212),
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 0), // ✨ Márgenes reducidos
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Expanded(
            child: Center(
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.black, 
                  borderRadius: BorderRadius.circular(10), 
                  boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 15)]
                ),
                clipBehavior: Clip.antiAlias,
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: _videoController != null && _videoController!.value.isInitialized
                      ? Stack(
                          alignment: Alignment.center,
                          children: [
                            VideoPlayer(_videoController!),
                            if (!_videoController!.value.isPlaying)
                              GestureDetector(
                                onTap: () {
                                  _videoController?.play();
                                  setState(() {});
                                },
                                child: Container(
                                  color: Colors.black54,
                                  child: const Center(
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(Icons.play_circle_fill, color: Colors.white, size: 60), // ✨ Ícono más pequeño
                                        SizedBox(height: 8),
                                        Text('INICIAR TRANSMISIÓN', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13, letterSpacing: 1.5))
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        )
                      : const Center(child: CircularProgressIndicator(color: Color(0xFF1B5E20))),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ✨ ALTURA REDUCIDA PARA 720p: 45px (Antes 65)
  Widget _buildBottomTicker() {
    return Container(
      height: 45,
      color: const Color(0xFF1E1E1E),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            color: const Color(0xFF1B5E20),
            alignment: Alignment.center,
            child: const Text('SPONSORS', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 9, letterSpacing: 1)),
          ),
          Expanded(
            child: PageView.builder(
              controller: _bottomBannerController,
              itemCount: _bottomSponsors.length,
              itemBuilder: (context, index) {
                final item = _bottomSponsors[index];
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(3),
                        child: Image.network(item['logo']!, height: 40, width: 200, fit: BoxFit.cover), // ✨ Logos de 28px
                      ),
                      const SizedBox(width: 10),
                      Expanded(child: Text(item['mensaje']!, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w500))), // ✨ Texto más pequeño
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildListaEquipos() {
    return ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 6), // ✨ Menos relleno
      itemCount: _equiposData.length,
      itemBuilder: (context, index) => Card(
        color: const Color(0xFF2A2A2A),
        elevation: 0, margin: const EdgeInsets.only(bottom: 4),
        child: ListTile(
          dense: true,
          visualDensity: VisualDensity.compact, // ✨ Obliga a la tarjeta a ser más delgada
          leading: Text('${index + 1}', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.grey, fontSize: 12)),
          title: Row(
            children: [
              Expanded(
                child: Text(_equiposData[index]['nombre_empresa'], style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.white), overflow: TextOverflow.ellipsis),
              ),
              const SizedBox(width: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                decoration: BoxDecoration(color: Colors.black38, borderRadius: BorderRadius.circular(3)),
                child: Text('Hoyo ${_equiposData[index]['holes_played'] ?? 0}', style: const TextStyle(fontSize: 8, color: Colors.grey, fontWeight: FontWeight.bold)),
              ),
            ],
          ),
          trailing: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text('${_equiposData[index]['score']}', style: const TextStyle(color: Colors.orange, fontWeight: FontWeight.bold, fontSize: 14)), // ✨ Número reducido
              const Text('NETO', style: TextStyle(color: Colors.grey, fontSize: 7, fontWeight: FontWeight.bold)), // ✨ Texto micro
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildListaIndividual() {
    return ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 6),
      itemCount: _individualData.length,
      itemBuilder: (context, index) => Container(
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: Colors.grey.shade900, width: 0.5))),
        child: ListTile(
          dense: true,
          visualDensity: VisualDensity.compact,
          leading: Text('${index + 1}°', style: const TextStyle(fontSize: 10, color: Colors.grey)),
          title: Row(
            children: [
              Expanded(
                child: Text(_individualData[index]['player_name'], style: const TextStyle(fontSize: 10, color: Colors.white60), overflow: TextOverflow.ellipsis),
              ),
              const SizedBox(width: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                decoration: BoxDecoration(color: Colors.black38, borderRadius: BorderRadius.circular(3)),
                child: Text('Hoyo ${_individualData[index]['holes_played'] ?? 0}', style: const TextStyle(fontSize: 8, color: Colors.grey, fontWeight: FontWeight.bold)),
              ),
            ],
          ),
          trailing: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                '${_individualData[index]['net_score']}', 
                style: const TextStyle(color: Color(0xFF81C784), fontWeight: FontWeight.bold, fontSize: 13) // ✨ Reducido
              ),
              const Text('NETO', style: TextStyle(color: Colors.grey, fontSize: 7, fontWeight: FontWeight.bold)),
            ],
          ),
        ),
      ),
    );
  }
}