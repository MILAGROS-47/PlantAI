import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../design_system.dart';
import '../services/registro_actividad.dart';
import '../services/scan_service.dart';

class RetroalimentacionCard extends StatefulWidget {
  final String scanId;
  final String claseModelo;
  const RetroalimentacionCard({super.key, required this.scanId, required this.claseModelo});

  @override
  State<RetroalimentacionCard> createState() => _RetroalimentacionCardState();
}

class _RetroalimentacionCardState extends State<RetroalimentacionCard> {
  static const _opciones = {
    'papa_sana': 'Está sana',
    'tizon_temprano': 'Tizón temprano (alternaria)',
    'tizon_tardio': 'Tizón tardío (rancha)',
    'no_se': 'No sé qué tiene',
  };

  bool? _acerto;
  String? _claseReal;

  String get _clave => 'retro_${widget.scanId}';

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final sp = await SharedPreferences.getInstance();
      final v = sp.getString(_clave);
      if (v == null || !mounted) return;
      setState(() {
        _acerto = v == 'si';
        _claseReal = v.startsWith('no:') ? v.substring(3) : null;
      });
    } catch (_) {}
  }

  Future<void> _guardar(bool acerto, {String? claseReal}) async {
    setState(() {
      _acerto = acerto;
      _claseReal = claseReal;
    });
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setString(_clave, acerto ? 'si' : 'no:${claseReal ?? 'no_se'}');
    } catch (_) {}
    ScanService().updateScan(widget.scanId, {
      'retroalimentacion': {
        'acerto': acerto,
        'claseModelo': widget.claseModelo,
        'claseReal': acerto ? widget.claseModelo : (claseReal ?? 'no_se'),
        'fecha': Timestamp.now(),
      },
    }).catchError((e) {
      RegistroActividad.error('Retroalimentación', e);
    });
    RegistroActividad.info('Retroalimentación',
        acerto ? 'acertó (${widget.claseModelo})' : 'no acertó: ${widget.claseModelo} -> ${claseReal ?? 'no_se'}');
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('¡Gracias! Tu respuesta ayuda a mejorar PlantAI.')),
      );
    }
  }

  Future<void> _preguntarQueTenia() async {
    final elegido = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text('¿Qué crees que tiene la planta?',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          ),
          for (final o in _opciones.entries)
            if (o.key != widget.claseModelo)
              ListTile(
                minVerticalPadding: 14,
                leading: const Icon(Icons.chevron_right_rounded, color: AppColors.deepGreen),
                title: Text(o.value, style: const TextStyle(fontSize: 17)),
                onTap: () => Navigator.pop(ctx, o.key),
              ),
          const SizedBox(height: 8),
        ]),
      ),
    );
    if (elegido != null) await _guardar(false, claseReal: elegido);
  }

  @override
  Widget build(BuildContext context) {
    final respondido = _acerto != null;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.lightGreen, width: 1.4),
      ),
      child: respondido
          ? Row(children: [
              Icon(_acerto! ? Icons.thumb_up_alt_rounded : Icons.thumb_down_alt_rounded,
                  color: AppColors.deepGreen),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  _acerto!
                      ? 'Marcaste que el diagnóstico fue correcto. ¡Gracias!'
                      : 'Marcaste que no acertó'
                          '${_claseReal != null && _claseReal != 'no_se' ? ' (dijiste: ${_opciones[_claseReal]})' : ''}. '
                          'Lo revisaremos para mejorar la app.',
                  style: const TextStyle(fontSize: 15, height: 1.35, color: Colors.black87),
                ),
              ),
              TextButton(
                onPressed: () => setState(() => _acerto = null),
                child: const Text('Cambiar'),
              ),
            ])
          : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('¿Acertó PlantAI?',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: Colors.black)),
              const SizedBox(height: 4),
              const Text('Si conoces lo que tiene tu planta, dinos si el resultado es correcto.',
                  style: TextStyle(fontSize: 14, color: Colors.black87, height: 1.35)),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.deepGreen,
                      minimumSize: const Size(48, 50),
                    ),
                    onPressed: () => _guardar(true),
                    icon: const Icon(Icons.thumb_up_alt_outlined),
                    label: const Text('Sí', style: TextStyle(fontSize: 16)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.deepGreen,
                      side: const BorderSide(color: AppColors.deepGreen),
                      minimumSize: const Size(48, 50),
                    ),
                    onPressed: _preguntarQueTenia,
                    icon: const Icon(Icons.thumb_down_alt_outlined),
                    label: const Text('No', style: TextStyle(fontSize: 16)),
                  ),
                ),
              ]),
            ]),
    );
  }
}
