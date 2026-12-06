import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:plantai/widgets/logotipo.dart';
import 'package:plantai/design_system.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/asistente_service.dart';
import '../services/classifier_service.dart';
import '../services/filtro_recomendacion.dart';
import '../services/ia_service.dart';
import '../services/recomendacion_service.dart';
import '../services/tema.dart';
import '../services/weather_service.dart';
import 'chat_screen.dart';
import '../widgets/como_aplicarlo.dart';
import '../widgets/foto_analisis.dart';
import '../widgets/retroalimentacion.dart';

class DiagnosticScreen extends StatefulWidget {
  final Map<String, dynamic> detectionData;
  const DiagnosticScreen({super.key, required this.detectionData});

  @override
  State<DiagnosticScreen> createState() => _DiagnosticScreenState();
}

class _DiagnosticScreenState extends State<DiagnosticScreen> {
  final _service = RecomendacionService();

  Recomendacion? _recomendacion;
  List<MedidaPreventiva> _medidas = [];
  bool _loading = true;

  DiasCosecha? _dias;
  EtapaCultivo? _etapa;
  SeveridadObservada? _severidad;
  String? _ultimoProducto;
  ContextoCultivo? _contexto;
  bool _sinPreguntas = false;
  List<ProductoRecomendado> _catalogo = const [];
  DateTime? _fechaRespuestas;
  String? _error;

  static const Duration _esperaPreguntas = Duration(seconds: 5);
  bool _esperandoPreguntas = false;
  bool _preguntasAbiertas = false;
  MedidasAdaptadas? _adaptadas;
  bool _iaCargando = false;
  bool _iaFallo = false;
  String? _iaError;
  bool _verTodasLasMedidas = false;

  String get _disease => (widget.detectionData['disease'] ?? 'Desconocida').toString();
  double get _confidence => ((widget.detectionData['confidence'] ?? 0.0) as num).toDouble();
  String? get _clase =>
      (widget.detectionData['clase'] as String?) ?? RecomendacionService.claseDesdeNombre(_disease);
  bool get _isHealthy => widget.detectionData['isHealthy'] == true || _clase == 'papa_sana';

  bool get _esAnalisisNuevo => widget.detectionData['esNuevo'] == true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final esReintento = _error != null;
    setState(() {
      _loading = true;
      _error = null;
    });

    await _cargarRespuestasGuardadas();

    final clase = _clase;
    if (clase == null) {
      setState(() => _loading = false);
      return;
    }

    try {
      if (esReintento) {
        await _service.sincronizar(forzar: true, reintentoManual: true);
      }
      final res = await Future.wait([
        _service.obtenerRecomendacion(clase),
        _service.obtenerMedidas(clase),
      ]).timeout(const Duration(seconds: 25));
      final recomendacion = res[0] as Recomendacion?;
      final medidas = res[1] as List<MedidaPreventiva>;
      if (!mounted) return;

      if (recomendacion == null && clase != 'papa_sana' &&
          RecomendacionService.ultimaSincronizacionFallo &&
          !await _service.hayDatosLocales) {
        setState(() {
          _error = 'Necesitas internet la primera vez para descargar las recomendaciones. '
              'Conéctate y toca Reintentar.';
          _loading = false;
        });
        return;
      }
      setState(() {
        _recomendacion = recomendacion;
        _medidas = medidas;
        _catalogo = recomendacion?.productos ?? const [];
        _loading = false;
      });

      final preguntara = _quizaAbrirPreguntas();

      if (!preguntara) _adaptarMedidas();
    } catch (e) {
      debugPrint('❌ Error cargando recomendación desde Supabase: $e');
      if (!mounted) return;
      setState(() {
        _error = 'No se pudo cargar la recomendación. Revisa tu conexión e inténtalo de nuevo.';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF9FBF8),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.black87),
          onPressed: () => Navigator.pop(context),
        ),
        title: const LogotipoPlantAI(),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
          : SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.of(context).padding.bottom),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildMainDiagnosticCard(),
            if (widget.detectionData['isReliable'] == false) ...[
              const SizedBox(height: 14),
              _buildNoteCard(
                icon: Icons.help_outline,
                color: Colors.orange,
                text: widget.detectionData['dudaPorRecortes'] == true
                    ? 'Resultado dudoso: en la foto se ven señales de más de una enfermedad. '
                        'Toma otra foto acercándote a la hoja con la mancha (a un palmo) antes de fumigar.'
                    : 'Resultado dudoso: la aplicación no está segura. Toma otra foto de cerca y con buena luz, '
                        'o consulta a un técnico antes de fumigar.',
              ),
            ],
            const SizedBox(height: 24),
            ..._buildContent(),
            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildContent() {
    if (_error != null) return [_buildErrorCard(_error!)];

    final rec = _recomendacion;
    if (rec == null) {
      return [
        _buildNoteCard(
          icon: Icons.info_outline,
          color: Colors.blueGrey,
          text: 'Todavía no tenemos recomendaciones registradas para este resultado. '
              'Consulta con un ingeniero agrónomo.',
        ),
      ];
    }

    final widgets = <Widget>[];

    if (rec.sintomas.isNotEmpty) {
      widgets
        ..add(_buildSectionHeader('Cómo reconocerlo', Icons.visibility_outlined))
        ..add(const SizedBox(height: 12))
        ..add(_buildTextCard(rec.sintomas))
        ..add(const SizedBox(height: 28));
    }

    if (!_isHealthy) {
      widgets
        ..add(_buildSectionHeader('Productos registrados en SENASA', Icons.science_outlined))
        ..add(const SizedBox(height: 12));

      if (rec.productos.isEmpty) {
        widgets.add(_buildNoteCard(
          icon: Icons.info_outline,
          color: Colors.blueGrey,
          text: 'Aún no hay productos registrados para esta enfermedad. '
              'Consulta con un ingeniero agrónomo.',
        ));
      } else {
        widgets.addAll(_buildProductos(rec.productos));
      }
      widgets
        ..add(const SizedBox(height: 8))
        ..add(_buildNoteCard(
          icon: Icons.warning_amber_rounded,
          color: Colors.orange,
          text: 'Información orientativa basada en el registro de SENASA (SIGIA). '
              'Antes de aplicar, lee la etiqueta del producto, respeta el periodo de '
              'carencia y consulta a un ingeniero agrónomo.',
        ))
        ..add(const SizedBox(height: 28));
    }

    if (_medidas.isNotEmpty) {
      widgets
        ..add(_buildSectionHeader(
            _isHealthy ? 'Recomendaciones de mantenimiento' : 'Medidas preventivas',
            Icons.eco_outlined))
        ..add(const SizedBox(height: 12))
        ..addAll(_buildMedidasConIa());
    }

    final id = _scanId;
    if (id != null && _clase != null) {
      widgets
        ..add(const SizedBox(height: 20))
        ..add(RetroalimentacionCard(scanId: id, claseModelo: _clase!));
    }

    if (IaService.disponible) {
      widgets
        ..add(const SizedBox(height: 20))
        ..add(_buildBotonAsistente());
    }

    return widgets;
  }

  Widget _buildMainDiagnosticCard() {
    final rec = _recomendacion;
    final imageUrl = (widget.detectionData['imageUrl'] ?? '').toString();
    final nombre = (rec?.nombreComun.isNotEmpty ?? false) ? rec!.nombreComun : _disease;
    final cientifico = rec?.nombreCientifico;
    final gravedad = _gravedadTexto(rec?.nivelGravedad);
    final badgeColor = _isHealthy ? AppColors.primary : AppColors.accent;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 10, offset: const Offset(0, 4))],
      ),
      padding: const EdgeInsets.all(20),
      child: Column(children: [
        Row(children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: FotoAnalisis(scanId: _scanId, url: imageUrl, size: 80),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                Expanded(child: Text(nombre, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold))),
                if (gravedad != null)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(color: badgeColor, borderRadius: BorderRadius.circular(8)),
                    child: Text(gravedad,
                        style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                  ),
              ]),
              if (ClassifierService.nombreLocal(_clase) != null)
                Text('También le dicen: ${ClassifierService.nombreLocal(_clase)}',
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: AppColors.deepGreen)),
              if (cientifico != null && cientifico.isNotEmpty)
                Text(cientifico,
                    style: TextStyle(fontSize: 14, fontStyle: FontStyle.italic, color: Colors.grey.shade700)),
            ]),
          ),
        ]),
        const SizedBox(height: 24),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          _ConfidenceCircle(percentage: _confidence, isHealthy: _isHealthy),
          const SizedBox(width: 20),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_isHealthy ? 'Confianza' : 'Probabilidad',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
            Text(_isHealthy ? 'del diagnóstico' : 'de infección',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
            Text(_isHealthy ? 'ESTADO: SALUDABLE' : 'ESTADO: ACTIVO',
                style: const TextStyle(color: Colors.grey, fontSize: 11, fontWeight: FontWeight.bold)),
          ]),
        ]),
        if (rec != null && rec.descripcion.isNotEmpty) ...[
          const SizedBox(height: 20),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: const Color(0xFFF1F8E9), borderRadius: BorderRadius.circular(16)),
            child: Text(rec.descripcion,
                style: const TextStyle(fontSize: 15, height: 1.5, color: Colors.black87)),
          ),
        ],
      ]),
    );
  }

  String? _gravedadTexto(String? nivel) {
    switch (nivel?.toLowerCase()) {
      case 'ninguno':
        return 'SALUDABLE';
      case 'leve':
        return 'LEVE';
      case 'moderado':
        return 'MODERADO';
      case 'alto':
        return 'ALTO';
      default:
        return _isHealthy ? 'SALUDABLE' : null;
    }
  }

  Widget _buildSectionHeader(String title, IconData icon) {
    return Row(children: [
      Expanded(child: Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
      Icon(icon, color: Colors.grey, size: 20),
    ]);
  }

  Widget _buildTextCard(String text) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade100),
      ),
      child: Text(text, style: const TextStyle(fontSize: 15.5, color: Colors.black87, height: 1.5)),
    );
  }

  String? get _scanId {
    final crudo = widget.detectionData['scanId']?.toString().trim() ?? '';
    return crudo.isEmpty ? null : crudo;
  }

  String? get _claveRespuestas {
    final id = _scanId;
    return id == null ? null : 'cuestionario_$id';
  }

  Future<void> _cargarRespuestasGuardadas() async {
    final clave = _claveRespuestas;
    if (clave == null) return;
    try {
      final sp = await SharedPreferences.getInstance();
      final crudo = sp.getString(clave);
      if (crudo == null) return;
      final m = jsonDecode(crudo) as Map<String, dynamic>;
      _fechaRespuestas = DateTime.tryParse(m['fecha'] as String? ?? '');
      _sinPreguntas = m['sin'] == true;
      _dias = _porNombre(DiasCosecha.values, m['dias'] as String?);
      _etapa = _porNombre(EtapaCultivo.values, m['etapa'] as String?);
      _severidad = _porNombre(SeveridadObservada.values, m['severidad'] as String?);
      _ultimoProducto = m['ultimo'] as String?;
      if (_dias != null && _etapa != null && _severidad != null) {
        _contexto = ContextoCultivo(
          diasCosecha: _dias!,
          etapa: _etapa!,
          severidad: _severidad!,
          ultimoProducto: _ultimoProducto,
        );
      }
    } catch (e) {
      debugPrint('No se pudieron leer las respuestas de este analisis: $e');
    }
  }

  Future<void> _guardarRespuestas() async {
    final clave = _claveRespuestas;
    if (clave == null) return;
    try {
      final sp = await SharedPreferences.getInstance();
      final ahora = DateTime.now();
      await sp.setString(
        clave,
        jsonEncode({
          'dias': _dias?.name,
          'etapa': _etapa?.name,
          'severidad': _severidad?.name,
          'ultimo': _ultimoProducto,
          'sin': _sinPreguntas,
          'fecha': ahora.toIso8601String(),
        }),
      );
      if (mounted) setState(() => _fechaRespuestas = ahora);
    } catch (e) {
      debugPrint('No se pudieron guardar las respuestas: $e');
    }
  }

  T? _porNombre<T extends Enum>(List<T> valores, String? nombre) {
    if (nombre == null) return null;
    for (final v in valores) {
      if (v.name == nombre) return v;
    }
    return null;
  }

  List<Widget> _buildProductos(List<ProductoRecomendado> catalogo) {
    if (_contexto == null && !_sinPreguntas) return [_buildInvitacionPreguntas()];

    if (_sinPreguntas) {
      return [
        _buildResumenRespuestas(),
        ...catalogo.take(maxProductos).map((p) => _buildProductCard(p)),
      ];
    }

    final res = filtrarProductos(catalogo, _contexto!);
    final widgets = <Widget>[_buildResumenRespuestas()];

    if (_contexto!.danoAlto) {
      widgets.add(_buildNoteCard(
        icon: Icons.schedule,
        color: AppColors.deepGreen,
        text: _contexto!.danoAltoTardio
            ? 'El daño es alto, pero el cultivo todavía puede recuperarse. Trata ahora '
                'para proteger las hojas que siguen sanas: son las que llenan las papas. '
                'Vuelve a revisar en unos días y, si la enfermedad sigue avanzando, '
                'consulta a un ingeniero agrónomo.'
            : 'El daño es alto, pero la planta todavía puede reponerse. Conviene tratar '
                'ahora y volver a revisar el cultivo en los próximos días.',
      ));
    }

    if (res.productos.isEmpty) {
      widgets.add(_buildNoteCard(
        icon: Icons.block,
        color: AppColors.accent,
        text: 'Ningún producto del catálogo puede aplicarse cuando faltan '
            '${_contexto!.diasCosecha.etiqueta.toLowerCase()} para cosechar, porque todos '
            'tienen un periodo de carencia mayor. No fumigues ahora: consulta a un ingeniero agrónomo.',
      ));
    } else {
      widgets.addAll(res.productos.map((f) => _buildProductCard(f.producto, filtrado: f)));
    }

    if (res.excluidosPorCarencia.isNotEmpty && res.productos.isNotEmpty) {
      final nombres = res.excluidosPorCarencia.map((p) => p.nombreComercial).join(', ');
      widgets.add(_buildNoteCard(
        icon: Icons.timer_off_outlined,
        color: Colors.blueGrey,
        text: 'No se muestran ${res.excluidosPorCarencia.length} productos porque tendrías que '
            'esperar más días de los que faltan para cosechar: $nombres.',
      ));
      widgets.add(const SizedBox(height: 8));
    }
    return widgets;
  }

  bool _quizaAbrirPreguntas() {
    if (!_esAnalisisNuevo) return false;
    if (_isHealthy || _catalogo.isEmpty) return false;
    if (_contexto != null || _sinPreguntas) return false;
    if (_esperandoPreguntas) return true;

    setState(() => _esperandoPreguntas = true);
    Future<void>.delayed(_esperaPreguntas, () {
      if (!mounted) return;
      setState(() => _esperandoPreguntas = false);
      if (_contexto != null || _sinPreguntas || _preguntasAbiertas) return;
      if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
      _abrirPreguntas();
    });
    return true;
  }

  Future<void> _abrirPreguntas() async {
    if (_catalogo.isEmpty || _preguntasAbiertas) return;
    _preguntasAbiertas = true;
    if (_esperandoPreguntas) setState(() => _esperandoPreguntas = false);
    final respuesta = await showModalBottomSheet<RespuestaCuestionario>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      isDismissible: false,
      enableDrag: false,
      builder: (_) => CuestionarioCultivoSheet(
        catalogo: _catalogo,
        diasInicial: _dias,
        etapaInicial: _etapa,
        severidadInicial: _severidad,
        ultimoInicial: _ultimoProducto,
      ),
    );
    _preguntasAbiertas = false;
    if (!mounted) return;
    if (respuesta == null) {
      if (_adaptadas == null) _adaptarMedidas();
      return;
    }
    setState(() {
      _dias = respuesta.dias;
      _etapa = respuesta.etapa;
      _severidad = respuesta.severidad;
      _ultimoProducto = respuesta.ultimoProducto;
      _contexto = respuesta.contexto;
      _sinPreguntas = respuesta.contexto == null;
    });
    await _guardarRespuestas();
    _adaptarMedidas(forzar: true);
  }

  Widget _buildInvitacionPreguntas() {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.lightGreen.withValues(alpha: 0.6)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (_esperandoPreguntas)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFFF1F8E9),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Row(children: [
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.primary),
              ),
              SizedBox(width: 10),
              Expanded(
                child: Text('Mira tu resultado. En unos segundos te haremos 4 preguntas cortas.',
                    style: TextStyle(fontSize: 13, color: AppColors.deepGreen, height: 1.35)),
              ),
            ]),
          ),
        const Text('Cuéntanos sobre tu cultivo',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.deepGreen)),
        const SizedBox(height: 6),
        Text('Responde cuatro preguntas y te mostramos solo los productos que '
            'puedes usar ahora, sin pasarte del periodo de carencia.',
            style: TextStyle(fontSize: 12, color: Colors.grey.shade700, height: 1.4)),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            onPressed: _abrirPreguntas,
            icon: const Icon(Icons.tune, size: 18),
            label: const Text('Responder preguntas', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ),
        Center(
          child: TextButton(
            onPressed: () {
              setState(() {
                _sinPreguntas = true;
                _esperandoPreguntas = false;
              });
              _guardarRespuestas();
              _adaptarMedidas();
            },
            child: const Text('Prefiero ver la lista sin responder'),
          ),
        ),
      ]),
    );
  }

  Widget _buildResumenRespuestas() {
    final ctx = _contexto;
    final texto = ctx == null
        ? 'Lista completa del catálogo (sin filtrar).'
        : 'Faltan ${ctx.diasCosecha.etiqueta.toLowerCase()} · ${ctx.etapa.etiqueta} · '
            '${ctx.severidad.etiqueta}'
            '${ctx.ultimoProducto != null ? ' · Último: ${ctx.ultimoProducto}' : ''}';
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F8E9),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.lightGreen, width: 1.3),
      ),
      child: Row(children: [
        const Icon(Icons.tune, size: 18, color: AppColors.deepGreen),
        const SizedBox(width: 8),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(texto, style: const TextStyle(fontSize: 13.5, color: Colors.black87)),
            if (_fechaRespuestas != null)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  'Guardado con este an\u00e1lisis',
                  style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                ),
              ),
          ]),
        ),
        TextButton(
          onPressed: _abrirPreguntas,
          child: const Text('Cambiar'),
        ),
      ]),
    );
  }

  Widget _buildImagenProducto(ProductoRecomendado p) {
    const size = 64.0;
    final placeholder = Container(
      width: size,
      height: size,
      color: const Color(0xFFF1F8E9),
      child: const Icon(Icons.inventory_2_outlined, color: AppColors.lightGreen),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: p.tieneImagen
          ? FotoOriginal(
              child: Image.network(
                p.imagenUrl!,
                width: size,
                height: size,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => placeholder,
                loadingBuilder: (context, child, progress) => progress == null ? child : placeholder,
              ),
            )
          : placeholder,
    );
  }

  Future<void> _abrirTienda(String url, {String queEs = 'la tienda'}) async {
    final uri = Uri.tryParse(url);
    var ok = false;
    try {
      ok = uri != null && await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (e) {
      debugPrint('No se pudo abrir $url -> $e');
    }
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo abrir $queEs. Revisa tu conexión.')),
      );
    }
  }

  Widget _buildProductCard(ProductoRecomendado p, {ProductoFiltrado? filtrado}) {
    final dosis = <MapEntry<String, String>>[
      if (p.dosisHectarea != null) MapEntry('Por hectárea', p.dosisHectarea!),
      if (p.dosisPorcentaje != null) MapEntry('Concentración', p.dosisPorcentaje!),
      if (p.dosisCilindro != null) MapEntry('Por cilindro', p.dosisCilindro!),
    ];

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: (filtrado?.mismoGrupoQueAnterior ?? false) ? Colors.orange.shade200 : Colors.grey.shade100,
        ),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _buildImagenProducto(p),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(p.nombreComercial,
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              const SizedBox(height: 4),
              Wrap(spacing: 6, runSpacing: 6, children: [
                if (p.mencionadoEnZona)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(color: const Color(0xFFF1F8E9), borderRadius: BorderRadius.circular(8)),
                    child: const Text('Usado en la zona',
                        style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppColors.deepGreen)),
                  ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(color: const Color(0xFFF5F5F5), borderRadius: BorderRadius.circular(8)),
                  child: Text(modoAccion(p),
                      style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: Colors.black87)),
                ),
              ]),
            ]),
          ),
        ]),
        const SizedBox(height: 10),
        Text('Ingrediente activo: ${p.ingredienteActivo}',
            style: TextStyle(fontSize: 14.5, color: Colors.grey.shade900)),
        const SizedBox(height: 2),
        Text('Registro SENASA: ${p.numeroRegistro}',
            style: TextStyle(fontSize: 13.5, color: Colors.grey.shade800)),
        if (p.categoriaToxicologica != null) ...[
          const SizedBox(height: 2),
          Text('Categoría toxicológica: ${p.categoriaToxicologica}',
              style: TextStyle(fontSize: 13.5, color: Colors.grey.shade800)),
        ],
        if (dosis.isNotEmpty) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: dosis.map((d) => _chip('${d.key}: ${d.value}')).toList(),
          ),
        ],
        if (p.periodoCarencia != null) ...[
          const SizedBox(height: 10),
          Row(children: [
            const Icon(Icons.timer_outlined, size: 16, color: AppColors.accent),
            const SizedBox(width: 6),
            Text('Carencia: ${p.periodoCarencia} días antes de cosechar',
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
          ]),
        ],
        if (filtrado != null && filtrado.motivos.isNotEmpty) ...[
          const SizedBox(height: 10),
          ...filtrado.motivos.map((m) => Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(
                    filtrado.mismoGrupoQueAnterior && m.startsWith('Mismo tipo')
                        ? Icons.sync_problem
                        : Icons.check,
                    size: 14,
                    color: filtrado.mismoGrupoQueAnterior && m.startsWith('Mismo tipo')
                        ? Colors.orange
                        : AppColors.primary,
                  ),
                  const SizedBox(width: 6),
                  Expanded(child: Text(m, style: TextStyle(fontSize: 13.5, color: Colors.grey.shade900))),
                ]),
              )),
        ],
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: FilledButton.tonalIcon(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFE8F5E9),
              foregroundColor: AppColors.deepGreen,
              minimumSize: const Size(48, 48),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () => _mostrarInfoProducto(p, filtrado: filtrado),
            icon: const Icon(Icons.info_outline, size: 18),
            label: const Text('Más información', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ),
        if (p.tieneLinkCompra) ...[
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.deepGreen,
                side: const BorderSide(color: AppColors.lightGreen),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: () => _abrirTienda(p.linkCompra!),
              icon: const Icon(Icons.storefront_outlined, size: 18),
              label: const Text('Dónde comprar'),
            ),
          ),
        ],
      ]),
    );
  }

  void _mostrarInfoProducto(ProductoRecomendado p, {ProductoFiltrado? filtrado}) {
    final frac = gruposFrac(p).toList()..sort();

    Widget dato(IconData icono, String titulo, String valor, {String? nota}) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icono, size: 20, color: AppColors.deepGreen),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(titulo, style: TextStyle(fontSize: 13.5, color: Colors.grey.shade800)),
              const SizedBox(height: 2),
              Text(valor, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
              if (nota != null) ...[
                const SizedBox(height: 3),
                Text(nota, style: TextStyle(fontSize: 12, color: Colors.grey.shade700, height: 1.35)),
              ],
            ]),
          ),
        ]),
      );
    }

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.85,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        expand: false,
        builder: (_, scroll) => Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            border: Border.all(color: AppColors.lightGreen, width: 1.5),
          ),
          child: ListView(
            controller: scroll,
            padding: const EdgeInsets.fromLTRB(22, 12, 22, 24),
            children: [
              Center(
                child: Container(
                  width: 44,
                  height: 4,
                  decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2)),
                ),
              ),
              const SizedBox(height: 16),
              if (p.tieneImagen)
                Container(
                  height: 190,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF7FAF5),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: AppColors.lightGreen.withValues(alpha: 0.5)),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: FotoOriginal(
                    child: Image.network(
                      p.imagenUrl!,
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) => const Center(
                        child: Icon(Icons.inventory_2_outlined, size: 56, color: AppColors.lightGreen),
                      ),
                      loadingBuilder: (_, child, progreso) => progreso == null
                          ? child
                          : const Center(child: CircularProgressIndicator(color: AppColors.primary)),
                    ),
                  ),
                ),
              Text(p.nombreComercial,
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: AppColors.deepGreen)),
              const SizedBox(height: 4),
              Text(modoAccion(p), style: TextStyle(fontSize: 13, color: Colors.grey.shade700)),
              const SizedBox(height: 18),
              if (p.titular != null) dato(Icons.factory_outlined, 'Fabricante o titular del registro', p.titular!),
              dato(Icons.science_outlined, 'Ingrediente activo', p.ingredienteActivo),
              if (frac.isNotEmpty)
                dato(
                  Icons.sync_alt,
                  'Grupo de rotación (FRAC)',
                  frac.join(' + '),
                  nota: 'No repitas varias veces seguidas productos del mismo grupo: '
                      'el hongo se acostumbra y el producto deja de funcionar.',
                ),
              dato(Icons.verified_outlined, 'Registro SENASA', p.numeroRegistro,
                  nota: 'Este número debe figurar en la etiqueta del envase. Si no coincide, no lo compres.'),
              if (p.categoriaToxicologica != null)
                dato(Icons.health_and_safety_outlined, 'Categoría toxicológica', p.categoriaToxicologica!),
              if (p.dosisCilindro != null)
                dato(Icons.water_drop_outlined, 'Dosis por cilindro de 200 litros', p.dosisCilindro!),
              if (p.dosisHectarea != null) dato(Icons.grass_outlined, 'Dosis por hectárea', p.dosisHectarea!),
              if (p.dosisPorcentaje != null) dato(Icons.percent, 'Concentración', p.dosisPorcentaje!),
              if (p.dosisCilindro == null && p.dosisHectarea == null && p.dosisPorcentaje == null)
                dato(Icons.water_drop_outlined, 'Dosis', 'Consulta la etiqueta del producto'),
              dato(
                Icons.timer_outlined,
                'Periodo de carencia',
                p.periodoCarencia == null ? 'Consulta la etiqueta del producto' : '${p.periodoCarencia} días',
                nota: 'Son los días que debes esperar entre la última aplicación y la cosecha.',
              ),
              if (filtrado != null && filtrado.motivos.isNotEmpty)
                dato(Icons.checklist_rounded, 'Por qué te lo mostramos', filtrado.motivos.join('. ')),
              ComoAplicarlo(producto: p, catalogo: _catalogo.map((e) => e.nombreComercial)),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF7ED),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFFED7AA)),
                ),
                child: const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(Icons.warning_amber_rounded, size: 20, color: Color(0xFFB54708)),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Antes de aplicar, lee la etiqueta del envase y usa guantes, mascarilla, '
                      'lentes y ropa que cubra el cuerpo. La dosis y la carencia de la etiqueta '
                      'mandan sobre cualquier otra indicación.',
                      style: TextStyle(fontSize: 12.5, height: 1.4, color: Colors.black87),
                    ),
                  ),
                ]),
              ),
              if (p.tieneLinkCompra) ...[
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: () => _abrirTienda(p.linkCompra!),
                    icon: const Icon(Icons.storefront_outlined, size: 20),
                    label: const Text('Dónde comprar', style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ),
              ],
              if (p.tieneLinkInfo) ...[
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.deepGreen,
                      side: const BorderSide(color: AppColors.lightGreen),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: () => _abrirTienda(p.linkInfo!, queEs: 'la ficha del fabricante'),
                    icon: const Icon(Icons.description_outlined, size: 20),
                    label: const Text('Ficha del fabricante', style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ),
              ],
              const SizedBox(height: 4),
              Center(
                child: TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cerrar')),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _chip(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(color: const Color(0xFFF5F5F5), borderRadius: BorderRadius.circular(10)),
      child: Text(text, style: const TextStyle(fontSize: 13.5, color: Colors.black87)),
    );
  }

  String? get _claveMedidasIa {
    final id = _scanId;
    return id == null ? null : 'medidas_ia_$id';
  }

  String get _firmaCaso => 'r2|${_clase ?? ''}|${_contexto?.diasCosecha.name ?? '-'}|'
      '${_contexto?.etapa.name ?? '-'}|${_contexto?.severidad.name ?? '-'}';

  Future<void> _adaptarMedidas({bool forzar = false}) async {
    if (_medidas.isEmpty || !IaService.disponible || _iaCargando) return;
    final clave = _claveMedidasIa;
    final firma = _firmaCaso;

    try {
      final sp = await SharedPreferences.getInstance();
      final crudo = clave == null ? null : sp.getString(clave);
      if (crudo != null) {
        final m = jsonDecode(crudo) as Map<String, dynamic>;
        final guardadas = MedidasAdaptadas.desdeJson(m);
        if (guardadas != null && (m['firma'] == firma || !forzar)) {
          if (mounted) setState(() => _adaptadas = guardadas);
          if (m['firma'] == firma) return;
        }
      }
    } catch (e) {
      debugPrint('No se pudieron leer las medidas adaptadas: $e');
    }
    if (!mounted) return;

    setState(() {
      _iaCargando = true;
      _iaFallo = false;
      _iaError = null;
    });
    try {
      var clima = WeatherService.ultimo;
      if (clima == null) {
        try {
          clima = await WeatherService().getCurrentWeather().timeout(const Duration(seconds: 8));
        } catch (_) {
        }
      }
      final r = await AsistenteService.adaptarMedidas(
        diagnostico: (_recomendacion?.nombreComun.isNotEmpty ?? false) ? _recomendacion!.nombreComun : _disease,
        sana: _isHealthy,
        certeza: _confidence,
        base: _medidas,
        contexto: _contexto,
        clima: clima,
      );
      if (clave != null) {
        final sp = await SharedPreferences.getInstance();
        await sp.setString(clave, jsonEncode({...r.toJson(), 'firma': firma}));
      }
      if (!mounted) return;
      setState(() {
        _adaptadas = r;
        _iaCargando = false;
      });
    } catch (e) {
      debugPrint('IA: no se pudieron adaptar las medidas -> $e');
      if (!mounted) return;
      setState(() {
        _iaCargando = false;
        _iaFallo = true;
        _iaError = e is IaException ? e.mensaje : null;
      });
    }
  }

  List<Widget> _buildMedidasConIa() {
    if (!IaService.disponible) return _buildMedidas();

    final adaptadas = _adaptadas;
    final widgets = <Widget>[];

    if (_iaCargando) {
      widgets.add(Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFFF1F8E9),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.lightGreen, width: 1.3),
        ),
        child: const Row(children: [
          SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2.4, color: AppColors.primary),
          ),
          SizedBox(width: 12),
          Expanded(
            child: Text('La IA está adaptando las medidas a tu caso (clima, etapa y daño)...',
                style: TextStyle(fontSize: 13, color: AppColors.deepGreen, height: 1.35)),
          ),
        ]),
      ));
    }

    if (adaptadas == null) {
      if (_iaFallo) {
        widgets.add(Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: _buildNoteCard(
            icon: Icons.cloud_off_outlined,
            color: Colors.blueGrey,
            text: '${_iaError ?? 'No se pudieron adaptar las medidas a tu caso.'} '
                'Te mostramos las medidas generales.',
          ),
        ));
        widgets.add(Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => _adaptarMedidas(forzar: true),
            style: TextButton.styleFrom(foregroundColor: AppColors.deepGreen, minimumSize: const Size(48, 44)),
            icon: const Icon(Icons.auto_awesome, size: 18),
            label: const Text('Adaptar a mi caso con IA'),
          ),
        ));
      }
      widgets.addAll(_buildMedidas());
      return widgets;
    }

    widgets.add(Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F8E9),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.lightGreen, width: 1.5),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Row(children: [
          Icon(Icons.auto_awesome, size: 18, color: AppColors.deepGreen),
          SizedBox(width: 8),
          Expanded(
            child: Text('Para tu caso',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: AppColors.deepGreen)),
          ),
        ]),
        if (adaptadas.consejo.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(adaptadas.consejo,
              style: const TextStyle(fontSize: 14, height: 1.45, color: Colors.black87)),
        ],
        const SizedBox(height: 8),
        Text('Adaptado con inteligencia artificial a partir de las medidas del INIA y el CIP.',
            style: TextStyle(fontSize: 11.5, color: Colors.grey.shade700, height: 1.35)),
      ]),
    ));

    for (var i = 0; i < adaptadas.medidas.length; i++) {
      final m = adaptadas.medidas[i];
      widgets.add(Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.grey.shade100),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 24,
            height: 24,
            alignment: Alignment.center,
            decoration: const BoxDecoration(color: AppColors.lightGreen, shape: BoxShape.circle),
            child: Text('${i + 1}',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(m.texto, style: TextStyle(fontSize: 13.5, color: Colors.grey.shade900, height: 1.4)),
              if (m.motivo.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(m.motivo,
                    style: const TextStyle(fontSize: 12, color: AppColors.deepGreen, height: 1.35)),
              ],
              if (m.momento.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(m.momento, style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
              ],
            ]),
          ),
        ]),
      ));
    }

    widgets.add(Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        onPressed: () => setState(() => _verTodasLasMedidas = !_verTodasLasMedidas),
        style: TextButton.styleFrom(foregroundColor: AppColors.deepGreen, minimumSize: const Size(48, 44)),
        icon: Icon(_verTodasLasMedidas ? Icons.expand_less : Icons.expand_more, size: 20),
        label: Text(_verTodasLasMedidas
            ? 'Ocultar la lista completa'
            : 'Ver todas las medidas (${_medidas.length})'),
      ),
    ));
    if (_verTodasLasMedidas) widgets.addAll(_buildMedidas());
    return widgets;
  }

  String _resumenParaAsistente() {
    final sb = StringBuffer()
      ..writeln('Resultado: ${(_recomendacion?.nombreComun.isNotEmpty ?? false) ? _recomendacion!.nombreComun : _disease} '
          '(certeza ${_confidence.round()} %).');
    final ctx = _contexto;
    if (ctx != null) {
      sb
        ..writeln('Etapa del cultivo: ${ctx.etapa.etiqueta}.')
        ..writeln('Daño observado: ${ctx.severidad.etiqueta}.')
        ..writeln('Faltan ${ctx.diasCosecha.etiqueta.toLowerCase()} para cosechar.');
      if (ctx.ultimoProducto != null) sb.writeln('Último producto aplicado: ${ctx.ultimoProducto}.');
    }
    return sb.toString();
  }

  Widget _buildBotonAsistente() {
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.deepGreen,
          backgroundColor: Colors.white,
          side: const BorderSide(color: AppColors.lightGreen, width: 1.5),
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => ChatScreen(contexto: _resumenParaAsistente())),
        ),
        icon: const Icon(Icons.support_agent_rounded, size: 22),
        label: const Text('¿Tienes dudas? Pregunta al asistente',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
      ),
    );
  }

  List<Widget> _buildMedidas() {
    final grupos = <String, List<MedidaPreventiva>>{};
    for (final m in _medidas) {
      grupos.putIfAbsent(m.momento, () => []).add(m);
    }

    final widgets = <Widget>[];
    grupos.forEach((momento, lista) {
      widgets.add(Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 8),
        child: Text(momento,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: AppColors.deepGreen)),
      ));
      for (final m in lista) {
        widgets.add(Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.grey.shade100),
          ),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Icon(Icons.check_circle_outline, color: AppColors.primary, size: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Text(m.medida, style: TextStyle(fontSize: 13, color: Colors.grey.shade800, height: 1.4)),
            ),
          ]),
        ));
      }
    });
    return widgets;
  }

  Widget _buildNoteCard({required IconData icon, required Color color, required String text}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, color: color, size: 20),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: const TextStyle(fontSize: 14.5, height: 1.4, color: Colors.black87))),
      ]),
    );
  }

  Widget _buildErrorCard(String message) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.orange.shade50,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.orange.shade200),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.wifi_off_rounded, color: Colors.orange, size: 18),
          const SizedBox(width: 8),
          Expanded(child: Text(message, style: const TextStyle(fontSize: 13, color: Colors.deepOrange))),
        ]),
        const SizedBox(height: 8),
        TextButton(onPressed: _load, child: const Text('Reintentar')),
      ]),
    );
  }
}

class _ConfidenceCircle extends StatelessWidget {
  final double percentage;
  final bool isHealthy;
  const _ConfidenceCircle({required this.percentage, required this.isHealthy});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 100,
      height: 100,
      child: Stack(alignment: Alignment.center, children: [
        SizedBox(
          width: 100,
          height: 100,
          child: CircularProgressIndicator(
            value: (percentage / 100).clamp(0.0, 1.0),
            strokeWidth: 10,
            backgroundColor: Colors.grey.shade100,
            color: isHealthy ? AppColors.primary : Colors.red,
          ),
        ),
        Text('${percentage.toStringAsFixed(0)}%',
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
      ]),
    );
  }
}

class RespuestaCuestionario {
  final ContextoCultivo? contexto;
  final DiasCosecha? dias;
  final EtapaCultivo? etapa;
  final SeveridadObservada? severidad;
  final String? ultimoProducto;

  const RespuestaCuestionario({
    this.contexto,
    this.dias,
    this.etapa,
    this.severidad,
    this.ultimoProducto,
  });
}

class CuestionarioCultivoSheet extends StatefulWidget {
  final List<ProductoRecomendado> catalogo;
  final DiasCosecha? diasInicial;
  final EtapaCultivo? etapaInicial;
  final SeveridadObservada? severidadInicial;
  final String? ultimoInicial;

  const CuestionarioCultivoSheet({
    super.key,
    required this.catalogo,
    this.diasInicial,
    this.etapaInicial,
    this.severidadInicial,
    this.ultimoInicial,
  });

  @override
  State<CuestionarioCultivoSheet> createState() => _CuestionarioCultivoSheetState();
}

class _CuestionarioCultivoSheetState extends State<CuestionarioCultivoSheet> {
  DiasCosecha? _dias;
  EtapaCultivo? _etapa;
  SeveridadObservada? _severidad;
  String? _ultimo;

  @override
  void initState() {
    super.initState();
    _dias = widget.diasInicial;
    _etapa = widget.etapaInicial;
    _severidad = widget.severidadInicial;
    _ultimo = widget.ultimoInicial;
  }

  bool get _completo => _dias != null && _etapa != null && _severidad != null;

  BoxDecoration get _marcoPregunta => BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.lightGreen.withValues(alpha: 0.6), width: 1.3),
      );

  int get _respondidas =>
      (_dias != null ? 1 : 0) + (_etapa != null ? 1 : 0) + (_severidad != null ? 1 : 0);

  @override
  Widget build(BuildContext context) {
    final nombres = <String>{for (final p in widget.catalogo) p.nombreComercial}.toList()..sort();

    return DraggableScrollableSheet(
      initialChildSize: 0.88,
      minChildSize: 0.55,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) {
        return Container(
          decoration: BoxDecoration(
            color: const Color(0xFFF9FBF8),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            border: Border.all(color: AppColors.primary, width: 2),
            boxShadow: [
              BoxShadow(color: Colors.black.withValues(alpha: 0.18), blurRadius: 24, offset: const Offset(0, -6)),
            ],
          ),
          child: Column(children: [
            Container(
              padding: const EdgeInsets.fromLTRB(22, 12, 22, 16),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
              ),
              child: Column(children: [
                Container(
                  width: 44,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 16),
                Row(children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF1F8E9),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(Icons.eco_outlined, color: AppColors.deepGreen),
                  ),
                  const SizedBox(width: 14),
                  const Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Cuéntanos sobre tu cultivo',
                          style: TextStyle(
                              fontSize: 17, fontWeight: FontWeight.bold, color: AppColors.deepGreen)),
                      SizedBox(height: 2),
                      Text('Así te mostramos solo lo que puedes usar ahora',
                          style: TextStyle(fontSize: 12, color: Colors.black54)),
                    ]),
                  ),
                ]),
                const SizedBox(height: 14),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: _respondidas / 3,
                    minHeight: 6,
                    backgroundColor: Colors.grey.shade200,
                    color: AppColors.primary,
                  ),
                ),
              ]),
            ),

            Expanded(
              child: ListView(
                controller: scrollController,
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 20),
                children: [
                  _bloque<DiasCosecha>(
                    numero: 1,
                    titulo: '¿Cuántos días faltan para cosechar?',
                    ayuda: 'Define qué productos puedes aplicar sin pasarte del periodo de carencia.',
                    opciones: DiasCosecha.values,
                    seleccion: _dias,
                    etiqueta: (v) => v.etiqueta,
                    onSelect: (v) => setState(() => _dias = v),
                  ),
                  _bloque<EtapaCultivo>(
                    numero: 2,
                    titulo: '¿En qué etapa está tu planta?',
                    opciones: EtapaCultivo.values,
                    seleccion: _etapa,
                    etiqueta: (v) => v.etiqueta,
                    onSelect: (v) => setState(() => _etapa = v),
                  ),
                  _bloque<SeveridadObservada>(
                    numero: 3,
                    titulo: '¿Cuánto ves afectado?',
                    opciones: SeveridadObservada.values,
                    seleccion: _severidad,
                    etiqueta: (v) => v.etiqueta,
                    onSelect: (v) => setState(() => _severidad = v),
                  ),
                  Container(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
                    decoration: _marcoPregunta,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  _tituloPregunta(4, '¿Qué producto echaste la última vez?', opcional: true),
                  const SizedBox(height: 4),
                  Padding(
                    padding: const EdgeInsets.only(left: 34),
                    child: Text('Si lo sabes, evitamos recomendarte uno del mismo tipo.',
                        style: TextStyle(fontSize: 13.5, color: Colors.grey.shade800)),
                  ),
                  const SizedBox(height: 10),
                  InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => _elegirUltimoProducto(nombres),
                    child: InputDecorator(
                      decoration: InputDecoration(
                        filled: true,
                        fillColor: const Color(0xFFF7FAF5),
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                        suffixIcon: const Icon(Icons.search, color: AppColors.deepGreen),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(color: Colors.grey.shade300),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(color: Colors.grey.shade300),
                        ),
                      ),
                      child: Text(
                        _ultimo ?? 'Toca para buscar el producto',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          color: _ultimo == null ? Colors.black54 : Colors.black87,
                          fontWeight: _ultimo == null ? FontWeight.normal : FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  if (_ultimo != null)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () => setState(() => _ultimo = null),
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.black54,
                          minimumSize: const Size(48, 40),
                        ),
                        icon: const Icon(Icons.close, size: 18),
                        label: const Text('Quitar (no recuerdo / ninguno)'),
                      ),
                    ),
                    ]),
                  ),
                  const SizedBox(height: 10),
                ],
              ),
            ),

            Container(
              padding: EdgeInsets.fromLTRB(
                  22, 14, 22, 14 + MediaQuery.of(context).padding.bottom),
              decoration: BoxDecoration(
                color: Colors.white,
                boxShadow: [
                  BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 12, offset: const Offset(0, -3)),
                ],
              ),
              child: Column(children: [
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: Colors.grey.shade300,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    ),
                    onPressed: _completo
                        ? () => Navigator.pop(
                              context,
                              RespuestaCuestionario(
                                contexto: ContextoCultivo(
                                  diasCosecha: _dias!,
                                  etapa: _etapa!,
                                  severidad: _severidad!,
                                  ultimoProducto: _ultimo,
                                ),
                                dias: _dias,
                                etapa: _etapa,
                                severidad: _severidad,
                                ultimoProducto: _ultimo,
                              ),
                            )
                        : null,
                    child: Text(
                      _completo
                          ? 'Ver productos para mi cultivo'
                          : 'Responde las 3 primeras preguntas',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(context, const RespuestaCuestionario()),
                  child: const Text('Prefiero ver la lista sin responder'),
                ),
              ]),
            ),
          ]),
        );
      },
    );
  }

  Future<void> _elegirUltimoProducto(List<String> nombres) async {
    final elegido = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => BuscadorProductoSheet(nombres: nombres, actual: _ultimo),
    );
    if (!mounted || elegido == null) return;
    setState(() => _ultimo = elegido.isEmpty ? null : elegido);
  }

  Widget _tituloPregunta(int numero, String titulo, {bool opcional = false}) {
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Container(
        width: 24,
        height: 24,
        alignment: Alignment.center,
        decoration: const BoxDecoration(color: AppColors.lightGreen, shape: BoxShape.circle),
        child: Text('$numero',
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white)),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: Text(titulo + (opcional ? '  (opcional)' : ''),
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
      ),
    ]);
  }

  Widget _bloque<T>({
    required int numero,
    required String titulo,
    String? ayuda,
    required List<T> opciones,
    required T? seleccion,
    required String Function(T) etiqueta,
    required ValueChanged<T> onSelect,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
      decoration: _marcoPregunta,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _tituloPregunta(numero, titulo),
        if (ayuda != null) ...[
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.only(left: 34),
            child: Text(ayuda, style: TextStyle(fontSize: 13.5, color: Colors.grey.shade800)),
          ),
        ],
        const SizedBox(height: 12),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: opciones.map((o) {
            final sel = seleccion == o;
            return ChoiceChip(
              label: Text(etiqueta(o)),
              selected: sel,
              showCheckmark: false,
              labelStyle: TextStyle(
                fontSize: 14,
                fontWeight: sel ? FontWeight.bold : FontWeight.normal,
                color: sel ? AppColors.deepGreen : Colors.black87,
              ),
              backgroundColor: const Color(0xFFF7FAF5),
              selectedColor: const Color(0xFFE8F5E9),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(
                  color: sel ? AppColors.primary : Colors.grey.shade300,
                  width: sel ? 1.6 : 1,
                ),
              ),
              onSelected: (_) => onSelect(o),
            );
          }).toList(),
        ),
      ]),
    );
  }
}

class BuscadorProductoSheet extends StatefulWidget {
  final List<String> nombres;
  final String? actual;
  const BuscadorProductoSheet({super.key, required this.nombres, this.actual});

  @override
  State<BuscadorProductoSheet> createState() => _BuscadorProductoSheetState();
}

class _BuscadorProductoSheetState extends State<BuscadorProductoSheet> {
  final TextEditingController _ctrl = TextEditingController();
  String _busqueda = '';

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  static String _plano(String t) => t
      .toLowerCase()
      .replaceAll('á', 'a')
      .replaceAll('é', 'e')
      .replaceAll('í', 'i')
      .replaceAll('ó', 'o')
      .replaceAll('ú', 'u')
      .trim();

  @override
  Widget build(BuildContext context) {
    final q = _plano(_busqueda);
    final escrito = _busqueda.trim();
    final filtrados = q.isEmpty
        ? widget.nombres
        : widget.nombres.where((n) => _plano(n).contains(q)).toList();
    final hayIgual = widget.nombres.any((n) => _plano(n) == q);

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.78,
        child: Column(children: [
          const SizedBox(height: 10),
          Container(
            width: 44,
            height: 4,
            decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2)),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 16, 20, 10),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text('¿Qué producto echaste la última vez?',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: AppColors.deepGreen)),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              controller: _ctrl,
              autofocus: true,
              textCapitalization: TextCapitalization.characters,
              style: const TextStyle(fontSize: 16),
              onChanged: (v) => setState(() => _busqueda = v),
              decoration: InputDecoration(
                hintText: 'Escribe el nombre del producto',
                prefixIcon: const Icon(Icons.search, color: AppColors.deepGreen),
                suffixIcon: _busqueda.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Borrar',
                        icon: const Icon(Icons.close),
                        onPressed: () {
                          _ctrl.clear();
                          setState(() => _busqueda = '');
                        },
                      ),
                filled: true,
                fillColor: const Color(0xFFF7FAF5),
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: Colors.grey.shade300),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: Colors.grey.shade300),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: AppColors.primary, width: 1.6),
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 12),
              children: [
                ListTile(
                  leading: const Icon(Icons.help_outline, color: Colors.black54),
                  title: const Text('No recuerdo / ninguno', style: TextStyle(fontSize: 15)),
                  onTap: () => Navigator.pop(context, ''),
                ),
                if (escrito.isNotEmpty && !hayIgual)
                  ListTile(
                    leading: const Icon(Icons.edit_outlined, color: AppColors.accent),
                    title: Text('Otro: «$escrito»',
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                    subtitle: const Text('Usar el nombre tal como lo escribí'),
                    onTap: () => Navigator.pop(context, escrito),
                  )
                else if (escrito.isEmpty)
                  const ListTile(
                    leading: Icon(Icons.edit_outlined, color: Colors.black38),
                    title: Text('Otro', style: TextStyle(fontSize: 15)),
                    subtitle: Text('Si no está en la lista, escribe su nombre arriba'),
                  ),
                const Divider(height: 8),
                if (filtrados.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(20),
                    child: Text('Ningún producto de la lista coincide con lo que escribiste.',
                        style: TextStyle(fontSize: 14, color: Colors.black54)),
                  ),
                for (final n in filtrados)
                  ListTile(
                    dense: true,
                    leading: Icon(
                      n == widget.actual ? Icons.check_circle : Icons.science_outlined,
                      color: n == widget.actual ? AppColors.primary : AppColors.lightGreen,
                      size: 22,
                    ),
                    title: Text(n,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: n == widget.actual ? FontWeight.bold : FontWeight.normal,
                        )),
                    onTap: () => Navigator.pop(context, n),
                  ),
              ],
            ),
          ),
        ]),
      ),
    );
  }
}
