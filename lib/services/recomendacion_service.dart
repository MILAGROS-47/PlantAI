import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'registro_actividad.dart';

class ProductoRecomendado {
  final String nombreComercial;
  final String numeroRegistro;
  final String ingredienteActivo;
  final String? categoriaToxicologica;
  final String? dosisHectarea;
  final String? dosisPorcentaje;
  final String? dosisCilindro;
  final int? periodoCarencia;
  final String? severidad;
  final bool mencionadoEnZona;
  final int? orden;

  final String? imagenUrl;

  final String? linkCompra;

  final String? titular;

  final String? linkInfo;

  ProductoRecomendado({
    required this.nombreComercial,
    required this.numeroRegistro,
    required this.ingredienteActivo,
    this.categoriaToxicologica,
    this.dosisHectarea,
    this.dosisPorcentaje,
    this.dosisCilindro,
    this.periodoCarencia,
    this.severidad,
    this.mencionadoEnZona = false,
    this.orden,
    this.imagenUrl,
    this.linkCompra,
    this.titular,
    this.linkInfo,
  });

  static String? _texto(dynamic v) {
    final s = v?.toString().trim();
    return (s == null || s.isEmpty) ? null : s;
  }

  bool get tieneImagen => imagenUrl != null;
  bool get tieneLinkCompra => linkCompra != null;
  bool get tieneLinkInfo => linkInfo != null;

  factory ProductoRecomendado.fromRow(Map<String, dynamic> r) {
    return ProductoRecomendado(
      nombreComercial: (r['nombre_comercial'] ?? '').toString(),
      numeroRegistro: (r['numero_registro'] ?? '').toString(),
      ingredienteActivo: (r['ingrediente_activo'] ?? '').toString(),
      categoriaToxicologica: r['categoria_toxicologica']?.toString(),
      dosisHectarea: r['dosis_hectarea']?.toString(),
      dosisPorcentaje: r['dosis_porcentaje']?.toString(),
      dosisCilindro: r['dosis_cilindro']?.toString(),
      periodoCarencia: (r['periodo_carencia'] as num?)?.toInt(),
      severidad: r['severidad']?.toString(),
      mencionadoEnZona: r['mencionado_en_zona'] == true,
      orden: (r['orden'] as num?)?.toInt(),
      imagenUrl: _texto(r['imagen_url']),
      linkCompra: _texto(r['link_compra']),
      titular: _texto(r['titular']),
      linkInfo: _texto(r['link_info']),
    );
  }

  String get dosisLegible {
    if (dosisCilindro != null && dosisCilindro!.isNotEmpty) {
      return '$dosisCilindro por cilindro de 200 litros';
    }
    if (dosisHectarea != null && dosisHectarea!.isNotEmpty) {
      return '$dosisHectarea por hectárea';
    }
    if (dosisPorcentaje != null && dosisPorcentaje!.isNotEmpty) {
      return 'Al $dosisPorcentaje';
    }
    return 'Consulta la etiqueta del producto';
  }

  String get carenciaLegible => periodoCarencia == null
      ? 'Consulta la etiqueta del producto'
      : 'Espera $periodoCarencia días antes de cosechar';
}

class ProductoDelCatalogo {
  final String clase;
  final String enfermedad;
  final ProductoRecomendado producto;
  const ProductoDelCatalogo({required this.clase, required this.enfermedad, required this.producto});
}

class Recomendacion {
  final String clase;
  final String nombreComun;
  final String? nombreCientifico;
  final String descripcion;
  final String sintomas;
  final String? nivelGravedad;
  final List<ProductoRecomendado> productos;

  Recomendacion({
    required this.clase,
    required this.nombreComun,
    this.nombreCientifico,
    required this.descripcion,
    required this.sintomas,
    this.nivelGravedad,
    required this.productos,
  });

  bool get esSana => clase == 'papa_sana';
}

class MedidaPreventiva {
  final String momento;
  final String medida;
  final int orden;

  MedidaPreventiva({
    required this.momento,
    required this.medida,
    required this.orden,
  });

  factory MedidaPreventiva.fromRow(Map<String, dynamic> r) => MedidaPreventiva(
    momento: (r['momento'] ?? '').toString(),
    medida: (r['medida'] ?? '').toString(),
    orden: (r['orden'] as num?)?.toInt() ?? 0,
  );
}

class RecomendacionService {
  SupabaseClient get _client => Supabase.instance.client;

  static const _kRecomendaciones = 'cache_recomendaciones_v4';
  static const _kMedidas = 'cache_medidas_v4';
  static const _kFecha = 'cache_fecha_sync_v4';

  static const Duration vigenciaCache = Duration(days: 1);

  List<Map<String, dynamic>>? _recMem;
  List<Map<String, dynamic>>? _medMem;

  static String? claseDesdeNombre(String nombre) {
    final n = nombre
        .toLowerCase()
        .replaceAll('á', 'a')
        .replaceAll('é', 'e')
        .replaceAll('í', 'i')
        .replaceAll('ó', 'o')
        .replaceAll('ú', 'u');
    if (n.contains('tardio') || n.contains('rancha')) return 'tizon_tardio';
    if (n.contains('temprano')) return 'tizon_temprano';
    if (n.contains('sana')) return 'papa_sana';
    return null;
  }

  static Future<bool>? _syncEnCurso;
  static DateTime? _falloEn;

  static bool get ultimaSincronizacionFallo =>
      _falloEn != null && DateTime.now().difference(_falloEn!) < const Duration(minutes: 1);

  Future<bool> sincronizar({bool forzar = false, bool reintentoManual = false}) {
    if (!reintentoManual && ultimaSincronizacionFallo) return Future.value(false);
    return _syncEnCurso ??= _sincronizar(forzar: forzar).whenComplete(() => _syncEnCurso = null);
  }

  Future<bool> _sincronizar({bool forzar = false}) async {
    try {
      if (!forzar && !await _cacheVencida()) return false;
      debugPrint('SUPABASE: descargando catálogo...');

      const limite = Duration(seconds: 15);
      final rec = await _client.from('v_recomendacion').select().timeout(limite);
      final med = await _client
          .from('medidas_preventivas')
          .select()
          .order('orden', ascending: true)
          .timeout(limite);

      final recList = List<Map<String, dynamic>>.from(rec);
      final medList = List<Map<String, dynamic>>.from(med);

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kRecomendaciones, jsonEncode(recList));
      await prefs.setString(_kMedidas, jsonEncode(medList));
      await prefs.setString(_kFecha, DateTime.now().toIso8601String());

      _recMem = recList;
      _medMem = medList;

      _falloEn = null;
      debugPrint('SUPABASE: ✅ catálogo sincronizado: ${recList.length} filas');
      RegistroActividad.info('Sincronización', 'catálogo ${recList.length} filas, medidas ${medList.length}');
      return true;
    } catch (e) {
      _falloEn = DateTime.now();
      debugPrint('SUPABASE: ⚠️ no se pudo descargar el catálogo -> $e');
      RegistroActividad.error('Sincronización', e);
      return false;
    }
  }

  Future<bool> get hayDatosLocales async {
    final rows = await _leerRecomendaciones();
    return rows.isNotEmpty;
  }

  Future<DateTime?> get fechaUltimaSincronizacion async {
    final prefs = await SharedPreferences.getInstance();
    final txt = prefs.getString(_kFecha);
    return txt == null ? null : DateTime.tryParse(txt);
  }

  Future<bool> _cacheVencida() async {
    final fecha = await fechaUltimaSincronizacion;
    if (fecha == null) return true;
    return DateTime.now().difference(fecha) > vigenciaCache;
  }

  Future<List<Map<String, dynamic>>> _leerRecomendaciones() async {
    if (_recMem != null) return _recMem!;
    final prefs = await SharedPreferences.getInstance();
    final txt = prefs.getString(_kRecomendaciones) ??
        prefs.getString('cache_recomendaciones_v3') ??
        prefs.getString('cache_recomendaciones');
    if (txt == null) return [];
    _recMem = List<Map<String, dynamic>>.from(jsonDecode(txt));
    return _recMem!;
  }

  Future<List<Map<String, dynamic>>> _leerMedidas() async {
    if (_medMem != null) return _medMem!;
    final prefs = await SharedPreferences.getInstance();
    final txt = prefs.getString(_kMedidas) ??
        prefs.getString('cache_medidas_v3') ??
        prefs.getString('cache_medidas');
    if (txt == null) return [];
    _medMem = List<Map<String, dynamic>>.from(jsonDecode(txt));
    return _medMem!;
  }

  Future<Recomendacion?> obtenerRecomendacion(String clase) async {
    var rows = await _leerRecomendaciones();

    if (rows.isEmpty) {
      await sincronizar(forzar: true);
      rows = await _leerRecomendaciones();
    } else {
      unawaited(sincronizar());
    }

    final propias = rows.where((r) => r['clase'] == clase).toList();
    if (propias.isEmpty) return null;
    final first = propias.first;

    final productos = propias
        .where((r) => r['nombre_comercial'] != null)
        .map<ProductoRecomendado>((r) => ProductoRecomendado.fromRow(r))
        .toList()
      ..sort((a, b) => (a.orden ?? 999).compareTo(b.orden ?? 999));

    return Recomendacion(
      clase: clase,
      nombreComun: (first['nombre_comun'] ?? '').toString(),
      nombreCientifico: first['nombre_cientifico']?.toString(),
      descripcion: (first['descripcion'] ?? '').toString(),
      sintomas: (first['sintomas'] ?? '').toString(),
      nivelGravedad: first['nivel_gravedad']?.toString(),
      productos: productos,
    );
  }

  Future<List<MedidaPreventiva>> obtenerMedidas(String clase) async {
    var rows = await _leerMedidas();

    if (rows.isEmpty) {
      await sincronizar(forzar: true);
      rows = await _leerMedidas();
    }

    return rows
        .where((r) => r['clase'] == null || r['clase'] == clase)
        .map<MedidaPreventiva>((r) => MedidaPreventiva.fromRow(r))
        .toList()
      ..sort((a, b) => a.orden.compareTo(b.orden));
  }

  Future<List<ProductoDelCatalogo>> catalogoCompleto() async {
    var rows = await _leerRecomendaciones();
    if (rows.isEmpty) {
      await sincronizar(forzar: true);
      rows = await _leerRecomendaciones();
    }
    return [
      for (final r in rows)
        if (r['nombre_comercial'] != null)
          ProductoDelCatalogo(
            clase: (r['clase'] ?? '').toString(),
            enfermedad: (r['nombre_comun'] ?? '').toString(),
            producto: ProductoRecomendado.fromRow(r),
          ),
    ];
  }

  Future<void> limpiarCache() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kRecomendaciones);
    await prefs.remove(_kMedidas);
    await prefs.remove(_kFecha);
    _recMem = null;
    _medMem = null;
  }
}