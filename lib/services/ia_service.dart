import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:http/http.dart' as http;

class IaException implements Exception {
  final String mensaje;
  const IaException(this.mensaje);

  @override
  String toString() => mensaje;
}

class MensajeIa {
  final bool esUsuario;
  final String texto;
  const MensajeIa({required this.esUsuario, required this.texto});
}

class IaService {
  static const _base = 'https://generativelanguage.googleapis.com/v1beta/models';

  static const _modelos = <String>[
    'gemini-3.5-flash-lite',
    'gemini-3.6-flash',
    'gemini-flash-latest',
    'gemini-2.5-flash',
  ];

  static String? _modeloQueResponde;

  static String get _clave => (dotenv.env['GEMINI_API_KEY'] ?? '').trim();

  static bool get disponible => _clave.isNotEmpty;

  static List<String> get _candidatos {
    final fijo = (dotenv.env['GEMINI_MODEL'] ?? '').trim();
    final lista = <String>[
      if (_modeloQueResponde != null) _modeloQueResponde!,
      if (fijo.isNotEmpty) fijo,
      ..._modelos,
    ];
    return lista.toSet().toList();
  }

  static Future<String> generar({
    required String sistema,
    required List<MensajeIa> mensajes,
    bool json = false,
    double temperatura = 0.4,
    Duration limite = const Duration(seconds: 40),
  }) async {
    if (!disponible) {
      throw const IaException('Falta configurar la clave de la IA (GEMINI_API_KEY).');
    }

    final cuerpo = jsonEncode({
      'systemInstruction': {
        'parts': [
          {'text': sistema},
        ],
      },
      'contents': [
        for (final m in mensajes)
          {
            'role': m.esUsuario ? 'user' : 'model',
            'parts': [
              {'text': m.texto},
            ],
          },
      ],
      'generationConfig': {
        'temperature': temperatura,
        'maxOutputTokens': 8192,
        if (json) 'responseMimeType': 'application/json',
      },
    });

    IaException? ultimoError;
    for (final modelo in _candidatos) {
      http.Response r;
      try {
        r = await http
            .post(
              Uri.parse('$_base/$modelo:generateContent'),
              headers: {
                'Content-Type': 'application/json',
                'x-goog-api-key': _clave,
              },
              body: cuerpo,
            )
            .timeout(limite);
      } on TimeoutException {
        throw const IaException('La respuesta está tardando demasiado. Revisa tu señal e inténtalo de nuevo.');
      } on SocketException {
        throw const IaException('No hay conexión a internet. Conéctate e inténtalo de nuevo.');
      } on http.ClientException {
        throw const IaException('No hay conexión a internet. Conéctate e inténtalo de nuevo.');
      }

      if (r.statusCode == 200) {
        final texto = _extraerTexto(r.body);
        if (texto.isEmpty) {
          throw const IaException('La IA no pudo responder esa consulta. Prueba a escribirla de otra forma.');
        }
        _modeloQueResponde = modelo;
        return texto;
      }

      debugPrint('IA: $modelo respondió ${r.statusCode} -> ${_recortar(r.body)}');

      if (r.statusCode == 404 || r.statusCode == 400 && _esErrorDeModelo(r.body)) {
        ultimoError = const IaException('El servicio de IA no está disponible en este momento.');
        continue;
      }
      if (r.body.contains('API_KEY_INVALID') || r.body.contains('API key not valid')) {
        throw const IaException('La clave de la IA no es válida (GEMINI_API_KEY).');
      }
      if (r.statusCode == 429) {
        throw const IaException('Se alcanzó el límite de consultas por ahora. Espera un minuto e inténtalo de nuevo.');
      }
      if (r.statusCode == 401 || r.statusCode == 403) {
        throw const IaException('La clave de la IA no es válida o no tiene permiso (GEMINI_API_KEY).');
      }
      if (r.statusCode >= 500) {
        ultimoError = const IaException('El servicio de IA está ocupado. Inténtalo de nuevo en un momento.');
        continue;
      }
      throw const IaException('La IA no pudo responder. Inténtalo de nuevo.');
    }
    throw ultimoError ?? const IaException('La IA no pudo responder. Inténtalo de nuevo.');
  }

  static bool _esErrorDeModelo(String cuerpo) {
    final t = cuerpo.toLowerCase();
    return t.contains('model') && (t.contains('not found') || t.contains('not supported') || t.contains('unsupported'));
  }

  static String _recortar(String t) => t.length <= 300 ? t : '${t.substring(0, 300)}...';

  static String _extraerTexto(String cuerpo) {
    try {
      final j = jsonDecode(cuerpo);
      if (j is! Map) return '';
      final candidatos = j['candidates'];
      if (candidatos is! List || candidatos.isEmpty) return '';
      final contenido = candidatos.first is Map ? (candidatos.first as Map)['content'] : null;
      final partes = contenido is Map ? contenido['parts'] : null;
      if (partes is! List) return '';
      final sb = StringBuffer();
      for (final p in partes) {
        if (p is Map && p['thought'] != true && p['text'] is String) {
          sb.write(p['text'] as String);
        }
      }
      return sb.toString().trim();
    } catch (e) {
      debugPrint('IA: respuesta que no se pudo leer -> $e');
      return '';
    }
  }

  static Map<String, dynamic>? extraerJson(String texto) {
    final a = texto.indexOf('{');
    final b = texto.lastIndexOf('}');
    if (a < 0 || b <= a) return null;
    try {
      final j = jsonDecode(texto.substring(a, b + 1));
      return j is Map ? Map<String, dynamic>.from(j) : null;
    } catch (_) {
      return null;
    }
  }
}
