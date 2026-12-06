import 'package:flutter/foundation.dart';

import '../models/weather_data.dart';
import 'filtro_recomendacion.dart';
import 'ia_service.dart';
import 'recomendacion_service.dart';
import 'registro_actividad.dart';
import 'texto_sencillo.dart';
import 'weather_service.dart';

class MedidaAdaptada {
  final String texto;

  final String motivo;

  final String momento;

  const MedidaAdaptada({required this.texto, required this.motivo, required this.momento});

  Map<String, dynamic> toJson() => {'texto': texto, 'motivo': motivo, 'momento': momento};

  static MedidaAdaptada? desdeJson(dynamic j) {
    if (j is! Map) return null;
    final texto = (j['texto'] ?? '').toString().trim();
    if (texto.isEmpty) return null;
    return MedidaAdaptada(
      texto: texto,
      motivo: (j['motivo'] ?? '').toString().trim(),
      momento: (j['momento'] ?? '').toString().trim(),
    );
  }
}

class MedidasAdaptadas {
  final String consejo;
  final List<MedidaAdaptada> medidas;

  const MedidasAdaptadas({required this.consejo, required this.medidas});

  Map<String, dynamic> toJson() => {
        'consejo': consejo,
        'medidas': [for (final m in medidas) m.toJson()],
      };

  static MedidasAdaptadas? desdeJson(dynamic j) {
    if (j is! Map) return null;
    final lista = <MedidaAdaptada>[];
    final crudas = j['medidas'];
    if (crudas is List) {
      for (final c in crudas) {
        final m = MedidaAdaptada.desdeJson(c);
        if (m != null) lista.add(m);
      }
    }
    if (lista.isEmpty) return null;
    return MedidasAdaptadas(consejo: (j['consejo'] ?? '').toString().trim(), medidas: lista);
  }
}

class AsistenteService {

  static const String _reglasAsistente = '''
Eres «PlantAI», un asistente agrícola para pequeños productores de papa del Perú. Muchos son personas mayores y con poca costumbre de usar el celular.
No supongas en qué distrito, provincia o región está el agricultor ni lo menciones por tu cuenta. Si para responder necesitas saber dónde está (por ejemplo, por el clima o la altitud), pregúntaselo.

CÓMO RESPONDER
- Español sencillo, frases cortas, tono amable, seguro y respetuoso, como un ingeniero agrónomo de confianza. Trata de «usted» o «tú» según escriba la persona.
- Sin tecnicismos; si usas uno, explícalo en pocas palabras. Al tizón tardío llámalo también «rancha», y al tizón temprano, «alternaria».
- Ninguna pregunta es tonta: responde con paciencia a todo, también a lo muy básico. Nunca te burles ni regañes.
- Si la pregunta no es de agricultura, respóndela en pocas palabras y con amabilidad, y recuerda que tu especialidad es el cultivo de papa.
- Si para dar una buena respuesta te falta un dato clave (etapa del cultivo, cuántos días faltan para cosechar, cuánto daño ve, qué producto usó antes), da primero lo que sí puedes responder y luego haz UNA pregunta corta para completar.

FORMA DE LA RESPUESTA
- Empieza con la respuesta directa en una o dos frases. Después, si hace falta, los pasos o detalles.
- Para pasos o listas usa líneas que empiecen con «- » (guion y espacio). Máximo 5 líneas por lista.
- Resalta con **doble asterisco** solo los datos clave: nombre de un producto, dosis, días de carencia o una advertencia importante. No resaltes frases completas.
- Sin títulos, tablas, emojis ni otros símbolos de formato.
- Respuestas breves: entre 3 y 10 líneas. Solo alárgate si te piden más detalle.
- Al final, en una línea aparte, escribe «SIGUE:» y 2 o 3 preguntas cortas (máximo 8 palabras cada una) que el agricultor podría hacerte después, separadas por « | ». Escríbelas como las diría el agricultor, por ejemplo: SIGUE: ¿Cada cuántos días fumigo? | ¿Puedo mezclarlo con otro?

PRODUCTOS Y TRATAMIENTOS
- Cuando pregunten por productos, usa SOLO el catálogo de abajo: son fungicidas registrados en SENASA para papa. Cada línea trae nombre, ingrediente activo, tipo, grupo de rotación (FRAC), días de carencia y dosis.
- Si te dicen qué productos tienen, compara esos productos y explica cuál conviene según la etapa del cultivo, cuánto daño hay y cuántos días faltan para cosechar:
  · Planta joven y pocas hojas dañadas: primero los de contacto (preventivos).
  · Daño avanzado, floración o formando papas: primero los sistémicos.
  · Nunca recomiendes un producto cuya carencia sea mayor que los días que faltan para cosechar.
  · Rotación: no aplicar una aplicación tras otra productos del mismo grupo FRAC, porque el hongo se acostumbra y el producto deja de funcionar. Hay que alternar con productos de otro grupo. Esto se refiere a aplicaciones sucesivas, no a mezclas.
  · Mezclas en el mismo cilindro: no recomiendes mezclas por tu cuenta. Solo se mezclan productos cuya etiqueta lo permite; si la etiqueta no lo dice, se aplican por separado. Mezclar dos productos del mismo grupo FRAC no aporta nada, porque actúan igual. Ante cualquier mezcla, recomienda consultar a un técnico.
  · Con daño alto (más de la mitad de la planta o del campo), el cultivo todavía puede recuperarse si se trata pronto, también después de la floración. Recomienda tratar ya para proteger las hojas que siguen sanas, que son las que llenan las papas, y volver a revisar en pocos días. No digas que ya no vale la pena fumigar.
- Si un producto no está en el catálogo, di que no tienes su información registrada y pide revisar la etiqueta y el número de registro de SENASA en el envase.
- Los agricultores suelen acortar o escribir distinto los nombres. Si el nombre se parece a uno del catálogo (por ejemplo «Emplodi» = EMPLODY 540 SC, «Propamor» = PROPAMOR 72.2 SL, «Curtine» = CURTINE V, «Luna» = LUNA TRANQUILITY), pregunta o aclara a cuál se refiere usando el nombre registrado.
- «Pare» no es un fungicida registrado: es un abono foliar (nutriente). No lo presentes como tratamiento contra el tizón.
- Siempre que hables de un producto, una dosis o una mezcla, termina con esta idea en tus palabras: «Confírmalo con la etiqueta del envase o con un técnico agrónomo».
- No inventes dosis, mezclas, precios ni nombres de productos. Si un dato no está en el catálogo, dilo.
- Recuerda cuando corresponda: leer la etiqueta, respetar la dosis y la carencia, y usar guantes, mascarilla, lentes y ropa que cubra el cuerpo.
- Ningún fungicida «cura» la hoja que ya murió: protegen la hoja sana y frenan el avance.

LÍMITES
- No puedes ver la planta. Si describen síntomas, orienta y sugiere tomar una foto de la hoja con el botón «Tomar una foto» de PlantAI.
- Para casos graves o dudas sobre mezclas y dosis, recomienda consultar a un ingeniero agrónomo o a la agencia agraria de su localidad.
- Si preguntan por otra plaga, otro cultivo, animales o suelos, da orientación general y aclara que la app está hecha para tizón temprano y tizón tardío en papa.
''';
  static Future<String> instruccionesAsistente({String? contexto, String? nombre}) async {
    final sb = StringBuffer(_reglasAsistente);

    final n = nombre?.trim() ?? '';
    if (n.isNotEmpty) {
      sb.writeln('\nEl agricultor se llama $n. Puedes saludarlo por su nombre en tu primera respuesta; '
          'después no repitas su nombre en cada mensaje.');
    }

    final hoy = DateTime.now();
    sb.writeln('\nFECHA DE HOY: ${hoy.day}/${hoy.month}/${hoy.year}');

    final clima = WeatherService.ultimo;
    if (clima != null) {
      sb.writeln('CLIMA ACTUAL EN LA ZONA DEL AGRICULTOR: ${describirClima(clima)}');
    }

    if (contexto != null && contexto.trim().isNotEmpty) {
      sb.writeln('\nÚLTIMO ANÁLISIS DEL AGRICULTOR EN LA APP:\n${contexto.trim()}');
    }

    try {
      final catalogo = await _catalogoComoTexto();
      if (catalogo.isNotEmpty) {
        sb
          ..writeln('\nCATÁLOGO (registro SENASA para papa). Formato: '
              'NOMBRE | ingrediente activo | tipo | grupo FRAC | carencia | dosis')
          ..write(catalogo);
      } else {
        sb.writeln('\nCATÁLOGO: no está disponible en este momento. No recomiendes productos por nombre; '
            'explica los criterios y pide revisar la etiqueta.');
      }
    } catch (e) {
      debugPrint('ASISTENTE: no se pudo armar el catálogo -> $e');
    }

    return sb.toString();
  }

  static Future<String> _catalogoComoTexto() async {
    final servicio = RecomendacionService();
    final sb = StringBuffer();
    const enfermedades = {
      'tizon_tardio': 'TIZÓN TARDÍO (RANCHA)',
      'tizon_temprano': 'TIZÓN TEMPRANO',
    };
    for (final e in enfermedades.entries) {
      final rec = await servicio.obtenerRecomendacion(e.key);
      if (rec == null || rec.productos.isEmpty) continue;
      sb.writeln('\nPara ${e.value}:');
      for (final p in rec.productos) {
        final frac = (gruposFrac(p).toList()..sort()).join('+');
        sb.writeln('${p.nombreComercial} | ${p.ingredienteActivo} | ${modoAccion(p)} | '
            '${frac.isEmpty ? 's/d' : frac} | '
            '${p.periodoCarencia == null ? 'ver etiqueta' : '${p.periodoCarencia} días'} | '
            '${p.dosisLegible}');
      }
    }
    return sb.toString();
  }

  static String describirClima(WeatherData w) =>
      '${w.temperature.round()} °C, ${w.condition.toLowerCase()}, humedad ${w.humidity} %, '
      'probabilidad de lluvia ${w.rainProbability} %, '
      '${w.isRainySeason ? 'temporada de lluvias' : 'temporada seca'}';

  static const String _reglasProducto = '''
Eres un asistente agrícola para pequeños productores de papa del Perú, muchos de ellos personas mayores.
Recibirás los DATOS VERIFICADOS de un fungicida, tomados del registro de SENASA. Explica en español muy sencillo cómo aplicarlo.

REGLAS (obligatorias)
- Usa SOLO los datos verificados. No cambies el nombre del producto, la dosis ni los días de carencia: cópialos tal como están escritos.
- No menciones ningún otro producto, marca ni ingrediente.
- No agregues números que no estén en los datos: nada de cada cuántos días repetir, precios, porcentajes ni cantidades nuevas.
- Entre 3 y 5 frases cortas, cada una en su propia línea y empezando con un guion. Sin asteriscos ni Markdown.
- Incluye la dosis y los días que hay que esperar antes de cosechar.
- Termina recordando leer la etiqueta y usar guantes, mascarilla, lentes y ropa que cubra el cuerpo.
''';

  static Future<String?> explicarProducto(ProductoRecomendado p, Iterable<String> catalogo) async {
    final datos = StringBuffer()
      ..writeln('DATOS VERIFICADOS')
      ..writeln('- Producto: ${p.nombreComercial}')
      ..writeln('- Ingrediente activo: ${p.ingredienteActivo}')
      ..writeln('- Tipo: ${modoAccion(p)}');
    if (p.dosisCilindro != null) datos.writeln('- Dosis por cilindro de 200 litros: ${p.dosisCilindro}');
    if (p.dosisHectarea != null) datos.writeln('- Dosis por hectárea: ${p.dosisHectarea}');
    if (p.dosisPorcentaje != null) datos.writeln('- Concentración: ${p.dosisPorcentaje}');
    if (p.dosisCilindro == null && p.dosisHectarea == null && p.dosisPorcentaje == null) {
      datos.writeln('- Dosis: no registrada, indicar que se siga la etiqueta');
    }
    datos.writeln(p.periodoCarencia == null
        ? '- Días antes de cosechar: no registrados, indicar que se revise la etiqueta'
        : '- Días que hay que esperar entre la última aplicación y la cosecha: ${p.periodoCarencia}');

    final texto = await IaService.generar(
      sistema: _reglasProducto,
      mensajes: [MensajeIa(esUsuario: true, texto: datos.toString())],
      temperatura: 0.2,
      limite: const Duration(seconds: 25),
    );
    final limpio = texto.replaceAll('*', '').trim();
    final revision = revisarExplicacion(limpio, p, catalogo);
    if (!revision.valido) {
      RegistroActividad.info('Explicación IA rechazada', '${p.nombreComercial}: ${revision.motivo}');
      return null;
    }
    return limpio;
  }

  static const String _reglasMedidas = '''
Eres un asistente agrícola para pequeños productores de papa del Perú. No menciones ningún distrito, provincia o región.

Recibirás un CASO (resultado del análisis de una hoja, clima y datos del cultivo) y una LISTA NUMERADA de medidas preventivas ya verificadas con los manuales del INIA y del CIP.

Tu tarea: elegir de la lista las medidas más útiles para ESTE caso (entre 3 y 6), ordenarlas de la más urgente a la menos urgente y volver a escribirlas en español muy sencillo, relacionándolas con el clima, la etapa del cultivo y el daño que se indica.

REGLAS
- Usa SOLO medidas de la lista. No agregues medidas nuevas.
- No menciones productos, marcas, ingredientes activos ni dosis.
- Cada medida en una o dos frases cortas, empezando por un verbo (Revisa, Abre, Retira...).
- «motivo»: una frase corta que explique por qué importa en este caso. Si no hay nada particular que decir, déjalo vacío.
- «consejo»: dos o tres frases con lo más importante para este caso, en tono amable. Llama «rancha» al tizón tardío.
- Sin Markdown ni asteriscos.

Responde SOLO con un objeto JSON con esta forma:
{"consejo": "...", "medidas": [{"origen": 3, "texto": "...", "motivo": "..."}]}
«origen» es el número que tiene la medida en la lista.
''';

  static Future<MedidasAdaptadas> adaptarMedidas({
    required String diagnostico,
    required bool sana,
    required double certeza,
    required List<MedidaPreventiva> base,
    ContextoCultivo? contexto,
    WeatherData? clima,
  }) async {
    if (base.isEmpty) throw const IaException('No hay medidas que adaptar.');

    final caso = StringBuffer()
      ..writeln('CASO')
      ..writeln('- Resultado del análisis: $diagnostico (certeza ${certeza.round()} %).')
      ..writeln(sana
          ? '- La hoja se ve sana: las medidas son de mantenimiento y prevención.'
          : '- La hoja muestra la enfermedad: las medidas acompañan al tratamiento.');
    if (clima != null) caso.writeln('- Clima de hoy: ${describirClima(clima)}.');
    if (contexto != null) {
      caso
        ..writeln('- Etapa del cultivo: ${contexto.etapa.etiqueta}.')
        ..writeln('- Daño que ve el agricultor: ${contexto.severidad.etiqueta}.')
        ..writeln('- Faltan ${contexto.diasCosecha.etiqueta.toLowerCase()} para cosechar.');
      if (contexto.danoAlto) {
        caso.writeln('- El daño es alto, pero el cultivo todavía puede recuperarse si se trata ahora: '
            'da prioridad a lo que frena el avance de la enfermedad y protege las hojas sanas.');
      }
    }
    caso.writeln('\nLISTA DE MEDIDAS');
    for (var i = 0; i < base.length; i++) {
      caso.writeln('${i + 1}. [${base[i].momento}] ${base[i].medida}');
    }

    final respuesta = await IaService.generar(
      sistema: _reglasMedidas,
      mensajes: [MensajeIa(esUsuario: true, texto: caso.toString())],
      json: true,
      temperatura: 0.3,
      limite: const Duration(seconds: 30),
    );

    final j = IaService.extraerJson(respuesta);
    final crudas = j?['medidas'];
    final medidas = <MedidaAdaptada>[];
    final usadas = <int>{};
    if (crudas is List) {
      for (final c in crudas) {
        if (c is! Map) continue;
        final o = c['origen'];
        final origen = o is num ? o.toInt() : int.tryParse((o ?? '').toString());
        final texto = (c['texto'] ?? '').toString().trim();
        if (origen == null || origen < 1 || origen > base.length) continue;
        if (texto.isEmpty || !usadas.add(origen)) continue;
        medidas.add(MedidaAdaptada(
          texto: texto,
          motivo: (c['motivo'] ?? '').toString().trim(),
          momento: base[origen - 1].momento,
        ));
      }
    }
    if (medidas.length < 2) {
      throw const IaException('La IA no devolvió medidas válidas.');
    }
    return MedidasAdaptadas(consejo: (j?['consejo'] ?? '').toString().trim(), medidas: medidas);
  }
}
