import 'recomendacion_service.dart';

String plano(String t) => t
    .toLowerCase()
    .replaceAll('á', 'a')
    .replaceAll('é', 'e')
    .replaceAll('í', 'i')
    .replaceAll('ó', 'o')
    .replaceAll('ú', 'u')
    .replaceAll('ü', 'u')
    .replaceAll('ñ', 'n')
    .replaceAll(RegExp(r'[^a-z0-9 ]'), ' ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

int distancia(String a, String b) {
  if (a == b) return 0;
  if (a.isEmpty) return b.length;
  if (b.isEmpty) return a.length;
  var previa = List<int>.generate(b.length + 1, (i) => i);
  for (var i = 1; i <= a.length; i++) {
    final actual = List<int>.filled(b.length + 1, 0)..[0] = i;
    for (var j = 1; j <= b.length; j++) {
      final costo = a[i - 1] == b[j - 1] ? 0 : 1;
      final v = [previa[j] + 1, actual[j - 1] + 1, previa[j - 1] + costo];
      actual[j] = v.reduce((x, y) => x < y ? x : y);
    }
    previa = actual;
  }
  return previa[b.length];
}

int _tolerancia(String q) => q.length >= 6 ? 2 : (q.length >= 4 ? 1 : 0);

bool coincideNombre(String consulta, String nombre) {
  final q = plano(consulta);
  final n = plano(nombre);
  if (q.isEmpty) return true;
  if (n.contains(q)) return true;
  final tol = _tolerancia(q);
  if (tol == 0) return false;
  for (final t in n.split(' ')) {
    if (distancia(q, t) <= tol) return true;
  }
  final junto = n.replaceAll(' ', '');
  final prefijo = junto.length > q.length ? junto.substring(0, q.length) : junto;
  return distancia(q.replaceAll(' ', ''), prefijo) <= tol;
}

const Map<String, String> notasEspeciales = {
  'pare': 'PARE no es un fungicida registrado para el tizón: es un abono foliar (un nutriente '
      'para la planta). No reemplaza a un fungicida.',
};

class ProductoEncontrado {
  final String nombre;
  final List<ProductoDelCatalogo> usos;
  const ProductoEncontrado(this.nombre, this.usos);
  ProductoRecomendado get producto => usos.first.producto;
}

class ResultadoBusqueda {
  final List<ProductoEncontrado> catalogo;
  final String? nota;
  const ResultadoBusqueda(this.catalogo, this.nota);
  bool get vacio => catalogo.isEmpty;
}

ResultadoBusqueda buscarProductos(String consulta, List<ProductoDelCatalogo> catalogo) {
  final q = plano(consulta);
  final porNombre = <String, List<ProductoDelCatalogo>>{};
  for (final c in catalogo) {
    final p = c.producto;
    final ok = coincideNombre(q, p.nombreComercial) ||
        (q.length >= 4 && plano(p.ingredienteActivo).contains(q));
    if (ok) porNombre.putIfAbsent(p.nombreComercial, () => []).add(c);
  }
  final encontrados = [
    for (final e in porNombre.entries) ProductoEncontrado(e.key, e.value),
  ]..sort((a, b) {
      final pa = plano(a.nombre).startsWith(q) ? 0 : 1;
      final pb = plano(b.nombre).startsWith(q) ? 0 : 1;
      return pa != pb ? pa - pb : a.nombre.compareTo(b.nombre);
    });

  return ResultadoBusqueda(encontrados, notasEspeciales[q]);
}
