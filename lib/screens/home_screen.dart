import 'package:flutter/material.dart';
import 'package:plantai/widgets/logotipo.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/scan_service.dart';
import '../models/scan_record.dart';
import '../models/weather_data.dart';
import '../services/weather_service.dart';
import '../design_system.dart';
import '../widgets/foto_analisis.dart';
import '../widgets/ventanas_info.dart';
import 'package:image_picker/image_picker.dart';
import 'history_screen.dart';
import 'result_screen.dart';

import '../services/alerta_clima.dart';
import '../services/analisis_flujo.dart';
import '../services/ia_service.dart';
import '../services/notificaciones_service.dart';
import '../services/tema.dart';
import 'buscar_producto_screen.dart';
import 'chat_screen.dart';
import 'cuidado_suelo_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final ScanService _scanService = ScanService();
  final _weatherService = WeatherService();
  final _auth = FirebaseAuth.instance;
  User? _currentUser;
  int _selectedIndex = 0;

  WeatherData? _weather;
  bool _weatherLoading = true;
  bool _alertaCerrada = false;
  AlertaClima? _alerta;

  late Stream<List<ScanRecord>> _scansStream;

  void _crearStreams() {
    _scansStream = _scanService.watchAllScans();
  }

  @override
  void initState() {
    super.initState();
    _currentUser = _auth.currentUser;
    _crearStreams();
    _loadWeather();
    _cargarAlerta();

    NotificacionesService.programar(pedirPermisoSiFalta: true);
  }

  String get _firstName {
    final name = (_currentUser?.displayName ?? '').trim();
    if (name.isEmpty) return 'Usuario';
    return name.split(' ').first;
  }

  Future<void> _loadWeather() async {
    try {
      final weather = await _weatherService.getCurrentWeather();
      if (mounted) {
        setState(() {
          _weather = weather;
          _weatherLoading = false;
        });
      }
    } catch (e) {
      debugPrint('Error obteniendo clima: $e');
      if (mounted) setState(() => _weatherLoading = false);
    }
  }

  Future<void> _cargarAlerta() async {
    final a = await AlertaClimaService.obtener();
    if (mounted) setState(() => _alerta = a);
  }

  String _fechaHoy() {
    const dias = ['lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'];
    const meses = ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio',
      'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre'];
    final h = DateTime.now();
    return '${dias[h.weekday - 1]} ${h.day} de ${meses[h.month - 1]}';
  }

  void _navigateToScanner([ImageSource fuente = ImageSource.camera]) {
    AnalisisFlujo.tomarYAnalizar(context, fuente);
  }

  List<Aviso> get _avisos {
    final a = _alerta;
    if (a == null) return [];
    return [
      Aviso(
        icono: _iconoAlerta(a.tipo),
        titulo: '${a.titulo} (${a.cuando})',
        mensaje: '${a.mensaje} ${a.recomendacion}',
      ),
    ];
  }

  IconData _iconoAlerta(TipoAlerta t) => switch (t) {
        TipoAlerta.helada => Icons.ac_unit,
        TipoAlerta.rancha => Icons.water_drop_outlined,
        TipoAlerta.tizonTemprano => Icons.thermostat_outlined,
      };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: _buildAppBar(),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 16),
            Text(
              '¡Hola, $_firstName!',
              style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: Colors.black),
            ),
            const SizedBox(height: 20),
            Row(children: [
              const Icon(Icons.wb_sunny_outlined, color: AppColors.deepGreen, size: 24),
              const SizedBox(width: 8),
              const Text('Clima de hoy',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.black)),
              const Spacer(),
              Text(_fechaHoy(),
                  style: const TextStyle(fontSize: 13, color: Colors.black54)),
            ]),
            const SizedBox(height: 10),
            _buildAlertCard(),
            _buildWeatherCard(),
            const SizedBox(height: 24),
            _buildEscaneaTuPapa(),
            const SizedBox(height: 16),
            _buildAccesos(),
            const SizedBox(height: 24),

            if (IaService.disponible) ...[
              _buildAsistente(),
              const SizedBox(height: 24),
            ],
            _buildSeccionAnalisis(),
            const SizedBox(height: 24),
            _buildLightingTip(),
            const SizedBox(height: 32),
          ],
        ),
      ),
      bottomNavigationBar: _buildBottomNav(),
    );
  }

  PreferredSizeWidget _buildAppBar() {
    return AppBar(
      backgroundColor: Colors.white,
      elevation: 0,
      title: const LogotipoPlantAI(),
      actions: [
        Stack(
          children: [
            IconButton(
              tooltip: 'Notificaciones',
              icon: const Icon(Icons.notifications_none_rounded, color: Colors.black87),
              onPressed: () => mostrarNotificaciones(context, avisos: _avisos),
            ),
            if (_avisos.isNotEmpty)
              Positioned(
                right: 12, top: 12,
                child: IgnorePointer(
                  child: Container(width: 8, height: 8, decoration: const BoxDecoration(color: Colors.red, shape: BoxShape.circle)),
                ),
              ),
          ],
        ),
        IconButton(
          icon: const Icon(Icons.settings_outlined, color: Colors.black87),
          onPressed: () => Navigator.of(context).pushNamed('/settings'),
        ),
      ],
    );
  }

  Widget _buildAlertCard() {
    final a = _alerta;
    if (a == null || _alertaCerrada) return const SizedBox.shrink();

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFFDECEC),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.red.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(_iconoAlerta(a.tipo), color: const Color(0xFFA43010), size: 30),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${a.titulo} ${a.cuando}',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17, color: Color(0xFF4A0A0A))),
                const SizedBox(height: 4),
                Text(a.mensaje, style: const TextStyle(fontSize: 15, height: 1.35, color: Color(0xFF5C1010))),
                const SizedBox(height: 6),
                Text('Qué hacer: ${a.recomendacion}',
                    style: const TextStyle(fontSize: 15, height: 1.35, fontWeight: FontWeight.w600, color: Color(0xFF4A0A0A))),
                if (a.desdeCelular) ...[
                  const SizedBox(height: 6),
                  Text('Sin señal: última alerta, consultada el ${a.consultadaTexto}.',
                      style: const TextStyle(fontSize: 13, color: Colors.black87)),
                ],
              ],
            ),
          ),
          IconButton(
            tooltip: 'Cerrar alerta',
            onPressed: () => setState(() => _alertaCerrada = true),
            icon: const Icon(Icons.close, size: 22, color: Colors.black54),
            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
          ),
        ],
      ),
    );
  }

  Future<void> _abrirClimaGoogle() async {
    final appClima = Uri.parse('dynact://velour/weather/ProxyActivity');
    final busqueda = Uri.parse('https://www.google.com/search?q=clima&hl=es');
    try {
      if (await launchUrl(appClima, mode: LaunchMode.externalApplication)) return;
    } catch (_) {
    }
    try {
      final ok = await launchUrl(busqueda, mode: LaunchMode.externalApplication);
      if (!ok) throw Exception('sin app');
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo abrir el clima. Revisa tu conexión.')),
      );
    }
  }

  String _capitalizar(String t) => t.isEmpty ? t : t[0].toUpperCase() + t.substring(1);

  Widget _recuadroVerde({required Widget child, EdgeInsets? padding}) {
    return Container(
      width: double.infinity,
      padding: padding ?? const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.lightGreen.withValues(alpha: 0.6), width: 1.3),
      ),
      child: child,
    );
  }

  Widget _iconoClima(WeatherData w, {double size = 54}) {
    final respaldo = Center(
      child: Icon(_iconoLocalClima(w.conditionType),
          color: AppColors.deepGreen, size: size * 0.74),
    );
    final url = w.iconUrl;
    return SizedBox(
      width: size,
      height: size,
      child: url == null
          ? respaldo
          : FotoOriginal(
              child: Image.network(
                url,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => respaldo,
                loadingBuilder: (_, child, progreso) => progreso == null ? child : respaldo,
              ),
            ),
    );
  }

  IconData _iconoLocalClima(String tipo) {
    final t = tipo.toUpperCase();
    if (t.contains('THUNDER')) return Icons.flash_on;
    if (t.contains('SNOW') || t.contains('HAIL')) return Icons.ac_unit;
    if (t.contains('RAIN') || t.contains('DRIZZLE') || t.contains('SHOWER')) {
      return Icons.water_drop_outlined;
    }
    if (t.contains('FOG') || t.contains('HAZE') || t.contains('MIST')) return Icons.blur_on;
    if (t.contains('WIND')) return Icons.air;
    if (t.contains('CLOUD') || t.contains('OVERCAST')) return Icons.cloud_outlined;
    if (t.contains('CLEAR') || t.contains('SUNNY')) return Icons.wb_sunny_outlined;
    return Icons.wb_cloudy_outlined;
  }

  Widget _buildWeatherCard() {
    if (_weatherLoading) {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: AppColors.surfaceVariant,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.lightGreen, width: 1.6),
        ),
        child: const Center(child: CircularProgressIndicator(color: AppColors.primary)),
      );
    }

    if (_weather == null) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surfaceVariant,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.lightGreen, width: 1.6),
        ),
        child: Row(children: [
          const Icon(Icons.cloud_off, color: Colors.grey),
          const SizedBox(width: 12),
          const Expanded(child: Text('No se pudo cargar el clima', style: TextStyle(color: Colors.grey))),
          TextButton(onPressed: _loadWeather, child: const Text('Reintentar')),
        ]),
      );
    }

    final w = _weather!;
    return Material(
      color: AppColors.surfaceVariant,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.lightGreen, width: 1.6),
      ),
      child: InkWell(
      onTap: _abrirClimaGoogle,
      child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        children: [
          _recuadroVerde(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(children: [
                  _iconoClima(w),
                  const SizedBox(width: 12),
                  Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${w.temperature.round()}°C', style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold)),
                    Text(_capitalizar(w.condition), style: TextStyle(color: Colors.grey.shade600, fontSize: 12)),
                  ]),
                ]),
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text('Humedad: ${w.humidity}%', style: TextStyle(color: Colors.grey.shade600, fontSize: 12)),
                  Text('Viento: ${w.windSpeedKmh.round()} km/h', style: TextStyle(color: Colors.grey.shade600, fontSize: 12)),
                ]),
              ],
            ),
          ),
          const SizedBox(height: 10),
          _recuadroVerde(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(children: [
              Expanded(
                child: Text('Probabilidad de lluvia: ${w.rainProbability}%',
                    style: TextStyle(color: Colors.grey.shade600, fontSize: 12)),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: w.isRainySeason ? Colors.blue.shade50 : Colors.orange.shade50,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  w.isRainySeason ? 'Temporada de lluvias' : 'Temporada seca',
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: w.isRainySeason ? Colors.blue.shade700 : Colors.orange.shade700),
                ),
              ),
            ]),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: _abrirClimaGoogle,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.deepGreen,
                minimumSize: const Size(48, 48),
                textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
              ),
              icon: const Icon(Icons.open_in_new, size: 20),
              label: const Text('Ver más'),
            ),
          ),
        ],
      ),
      ),
      ),
    );
  }

  Widget _buildEscaneaTuPapa() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 12),
      decoration: BoxDecoration(
        color: AppColors.surfaceVariant,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.lightGreen, width: 1.6),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Escanea tu papa',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.black)),
          const SizedBox(height: 4),
          const Text('Detecta el tizón temprano y el tizón tardío (rancha) con una foto de la hoja.',
              style: TextStyle(fontSize: 14, color: Colors.black54, height: 1.4)),
          const SizedBox(height: 18),
          const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _Paso(numero: 1, icono: Icons.photo_camera_rounded, texto: 'Toma una foto de la hoja')),
              _Flecha(),
              Expanded(child: _Paso(numero: 2, icono: Icons.manage_search_rounded, texto: 'Mira el diagnóstico')),
              _Flecha(),
              Expanded(child: _Paso(numero: 3, icono: Icons.medication_liquid_rounded, texto: 'Recibe el tratamiento')),
            ],
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            height: 60,
            child: ElevatedButton.icon(
              onPressed: () => _navigateToScanner(ImageSource.camera),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                elevation: 3,
                shadowColor: AppColors.primary.withValues(alpha: 0.4),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
              icon: const Icon(Icons.photo_camera_rounded, size: 28),
              label: const Text('Tomar una foto', style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
            ),
          ),
          Center(
            child: TextButton.icon(
              onPressed: () => _navigateToScanner(ImageSource.gallery),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.deepGreen,
                minimumSize: const Size(48, 48),
              ),
              icon: const Icon(Icons.photo_library_outlined, size: 22),
              label: const Text('o elegir una foto guardada', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
            ),
          ),
          const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(Icons.lightbulb_outline, size: 20, color: AppColors.deepGreen),
            SizedBox(width: 8),
            Expanded(
              child: Text('Acércate a la hoja que tiene la mancha, a un palmo, para que llene la foto. '
                  'Mejor con luz del día y sin que salga borrosa.',
                  style: TextStyle(fontSize: 14, height: 1.35, color: Colors.black87)),
            ),
          ]),
          const SizedBox(height: 4),
        ],
      ),
    );
  }

  Widget _buildAccesos() {
    Widget acceso(IconData icono, String titulo, String sub, Widget pantalla) => Expanded(
          child: Material(
            color: Colors.white,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: const BorderSide(color: AppColors.lightGreen, width: 1.6),
            ),
            child: InkWell(
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => pantalla)),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(icono, color: AppColors.deepGreen, size: 32),
                  const SizedBox(height: 8),
                  Text(titulo,
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: Colors.black)),
                  const SizedBox(height: 2),
                  Text(sub, style: const TextStyle(fontSize: 13.5, height: 1.3, color: Colors.black87)),
                ]),
              ),
            ),
          ),
        );
    return IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        acceso(Icons.search_rounded, 'Buscar producto', '¿Está registrado? Dosis y carencia',
            const BuscarProductoScreen()),
        const SizedBox(width: 12),
        acceso(Icons.landscape_outlined, 'Cuida tu suelo', 'Qué hacer antes de sembrar',
            const CuidadoSueloScreen()),
      ]),
    );
  }

  Widget _buildAsistente() {
    return Material(
      color: Colors.white,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: AppColors.lightGreen, width: 1.6),
      ),
      child: InkWell(
        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ChatScreen())),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            Container(
              width: 56,
              height: 56,
              decoration: const BoxDecoration(color: Color(0xFFE8F5E9), shape: BoxShape.circle),
              child: const Icon(Icons.support_agent_rounded, color: AppColors.deepGreen, size: 32),
            ),
            const SizedBox(width: 14),
            const Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Pregunta al asistente',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.black)),
                SizedBox(height: 4),
                Text('Productos, dosis, cuándo fumigar… Escribe o habla.',
                    style: TextStyle(fontSize: 14, color: Colors.black54, height: 1.35)),
              ]),
            ),
            const Icon(Icons.mic_rounded, color: AppColors.deepGreen, size: 26),
            const Icon(Icons.chevron_right_rounded, color: Colors.black38, size: 28),
          ]),
        ),
      ),
    );
  }

  Widget _buildSeccionAnalisis() {
    final titulo = Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        const Text('Análisis recientes', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
        TextButton(
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const HistoryScreen())),
          child: const Text('Ver todo', style: TextStyle(color: Color(0xFF7CBF52), fontWeight: FontWeight.bold)),
        ),
      ],
    );

    return StreamBuilder<List<ScanRecord>>(
      stream: _scansStream,
      builder: (context, snapshot) {
        if (snapshot.hasError && !snapshot.hasData) {
          return Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: AppColors.surfaceVariant, borderRadius: BorderRadius.circular(16)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const Icon(Icons.cloud_off, color: Colors.grey),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text('No se pudieron cargar tus análisis.',
                      style: TextStyle(color: Colors.black87, fontSize: 15, fontWeight: FontWeight.w600)),
                ),
                TextButton(onPressed: () => setState(_crearStreams), child: const Text('Reintentar')),
              ]),
              const SizedBox(height: 4),
              Text(ScanService.explicarError(snapshot.error),
                  style: const TextStyle(color: Colors.black54, fontSize: 12)),
            ]),
          );
        }

        if (!snapshot.hasData) {
          return const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator(color: AppColors.primary)),
          );
        }

        final scans = snapshot.data!;
        final total = scans.length;
        final healthyCount = scans.where((s) => s.isHealthy).length;
        final healthIndex = total == 0 ? 0 : ((healthyCount / total) * 100).round();
        final hoy = DateTime.now();
        final scansToday = scans.where((s) =>
            s.timestamp.year == hoy.year && s.timestamp.month == hoy.month && s.timestamp.day == hoy.day).length;
        final recientes = scans.take(3).toList();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Expanded(
                child: _StatCard(
                  label: 'ANÁLISIS REALIZADOS',
                  value: '$total',
                  delta: scansToday > 0 ? '+$scansToday' : null,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _StatCard(
                  label: 'HOJAS SANAS',
                  value: total == 0 ? '—' : '$healthIndex%',
                  subtitle: total == 0
                      ? 'Sin datos'
                      : healthIndex >= 80 ? 'Óptimo' : healthIndex >= 50 ? 'Regular' : 'Crítico',
                  isGreen: healthIndex >= 50,
                ),
              ),
            ]),
            const SizedBox(height: 32),
            titulo,
            if (recientes.isEmpty)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text('Aún no tienes análisis. Toca «Tomar una foto» para empezar.'),
              )
            else
              ...recientes.map((s) => _RecentScanTile(scan: s)),
          ],
        );
      },
    );
  }

  Widget _buildLightingTip() {
    if (_weatherLoading || _weather == null) return const SizedBox.shrink();

    String tip = 'Luz óptima para escaneo.';
    String subTip = 'Asegúrate de que la hoja esté bien iluminada.';

    if (_weather!.condition.toLowerCase().contains('lluvia') || _weather!.condition.toLowerCase().contains('tormenta')) {
      tip = 'Condiciones de luz baja.';
      subTip = 'Usa el flash si es necesario para detectar detalles.';
    } else if (_weather!.temperature > 28) {
      tip = 'Radiación solar alta.';
      subTip = 'Usa protección solar mientras trabajas en el campo.';
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: AppColors.surfaceVariant.withValues(alpha: 0.8), borderRadius: BorderRadius.circular(16)),
      child: Row(
        children: [
          const Icon(Icons.wb_sunny_outlined, color: AppColors.deepGreen, size: 24),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tip, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: AppColors.deepGreen)),
                Text(subTip, style: const TextStyle(fontSize: 12, color: Colors.black54)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomNav() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 20),
      decoration: BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: Colors.grey.shade200))),
      child: SafeArea(
        top: false,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _buildNavItem(0, Icons.home_rounded, 'Inicio'),
            _buildNavItem(1, Icons.history_rounded, 'Historial'),
            _buildNavItem(2, Icons.person_rounded, 'Perfil'),
          ],
        ),
      ),
    );
  }

  Widget _buildNavItem(int index, IconData icon, String label) {
    bool isSelected = _selectedIndex == index;
    return GestureDetector(
      onTap: () async {
        if (index == 0) return;
        setState(() => _selectedIndex = index);
        if (index == 1) {
          await Navigator.push(context, MaterialPageRoute(builder: (_) => const HistoryScreen()));
        } else if (index == 2) {
          await Navigator.of(context).pushNamed('/settings');
        }
        if (mounted) setState(() => _selectedIndex = 0);
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: isSelected ? BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(12)) : null,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: isSelected ? Colors.white : Colors.grey),
            const SizedBox(height: 4),
            Text(label, style: TextStyle(fontSize: 12, color: isSelected ? Colors.white : Colors.grey, fontWeight: isSelected ? FontWeight.bold : FontWeight.normal)),
          ],
        ),
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final String label;
  final String value;
  final String? delta;
  final String? subtitle;
  final bool isGreen;
  const _StatCard({required this.label, required this.value, this.delta, this.subtitle, this.isGreen = false});
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.surfaceVariant)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.grey, letterSpacing: 0.5)),
          const SizedBox(height: 8),
          Row(
            children: [
              Text(value, style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: isGreen ? const Color(0xFF2E7D32) : Colors.black)),
              if (delta != null) ...[const SizedBox(width: 4), Text(delta!, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Colors.black54))],
              if (subtitle != null) ...[const SizedBox(width: 4), Text(subtitle!, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: isGreen ? const Color(0xFF2E7D32) : Colors.black54))],
            ],
          ),
        ],
      ),
    );
  }
}

class _RecentScanTile extends StatelessWidget {
  final ScanRecord scan;
  const _RecentScanTile({required this.scan});
  @override
  Widget build(BuildContext context) {
    final isHealthy = scan.isHealthy;
    final timestamp = scan.timestamp;
    String formattedTime = '';
    final diff = DateTime.now().difference(timestamp);
    if (diff.inMinutes < 1) { formattedTime = 'hace un momento'; }
    else if (diff.inMinutes < 60) { formattedTime = 'hace ${diff.inMinutes} min'; }
    else if (diff.inHours < 24) { formattedTime = 'hace ${diff.inHours} h'; }
    else { formattedTime = 'el ${DateFormat('dd/MM/yyyy').format(timestamp)}'; }
    return GestureDetector(
      onTap: () {
        final detectionData = {
          'scanId': scan.id,
          'disease': scan.diagnosis,
          'confidence': scan.confidence,
          'isHealthy': scan.isHealthy,
          'imageUrl': scan.imageUrl ?? '',
          'timestamp': Timestamp.fromDate(scan.timestamp),
          'treatmentPlan': scan.treatmentPlan,
          'marketplaceProducts': scan.marketplaceProducts,
          'aiFailed': scan.aiFailed,
          if (scan.clase != null) 'clase': scan.clase,
        };
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => DiagnosticScreen(detectionData: detectionData)));
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: AppColors.surfaceVariant.withValues(alpha: 0.5), borderRadius: BorderRadius.circular(16)),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: FotoAnalisis(scanId: scan.id, url: scan.imageUrl, size: 60),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(scan.diagnosis, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                  const SizedBox(height: 4),
                  Text('Analizado $formattedTime', style: const TextStyle(fontSize: 12, color: Colors.grey)),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(color: isHealthy ? const Color(0xFF1B5E20) : const Color(0xFFB71C1C), borderRadius: BorderRadius.circular(6)),
              child: Text(isHealthy ? 'SANA' : 'ENFERMA', style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }
}

class _Paso extends StatelessWidget {
  final int numero;
  final IconData icono;
  final String texto;
  const _Paso({required this.numero, required this.icono, required this.texto});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
              child: Icon(icono, color: AppColors.deepGreen, size: 30),
            ),
            Positioned(
              right: -4,
              top: -4,
              child: Container(
                width: 22,
                height: 22,
                alignment: Alignment.center,
                decoration: const BoxDecoration(color: AppColors.accent, shape: BoxShape.circle),
                child: Text('$numero', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(texto,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13, height: 1.25, color: Colors.black87, fontWeight: FontWeight.w500)),
      ],
    );
  }
}

class _Flecha extends StatelessWidget {
  const _Flecha();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.only(top: 16),
      child: Icon(Icons.chevron_right_rounded, color: Colors.black38, size: 24),
    );
  }
}
