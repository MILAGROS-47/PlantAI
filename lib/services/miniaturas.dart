import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';

class Miniaturas {
  static const int lado = 240;
  static final Map<String, Uint8List?> _memoria = {};

  static String _clave(String scanId) => 'miniatura_$scanId';

  static Future<void> guardar(String scanId, Uint8List original) async {
    try {
      final mini = await compute(_reducir, original);
      if (mini == null) return;
      _memoria[scanId] = mini;
      final sp = await SharedPreferences.getInstance();
      await sp.setString(_clave(scanId), base64Encode(mini));
    } catch (e) {
      debugPrint('MINIATURA: no se pudo guardar -> $e');
    }
  }

  static Future<Uint8List?> leer(String scanId) async {
    if (_memoria.containsKey(scanId)) return _memoria[scanId];
    try {
      final sp = await SharedPreferences.getInstance();
      final txt = sp.getString(_clave(scanId));
      final bytes = txt == null ? null : base64Decode(txt);
      _memoria[scanId] = bytes;
      return bytes;
    } catch (_) {
      return null;
    }
  }

  static Future<void> borrar(String scanId) async {
    _memoria.remove(scanId);
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.remove(_clave(scanId));
    } catch (_) {}
  }
}

Uint8List? _reducir(Uint8List bytes) {
  final decod = img.decodeImage(bytes);
  if (decod == null) return null;
  final foto = img.bakeOrientation(decod);
  final vertical = foto.height >= foto.width;
  final chica = img.copyResize(
    foto,
    width: vertical ? Miniaturas.lado : null,
    height: vertical ? null : Miniaturas.lado,
    interpolation: img.Interpolation.average,
  );
  return Uint8List.fromList(img.encodeJpg(chica, quality: 75));
}
