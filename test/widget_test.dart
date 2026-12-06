import 'package:flutter_test/flutter_test.dart';
import 'package:plantai/services/registro_actividad.dart';

void main() {
  test('Quita correos, enlaces e identificadores largos', () {
    final t = RegistroActividad.limpiar(
        'Error de ana.perez@gmail.com al subir https://x.supabase.co/foto.jpg uid=Ab3dE6fG9hJ2kL5mN8pQ1rS4tU7');
    expect(t, isNot(contains('@')));
    expect(t, isNot(contains('https')));
    expect(t, isNot(contains('Ab3dE6fG9hJ2kL5mN8pQ1rS4tU7')));
    expect(t, contains('[correo]'));
  });

  test('Recorta los textos muy largos', () {
    expect(RegistroActividad.limpiar('a ' * 500).length, lessThanOrEqualTo(241));
  });
}
