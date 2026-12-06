import 'recomendacion_service.dart';

enum DiasCosecha {
  menos7('Menos de 7 días', 0),
  de7a15('7 a 15 días', 7),
  de15a30('15 a 30 días', 15),
  mas30('Más de 30 días', 30);

  final String etiqueta;

  final int diasMinimos;
  const DiasCosecha(this.etiqueta, this.diasMinimos);
}

enum EtapaCultivo {
  emergencia('Recién brotó'),
  crecimiento('Crecimiento'),
  floracion('Floración'),
  tuberizacion('Formando papas');

  final String etiqueta;
  const EtapaCultivo(this.etiqueta);

  bool get esTemprana => this == EtapaCultivo.emergencia || this == EtapaCultivo.crecimiento;
}

enum SeveridadObservada {
  leve('Pocas hojas'),
  moderada('Varias plantas'),
  alta('Más de la mitad');

  final String etiqueta;
  const SeveridadObservada(this.etiqueta);
}

class ContextoCultivo {
  final DiasCosecha diasCosecha;
  final EtapaCultivo etapa;
  final SeveridadObservada severidad;

  final String? ultimoProducto;

  const ContextoCultivo({
    required this.diasCosecha,
    required this.etapa,
    required this.severidad,
    this.ultimoProducto,
  });

  bool get danoAlto => severidad == SeveridadObservada.alta;

  bool get danoAltoTardio => danoAlto && !etapa.esTemprana;
}

const Map<String, String> _fracPorIngrediente = {
  'azoxistrobina': '11',
  'trifloxistrobina': '11',
  'piraclostrobina': '11',
  'famoxadona': '11',
  'fenamidona': '11',
  'fluoxastrobina': '11',
  'difenoconazol': '3',
  'tebuconazol': '3',
  'procloraz': '3',
  'miclobutanil': '3',
  'protioconazol': '3',
  'mefentrifluconazol': '3',
  'triadimenol': '3',
  'fluopyram': '7',
  'boscalid': '7',
  'fluxapiroxad': '7',
  'pidiflumetofen': '7',
  'carboxin': '7',
  'pirimetanil': '9',
  'ciprodinil': '9',
  'fludioxonil': '12',
  'carbendazim': '1',
  'tiofanato': '1',
  'metalaxil': '4',
  'benalaxil': '4',
  'propamocarb': '28',
  'cimoxanilo': '27',
  'dimetomorf': '40',
  'mandipropamid': '40',
  'iprovalicarb': '40',
  'flumorf': '40',
  'fluopicolide': '43',
  'ciazofamida': '21',
  'ametoctradina': '45',
  'oxatiapiprolina': '49',
  'fluoxapiprolina': '49',
  'zoxamida': '22',
  'etaboxam': '22',
  'fluazinam': '29',
  'fosetil': 'P07',
  'mancozeb': 'M03',
  'propineb': 'M03',
  'metiram': 'M03',
  'tiram': 'M03',
  'clorotalonil': 'M05',
  'captan': 'M04',
  'folpet': 'M04',
  'cobre': 'M01',
  'cupros': 'M01',
  'caldo bordel': 'M01',
  'trichoderma': 'BM02',
  'pythium': 'BM02',
  'arbol del te': 'BM01',
};

String _normalizar(String s) => s
    .toLowerCase()
    .replaceAll('á', 'a')
    .replaceAll('é', 'e')
    .replaceAll('í', 'i')
    .replaceAll('ó', 'o')
    .replaceAll('ú', 'u');

Set<String> gruposFrac(ProductoRecomendado p) {
  final ia = _normalizar(p.ingredienteActivo);
  return {
    for (final e in _fracPorIngrediente.entries)
      if (ia.contains(e.key)) e.value,
  };
}

bool _esDeContacto(String grupo) => grupo.startsWith('M') || grupo.startsWith('BM');

bool esSoloContacto(ProductoRecomendado p) {
  final g = gruposFrac(p);
  return g.isNotEmpty && g.every(_esDeContacto);
}

String modoAccion(ProductoRecomendado p) {
  final g = gruposFrac(p);
  if (g.isEmpty) return 'Consulta la etiqueta';
  if (esSoloContacto(p)) return 'Preventivo (de contacto)';
  if (g.any(_esDeContacto)) return 'Sistémico + contacto';
  return 'Sistémico';
}

class ProductoFiltrado {
  final ProductoRecomendado producto;

  final List<String> motivos;

  final bool mismoGrupoQueAnterior;

  ProductoFiltrado(this.producto, this.motivos, {this.mismoGrupoQueAnterior = false});
}

class ResultadoFiltro {
  final List<ProductoFiltrado> productos;

  final List<ProductoRecomendado> excluidosPorCarencia;

  ResultadoFiltro(this.productos, this.excluidosPorCarencia);
}

const int maxProductos = 10;

ResultadoFiltro filtrarProductos(List<ProductoRecomendado> catalogo, ContextoCultivo ctx) {
  final dias = ctx.diasCosecha.diasMinimos;

  final excluidos = <ProductoRecomendado>[];
  final aptos = <ProductoRecomendado>[];
  for (final p in catalogo) {
    final pc = p.periodoCarencia;
    if (pc != null && pc > dias) {
      excluidos.add(p);
    } else {
      aptos.add(p);
    }
  }

  Set<String> gruposAnterior = {};
  if (ctx.ultimoProducto != null) {
    for (final p in catalogo) {
      if (p.nombreComercial == ctx.ultimoProducto) {
        gruposAnterior = gruposFrac(p).where((g) => !_esDeContacto(g)).toSet();
        break;
      }
    }
  }

  final preferirContacto = ctx.severidad == SeveridadObservada.leve && ctx.etapa.esTemprana;
  final preferirSistemico = ctx.severidad == SeveridadObservada.alta || !ctx.etapa.esTemprana;

  int puntaje(ProductoRecomendado p) {
    var s = 0;
    final contacto = esSoloContacto(p);
    if (preferirContacto && contacto) s += 20;
    if (preferirSistemico && !contacto) s += 20;
    if (p.mencionadoEnZona) s += 5;
    return s;
  }

  bool repiteGrupo(ProductoRecomendado p) =>
      gruposAnterior.isNotEmpty && gruposFrac(p).intersection(gruposAnterior).isNotEmpty;

  aptos.sort((a, b) {
    final ra = repiteGrupo(a) ? 1 : 0;
    final rb = repiteGrupo(b) ? 1 : 0;
    if (ra != rb) return ra.compareTo(rb);
    final pa = puntaje(a), pb = puntaje(b);
    if (pa != pb) return pb.compareTo(pa);
    return (a.orden ?? 999).compareTo(b.orden ?? 999);
  });

  final lista = aptos.take(maxProductos).map((p) {
    final motivos = <String>[];
    if (p.periodoCarencia != null) {
      motivos.add('Carencia de ${p.periodoCarencia} días: puedes cosechar a tiempo');
    }
    final contacto = esSoloContacto(p);

    if (preferirContacto && contacto) {
      motivos.add('De contacto: protege la hoja sana si cubres bien toda la planta');
    }
    if (preferirSistemico && !contacto) {
      motivos.add('Sistémico: entra a la planta y protege también las hojas nuevas');
    }
    final repite = repiteGrupo(p);
    if (repite) motivos.add('Mismo tipo que el último producto: mejor cambia para evitar resistencia');
    return ProductoFiltrado(p, motivos, mismoGrupoQueAnterior: repite);
  }).toList();

  return ResultadoFiltro(lista, excluidos);
}
