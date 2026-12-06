import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class Tema {
  static const _clave = 'tema_oscuro';
  static const _claveLetra = 'letra_grande';

  static final ValueNotifier<bool> letraGrande = ValueNotifier<bool>(false);
  static const double aumentoLetra = 1.2;

  static final ValueNotifier<bool> oscuro = ValueNotifier<bool>(false);

  static Future<void> cargar() async {
    try {
      final sp = await SharedPreferences.getInstance();
      oscuro.value = sp.getBool(_clave) ?? false;
      letraGrande.value = sp.getBool(_claveLetra) ?? false;
    } catch (e) {
      debugPrint('TEMA: no se pudo leer la preferencia -> $e');
    }
  }

  static Future<void> cambiar(bool valor) async {
    oscuro.value = valor;
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setBool(_clave, valor);
    } catch (e) {
      debugPrint('TEMA: no se pudo guardar la preferencia -> $e');
    }
  }

  static Future<void> cambiarLetra(bool valor) async {
    letraGrande.value = valor;
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setBool(_claveLetra, valor);
    } catch (e) {
      debugPrint('TEMA: no se pudo guardar el tamaño de letra -> $e');
    }
  }

  static const double _lr = 0.2126, _lg = 0.7152, _lb = 0.0722;

  static const ColorFilter filtroOscuro = ColorFilter.matrix(<double>[
    1 - 2 * _lr, -2 * _lg, -2 * _lb, 0, 255,
    -2 * _lr, 1 - 2 * _lg, -2 * _lb, 0, 255,
    -2 * _lr, -2 * _lg, 1 - 2 * _lb, 0, 255,
    0, 0, 0, 1, 0,
  ]);

  static const ColorFilter sinFiltro = ColorFilter.matrix(<double>[
    1, 0, 0, 0, 0,
    0, 1, 0, 0, 0,
    0, 0, 1, 0, 0,
    0, 0, 0, 1, 0,
  ]);

  static Widget envolver(BuildContext context, Widget? child) {
    return ValueListenableBuilder<bool>(
      valueListenable: letraGrande,
      builder: (ctx, grande, hijo) {
        final mq = MediaQuery.of(ctx);
        final escala = grande
            ? TextScaler.linear(mq.textScaler.scale(1) * aumentoLetra)
            : mq.textScaler;
        return MediaQuery(data: mq.copyWith(textScaler: escala), child: hijo!);
      },
      child: ValueListenableBuilder<bool>(
        valueListenable: oscuro,
        builder: (_, activo, hijo) => ColorFiltered(
          colorFilter: activo ? filtroOscuro : sinFiltro,
          child: hijo,
        ),
        child: child,
      ),
    );
  }
}

class FotoOriginal extends StatelessWidget {
  final Widget child;
  const FotoOriginal({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: Tema.oscuro,
      builder: (_, activo, hijo) => activo
          ? ColorFiltered(colorFilter: Tema.filtroOscuro, child: hijo)
          : hijo!,
      child: child,
    );
  }
}
