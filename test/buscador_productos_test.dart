import 'package:flutter_test/flutter_test.dart';
import 'package:plantai/services/buscador_productos.dart';
import 'package:plantai/services/recomendacion_service.dart';

ProductoDelCatalogo _c(String nombre, String ia, String clase) => ProductoDelCatalogo(
      clase: clase,
      enfermedad: clase,
      producto: ProductoRecomendado(nombreComercial: nombre, numeroRegistro: 'X', ingredienteActivo: ia),
    );

void main() {
  final catalogo = [
    _c('EMPLODY 540 SC', 'Fluazinam', 'tizon_tardio'),
    _c('CURTINE V', 'Cimoxanilo, mancozeb', 'tizon_tardio'),
    _c('PROPAMOR 72.2 SL', 'Propamocarb', 'tizon_tardio'),
    _c('LUNA TRANQUILITY', 'Fluopyram, pirimetanil', 'tizon_temprano'),
    _c('PROMESS', 'Propamocarb clorhidrato', 'tizon_tardio'),
    _c('PROMESS', 'Propamocarb clorhidrato', 'tizon_temprano'),
  ];

  List<String> nombres(String q) => buscarProductos(q, catalogo).catalogo.map((e) => e.nombre).toList();

  test('Encuentra nombres escritos con errores (Tablas 19 y 20)', () {
    expect(nombres('Emplodi'), contains('EMPLODY 540 SC'));
    expect(nombres('Curtine'), contains('CURTINE V'));
    expect(nombres('propamor'), contains('PROPAMOR 72.2 SL'));
    expect(nombres('Luna'), contains('LUNA TRANQUILITY'));
  });

  test('Busca también por ingrediente activo', () {
    expect(nombres('mancozeb'), contains('CURTINE V'));
  });

  test('Un producto registrado para dos enfermedades sale una sola vez', () {
    final r = buscarProductos('promess', catalogo).catalogo;
    expect(r.length, 1);
    expect(r.first.usos.length, 2);
  });

  test('Pare no es un fungicida: sin resultados y con aviso', () {
    final r = buscarProductos('Pare', catalogo);
    expect(r.catalogo, isEmpty);
    expect(r.nota, isNotNull);
  });

  test('Sin texto muestra todos los productos', () {
    expect(buscarProductos('', catalogo).catalogo.length, 5);
  });
}
