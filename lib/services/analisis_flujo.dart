import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'classifier_service.dart';
import 'miniaturas.dart';
import 'registro_actividad.dart';
import 'storage_service.dart';
import 'scan_service.dart';
import '../design_system.dart';
import '../screens/result_screen.dart';

class AnalisisFlujo {
  static final _picker = ImagePicker();
  static ClassifierService? _classifier;

  static Future<ClassifierService> _modelo() async {
    if (_classifier == null) {
      final c = ClassifierService();
      await c.loadModel();
      _classifier = c;
    }
    return _classifier!;
  }

  static Future<void> tomarYAnalizar(
    BuildContext context,
    ImageSource source, {
    bool reemplazar = false,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);

    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) {
      messenger.showSnackBar(const SnackBar(
        content: Text('Inicia sesión para guardar tus diagnósticos'),
        backgroundColor: AppColors.error,
      ));
      return;
    }

    final modeloFuturo = _modelo();

    final picked = await _picker.pickImage(
      source: source,
      imageQuality: 90,
      maxWidth: 1600,
      maxHeight: 1600,
    );
    if (picked == null || !context.mounted) return;

    final paso = ValueNotifier<String>('Cargando la imagen...');
    var cargando = false;
    void abrirAviso(String texto) {
      paso.value = texto;
      if (cargando) return;
      cargando = true;
      _mostrarCarga(context, paso);
    }

    void cerrarAviso() {
      if (!cargando) return;
      cargando = false;
      if (navigator.mounted && navigator.canPop()) navigator.pop();
    }

    abrirAviso('Cargando la imagen...');
    await Future<void>.delayed(const Duration(milliseconds: 150));

    try {
      final classifier = await modeloFuturo;
      paso.value = 'Analizando la hoja...';
      final result = await classifier.classify(picked);

      var label = result['disease'] as String;
      var score = result['score'] as double;

      cerrarAviso();
      if (!context.mounted) return;

      var forzado = false;
      if (result['noEsPapa'] == true) {
        final decision = await _avisoNoEsPapa(context);
        if (!context.mounted) return;
        if (decision == 'otra') {
          return tomarYAnalizar(context, source, reemplazar: reemplazar);
        }
        if (decision != 'igual') return;
        final todas = Map<String, double>.from(result['all'] as Map);
        final pNo = todas.remove(ClassifierService.claseNoPapa) ?? 0;
        final mejor = todas.entries.reduce((a, b) => a.value >= b.value ? a : b);
        label = mejor.key;
        score = pNo >= 1 ? 0 : mejor.value / (1 - pNo);
        forzado = true;
        debugPrint('ANALISIS: analizar igual -> $label (${(score * 100).toStringAsFixed(0)} %)');
      }

      final nombreVisible = ClassifierService.displayName(label);
      final confidence = score * 100;
      final dudaPorRecortes = !forzado && result['dudaPorRecortes'] == true;
      final isReliable = score >= ClassifierService.confidenceThreshold && !dudaPorRecortes;
      final isHealthy = label == 'papa_sana';
      RegistroActividad.info('Diagnóstico',
          '$label ${confidence.toStringAsFixed(0)} %${isReliable ? '' : ' (dudoso)'}'
          '${dudaPorRecortes ? ' partes con otra enfermedad' : ''}'
          '${forzado ? ' analizado igual' : ''}');

      if (!isReliable) {
        final decision = await _avisoBajaCerteza(context, confidence, mancha: dudaPorRecortes);
        if (!context.mounted) return;
        if (decision == 'otra') {
          return tomarYAnalizar(context, source, reemplazar: reemplazar);
        }
        if (decision != 'ver') return;
      }

      abrirAviso('Guardando el resultado...');

      String url = '';
      bool fotoGuardada = true;
      try {
        url = await StorageService()
            .uploadDetectionImage(picked, uid)
            .timeout(const Duration(seconds: 25));
      } catch (e) {
        fotoGuardada = false;
        debugPrint('No se pudo subir la foto a Supabase: $e');
        RegistroActividad.error('Subir foto', e);
      }

      final scanId = await ScanService().saveScan(
        cropName: 'Papa',
        diagnosis: nombreVisible,
        isHealthy: isHealthy,
        confidence: confidence,
        imageUrl: url,
        clase: label,
      );

      try {
        await Miniaturas.guardar(scanId, await picked.readAsBytes());
      } catch (_) {}

      final detection = <String, dynamic>{
        'esNuevo': true,
        'scanId': scanId,
        'disease': nombreVisible,
        'confidence': confidence,
        'isHealthy': isHealthy,
        'isReliable': isReliable,
        'dudaPorRecortes': dudaPorRecortes,
        'clase': label,
        'analizadoIgual': forzado,
        'imageUrl': url,
        'timestamp': Timestamp.now(),
        'userId': uid,
      };

      cerrarAviso();
      final ruta = MaterialPageRoute(builder: (_) => DiagnosticScreen(detectionData: detection));
      if (reemplazar) {
        navigator.pushReplacement(ruta);
      } else {
        navigator.push(ruta);
      }
      if (!fotoGuardada) {
        messenger.showSnackBar(const SnackBar(
          content: Text('El diagnóstico se guardó, pero no se pudo subir la foto'),
        ));
      }
    } catch (e) {
      debugPrint('Error en el análisis: $e');
      RegistroActividad.error('Diagnóstico', e);
      cerrarAviso();
      messenger.showSnackBar(SnackBar(
        content: const Text('No se pudo analizar la foto. Inténtalo de nuevo.'),
        backgroundColor: AppColors.error,
      ));
    }
  }

  static void _mostrarCarga(BuildContext context, ValueNotifier<String> paso) {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PopScope(
        canPop: false,
        child: Center(
          child: Card(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: const BorderSide(color: AppColors.lightGreen, width: 1.5),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const CircularProgressIndicator(
                    valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary)),
                const SizedBox(height: 18),
                ValueListenableBuilder<String>(
                  valueListenable: paso,
                  builder: (_, texto, _) => Text(texto,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                ),
                const SizedBox(height: 6),
                const Text('Espera un momento, no cierres la aplicación.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, color: Colors.black54)),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  static Future<String?> _avisoNoEsPapa(BuildContext context) {
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        icon: const Icon(Icons.eco_outlined, size: 44, color: Colors.orange),
        title: const Text('No vemos una planta de papa'),
        content: const Text(
          'La foto no parece una planta vista de cerca. Acércate hasta que las '
          'hojas de la papa llenen la foto, con buena luz y sin que salga borrosa.\n\n'
          'Si la foto SÍ es de tu papa, puedes analizarla igual.',
          style: TextStyle(fontSize: 15, height: 1.4),
        ),
        actionsOverflowDirection: VerticalDirection.down,
        actions: [
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: AppColors.deepGreen, minimumSize: const Size(48, 48)),
              onPressed: () => Navigator.of(ctx).pop('otra'),
              icon: const Icon(Icons.photo_camera_rounded),
              label: const Text('Tomar otra foto'),
            ),
          ),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(foregroundColor: AppColors.deepGreen, minimumSize: const Size(48, 48)),
              onPressed: () => Navigator.of(ctx).pop('igual'),
              icon: const Icon(Icons.check_circle_outline),
              label: const Text('Sí es papa, analizar igual'),
            ),
          ),
          SizedBox(
            width: double.infinity,
            child: TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancelar')),
          ),
        ],
      ),
    );
  }

  static Future<String?> _avisoBajaCerteza(BuildContext context, double confidence, {bool mancha = false}) {
    final texto = mancha
        ? 'En la foto se ven señales de más de una enfermedad. Suele pasar cuando '
            'la foto se toma de lejos y la mancha sale pequeña.\n\n'
            'Acércate a la hoja que tiene la mancha, más o menos a un palmo, '
            'para que la hoja llene la foto, y vuelve a tomarla.'
        : 'La aplicación solo tiene ${confidence.toStringAsFixed(0)} % de certeza '
            'sobre esta foto.\n\n'
            'Toma otra con buena luz del día, acercándote a la hoja (a un palmo) y '
            'evitando que salga borrosa. Si el resultado sigue sin convencerte, '
            'consulta a un técnico agrícola.';
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        icon: const Icon(Icons.help_outline, size: 44, color: Colors.orange),
        title: const Text('No estamos seguros'),
        content: Text(texto, style: const TextStyle(fontSize: 16, height: 1.4)),
        actionsOverflowDirection: VerticalDirection.down,
        actions: [
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: AppColors.deepGreen, minimumSize: const Size(48, 52)),
              onPressed: () => Navigator.of(ctx).pop('otra'),
              icon: const Icon(Icons.photo_camera_rounded),
              label: const Text('Tomar otra foto', style: TextStyle(fontSize: 16)),
            ),
          ),
          SizedBox(
            width: double.infinity,
            child: TextButton(
              style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: () => Navigator.of(ctx).pop('ver'),
              child: const Text('Ver el resultado de todas formas', style: TextStyle(fontSize: 15)),
            ),
          ),
        ],
      ),
    );
  }
}
