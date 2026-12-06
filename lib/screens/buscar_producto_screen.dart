import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../design_system.dart';
import '../services/buscador_productos.dart';
import '../services/filtro_recomendacion.dart';
import '../services/recomendacion_service.dart';
import '../services/registro_actividad.dart';
import '../services/tema.dart';
import '../widgets/logotipo.dart';

class BuscarProductoScreen extends StatefulWidget {
  const BuscarProductoScreen({super.key});

  @override
  State<BuscarProductoScreen> createState() => _BuscarProductoScreenState();
}

class _BuscarProductoScreenState extends State<BuscarProductoScreen> {
  static const _consultaSenasa =
      'https://www.gob.pe/institucion/senasa/campa%C3%B1as/118609-normativa-registros-y-fiscalizacion-posregistro-de-plaguicidas-agricolas';

  final _service = RecomendacionService();
  final _ctrl = TextEditingController();

  List<ProductoDelCatalogo> _catalogo = const [];
  bool _cargando = true;
  String _consulta = '';

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    final cat = await _service.catalogoCompleto();
    if (!mounted) return;
    setState(() {
      _catalogo = cat;
      _cargando = false;
    });
  }

  void _buscar(String t) {
    setState(() => _consulta = t);
  }

  Future<void> _abrir(String url) async {
    try {
      final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
      if (!ok) throw Exception('no se abrió');
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo abrir la página. Revisa tu conexión.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = buscarProductos(_consulta, _catalogo);
    return Scaffold(
      backgroundColor: const Color(0xFFF9FBF8),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: const LogotipoPlantAI(),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.black87),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Buscar un producto',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.black)),
            const SizedBox(height: 4),
            const Text('Escribe el nombre como lo conoces, aunque no sea exacto.',
                style: TextStyle(fontSize: 15, color: Colors.black87)),
            const SizedBox(height: 12),
            TextField(
              controller: _ctrl,
              onChanged: _buscar,
              onSubmitted: (t) {
                if (t.trim().isNotEmpty) {
                  RegistroActividad.info('Buscar producto', buscarProductos(t, _catalogo).vacio
                      ? 'sin resultados' : 'con resultados');
                }
              },
              textInputAction: TextInputAction.search,
              style: const TextStyle(fontSize: 18),
              decoration: InputDecoration(
                hintText: 'Por ejemplo: Emplody, Curtine',
                prefixIcon: const Icon(Icons.search_rounded, size: 28),
                suffixIcon: _consulta.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Borrar',
                        icon: const Icon(Icons.close),
                        onPressed: () {
                          _ctrl.clear();
                          _buscar('');
                        },
                      ),
                filled: true,
                fillColor: Colors.white,
                contentPadding: const EdgeInsets.symmetric(vertical: 16),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: const BorderSide(color: AppColors.lightGreen, width: 1.5),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: const BorderSide(color: AppColors.lightGreen, width: 1.5),
                ),
              ),
            ),
          ]),
        ),
        Expanded(
          child: _cargando
              ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
              : _catalogo.isEmpty
                  ? _mensaje(Icons.cloud_off, 'Necesitas internet una vez para descargar la lista de productos. '
                      'Conéctate y vuelve a abrir esta pantalla.')
                  : ListView(
                      padding: EdgeInsets.fromLTRB(20, 4, 20, 24 + MediaQuery.of(context).padding.bottom),
                      children: [
                        if (r.nota != null) _nota(r.nota!),
                        if (r.vacio) _noEncontrado(),
                        if (_consulta.trim().isEmpty)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Text('${r.catalogo.length} productos registrados en SENASA para el tizón en papa:',
                                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                          ),
                        for (final p in r.catalogo) _tarjetaCatalogo(p),
                      ],
                    ),
        ),
      ]),
    );
  }

  Widget _mensaje(IconData icono, String texto) => Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icono, size: 48, color: Colors.grey),
            const SizedBox(height: 12),
            Text(texto, textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, height: 1.4)),
          ]),
        ),
      );

  Widget _nota(String texto) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFFFFF7ED),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFFED7AA)),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Icon(Icons.info_outline, color: Color(0xFFB54708)),
          const SizedBox(width: 10),
          Expanded(child: Text(texto, style: const TextStyle(fontSize: 15, height: 1.4))),
        ]),
      );

  Widget _noEncontrado() => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.orange.shade200),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('No encontramos «${_consulta.trim()}»',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          const Text(
            'No figura entre los productos registrados en SENASA para el tizón en papa que tenemos. '
            'Puede que no esté registrado o que su nombre sea otro. Revisa en la etiqueta el '
            'número de registro de SENASA y, ante la duda, consulta a un técnico.',
            style: TextStyle(fontSize: 15, height: 1.4),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: AppColors.deepGreen, minimumSize: const Size(48, 50)),
              onPressed: () {
                _ctrl.clear();
                _buscar('');
              },
              icon: const Icon(Icons.list_alt_rounded),
              label: const Text('Ver los productos autorizados', style: TextStyle(fontSize: 16)),
            ),
          ),
          const SizedBox(height: 6),
          SizedBox(
            width: double.infinity,
            child: TextButton.icon(
              onPressed: () => _abrir(_consultaSenasa),
              icon: const Icon(Icons.open_in_new),
              label: const Text('Registro de plaguicidas de SENASA'),
            ),
          ),
        ]),
      );

  Widget _dato(String titulo, String valor) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: RichText(
          text: TextSpan(style: const TextStyle(fontSize: 15, height: 1.35, color: Colors.black87), children: [
            TextSpan(text: '$titulo: ', style: const TextStyle(fontWeight: FontWeight.w600)),
            TextSpan(text: valor),
          ]),
        ),
      );

  static String _enfermedad(ProductoDelCatalogo u) => switch (u.clase) {
        'tizon_tardio' => 'Tizón tardío (rancha)',
        'tizon_temprano' => 'Tizón temprano (alternaria)',
        _ => u.enfermedad,
      };

  Widget _tarjetaCatalogo(ProductoEncontrado e) {
    final p = e.producto;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.lightGreen, width: 1.2),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (p.tieneImagen) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: FotoOriginal(
                child: Image.network(p.imagenUrl!, width: 56, height: 56, fit: BoxFit.contain,
                    errorBuilder: (_, _, _) => const SizedBox(width: 56, height: 56,
                        child: Icon(Icons.inventory_2_outlined, color: AppColors.lightGreen))),
              ),
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(e.nombre, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.deepGreen)),
              const SizedBox(height: 4),
              const Row(children: [
                Icon(Icons.verified, size: 18, color: AppColors.primary),
                SizedBox(width: 6),
                Expanded(child: Text('Registrado en SENASA para papa', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600))),
              ]),
            ]),
          ),
        ]),
        _dato('Sirve para', e.usos.map(_enfermedad).toSet().join(' y ')),
        _dato('Ingrediente activo', p.ingredienteActivo),
        _dato('Tipo', modoAccion(p)),
        _dato('Registro SENASA', p.numeroRegistro),
        for (final u in e.usos)
          _dato(e.usos.length > 1 ? 'Dosis contra ${_enfermedad(u).toLowerCase()}' : 'Dosis', u.producto.dosisLegible),
        _dato('Días antes de cosechar', p.periodoCarencia == null ? 'ver la etiqueta' : '${p.periodoCarencia} días'),
        if (p.tieneLinkCompra) ...[
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.deepGreen,
                side: const BorderSide(color: AppColors.lightGreen),
                minimumSize: const Size(48, 48),
              ),
              onPressed: () => _abrir(p.linkCompra!),
              icon: const Icon(Icons.storefront_outlined),
              label: const Text('Dónde comprar'),
            ),
          ),
        ],
      ]),
    );
  }
}
