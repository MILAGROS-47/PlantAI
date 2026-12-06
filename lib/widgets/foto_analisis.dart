import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../services/miniaturas.dart';
import '../services/tema.dart';

class FotoAnalisis extends StatefulWidget {
  final String? scanId;
  final String? url;
  final double size;
  const FotoAnalisis({super.key, required this.scanId, required this.url, this.size = 80});

  @override
  State<FotoAnalisis> createState() => _FotoAnalisisState();
}

class _FotoAnalisisState extends State<FotoAnalisis> {
  Future<Uint8List?>? _mini;

  @override
  void initState() {
    super.initState();
    final id = widget.scanId;
    if (id != null && id.isNotEmpty) _mini = Miniaturas.leer(id);
  }

  Widget _icono() => Container(
        width: widget.size,
        height: widget.size,
        color: Colors.grey.shade200,
        child: Icon(Icons.image_not_supported_outlined, color: Colors.grey.shade500, size: widget.size * 0.4),
      );

  Widget _copiaLocal() => FutureBuilder<Uint8List?>(
        future: _mini,
        builder: (_, snap) {
          final b = snap.data;
          if (b == null) return _icono();
          return Image.memory(b, width: widget.size, height: widget.size, fit: BoxFit.cover,
              gaplessPlayback: true, errorBuilder: (_, _, _) => _icono());
        },
      );

  @override
  Widget build(BuildContext context) {
    final url = widget.url?.trim() ?? '';
    final Widget foto = url.isEmpty
        ? _copiaLocal()
        : Image.network(
            url,
            width: widget.size,
            height: widget.size,
            fit: BoxFit.cover,
            loadingBuilder: (_, hijo, progreso) => progreso == null ? hijo : _copiaLocal(),
            errorBuilder: (_, error, _) {
              debugPrint('FOTO: no se pudo cargar $url -> $error');
              return _copiaLocal();
            },
          );
    return SizedBox(width: widget.size, height: widget.size, child: FotoOriginal(child: foto));
  }
}
