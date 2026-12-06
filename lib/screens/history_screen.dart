import 'package:flutter/material.dart';
import 'package:plantai/widgets/logotipo.dart';
import 'package:plantai/widgets/ventanas_info.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import 'package:plantai/design_system.dart';
import 'package:plantai/screens/result_screen.dart';
import 'package:image_picker/image_picker.dart';
import 'package:plantai/services/analisis_flujo.dart';
import 'package:plantai/services/miniaturas.dart';
import 'package:plantai/widgets/foto_analisis.dart';
import 'package:plantai/services/scan_service.dart';
import 'package:plantai/services/storage_service.dart';
import 'package:plantai/models/scan_record.dart';
import 'package:shared_preferences/shared_preferences.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  final _auth = FirebaseAuth.instance;
  final _scanService = ScanService();
  User? _currentUser;

  late final Stream<List<ScanRecord>> _scansStream;

  String _selectedFilter = 'Todos';
  final List<String> _filters = ['Todos', 'Sanas', 'Con Problemas'];
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _currentUser = _auth.currentUser;
    _scansStream = _scanService.watchAllScans();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: _buildAppBar(),
      body: _buildBody(),

      floatingActionButton: FloatingActionButton(
        tooltip: 'Tomar una foto',
        onPressed: () => AnalisisFlujo.tomarYAnalizar(context, ImageSource.camera),
        backgroundColor: const Color(0xFFEF4600),
        child: const Icon(Icons.camera_alt, color: Colors.white),
      ),
      bottomNavigationBar: _buildBottomNav(),
    );
  }

  PreferredSizeWidget _buildAppBar() {
    return AppBar(
      backgroundColor: Colors.white,
      elevation: 0,
      automaticallyImplyLeading: false,
      title: const LogotipoPlantAI(),
      actions: [
        IconButton(tooltip: 'Notificaciones', icon: const Icon(Icons.notifications_none_rounded, color: Colors.black87), onPressed: () => mostrarNotificaciones(context)),
        IconButton(icon: const Icon(Icons.settings_outlined, color: Colors.black87), onPressed: () => Navigator.of(context).pushNamed('/settings')),
      ],
    );
  }

  Widget _buildBody() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 16, 20, 8),
          child: Text('Historial de Escaneos', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
        ),
        _buildSearchBar(),
        _buildFilterChips(),
        Expanded(child: _buildHistoryList()),
      ],
    );
  }

  Widget _buildSearchBar() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      child: TextField(
        controller: _searchController,
        onChanged: (value) => setState(() => _searchQuery = value.toLowerCase()),
        decoration: InputDecoration(
          hintText: 'Busca tus plantas...',
          prefixIcon: const Icon(Icons.search, color: Colors.grey),
          filled: true,
          fillColor: const Color(0xFFF5F5F5),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
          contentPadding: const EdgeInsets.symmetric(vertical: 0),
        ),
      ),
    );
  }

  Widget _buildFilterChips() {
    return Container(
      height: 50,
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: _filters.length,
        itemBuilder: (context, index) {
          final filter = _filters[index];
          final isSelected = _selectedFilter == filter;
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilterChip(
              label: Text(filter),
              selected: isSelected,
              onSelected: (selected) => setState(() => _selectedFilter = filter),
              selectedColor: const Color(0xFF1E4A0A),
              labelStyle: TextStyle(color: isSelected ? Colors.white : Colors.black87, fontWeight: isSelected ? FontWeight.bold : FontWeight.normal),
              backgroundColor: const Color(0xFFE0E5DD),
              checkmarkColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              showCheckmark: false,
            ),
          );
        },
      ),
    );
  }

  Widget _buildHistoryList() {
    if (_currentUser == null) return const Center(child: Text('Inicia sesión para ver tu historial'));

    return StreamBuilder<List<ScanRecord>>(
      stream: _scansStream,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator(color: AppColors.primary));
        }
        if (snapshot.hasError) {
          debugPrint('❌ Error cargando historial: ${snapshot.error}');
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'No se pudo cargar tu historial. Revisa tu conexión e inténtalo de nuevo.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.black54),
              ),
            ),
          );
        }

        var scans = snapshot.data ?? [];

        if (scans.isEmpty) {
          return const Center(child: Text('No hay diagnósticos registrados'));
        }

        scans = scans.where((s) {
          final disease = s.diagnosis.toLowerCase();
          if (_searchQuery.isNotEmpty && !disease.contains(_searchQuery)) return false;
          if (_selectedFilter == 'Sanas') return s.isHealthy;
          if (_selectedFilter == 'Con Problemas') return !s.isHealthy;
          return true;
        }).toList();

        if (scans.isEmpty) {
          return const Center(child: Text('No se encontraron resultados'));
        }

        return ListView.builder(
          padding: const EdgeInsets.all(20),
          itemCount: scans.length + 1,
          itemBuilder: (context, index) {
            if (index == scans.length) {
              return const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Center(child: Text('Fin del historial', style: TextStyle(color: Colors.grey, fontSize: 12))),
              );
            }
            return _buildDetectionCard(scans[index]);
          },
        );
      },
    );
  }

  Widget _buildDetectionCard(ScanRecord scan) {
    String formattedDate = DateFormat('dd/MM/yyyy • HH:mm').format(scan.timestamp);

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.grey.shade200)),
      child: InkWell(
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
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: FotoAnalisis(scanId: scan.id, url: scan.imageUrl, size: 80),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(child: Text(scan.diagnosis, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16), overflow: TextOverflow.ellipsis)),
                        _buildStatusBadge(scan.isHealthy),
                        _buildMenuTarjeta(scan),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(formattedDate, style: const TextStyle(fontSize: 13, color: Colors.grey)),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Text(
                          scan.isHealthy ? 'Ver análisis' : 'Tratamiento requerido',
                          style: TextStyle(fontSize: 13, color: scan.isHealthy ? const Color(0xFF1E4A0A) : const Color(0xFFEF4600), fontWeight: FontWeight.bold),
                        ),
                        Icon(Icons.chevron_right, size: 16, color: scan.isHealthy ? const Color(0xFF1E4A0A) : const Color(0xFFEF4600)),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMenuTarjeta(ScanRecord scan) {
    return PopupMenuButton<String>(
      tooltip: 'Más opciones',
      iconSize: 22,
      icon: Icon(Icons.more_vert, color: Colors.grey.shade600),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      onSelected: (valor) {
        if (valor == 'eliminar') _confirmarEliminar(scan);
      },
      itemBuilder: (_) => const [
        PopupMenuItem<String>(
          value: 'eliminar',
          child: Row(children: [
            Icon(Icons.delete_outline, size: 20, color: AppColors.accent),
            SizedBox(width: 10),
            Text('Eliminar análisis'),
          ]),
        ),
      ],
    );
  }

  Future<void> _confirmarEliminar(ScanRecord scan) async {
    final fecha = DateFormat('dd/MM/yyyy • HH:mm').format(scan.timestamp);
    final confirmado = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('¿Eliminar este análisis?'),
        content: Text(
          'Se borrará el diagnóstico de ${scan.diagnosis.toLowerCase()} del $fecha, '
          'junto con su foto. Esto no se puede deshacer.',
          style: const TextStyle(height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.accent,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirmado != true || !mounted) return;
    await _eliminarAnalisis(scan);
  }

  Future<void> _eliminarAnalisis(ScanRecord scan) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await _scanService.deleteScan(scan.id);
      Miniaturas.borrar(scan.id);
    } catch (e) {
      messenger.showSnackBar(SnackBar(
        content: Text('No se pudo eliminar. ${ScanService.explicarError(e)}'),
        backgroundColor: AppColors.error,
      ));
      return;
    }
    final url = scan.imageUrl;
    if (url != null && url.isNotEmpty) {
      try {
        await StorageService().deleteDetectionImage(url);
      } catch (e) {
        debugPrint('No se pudo borrar la foto en Supabase: $e');
      }
    }
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.remove('cuestionario_${scan.id}');
    } catch (e) {
      debugPrint('No se pudieron borrar las respuestas guardadas: $e');
    }
    messenger.showSnackBar(const SnackBar(content: Text('Análisis eliminado')));
  }

  Widget _buildStatusBadge(bool isHealthy) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: isHealthy ? AppColors.primary : const Color(0xFFA43010), borderRadius: BorderRadius.circular(6)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(isHealthy ? Icons.check_circle : Icons.warning, size: 10, color: Colors.white),
          const SizedBox(width: 4),
          Text(isHealthy ? 'SANA' : 'PROBLEMA', style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold)),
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
            _buildNavItem(0, Icons.home_rounded, 'Inicio', false),
            _buildNavItem(1, Icons.history_rounded, 'Historial', true),
            _buildNavItem(2, Icons.person_rounded, 'Perfil', false),
          ],
        ),
      ),
    );
  }

  Widget _buildNavItem(int index, IconData icon, String label, bool isSelected) {
    return GestureDetector(
      onTap: () {
        if (index == 0) Navigator.of(context).popUntil((route) => route.isFirst);
        if (index == 2) Navigator.pushNamed(context, '/settings');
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