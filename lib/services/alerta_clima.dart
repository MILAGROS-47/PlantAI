import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/weather_data.dart';
import 'registro_actividad.dart';
import 'weather_service.dart';

enum TipoAlerta { helada, rancha, tizonTemprano }

class AlertaClima {
  final TipoAlerta tipo;
  final String titulo;
  final String mensaje;
  final String recomendacion;
  final DateTime dia;
  final DateTime calculadaEl;
  final bool desdeCelular;

  const AlertaClima({
    required this.tipo,
    required this.titulo,
    required this.mensaje,
    required this.recomendacion,
    required this.dia,
    required this.calculadaEl,
    this.desdeCelular = false,
  });

  Map<String, dynamic> toJson() => {
        'tipo': tipo.name,
        'titulo': titulo,
        'mensaje': mensaje,
        'recomendacion': recomendacion,
        'dia': dia.toIso8601String(),
        'calculadaEl': calculadaEl.toIso8601String(),
      };

  static AlertaClima? desdeJson(dynamic j, {bool desdeCelular = false}) {
    if (j is! Map) return null;
    final tipo = TipoAlerta.values.asNameMap()[(j['tipo'] ?? '').toString()];
    final dia = DateTime.tryParse((j['dia'] ?? '').toString());
    final cal = DateTime.tryParse((j['calculadaEl'] ?? '').toString());
    if (tipo == null || dia == null || cal == null) return null;
    return AlertaClima(
      tipo: tipo,
      titulo: (j['titulo'] ?? '').toString(),
      mensaje: (j['mensaje'] ?? '').toString(),
      recomendacion: (j['recomendacion'] ?? '').toString(),
      dia: dia,
      calculadaEl: cal,
      desdeCelular: desdeCelular,
    );
  }

  String get cuando {
    final hoy = DateTime.now();
    final h = DateTime(hoy.year, hoy.month, hoy.day);
    final d = DateTime(dia.year, dia.month, dia.day);
    final dif = d.difference(h).inDays;
    if (dif == 0) return 'hoy';
    if (dif == 1) return 'mañana';
    return 'el ${d.day}/${d.month}';
  }

  String get consultadaTexto {
    String dos(int n) => n.toString().padLeft(2, '0');
    return '${calculadaEl.day}/${calculadaEl.month} a las ${dos(calculadaEl.hour)}:${dos(calculadaEl.minute)}';
  }
}

class AlertaClimaService {
  static const _clave = 'alerta_clima_v1';

  static Future<AlertaClima?> obtener() async {
    try {
      final dias = await WeatherService().getPronostico(dias: 2).timeout(const Duration(seconds: 15));
      final alerta = desdePronostico(dias, DateTime.now());
      await _guardar(alerta);
      return alerta;
    } catch (e) {
      RegistroActividad.error('Alerta del clima', e);
      return _ultimaGuardada();
    }
  }

  @visibleForTesting
  static AlertaClima? desdePronostico(List<PronosticoDia> dias, DateTime ahora) {
    for (final d in dias.take(2)) {
      final tipo = d.riesgoHelada
          ? TipoAlerta.helada
          : d.riesgoRancha
              ? TipoAlerta.rancha
              : d.riesgoTizonTemprano
                  ? TipoAlerta.tizonTemprano
                  : null;
      if (tipo == null) continue;
      return switch (tipo) {
        TipoAlerta.helada => AlertaClima(
            tipo: tipo,
            titulo: 'Riesgo de helada',
            mensaje: 'La temperatura puede bajar a ${d.tempMin.round()} °C.',
            recomendacion: 'Protege tu cultivo y revisa las hojas al amanecer.',
            dia: d.fecha,
            calculadaEl: ahora,
          ),
        TipoAlerta.rancha => AlertaClima(
            tipo: tipo,
            titulo: 'Clima favorable para la rancha',
            mensaje: 'Se espera lluvia (${d.lluvia} %) y humedad alta (${d.humedad} %). '
                'Con este clima la rancha (tizón tardío) avanza rápido.',
            recomendacion: 'Revisa tus plantas. Si vas a fumigar con un preventivo, hazlo antes '
                'de la lluvia y con las hojas secas. Que el agua no se quede empozada en los surcos.',
            dia: d.fecha,
            calculadaEl: ahora,
          ),
        TipoAlerta.tizonTemprano => AlertaClima(
            tipo: tipo,
            titulo: 'Clima favorable para el tizón temprano',
            mensaje: 'Se espera un día templado (${d.tempMax.round()} °C) y húmedo (${d.humedad} %).',
            recomendacion: 'Revisa las hojas de abajo, donde empieza el tizón temprano. '
                'Si ves manchas, toma una foto con PlantAI.',
            dia: d.fecha,
            calculadaEl: ahora,
          ),
      };
    }
    return null;
  }

  static Future<void> _guardar(AlertaClima? a) async {
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setString(_clave, jsonEncode(a?.toJson() ?? {'ninguna': DateTime.now().toIso8601String()}));
    } catch (_) {}
  }

  static Future<AlertaClima?> _ultimaGuardada() async {
    try {
      final sp = await SharedPreferences.getInstance();
      final txt = sp.getString(_clave);
      if (txt == null) return null;
      final a = AlertaClima.desdeJson(jsonDecode(txt), desdeCelular: true);
      if (a == null) return null;
      final hoy = DateTime.now();
      if (DateTime(a.dia.year, a.dia.month, a.dia.day).isBefore(DateTime(hoy.year, hoy.month, hoy.day))) {
        return null;
      }
      return a;
    } catch (_) {
      return null;
    }
  }
}
