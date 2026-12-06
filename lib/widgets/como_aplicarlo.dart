import 'package:flutter/material.dart';

import '../design_system.dart';
import '../services/asistente_service.dart';
import '../services/ia_service.dart';
import '../services/recomendacion_service.dart';
import '../services/texto_sencillo.dart';

class ComoAplicarlo extends StatefulWidget {
  final ProductoRecomendado producto;
  final Iterable<String> catalogo;
  const ComoAplicarlo({super.key, required this.producto, required this.catalogo});

  @override
  State<ComoAplicarlo> createState() => _ComoAplicarloState();
}

class _ComoAplicarloState extends State<ComoAplicarlo> {
  static final Map<String, String> _guardadas = {};

  bool _cargando = false;
  String? _textoIa;
  String? _aviso;

  @override
  void initState() {
    super.initState();
    _textoIa = _guardadas[widget.producto.nombreComercial];
  }

  Future<void> _pedirIa() async {
    setState(() {
      _cargando = true;
      _aviso = null;
    });
    try {
      final t = await AsistenteService.explicarProducto(widget.producto, widget.catalogo);
      if (!mounted) return;
      setState(() {
        if (t != null) {
          _textoIa = t;
          _guardadas[widget.producto.nombreComercial] = t;
        } else {
          _aviso = 'La explicación no coincidía con el registro de SENASA. '
              'Te mostramos los pasos tal como figuran en el registro.';
        }
      });
    } on IaException catch (e) {
      if (mounted) setState(() => _aviso = e.mensaje);
    } catch (_) {
      if (mounted) setState(() => _aviso = 'No se pudo preparar la explicación. Inténtalo de nuevo.');
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pasos = pasosAplicacion(widget.producto);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F8E9),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Row(children: [
          Icon(Icons.format_list_numbered_rounded, color: AppColors.deepGreen),
          SizedBox(width: 8),
          Text('Cómo aplicarlo, paso a paso',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.deepGreen)),
        ]),
        const SizedBox(height: 10),
        if (_textoIa != null) ...[
          Text(_textoIa!, style: const TextStyle(fontSize: 15.5, height: 1.45, color: Colors.black87)),
          const SizedBox(height: 8),
          const Row(children: [
            Icon(Icons.verified_outlined, size: 16, color: AppColors.deepGreen),
            SizedBox(width: 6),
            Expanded(
              child: Text('Revisado: producto, dosis y días iguales al registro de SENASA.',
                  style: TextStyle(fontSize: 12.5, color: Colors.black87)),
            ),
          ]),
        ] else
          for (var i = 0; i < pasos.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                CircleAvatar(
                  radius: 12,
                  backgroundColor: AppColors.deepGreen,
                  child: Text('${i + 1}', style: const TextStyle(color: Colors.white, fontSize: 12)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(pasos[i], style: const TextStyle(fontSize: 15.5, height: 1.4, color: Colors.black87)),
                ),
              ]),
            ),
        if (_aviso != null) ...[
          const SizedBox(height: 6),
          Text(_aviso!, style: const TextStyle(fontSize: 13, color: Color(0xFF8D3B00), height: 1.35)),
        ],
        if (IaService.disponible && _textoIa == null) ...[
          const SizedBox(height: 6),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.deepGreen,
                side: const BorderSide(color: AppColors.lightGreen),
                minimumSize: const Size(48, 48),
              ),
              onPressed: _cargando ? null : _pedirIa,
              icon: _cargando
                  ? const SizedBox(
                      width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.deepGreen))
                  : const Icon(Icons.record_voice_over_outlined),
              label: Text(_cargando ? 'Preparando...' : 'Explícamelo más fácil'),
            ),
          ),
        ],
      ]),
    );
  }
}
