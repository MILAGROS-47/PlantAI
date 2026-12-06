import 'package:flutter/material.dart';
import 'package:plantai/design_system.dart';
import 'package:plantai/widgets/logotipo.dart';

const String kVersionTerminos = '1.0 (noviembre 2026)';

enum DocumentoLegal { terminos, privacidad }

class TerminosScreen extends StatefulWidget {
  final DocumentoLegal documento;
  const TerminosScreen({super.key, this.documento = DocumentoLegal.terminos});

  @override
  State<TerminosScreen> createState() => _TerminosScreenState();
}

class _TerminosScreenState extends State<TerminosScreen> {
  final _scroll = ScrollController();
  bool _leyoTodo = false;
  bool _acepta = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_revisarFinal);
    WidgetsBinding.instance.addPostFrameCallback((_) => _revisarFinal());
  }

  void _revisarFinal() {
    if (_leyoTodo || !_scroll.hasClients) return;
    final p = _scroll.position;
    if (p.pixels >= p.maxScrollExtent - 40) setState(() => _leyoTodo = true);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  static const _seccionesTerminos = <(String, String)>[
    ('1. ¿Qué es PlantAI?',
        'PlantAI es una aplicación que analiza la foto de una hoja de papa y te dice si puede tener '
        'tizón temprano, tizón tardío (rancha) o si está sana. También te muestra productos '
        'registrados en SENASA y medidas para prevenir la enfermedad.'),
    ('2. Es una ayuda, no reemplaza al técnico',
        'El resultado de PlantAI es una orientación y puede equivocarse, sobre todo si la foto está '
        'borrosa, oscura o muestra varias hojas. Antes de comprar o aplicar un producto, confirma el '
        'diagnóstico con un técnico agrónomo o una agencia agraria.'),
    ('3. Uso de los productos',
        'Lee siempre la etiqueta del producto y respeta la dosis, el periodo de carencia (los días '
        'que deben pasar entre la última aplicación y la cosecha) y el equipo de protección. '
        'Usa solo productos con registro vigente en SENASA. PlantAI no vende productos; los enlaces '
        '"Dónde comprar" solo te muestran dónde encontrarlos.'),
    ('4. Tu cuenta',
        'Para usar PlantAI necesitas una cuenta con tu correo o con Google. Eres responsable de '
        'cuidar tu contraseña. Si usas un celular prestado, cierra sesión al terminar.'),
    ('5. Uso correcto',
        'Usa la aplicación solo para analizar tus cultivos. No subas fotos de personas ni imágenes '
        'que no tengan relación con las plantas.'),
    ('6. Cambios',
        'Si estos términos cambian, te lo avisaremos en la aplicación y te pediremos aceptarlos otra vez.'),
  ];

  static const _seccionesPrivacidad = <(String, String)>[
    ('1. Qué datos guardamos',
        '• Tu nombre y tu correo, para identificar tu cuenta.\n'
        '• Las fotos que analizas y sus resultados, para mostrarte tu historial.\n'
        '• Tu ubicación aproximada, solo para mostrarte el clima de tu zona. No se guarda en tu historial.'),
    ('2. Para qué usamos tus datos',
        'Tus datos se usan solo para que la aplicación funcione y para mejorar la detección de '
        'enfermedades en el marco de la investigación de tesis de PlantAI. Los resultados de la '
        'investigación se presentan sin tu nombre ni tu correo. No vendemos ni regalamos tus datos.'),
    ('3. Dónde se guardan',
        'Tus datos se guardan en servicios en la nube (Firebase de Google y Supabase), protegidos '
        'con tu cuenta.'),
    ('4. Tus derechos',
        'Puedes pedir ver, corregir o borrar tus datos y tu cuenta en cualquier momento, según la '
        'Ley N.° 29733 de Protección de Datos Personales del Perú. Para hacerlo, escribe al correo '
        'de contacto de PlantAI.'),
    ('5. Cambios',
        'Si esta política cambia, te lo avisaremos en la aplicación y te pediremos aceptarla otra vez.'),
  ];

  bool get _esTerminos => widget.documento == DocumentoLegal.terminos;
  String get _titulo => _esTerminos ? 'Términos y Condiciones' : 'Política de Privacidad';
  List<(String, String)> get _secciones => _esTerminos ? _seccionesTerminos : _seccionesPrivacidad;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.black87),
        title: const LogotipoPlantAI(),
      ),
      body: Column(
        children: [
          Expanded(
            child: Scrollbar(
              controller: _scroll,
              thumbVisibility: true,
              child: ListView(
                controller: _scroll,
                padding: const EdgeInsets.fromLTRB(22, 8, 22, 24),
                children: [
                  Text(_titulo,
                      style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: AppColors.deepGreen, height: 1.25)),
                  const SizedBox(height: 6),
                  Text('Versión $kVersionTerminos', style: const TextStyle(fontSize: 13, color: Colors.black45)),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(color: AppColors.surfaceVariant, borderRadius: BorderRadius.circular(12)),
                    child: const Row(children: [
                      Icon(Icons.swipe_up_alt_rounded, color: AppColors.deepGreen, size: 28),
                      SizedBox(width: 12),
                      Expanded(
                        child: Text('Lee con calma y baja hasta el final para poder aceptar.',
                            style: TextStyle(fontSize: 15, height: 1.35)),
                      ),
                    ]),
                  ),
                  const SizedBox(height: 8),
                  for (final (titulo, texto) in _secciones) ...[
                    const SizedBox(height: 18),
                    Text(titulo, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.deepGreen)),
                    const SizedBox(height: 6),
                    Text(texto, style: const TextStyle(fontSize: 16, height: 1.5, color: Colors.black87)),
                  ],
                  const SizedBox(height: 24),
                  const Center(
                    child: Text('— Fin del documento —', style: TextStyle(color: Colors.black45, fontSize: 14)),
                  ),
                ],
              ),
            ),
          ),
          _buildPie(),
        ],
      ),
    );
  }

  Widget _buildPie() {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        boxShadow: [BoxShadow(color: Color(0x1A000000), blurRadius: 10, offset: Offset(0, -2))],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!_leyoTodo)
                const Padding(
                  padding: EdgeInsets.fromLTRB(8, 4, 0, 4),
                  child: Row(children: [
                    Icon(Icons.keyboard_double_arrow_down_rounded, color: AppColors.accent),
                    SizedBox(width: 8),
                    Expanded(child: Text('Baja hasta el final para habilitar la casilla',
                        style: TextStyle(fontSize: 14, color: AppColors.accent, fontWeight: FontWeight.w600))),
                  ]),
                ),
              CheckboxListTile(
                value: _acepta,
                enabled: _leyoTodo,
                onChanged: (v) => setState(() => _acepta = v ?? false),
                controlAffinity: ListTileControlAffinity.leading,
                activeColor: AppColors.primary,
                contentPadding: EdgeInsets.zero,
                title: Text(_esTerminos
                    ? 'He leído y estoy conforme con los Términos y Condiciones'
                    : 'He leído y estoy conforme con la Política de Privacidad',
                    style: TextStyle(fontSize: 15, height: 1.35)),
              ),
              const SizedBox(height: 4),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton(
                  onPressed: _acepta ? () => Navigator.pop(context, true) : null,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.deepGreen,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  child: const Text('Aceptar y continuar', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
