import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:tflite_flutter/tflite_flutter.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';

class FotoRgb {
  final int ancho;
  final int alto;
  final Uint8List rgb;
  const FotoRgb(this.ancho, this.alto, this.rgb);
}

class FotoPreparada {
  final FotoRgb foto;
  final Float32List paraEnfermedad;
  final Float32List paraPortero;
  const FotoPreparada(this.foto, this.paraEnfermedad, this.paraPortero);
}

const int ladoModelo = 224;

FotoPreparada prepararFoto(Uint8List bytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) throw Exception('No se pudo leer la imagen.');
  final im = img.bakeOrientation(decoded);

  final w = im.width, h = im.height;
  final maximo = im.maxChannelValue.toDouble();
  final factor = maximo <= 0 ? 1.0 : 255.0 / maximo;
  final rgb = Uint8List(w * h * 3);
  var i = 0;
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final p = im.getPixel(x, y);
      rgb[i++] = _aByte(p.r * factor);
      rgb[i++] = _aByte(p.g * factor);
      rgb[i++] = _aByte(p.b * factor);
    }
  }
  final foto = FotoRgb(w, h, rgb);

  final lado = w < h ? w : h;
  return FotoPreparada(
    foto,
    reducirRegion(foto, 0, 0, w, h),
    reducirRegion(foto, (w - lado) ~/ 2, (h - lado) ~/ 2, lado, lado),
  );
}

int _aByte(num v) {
  final r = v.round();
  if (r < 0) return 0;
  if (r > 255) return 255;
  return r;
}

class _Pesos {
  final Int32List inicio;
  final Int32List cuenta;
  final Int32List desde;
  final Float64List valores;
  const _Pesos(this.inicio, this.cuenta, this.desde, this.valores);
}

_Pesos _pesosEje(int origen, int salida) {
  final escala = origen / salida;
  final soporte = escala < 1.0 ? 1.0 : escala;
  final inicio = Int32List(salida);
  final cuenta = Int32List(salida);
  final desde = Int32List(salida);
  final valores = <double>[];
  for (var k = 0; k < salida; k++) {
    final centro = (k + 0.5) * escala;
    var lo = (centro - soporte).floor();
    if (lo < 0) lo = 0;
    var hi = (centro + soporte).floor() + 1;
    if (hi > origen) hi = origen;
    if (hi <= lo) {
      if (lo > origen - 1) lo = origen - 1;
      hi = lo + 1;
    }
    final primero = valores.length;
    var suma = 0.0;
    for (var j = lo; j < hi; j++) {
      var peso = 1.0 - ((j + 0.5 - centro) / soporte).abs();
      if (peso < 0) peso = 0;
      valores.add(peso);
      suma += peso;
    }
    for (var j = primero; j < valores.length; j++) {
      valores[j] = suma > 0 ? valores[j] / suma : 1.0 / (hi - lo);
    }
    inicio[k] = lo;
    cuenta[k] = hi - lo;
    desde[k] = primero;
  }
  return _Pesos(inicio, cuenta, desde, Float64List.fromList(valores));
}

Float32List reducirRegion(FotoRgb f, int rx, int ry, int rw, int rh) {
  const lado = ladoModelo;
  final px = _pesosEje(rw, lado);
  final py = _pesosEje(rh, lado);
  final src = f.rgb;
  final paso = f.ancho * 3;

  final tmp = Float32List(rh * lado * 3);
  var o = 0;
  for (var y = 0; y < rh; y++) {
    final fila = (ry + y) * paso + rx * 3;
    for (var k = 0; k < lado; k++) {
      final n = px.cuenta[k];
      final base = px.desde[k];
      var s = fila + px.inicio[k] * 3;
      var r = 0.0, g = 0.0, b = 0.0;
      for (var t = 0; t < n; t++) {
        final peso = px.valores[base + t];
        r += src[s] * peso;
        g += src[s + 1] * peso;
        b += src[s + 2] * peso;
        s += 3;
      }
      tmp[o++] = r;
      tmp[o++] = g;
      tmp[o++] = b;
    }
  }

  final salida = Float32List(lado * lado * 3);
  const pasoTmp = lado * 3;
  for (var k = 0; k < lado; k++) {
    final n = py.cuenta[k];
    final base = py.desde[k];
    for (var x = 0; x < lado; x++) {
      var s = py.inicio[k] * pasoTmp + x * 3;
      var r = 0.0, g = 0.0, b = 0.0;
      for (var t = 0; t < n; t++) {
        final peso = py.valores[base + t];
        r += tmp[s] * peso;
        g += tmp[s + 1] * peso;
        b += tmp[s + 2] * peso;
        s += pasoTmp;
      }
      final d = (k * lado + x) * 3;
      salida[d] = r / 255.0;
      salida[d + 1] = g / 255.0;
      salida[d + 2] = b / 255.0;
    }
  }
  return salida;
}

class ClassifierService {
  Interpreter? _interpreter;
  bool _isNCHW = false;

  Interpreter? _portero;
  bool _porteroNCHW = false;
  int _iCultivo = 0;

  static const double umbralCultivo = 0.35;

  static const String claseNoPapa = 'no_papa';

  static List<String> labels = const ['papa_sana', 'tizon_tardio', 'tizon_temprano'];

  static const double confidenceThreshold = 0.70;

  Future<void> loadModel() async {
    _interpreter = await Interpreter.fromAsset('assets/model/plantai.tflite');

    final shape = _interpreter!.getInputTensor(0).shape;
    _isNCHW = shape.length == 4 && shape[1] == 3;

    try {
      final txt = await rootBundle.loadString('assets/model/labels.txt');
      final leidas = txt.split(RegExp(r'\r?\n')).map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
      if (leidas.isNotEmpty) labels = leidas;
    } catch (e) {
      debugPrint('MODELO: no se pudo leer labels.txt, se usan las 3 clases por defecto -> $e');
    }

    final salidas = _interpreter!.getOutputTensor(0).shape.last;
    if (salidas != labels.length) {
      throw StateError('El modelo tiene $salidas clases pero labels.txt tiene ${labels.length}. '
          'Reemplaza los dos archivos juntos.');
    }
    debugPrint('MODELO: ${labels.length} clases -> $labels');

    await _cargarPortero();
  }

  Future<void> _cargarPortero() async {
    try {
      final p = await Interpreter.fromAsset('assets/model/portero.tflite');
      final forma = p.getInputTensor(0).shape;
      _porteroNCHW = forma.length == 4 && forma[1] == 3;

      var etiquetas = const ['cultivo', 'no_cultivo'];
      try {
        final txt = await rootBundle.loadString('assets/model/portero_labels.txt');
        final leidas = txt.split(RegExp(r'\r?\n')).map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
        if (leidas.isNotEmpty) etiquetas = leidas;
      } catch (_) {}

      final salidas = p.getOutputTensor(0).shape.last;
      final i = etiquetas.indexOf('cultivo');
      if (salidas != etiquetas.length || i < 0) {
        p.close();
        throw StateError('portero.tflite tiene $salidas salidas y portero_labels.txt dice $etiquetas');
      }
      _iCultivo = i;
      _portero = p;
      debugPrint('PORTERO: cargado -> $etiquetas (umbral $umbralCultivo)');
    } catch (e) {
      _portero = null;
      debugPrint('PORTERO: no se pudo cargar, se analiza sin filtro de entrada -> $e');
    }
  }

  double? _probCultivo(Float32List entradaPortero) {
    final p = _portero;
    if (p == null) return null;
    final entrada = _aEntrada(entradaPortero, nchw: _porteroNCHW);
    final salida = List.filled(2, 0.0).reshape([1, 2]);
    p.run(entrada, salida);
    return ((salida[0] as List).cast<double>())[_iCultivo];
  }

  static bool get detectaNoPapa => labels.contains(claseNoPapa);

  Future<Map<String, dynamic>> classify(XFile file) async {
    if (_interpreter == null) {
      await loadModel();
    }

    final bytes = await file.readAsBytes();
    final prep = await compute(prepararFoto, bytes);
    final original = prep.foto;

    final pCultivo = _probCultivo(prep.paraPortero);
    final rechazadaPorPortero = pCultivo != null && pCultivo < umbralCultivo;
    if (pCultivo != null) {
      debugPrint('PORTERO: cultivo ${(pCultivo * 100).toStringAsFixed(1)} % -> '
          '${rechazadaPorPortero ? "RECHAZADA" : "aceptada"}');
    }

    var probs = _correr(prep.paraEnfermedad);
    var porRecorte = false;

    final iNo = labels.indexOf(claseNoPapa);
    if (iNo >= 0 && _indiceMax(probs) == iNo) {
      List<double>? mejor;
      for (final r in _recortes(original)) {
        final p = _correr(reducirRegion(original, r[0], r[1], r[2], r[3]));
        if (_indiceMax(p) != iNo && p[_indiceMax(p)] >= umbralRecorte &&
            (mejor == null || p[iNo] < mejor[iNo])) {
          mejor = p;
        }
      }
      if (mejor != null) {
        probs = mejor;
        porRecorte = true;
        debugPrint('MODELO: foto completa = no_papa, pero un recorte muestra papa -> se usa el recorte');
      }
    }

    final maxIndex = _indiceMax(probs);
    final maxProb = probs[maxIndex];

    var dudaPorRecortes = false;
    if (!porRecorte && labels[maxIndex] != claseNoPapa) {
      for (final r in _recortes(original)) {
        final p = _correr(reducirRegion(original, r[0], r[1], r[2], r[3]));
        final k = _indiceMax(p);
        if (k != maxIndex &&
            labels[k] != claseNoPapa &&
            labels[k] != claseSana &&
            p[k] >= umbralDesacuerdo) {
          dudaPorRecortes = true;
          debugPrint('MODELO: foto completa = ${labels[maxIndex]}, pero una parte muestra '
              '${labels[k]} (${(p[k] * 100).toStringAsFixed(0)} %) -> resultado dudoso');
          break;
        }
      }
    }

    return {
      'disease': labels[maxIndex],
      'displayName': displayName(labels[maxIndex]),
      'confidence': (maxProb * 100).toStringAsFixed(2),
      'score': maxProb,
      'isReliable': maxProb >= confidenceThreshold && !dudaPorRecortes,
      'dudaPorRecortes': dudaPorRecortes,
      'noEsPapa': rechazadaPorPortero || labels[maxIndex] == claseNoPapa,
      'rechazadaPorPortero': rechazadaPorPortero,
      'pCultivo': pCultivo,
      'porRecorte': porRecorte,
      'all': {
        for (var i = 0; i < labels.length; i++) labels[i]: probs[i],
      },
    };
  }

  static const double umbralRecorte = 0.60;

  static const double umbralDesacuerdo = 0.85;

  static const String claseSana = 'papa_sana';

  List<double> _correr(Float32List entrada) {
    final input = _aEntrada(entrada, nchw: _isNCHW);
    final output = List.filled(labels.length, 0.0).reshape([1, labels.length]);
    _interpreter!.run(input, output);
    return (output[0] as List).cast<double>();
  }

  static int _indiceMax(List<double> p) {
    var m = 0;
    for (var i = 1; i < p.length; i++) {
      if (p[i] > p[m]) m = i;
    }
    return m;
  }

  List<List<int>> _recortes(FotoRgb o) {
    List<int> corte(double fx, double fy, double fr) {
      final w = (o.ancho * fr).round(), h = (o.alto * fr).round();
      return [((o.ancho - w) * fx).round(), ((o.alto - h) * fy).round(), w, h];
    }
    return [
      corte(0.5, 0.5, 0.60),
      corte(0, 0, 0.55), corte(1, 0, 0.55),
      corte(0, 1, 0.55), corte(1, 1, 0.55),
    ];
  }

  Object _aEntrada(Float32List v, {required bool nchw}) {
    const n = ladoModelo;
    if (nchw) {
      return [
        List.generate(3, (c) {
          return List.generate(n, (y) {
            return List.generate(n, (x) => v[(y * n + x) * 3 + c].toDouble());
          });
        })
      ];
    }
    return [
      List.generate(n, (y) {
        return List.generate(n, (x) {
          final i = (y * n + x) * 3;
          return [v[i].toDouble(), v[i + 1].toDouble(), v[i + 2].toDouble()];
        });
      })
    ];
  }

  static String displayName(String label) => switch (label) {
    'papa_sana' => 'Planta sana',
    'tizon_temprano' => 'Tizón temprano (alternaria)',
    'tizon_tardio' => 'Tizón tardío (rancha)',
    claseNoPapa => 'No es una planta de papa',
    _ => label,
  };

  static String? nombreLocal(String? clase) => switch (clase) {
    'tizon_tardio' => 'rancha o hielo',
    'tizon_temprano' => 'alternaria',
    _ => null,
  };

  void dispose() {
    _interpreter?.close();
    _interpreter = null;
    _portero?.close();
    _portero = null;
  }
}