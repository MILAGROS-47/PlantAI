import 'package:flutter/material.dart';
import 'package:plantai/widgets/logotipo.dart';
import 'package:image_picker/image_picker.dart';
import '../services/classifier_service.dart';
import '../design_system.dart';
import '../services/analisis_flujo.dart';

class DetectionScreen extends StatefulWidget {
  final ImageSource? fuenteInicial;

  const DetectionScreen({super.key, this.fuenteInicial});

  @override
  State<DetectionScreen> createState() => _DetectionScreenState();
}

class _DetectionScreenState extends State<DetectionScreen> {
  final _classifier = ClassifierService();

  bool _modelReady = false;
  String? _modelError;

  @override
  void initState() {
    super.initState();
    _prepareModel();
  }

  Future<void> _prepareModel() async {
    try {
      await _classifier.loadModel();
      if (mounted) setState(() => _modelReady = true);
      final fuente = widget.fuenteInicial;
      if (mounted && fuente != null) _processImage(fuente);
    } catch (e) {
      debugPrint('❌ No se pudo cargar el modelo: $e');
      if (mounted) {
        setState(() => _modelError = 'No se pudo cargar el modelo de detección.');
      }
    }
  }

  @override
  void dispose() {
    _classifier.dispose();
    super.dispose();
  }

  Future<void> _processImage(ImageSource source) =>
      AnalisisFlujo.tomarYAnalizar(context, source, reemplazar: true);

  @override
  Widget build(BuildContext context) {
    final habilitado = _modelReady && _modelError == null;

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: const LogotipoPlantAI(),
        backgroundColor: Colors.white,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.black87),
      ),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.camera_enhance_outlined, size: 80, color: AppColors.primary),
            const SizedBox(height: 24),
            const Text(
              'Nuevo análisis',
              style: TextStyle(fontSize: 15, color: AppColors.deepGreen, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 4),
            const Text(
              'Selecciona una fuente',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 40),
            _buildSourceButton(
              icon: Icons.camera_alt,
              label: 'Cámara',
              onTap: habilitado ? () => _processImage(ImageSource.camera) : null,
            ),
            const SizedBox(height: 16),
            _buildSourceButton(
              icon: Icons.photo_library,
              label: 'Galería',
              onTap: habilitado ? () => _processImage(ImageSource.gallery) : null,
            ),
            const SizedBox(height: 28),
            if (_modelError != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: Text(
                  _modelError!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.error),
                ),
              )
            else if (!_modelReady)
              const Text(
                'Preparando el detector...',
                style: TextStyle(color: Colors.black54),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildSourceButton({
    required IconData icon,
    required String label,
    required VoidCallback? onTap,
  }) {
    return SizedBox(
      width: 200,
      height: 60,
      child: ElevatedButton.icon(
        onPressed: onTap,
        icon: Icon(icon),
        label: Text(label),
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          disabledBackgroundColor: Colors.grey.shade300,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
    );
  }
}