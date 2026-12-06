import 'package:flutter_test/flutter_test.dart';
import 'package:plantai/services/filtro_recomendacion.dart';
import 'package:plantai/services/recomendacion_service.dart';

ProductoRecomendado _p(String nombre, String ia, int pc, {int orden = 1, bool zona = false}) =>
    ProductoRecomendado(
      nombreComercial: nombre,
      numeroRegistro: 'X',
      ingredienteActivo: ia,
      periodoCarencia: pc,
      orden: orden,
      mencionadoEnZona: zona,
    );

void main() {
  final tardio = [
    _p('ARADO', 'Clorotalonil, dimetomorf', 14, orden: 1, zona: true),
    _p('MOXAN MZ WP', 'Cimoxanilo, mancozeb', 8, orden: 2, zona: true),
    _p('CURTINE V', 'Cimoxanilo, mancozeb', 15, orden: 3, zona: true),
    _p('PROMESS', 'Propamocarb clorhidrato', 21, orden: 4, zona: true),
    _p('ANTRACOL 70% PM', 'Propineb', 7, orden: 7, zona: true),
    _p('INFINITO 688 SC', 'Fluopicolide, propamocarb clorhidrato', 7, orden: 8, zona: true),
  ];

  test('Excluye los productos con carencia mayor a los días que faltan', () {
    final r = filtrarProductos(
      tardio,
      const ContextoCultivo(
        diasCosecha: DiasCosecha.de7a15,
        etapa: EtapaCultivo.tuberizacion,
        severidad: SeveridadObservada.moderada,
      ),
    );
    final nombres = r.productos.map((f) => f.producto.nombreComercial).toSet();
    expect(nombres, {'ANTRACOL 70% PM', 'INFINITO 688 SC'});
    expect(r.excluidosPorCarencia.length, 4);
    for (final f in r.productos) {
      expect(f.producto.periodoCarencia! <= 7, isTrue);
    }
  });

  test('A menos de 7 días de la cosecha no recomienda nada', () {
    final r = filtrarProductos(
      tardio,
      const ContextoCultivo(
        diasCosecha: DiasCosecha.menos7,
        etapa: EtapaCultivo.tuberizacion,
        severidad: SeveridadObservada.alta,
      ),
    );
    expect(r.productos, isEmpty);
  });

  test('Ataque leve en planta joven: primero los preventivos de contacto', () {
    final r = filtrarProductos(
      tardio,
      const ContextoCultivo(
        diasCosecha: DiasCosecha.mas30,
        etapa: EtapaCultivo.crecimiento,
        severidad: SeveridadObservada.leve,
      ),
    );
    expect(r.productos.first.producto.nombreComercial, 'ANTRACOL 70% PM');
    expect(esSoloContacto(r.productos.first.producto), isTrue);
  });

  test('Ataque fuerte: primero los sistémicos', () {
    final r = filtrarProductos(
      tardio,
      const ContextoCultivo(
        diasCosecha: DiasCosecha.mas30,
        etapa: EtapaCultivo.floracion,
        severidad: SeveridadObservada.alta,
      ),
    );
    expect(esSoloContacto(r.productos.first.producto), isFalse);
  });

  test('Rotación: baja al final los del mismo grupo FRAC que el último producto', () {
    final r = filtrarProductos(
      tardio,
      const ContextoCultivo(
        diasCosecha: DiasCosecha.mas30,
        etapa: EtapaCultivo.floracion,
        severidad: SeveridadObservada.alta,
        ultimoProducto: 'PROMESS',
      ),
    );
    final ultimos = r.productos.where((f) => f.mismoGrupoQueAnterior).map((f) => f.producto.nombreComercial);
    expect(ultimos.toSet(), {'PROMESS', 'INFINITO 688 SC'});
    expect(r.productos.last.mismoGrupoQueAnterior, isTrue);
  });

  test('Nunca devuelve más de 10 productos', () {
    final muchos = List.generate(15, (i) => _p('P$i', 'Mancozeb', 7, orden: i));
    final r = filtrarProductos(
      muchos,
      const ContextoCultivo(
        diasCosecha: DiasCosecha.mas30,
        etapa: EtapaCultivo.crecimiento,
        severidad: SeveridadObservada.leve,
      ),
    );
    expect(r.productos.length, maxProductos);
  });
}
