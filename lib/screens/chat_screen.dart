import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../design_system.dart';
import '../services/analisis_flujo.dart';
import '../services/asistente_service.dart';
import '../services/ia_service.dart';
import '../services/registro_actividad.dart';
import '../services/tema.dart';

class ChatScreen extends StatefulWidget {
  final String? contexto;

  final String? preguntaInicial;

  const ChatScreen({super.key, this.contexto, this.preguntaInicial});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _Mensaje {
  final bool esUsuario;
  final String texto;
  final bool esError;
  final DateTime hora;
  final List<String> sugerencias;

  _Mensaje({
    required this.esUsuario,
    required this.texto,
    this.esError = false,
    DateTime? hora,
    this.sugerencias = const [],
  }) : hora = hora ?? DateTime.now();

  String get plano => texto.replaceAll('**', '');

  Map<String, dynamic> toJson() => {
        'u': esUsuario,
        't': texto,
        'e': esError,
        'h': hora.toIso8601String(),
        's': sugerencias,
      };

  static _Mensaje? desdeJson(dynamic j) {
    if (j is! Map) return null;
    final t = (j['t'] ?? '').toString();
    if (t.isEmpty) return null;
    return _Mensaje(
      esUsuario: j['u'] == true,
      texto: t,
      esError: j['e'] == true,
      hora: DateTime.tryParse((j['h'] ?? '').toString()),
      sugerencias: [for (final s in (j['s'] as List? ?? const [])) s.toString()],
    );
  }
}

@visibleForTesting
({String texto, List<String> sugerencias}) separarSugerencias(String respuesta) {
  final lineas = respuesta.split('\n');
  final sugerencias = <String>[];
  final quedan = <String>[];
  for (final l in lineas) {
    final m = RegExp(r'^\s*\**\s*sigue\s*\**\s*:\s*(.*)$', caseSensitive: false).firstMatch(l);
    if (m != null) {
      for (final s in m.group(1)!.split('|')) {
        final t = s.replaceAll('*', '').trim();
        if (t.isNotEmpty && t.length <= 90 && sugerencias.length < 3) sugerencias.add(t);
      }
    } else {
      quedan.add(l);
    }
  }
  return (texto: quedan.join('\n').trim(), sugerencias: sugerencias);
}

class _ChatScreenState extends State<ChatScreen> {
  static final List<_Mensaje> _memoria = <_Mensaje>[];
  static String? _duenoMemoria;
  static const int _maxGuardados = 60;

  static const int _maxTurnos = 12;

  static const List<({IconData icono, String titulo, String pregunta})> _temas = [
    (icono: Icons.science_outlined, titulo: 'Productos y dosis',
        pregunta: '¿Qué producto uso contra la rancha y en qué dosis?'),
    (icono: Icons.event_repeat_rounded, titulo: 'Cuándo fumigar',
        pregunta: '¿Cada cuántos días debo fumigar contra la rancha?'),
    (icono: Icons.search_rounded, titulo: 'Reconocer la enfermedad',
        pregunta: '¿Cómo sé si es rancha o tizón temprano?'),
    (icono: Icons.shield_outlined, titulo: 'Prevenir',
        pregunta: '¿Qué hago para que no aparezca la rancha?'),
  ];

  static const List<String> _frecuentes = [
    '¿Qué es el periodo de carencia?',
    '¿Puedo mezclar dos productos en el mismo cilindro?',
    'Tengo dos productos, ¿cuál uso si mi papa está floreciendo?',
  ];

  static const List<String> _sobreAnalisis = [
    '¿Qué producto me conviene para este caso?',
    '¿Qué tan grave es lo que tiene mi planta?',
    '¿Cómo evito que se extienda a otras plantas?',
  ];

  final TextEditingController _ctrl = TextEditingController();
  final ScrollController _scroll = ScrollController();
  bool _enviando = false;
  String? _instrucciones;

  final SpeechToText _voz = SpeechToText();
  bool _vozLista = false;
  bool _escuchando = false;
  String? _idiomaVoz;
  String _antesDeDictar = '';

  final FlutterTts _tts = FlutterTts();
  bool _ttsListo = false;
  _Mensaje? _leyendo;

  List<_Mensaje> get _mensajes => _memoria;

  String get _uid => FirebaseAuth.instance.currentUser?.uid ?? 'sin_sesion';
  String get _clave => 'chat_conversacion_v1_$_uid';

  String get _nombre {
    final n = (FirebaseAuth.instance.currentUser?.displayName ?? '').trim();
    return n.isEmpty ? '' : n.split(' ').first;
  }

  bool get _conAnalisis => (widget.contexto ?? '').trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    _ctrl.addListener(() {
      if (mounted) setState(() {});
    });
    _cargarConversacion().then((_) {
      if (!mounted) return;
      final inicial = widget.preguntaInicial?.trim() ?? '';
      if (inicial.isNotEmpty) {
        _enviar(inicial);
      } else {
        _bajar(animado: false);
      }
    });
  }

  @override
  void dispose() {
    if (_escuchando) _voz.stop();
    _tts.stop();
    _ctrl.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _cargarConversacion() async {
    if (_duenoMemoria == _uid) return;
    _memoria.clear();
    _duenoMemoria = _uid;
    try {
      final sp = await SharedPreferences.getInstance();
      final txt = sp.getString(_clave);
      if (txt != null) {
        for (final j in jsonDecode(txt) as List) {
          final m = _Mensaje.desdeJson(j);
          if (m != null) _memoria.add(m);
        }
      }
    } catch (e) {
      debugPrint('CHAT: no se pudo leer la conversación guardada -> $e');
    }
    if (mounted) setState(() {});
  }

  Future<void> _guardarConversacion() async {
    try {
      final lista = _memoria.where((m) => !m.esError).toList();
      final recientes = lista.length > _maxGuardados ? lista.sublist(lista.length - _maxGuardados) : lista;
      final sp = await SharedPreferences.getInstance();
      await sp.setString(_clave, jsonEncode([for (final m in recientes) m.toJson()]));
    } catch (e) {
      debugPrint('CHAT: no se pudo guardar la conversación -> $e');
    }
  }

  void _aviso(String texto) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texto)));
  }

  void _bajar({bool animado = true}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final fin = _scroll.position.maxScrollExtent;
      if (animado) {
        _scroll.animateTo(fin, duration: const Duration(milliseconds: 280), curve: Curves.easeOut);
      } else {
        _scroll.jumpTo(fin);
      }
    });
  }

  List<MensajeIa> _turnos() {
    final lista = <MensajeIa>[];
    for (final m in _mensajes) {
      if (m.esError) continue;
      if (lista.isNotEmpty && lista.last.esUsuario == m.esUsuario) {
        final anterior = lista.removeLast();
        lista.add(MensajeIa(esUsuario: m.esUsuario, texto: '${anterior.texto}\n${m.texto}'));
      } else {
        lista.add(MensajeIa(esUsuario: m.esUsuario, texto: m.texto));
      }
    }
    var recientes = lista.length > _maxTurnos ? lista.sublist(lista.length - _maxTurnos) : lista;
    while (recientes.isNotEmpty && !recientes.first.esUsuario) {
      recientes = recientes.sublist(1);
    }
    return recientes;
  }

  String _limpiar(String t) => t
      .replaceAll(RegExp(r'^\s*#+\s*', multiLine: true), '')
      .replaceAll(RegExp(r'^(\s*)[*•]\s+', multiLine: true), '- ')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n')
      .trim();

  Future<void> _enviar(String texto) async {
    final pregunta = texto.trim();
    if (pregunta.isEmpty || _enviando) return;
    if (_escuchando) await _detenerVoz();
    FocusManager.instance.primaryFocus?.unfocus();

    _ctrl.clear();
    setState(() {
      _mensajes.add(_Mensaje(esUsuario: true, texto: pregunta));
      _enviando = true;
    });
    _bajar();

    try {
      _instrucciones ??= await AsistenteService.instruccionesAsistente(
        contexto: widget.contexto,
        nombre: _nombre,
      );
      final respuesta = await IaService.generar(
        sistema: _instrucciones!,
        mensajes: _turnos(),
        temperatura: 0.4,
      );
      final r = separarSugerencias(_limpiar(respuesta));
      _mensajes.add(_Mensaje(
        esUsuario: false,
        texto: r.texto.isEmpty ? 'No tengo una respuesta para eso. ¿Puedes decirlo de otra forma?' : r.texto,
        sugerencias: r.sugerencias,
      ));
      RegistroActividad.info('Asistente', 'respuesta recibida');
    } on IaException catch (e) {
      RegistroActividad.error('Asistente', e);
      _mensajes.add(_Mensaje(esUsuario: false, texto: e.mensaje, esError: true));
    } catch (e) {
      debugPrint('CHAT: error inesperado -> $e');
      RegistroActividad.error('Asistente', e);
      _mensajes.add(_Mensaje(
        esUsuario: false,
        texto: 'No se pudo obtener la respuesta. Inténtalo de nuevo.',
        esError: true,
      ));
    }
    if (!mounted) return;
    setState(() => _enviando = false);
    _guardarConversacion();
    _bajar();
  }

  void _reintentar() {
    if (_enviando) return;
    String? ultima;
    for (final m in _mensajes.reversed) {
      if (m.esUsuario) {
        ultima = m.texto;
        break;
      }
    }
    if (ultima == null) return;
    setState(() {
      while (_mensajes.isNotEmpty && !_mensajes.last.esUsuario) {
        _mensajes.removeLast();
      }
      if (_mensajes.isNotEmpty) _mensajes.removeLast();
    });
    _enviar(ultima);
  }

  Future<void> _nuevaConversacion() async {
    if (_mensajes.isEmpty) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Empezar una conversación nueva?'),
        content: const Text('Se borrarán las preguntas y respuestas de esta conversación.',
            style: TextStyle(fontSize: 15, height: 1.4)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.deepGreen),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Empezar de nuevo'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await _tts.stop();
    setState(() {
      _mensajes.clear();
      _instrucciones = null;
      _leyendo = null;
    });
    _guardarConversacion();
  }

  Future<void> _copiar(_Mensaje m) async {
    await Clipboard.setData(ClipboardData(text: m.plano));
    _aviso('Respuesta copiada');
  }

  Future<void> _alternarLectura(_Mensaje m) async {
    if (identical(_leyendo, m)) {
      await _tts.stop();
      if (mounted) setState(() => _leyendo = null);
      return;
    }
    try {
      if (!_ttsListo) {
        for (final idioma in const ['es-PE', 'es-US', 'es-MX', 'es-ES']) {
          final ok = await _tts.isLanguageAvailable(idioma);
          if (ok == true) {
            await _tts.setLanguage(idioma);
            break;
          }
        }
        await _tts.setSpeechRate(0.45);
        _tts.setCompletionHandler(() {
          if (mounted) setState(() => _leyendo = null);
        });
        _tts.setCancelHandler(() {
          if (mounted) setState(() => _leyendo = null);
        });
        _ttsListo = true;
      }
      await _tts.stop();
      setState(() => _leyendo = m);
      await _tts.speak(m.plano.replaceAll(RegExp(r'^\s*-\s+', multiLine: true), ''));
    } catch (e) {
      debugPrint('CHAT: no se pudo leer en voz alta -> $e');
      if (mounted) setState(() => _leyendo = null);
      _aviso('No se pudo leer en voz alta en este celular.');
    }
  }

  Future<String?> _elegirIdioma() async {
    try {
      final disponibles = await _voz.locales();
      final ids = <String>[for (final l in disponibles) l.localeId];
      const preferidos = <String>[
        'es_PE', 'es-PE', 'es_US', 'es-US', 'es_419', 'es-419', 'es_MX', 'es-MX', 'es_ES', 'es-ES',
      ];
      for (final p in preferidos) {
        if (ids.contains(p)) return p;
      }
      for (final id in ids) {
        if (id.toLowerCase().startsWith('es')) return id;
      }
    } catch (e) {
      debugPrint('CHAT: no se pudo leer la lista de idiomas -> $e');
    }
    return null;
  }

  Future<void> _detenerVoz() async {
    try {
      await _voz.stop();
    } catch (_) {}
    if (mounted) setState(() => _escuchando = false);
  }

  Future<void> _alternarVoz() async {
    if (_escuchando) {
      await _detenerVoz();
      return;
    }
    await _tts.stop();
    try {
      if (!_vozLista) {
        _vozLista = await _voz.initialize(
          onStatus: (estado) {
            if ((estado == 'done' || estado == 'notListening') && mounted) {
              setState(() => _escuchando = false);
            }
          },
          onError: (error) {
            debugPrint('CHAT: error del micrófono -> $error');
            if (mounted) setState(() => _escuchando = false);
          },
        );
        if (_vozLista) _idiomaVoz = await _elegirIdioma();
      }
      if (!_vozLista) {
        _aviso('No se pudo usar el micrófono. Revisa el permiso de micrófono de PlantAI '
            'o escribe tu pregunta.');
        return;
      }

      _antesDeDictar = _ctrl.text.trim();
      if (!mounted) return;
      setState(() {
        _escuchando = true;
        _leyendo = null;
      });
      await _voz.listen(
        onResult: (resultado) {
          if (!mounted) return;
          final dicho = resultado.recognizedWords;
          final texto = _antesDeDictar.isEmpty ? dicho : '$_antesDeDictar $dicho';
          _ctrl.value = TextEditingValue(
            text: texto,
            selection: TextSelection.collapsed(offset: texto.length),
          );
        },
        localeId: _idiomaVoz,
        listenFor: const Duration(seconds: 60),
        pauseFor: const Duration(seconds: 5),
        listenOptions: SpeechListenOptions(partialResults: true, cancelOnError: true),
      );
    } catch (e) {
      debugPrint('CHAT: no se pudo iniciar el dictado -> $e');
      if (mounted) setState(() => _escuchando = false);
      _aviso('El dictado por voz no está disponible en este celular. Escribe tu pregunta.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F7F2),
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0.5,
        shadowColor: Colors.black12,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.black87),
          onPressed: () => Navigator.pop(context),
        ),
        titleSpacing: 0,
        title: Row(children: [
          const _Avatar(size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Asistente PlantAI',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.black)),
              Row(children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: _enviando ? Colors.orange : AppColors.primary,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    _enviando ? 'Escribiendo...' : 'Especialista en cultivo de papa',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13, color: Colors.black54),
                  ),
                ),
              ]),
            ]),
          ),
        ]),
        actions: [
          if (_mensajes.isNotEmpty)
            IconButton(
              tooltip: 'Conversación nueva',
              icon: const Icon(Icons.edit_note_rounded, color: Colors.black87, size: 28),
              onPressed: _nuevaConversacion,
            ),
        ],
      ),
      body: Column(children: [
        Expanded(
          child: !IaService.disponible
              ? _sinClave()
              : _mensajes.isEmpty && !_enviando
                  ? _bienvenida()
                  : ListView.builder(
                      controller: _scroll,
                      padding: const EdgeInsets.fromLTRB(12, 16, 12, 12),
                      itemCount: _mensajes.length + (_enviando ? 1 : 0),
                      itemBuilder: (_, i) {
                        if (i >= _mensajes.length) return const _Escribiendo();
                        final m = _mensajes[i];
                        final esUltimo = i == _mensajes.length - 1;
                        final nuevoDia = i == 0 || !_mismoDia(_mensajes[i - 1].hora, m.hora);
                        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          if (nuevoDia) _separadorDia(m.hora),
                          if (i == 0 && _conAnalisis) _avisoAnalisis(),
                          _burbuja(m, esUltimo: esUltimo),
                        ]);
                      },
                    ),
        ),
        if (IaService.disponible) _barraEntrada(),
      ]),
    );
  }

  static bool _mismoDia(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  static String _hora(DateTime h) =>
      '${h.hour.toString().padLeft(2, '0')}:${h.minute.toString().padLeft(2, '0')}';

  Widget _separadorDia(DateTime d) {
    final hoy = DateTime.now();
    final ayer = hoy.subtract(const Duration(days: 1));
    final texto = _mismoDia(d, hoy)
        ? 'Hoy'
        : _mismoDia(d, ayer)
            ? 'Ayer'
            : '${d.day}/${d.month}/${d.year}';
    return Center(
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
        child: Text(texto, style: const TextStyle(fontSize: 12.5, color: Colors.black54, fontWeight: FontWeight.w600)),
      ),
    );
  }

  Widget _avisoAnalisis() => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: const Color(0xFFE8F5E9),
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Row(children: [
          Icon(Icons.eco_outlined, size: 18, color: AppColors.deepGreen),
          SizedBox(width: 8),
          Expanded(
            child: Text('El asistente conoce el resultado de tu último análisis.',
                style: TextStyle(fontSize: 13.5, color: AppColors.deepGreen)),
          ),
        ]),
      );

  Widget _sinClave() {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(28),
        child: Text(
          'El asistente no está configurado en esta versión de la aplicación.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 15, color: Colors.black54, height: 1.4),
        ),
      ),
    );
  }

  Widget _bienvenida() {
    final saludo = _nombre.isEmpty ? '¡Hola!' : '¡Hola, $_nombre!';
    return ListView(
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [AppColors.deepGreen, Color(0xFF2F7A12)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(color: AppColors.deepGreen.withValues(alpha: 0.25), blurRadius: 16, offset: const Offset(0, 6)),
            ],
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const _Avatar(size: 48, claro: true),
              const SizedBox(width: 12),
              Expanded(
                child: Text(saludo,
                    style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.white)),
              ),
            ]),
            const SizedBox(height: 12),
            const Text(
              'Soy tu asistente para el cultivo de papa. Pregúntame sobre productos, dosis, '
              'cuándo fumigar o cómo prevenir la rancha y la alternaria.',
              style: TextStyle(fontSize: 16, height: 1.45, color: Colors.white),
            ),
            const SizedBox(height: 10),
            const Row(children: [
              Icon(Icons.mic_rounded, size: 18, color: Color(0xFFCDEFB8)),
              SizedBox(width: 6),
              Expanded(
                child: Text('Escribe o toca el micrófono y habla.',
                    style: TextStyle(fontSize: 14, color: Color(0xFFCDEFB8))),
              ),
            ]),
          ]),
        ),
        const SizedBox(height: 22),
        if (_conAnalisis) ...[
          _tituloSeccion('Sobre tu último análisis'),
          for (final s in _sobreAnalisis) _filaPregunta(s, Icons.eco_outlined),
          const SizedBox(height: 18),
        ],
        _tituloSeccion('¿Sobre qué quieres preguntar?'),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 1.45,
          children: [for (final t in _temas) _tarjetaTema(t.icono, t.titulo, t.pregunta)],
        ),
        const SizedBox(height: 18),
        _tituloSeccion('Preguntas frecuentes'),
        for (final s in _frecuentes) _filaPregunta(s, Icons.help_outline_rounded),
        const SizedBox(height: 10),
        Material(
          color: Colors.white,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: AppColors.lightGreen),
          ),
          child: ListTile(
            minVerticalPadding: 14,
            leading: const Icon(Icons.photo_camera_rounded, color: AppColors.deepGreen, size: 28),
            title: const Text('¿No sabes qué tiene tu planta?',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            subtitle: const Text('Toma una foto de la hoja y PlantAI la analiza.',
                style: TextStyle(fontSize: 14, color: Colors.black87)),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => AnalisisFlujo.tomarYAnalizar(context, ImageSource.camera),
          ),
        ),
      ],
    );
  }

  Widget _tituloSeccion(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 10, left: 2),
        child: Text(t, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.black)),
      );

  Widget _tarjetaTema(IconData icono, String titulo, String pregunta) {
    return Material(
      color: Colors.white,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: Colors.grey.shade300),
      ),
      child: InkWell(
        onTap: () => _enviar(pregunta),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(color: const Color(0xFFE8F5E9), borderRadius: BorderRadius.circular(12)),
              child: Icon(icono, color: AppColors.deepGreen, size: 24),
            ),
            Text(titulo,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.bold, height: 1.2)),
          ]),
        ),
      ),
    );
  }

  Widget _filaPregunta(String s, IconData icono) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Material(
          color: Colors.white,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: Colors.grey.shade300),
          ),
          child: InkWell(
            onTap: () => _enviar(s),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
              child: Row(children: [
                Icon(icono, size: 20, color: AppColors.deepGreen),
                const SizedBox(width: 10),
                Expanded(child: Text(s, style: const TextStyle(fontSize: 15, height: 1.3))),
                const Icon(Icons.north_east_rounded, size: 18, color: Colors.black38),
              ]),
            ),
          ),
        ),
      );

  Widget _burbuja(_Mensaje m, {required bool esUltimo}) {
    final ancho = MediaQuery.of(context).size.width * (m.esUsuario ? 0.78 : 0.80);

    if (m.esUsuario) {
      return Align(
        alignment: Alignment.centerRight,
        child: Container(
          constraints: BoxConstraints(maxWidth: ancho),
          margin: const EdgeInsets.only(bottom: 12, left: 40),
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
          decoration: const BoxDecoration(
            color: AppColors.deepGreen,
            borderRadius: BorderRadius.only(
              topLeft: Radius.circular(20),
              topRight: Radius.circular(20),
              bottomLeft: Radius.circular(20),
              bottomRight: Radius.circular(6),
            ),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
            SelectableText(m.texto, style: const TextStyle(fontSize: 16, height: 1.4, color: Colors.white)),
            const SizedBox(height: 3),
            Text(_hora(m.hora), style: const TextStyle(fontSize: 11.5, color: Color(0xFFCDEFB8))),
          ]),
        ),
      );
    }

    final leyendo = identical(_leyendo, m);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Padding(padding: EdgeInsets.only(top: 2), child: _Avatar(size: 32)),
        const SizedBox(width: 8),
        Flexible(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              constraints: BoxConstraints(maxWidth: ancho),
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
              decoration: BoxDecoration(
                color: m.esError ? const Color(0xFFFFF7ED) : Colors.white,
                border: Border.all(color: m.esError ? const Color(0xFFFED7AA) : Colors.grey.shade200),
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(6),
                  topRight: Radius.circular(20),
                  bottomLeft: Radius.circular(20),
                  bottomRight: Radius.circular(20),
                ),
                boxShadow: [
                  BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 8, offset: const Offset(0, 2)),
                ],
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                if (m.esError)
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Icon(Icons.wifi_off_rounded, size: 20, color: Color(0xFFB54708)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(m.texto,
                          style: const TextStyle(fontSize: 15.5, height: 1.4, color: Color(0xFF8D3B00))),
                    ),
                  ])
                else
                  _TextoFormateado(m.texto),
                const SizedBox(height: 4),
                Row(children: [
                  Text(_hora(m.hora), style: const TextStyle(fontSize: 11.5, color: Colors.black45)),
                  const Spacer(),
                  if (m.esError)
                    TextButton.icon(
                      onPressed: _reintentar,
                      style: TextButton.styleFrom(
                        foregroundColor: const Color(0xFFB54708),
                        minimumSize: const Size(48, 40),
                      ),
                      icon: const Icon(Icons.refresh, size: 18),
                      label: const Text('Reintentar'),
                    )
                  else ...[
                    _accion(
                      leyendo ? Icons.stop_circle_outlined : Icons.volume_up_rounded,
                      leyendo ? 'Detener' : 'Escuchar',
                      () => _alternarLectura(m),
                      activo: leyendo,
                    ),
                    _accion(Icons.copy_rounded, 'Copiar', () => _copiar(m)),
                  ],
                ]),
              ]),
            ),
            if (esUltimo && !m.esError && !_enviando && m.sugerencias.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final s in m.sugerencias)
                  ActionChip(
                    avatar: const Icon(Icons.subdirectory_arrow_right_rounded, size: 18, color: AppColors.deepGreen),
                    label: Text(s, style: const TextStyle(fontSize: 14.5, color: AppColors.deepGreen)),
                    backgroundColor: Colors.white,
                    side: const BorderSide(color: AppColors.lightGreen),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                    onPressed: () => _enviar(s),
                  ),
              ]),
            ],
          ]),
        ),
      ]),
    );
  }

  Widget _accion(IconData icono, String texto, VoidCallback onTap, {bool activo = false}) {
    final color = activo ? AppColors.accent : AppColors.deepGreen;
    return TextButton.icon(
      onPressed: onTap,
      style: TextButton.styleFrom(
        foregroundColor: color,
        minimumSize: const Size(44, 40),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        visualDensity: VisualDensity.compact,
      ),
      icon: Icon(icono, size: 19),
      label: Text(texto, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
    );
  }

  Widget _barraEntrada() {
    final hayTexto = _ctrl.text.trim().isNotEmpty;
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 10, offset: const Offset(0, -2))],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (_escuchando)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  const _Pulso(),
                  const SizedBox(width: 8),
                  Text(_ctrl.text.isEmpty ? 'Te escucho... habla ahora' : 'Te escucho... toca ■ para terminar',
                      style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: AppColors.accent)),
                ]),
              ),
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFFF4F7F2),
                    borderRadius: BorderRadius.circular(26),
                    border: Border.all(color: _escuchando ? AppColors.accent : Colors.grey.shade300, width: 1.3),
                  ),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Expanded(
                      child: TextField(
                        controller: _ctrl,
                        minLines: 1,
                        maxLines: 5,
                        textCapitalization: TextCapitalization.sentences,
                        textInputAction: TextInputAction.send,
                        onSubmitted: _enviar,
                        style: const TextStyle(fontSize: 16.5),
                        decoration: const InputDecoration(
                          hintText: 'Escribe tu pregunta...',
                          border: InputBorder.none,
                          contentPadding: EdgeInsets.fromLTRB(18, 14, 8, 14),
                        ),
                      ),
                    ),
                    if (hayTexto && !_escuchando)
                      IconButton(
                        tooltip: 'Dictar',
                        onPressed: _enviando ? null : _alternarVoz,
                        icon: const Icon(Icons.mic_none_rounded, color: AppColors.deepGreen),
                      ),
                  ]),
                ),
              ),
              const SizedBox(width: 8),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
                child: _escuchando
                    ? _botonRedondo(const ValueKey('stop'), Icons.stop_rounded, AppColors.accent, 'Terminar', _alternarVoz)
                    : hayTexto
                        ? _botonRedondo(const ValueKey('send'), Icons.send_rounded, AppColors.primary, 'Enviar',
                            _enviando ? null : () => _enviar(_ctrl.text))
                        : _botonRedondo(const ValueKey('mic'), Icons.mic_rounded, AppColors.deepGreen, 'Hablar',
                            _enviando ? null : _alternarVoz),
              ),
            ]),
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text(
                'Respuestas generadas con IA a partir del registro de SENASA. '
                'Antes de aplicar un producto, lee la etiqueta y consulta a un técnico.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11.5, color: Colors.black54, height: 1.3),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _botonRedondo(Key key, IconData icono, Color color, String tooltip, VoidCallback? onTap) {
    return SizedBox(
      key: key,
      width: 54,
      height: 54,
      child: IconButton(
        tooltip: tooltip,
        onPressed: onTap,
        style: IconButton.styleFrom(
          backgroundColor: color,
          foregroundColor: Colors.white,
          disabledBackgroundColor: Colors.grey.shade300,
          shape: const CircleBorder(),
        ),
        icon: Icon(icono, size: 26),
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  final double size;
  final bool claro;
  const _Avatar({required this.size, this.claro = false});

  @override
  Widget build(BuildContext context) {
    return FotoOriginal(
      child: Container(
        width: size,
        height: size,
        padding: EdgeInsets.all(size * 0.14),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white,
          border: claro ? null : Border.all(color: AppColors.lightGreen.withValues(alpha: 0.6), width: 1.2),
          boxShadow: claro
              ? null
              : [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 4, offset: const Offset(0, 1))],
        ),
        child: Image.asset('assets/images/logo_plantai.png', fit: BoxFit.contain),
      ),
    );
  }
}

class _TextoFormateado extends StatelessWidget {
  final String texto;
  const _TextoFormateado(this.texto);

  static const _base = TextStyle(fontSize: 16, height: 1.45, color: Colors.black87);

  List<InlineSpan> _spans(String linea) {
    final spans = <InlineSpan>[];
    final partes = linea.split('**');
    for (var i = 0; i < partes.length; i++) {
      if (partes[i].isEmpty) continue;
      final resaltado = i.isOdd && i < partes.length - 1;
      spans.add(TextSpan(
        text: partes[i],
        style: resaltado ? const TextStyle(fontWeight: FontWeight.bold, color: AppColors.deepGreen) : null,
      ));
    }
    return spans;
  }

  @override
  Widget build(BuildContext context) {
    final hijos = <Widget>[];
    final vineta = RegExp(r'^\s*[-•]\s+(.*)$');
    final numero = RegExp(r'^\s*(\d+)[.)]\s+(.*)$');
    for (final linea in texto.split('\n')) {
      if (linea.trim().isEmpty) {
        hijos.add(const SizedBox(height: 8));
        continue;
      }
      final v = vineta.firstMatch(linea);
      final n = numero.firstMatch(linea);
      if (v != null || n != null) {
        hijos.add(Padding(
          padding: const EdgeInsets.only(top: 3, bottom: 3),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(
              width: 22,
              child: n != null
                  ? Text('${n.group(1)}.', style: _base.copyWith(fontWeight: FontWeight.bold, color: AppColors.deepGreen))
                  : const Padding(
                      padding: EdgeInsets.only(top: 9),
                      child: Icon(Icons.circle, size: 7, color: AppColors.primary),
                    ),
            ),
            Expanded(child: Text.rich(TextSpan(style: _base, children: _spans(n != null ? n.group(2)! : v!.group(1)!)))),
          ]),
        ));
      } else {
        hijos.add(Text.rich(TextSpan(style: _base, children: _spans(linea))));
      }
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: hijos);
  }
}

class _Escribiendo extends StatefulWidget {
  const _Escribiendo();

  @override
  State<_Escribiendo> createState() => _EscribiendoState();
}

class _EscribiendoState extends State<_Escribiendo> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(children: [
        const _Avatar(size: 32),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: Colors.grey.shade200),
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(6),
              topRight: Radius.circular(20),
              bottomLeft: Radius.circular(20),
              bottomRight: Radius.circular(20),
            ),
          ),
          child: AnimatedBuilder(
            animation: _c,
            builder: (_, _) => Row(mainAxisSize: MainAxisSize.min, children: [
              for (var i = 0; i < 3; i++)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: Opacity(
                    opacity: 0.3 + 0.7 * (((_c.value * 3 - i) % 3) < 1 ? 1 - ((_c.value * 3 - i) % 3) : 0),
                    child: Container(
                      width: 9,
                      height: 9,
                      decoration: const BoxDecoration(color: AppColors.deepGreen, shape: BoxShape.circle),
                    ),
                  ),
                ),
            ]),
          ),
        ),
      ]),
    );
  }
}

class _Pulso extends StatefulWidget {
  const _Pulso();

  @override
  State<_Pulso> createState() => _PulsoState();
}

class _PulsoState extends State<_Pulso> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 800))..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: Tween<double>(begin: 0.35, end: 1).animate(_c),
      child: const Icon(Icons.fiber_manual_record, size: 16, color: AppColors.accent),
    );
  }
}
