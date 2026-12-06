import 'recomendacion_service.dart';

List<String> pasosAplicacion(ProductoRecomendado p) {
  final pasos = <String>[];
  final nombre = p.nombreComercial;
  if (_tiene(p.dosisCilindro)) {
    pasos
      ..add('Llena un cilindro de 200 litros con agua limpia.')
      ..add('Echa ${p.dosisCilindro} de $nombre y mezcla bien.');
  } else if (_tiene(p.dosisHectarea)) {
    pasos.add('Para una hectárea se usa ${p.dosisHectarea} de $nombre. '
        'Si tu chacra es más pequeña se usa menos: pide en la tienda o a un técnico '
        'que te ayude a calcularlo.');
  } else if (_tiene(p.dosisPorcentaje)) {
    pasos.add('Prepara $nombre al ${p.dosisPorcentaje}. La etiqueta dice cuánto echar '
        'en tu mochila o en tu cilindro.');
  } else {
    pasos.add('No tenemos la dosis de $nombre en el registro: sigue lo que dice la etiqueta del envase.');
  }
  pasos.add('Fumiga con las hojas secas y sin lluvia, mojando bien las hojas por arriba y por abajo.');
  pasos.add(p.periodoCarencia == null
      ? 'Antes de cosechar, revisa en la etiqueta cuántos días hay que esperar desde la última fumigación.'
      : 'Después de la última fumigación, espera ${p.periodoCarencia} días antes de cosechar.');
  pasos.add('Protégete: guantes, mascarilla, lentes y ropa que cubra todo el cuerpo.');
  return pasos;
}

bool _tiene(String? s) => s != null && s.trim().isNotEmpty;

class RevisionTexto {
  final bool valido;
  final String? motivo;
  const RevisionTexto.ok()
      : valido = true,
        motivo = null;
  const RevisionTexto.rechazado(this.motivo) : valido = false;
}

String _plano(String t) => t
    .toLowerCase()
    .replaceAll('á', 'a')
    .replaceAll('é', 'e')
    .replaceAll('í', 'i')
    .replaceAll('ó', 'o')
    .replaceAll('ú', 'u')
    .replaceAll('ñ', 'n');

Set<String> numerosEn(String texto) => {
      for (final m in RegExp(r'\d+(?:[.,]\d+)?').allMatches(texto))
        _numeroNormal(m.group(0)!),
    };

String _numeroNormal(String n) {
  var t = n.replaceAll(',', '.');
  if (t.contains('.')) {
    t = t.replaceAll(RegExp(r'0+$'), '');
    if (t.endsWith('.')) t = t.substring(0, t.length - 1);
  }
  return t;
}

RevisionTexto revisarExplicacion(String texto, ProductoRecomendado p, Iterable<String> catalogo) {
  final t = _plano(texto);
  if (t.trim().isEmpty) return const RevisionTexto.rechazado('texto vacío');

  final propio = _plano(p.nombreComercial);
  for (final otro in catalogo) {
    final o = _plano(otro).trim();
    if (o.isEmpty || o == propio) continue;
    final primera = o.split(RegExp(r'\s+')).first;
    final nombraOtro = t.contains(o) ||
        (primera.length >= 5 && !propio.startsWith(primera) && RegExp('\\b${RegExp.escape(primera)}\\b').hasMatch(t));
    if (nombraOtro) return RevisionTexto.rechazado('nombra otro producto: $otro');
  }

  final permitidos = <String>{
    '1',
    '200',
    ...numerosEn(p.nombreComercial),
    ...numerosEn(p.dosisCilindro ?? ''),
    ...numerosEn(p.dosisHectarea ?? ''),
    ...numerosEn(p.dosisPorcentaje ?? ''),
    if (p.periodoCarencia != null) '${p.periodoCarencia}',
  };
  final extra = numerosEn(texto).difference(permitidos);
  if (extra.isNotEmpty) return RevisionTexto.rechazado('números fuera del registro: ${extra.join(', ')}');

  final dosis = p.dosisCilindro ?? p.dosisHectarea ?? p.dosisPorcentaje;
  if (dosis != null && dosis.trim().isNotEmpty) {
    final enTexto = numerosEn(texto);
    if (!numerosEn(dosis).every(enTexto.contains)) {
      return const RevisionTexto.rechazado('falta la dosis registrada');
    }
  }
  if (p.periodoCarencia != null && !numerosEn(texto).contains('${p.periodoCarencia}')) {
    return const RevisionTexto.rechazado('faltan los días de carencia');
  }
  return const RevisionTexto.ok();
}
