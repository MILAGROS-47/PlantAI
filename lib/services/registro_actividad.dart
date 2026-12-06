import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class EventoRegistro {
  final DateTime fecha;
  final bool esError;
  final String evento;
  final String detalle;

  const EventoRegistro({
    required this.fecha,
    required this.esError,
    required this.evento,
    required this.detalle,
  });

  Map<String, dynamic> toJson() => {
        't': fecha.toIso8601String(),
        'e': esError,
        'ev': evento,
        'd': detalle,
      };

  static EventoRegistro? desdeJson(dynamic j) {
    if (j is! Map) return null;
    final f = DateTime.tryParse((j['t'] ?? '').toString());
    if (f == null) return null;
    return EventoRegistro(
      fecha: f,
      esError: j['e'] == true,
      evento: (j['ev'] ?? '').toString(),
      detalle: (j['d'] ?? '').toString(),
    );
  }

  String get comoTexto {
    String dos(int n) => n.toString().padLeft(2, '0');
    final f = '${fecha.year}-${dos(fecha.month)}-${dos(fecha.day)} '
        '${dos(fecha.hour)}:${dos(fecha.minute)}:${dos(fecha.second)}';
    return '$f ${esError ? 'ERROR' : 'OK'} | $evento | $detalle';
  }
}

class RegistroActividad {
  static const _clave = 'registro_actividad_v1';
  static const maximo = 300;

  static List<EventoRegistro>? _memoria;
  static Future<void> _cola = Future.value();

  static Future<void> info(String evento, String detalle) => _agregar(evento, detalle, false);

  static Future<void> error(String evento, Object e) => _agregar(evento, e.toString(), true);

  @visibleForTesting
  static String limpiar(String texto) {
    var t = texto
        .replaceAll(RegExp(r'[\w.+-]+@[\w-]+\.[\w.]+'), '[correo]')
        .replaceAll(RegExp(r'https?://\S+'), '[enlace]')
        .replaceAll(RegExp(r'\b[A-Za-z0-9_-]{25,}\b'), '[id]')
        .replaceAll(RegExp(r'\b\d{7,}\b'), '[número]')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (t.length > 240) t = '${t.substring(0, 240)}…';
    return t;
  }

  static Future<void> _agregar(String evento, String detalle, bool esError) {
    final nuevo = EventoRegistro(
      fecha: DateTime.now(),
      esError: esError,
      evento: evento,
      detalle: limpiar(detalle),
    );
    debugPrint('REGISTRO: ${nuevo.comoTexto}');
    _cola = _cola.then((_) async {
      try {
        final lista = await leer();
        lista.insert(0, nuevo);
        if (lista.length > maximo) lista.removeRange(maximo, lista.length);
        _memoria = lista;
        final sp = await SharedPreferences.getInstance();
        await sp.setString(_clave, jsonEncode([for (final e in lista) e.toJson()]));
      } catch (e) {
        debugPrint('REGISTRO: no se pudo guardar -> $e');
      }
    });
    return _cola;
  }

  static Future<List<EventoRegistro>> leer() async {
    if (_memoria != null) return List.of(_memoria!);
    try {
      final sp = await SharedPreferences.getInstance();
      final txt = sp.getString(_clave);
      final lista = <EventoRegistro>[];
      if (txt != null) {
        for (final j in jsonDecode(txt) as List) {
          final e = EventoRegistro.desdeJson(j);
          if (e != null) lista.add(e);
        }
      }
      _memoria = lista;
      return List.of(lista);
    } catch (e) {
      debugPrint('REGISTRO: no se pudo leer -> $e');
      return [];
    }
  }

  static Future<void> borrar() async {
    _memoria = [];
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.remove(_clave);
    } catch (_) {}
  }
}
