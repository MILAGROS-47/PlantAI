import 'package:flutter_test/flutter_test.dart';
import 'package:plantai/services/recomendacion_service.dart';
import 'package:plantai/services/texto_sencillo.dart';

void main() {
  final curtine = ProductoRecomendado(
    nombreComercial: 'CURTINE V',
    numeroRegistro: 'PQUA N 0-SENASA',
    ingredienteActivo: 'Cimoxanilo, mancozeb',
    dosisCilindro: '500 g',
    periodoCarencia: 15,
  );
  const catalogo = ['CURTINE V', 'ARADO', 'MOXAN MZ WP', 'EMPLODY 540 SC'];

  test('Los pasos fijos llevan la dosis y la carencia del catálogo', () {
    final pasos = pasosAplicacion(curtine).join(' ');
    expect(pasos, contains('500 g de CURTINE V'));
    expect(pasos, contains('espera 15 días'));
    expect(pasos, contains('200 litros'));
  });

  test('Acepta una explicación que respeta el catálogo', () {
    const t = '- Llena tu cilindro de 200 litros con agua.\n'
        '- Echa 500 g de Curtine V y mezcla.\n'
        '- Después espera 15 días para cosechar.\n'
        '- Lee la etiqueta y usa guantes.';
    expect(revisarExplicacion(t, curtine, catalogo).valido, isTrue);
  });

  test('Rechaza una dosis distinta', () {
    const t = '- Echa 600 g de Curtine V en el cilindro de 200 litros.\n- Espera 15 días.';
    expect(revisarExplicacion(t, curtine, catalogo).valido, isFalse);
  });

  test('Rechaza números nuevos, como cada cuántos días repetir', () {
    const t = '- Echa 500 g en 200 litros.\n- Repite cada 7 días.\n- Espera 15 días antes de cosechar.';
    expect(revisarExplicacion(t, curtine, catalogo).valido, isFalse);
  });

  test('Rechaza si nombra otro producto del catálogo', () {
    const t = '- Echa 500 g en 200 litros.\n- Si no hay, usa Arado.\n- Espera 15 días.';
    expect(revisarExplicacion(t, curtine, catalogo).valido, isFalse);
  });

  test('Rechaza si falta la carencia', () {
    const t = '- Echa 500 g de Curtine V en el cilindro de 200 litros.';
    expect(revisarExplicacion(t, curtine, catalogo).valido, isFalse);
  });

  test('Acepta la coma decimal igual que el punto', () {
    final p = ProductoRecomendado(
      nombreComercial: 'PROMESS',
      numeroRegistro: 'X',
      ingredienteActivo: 'Propamocarb',
      dosisHectarea: '1.5 L',
      periodoCarencia: 21,
    );
    const t = '- Para una hectárea usa 1,5 L de Promess.\n- Espera 21 días antes de cosechar.';
    expect(revisarExplicacion(t, p, const ['PROMESS']).valido, isTrue);
  });
}
