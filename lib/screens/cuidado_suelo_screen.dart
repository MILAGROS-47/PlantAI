import 'package:flutter/material.dart';

import '../design_system.dart';
import '../widgets/logotipo.dart';

class CuidadoSueloScreen extends StatelessWidget {
  const CuidadoSueloScreen({super.key});

  static const _temas = <_Tema>[
    _Tema(
      icono: Icons.science_outlined,
      titulo: 'Conoce tu terreno',
      puntos: [
        'Antes de abonar, haz un análisis de suelo. Así sabrás qué le falta a tu tierra y no gastarás en abonos que no necesita.',
        'Para la muestra, saca un poco de tierra de varios puntos de la chacra, a un palmo de profundidad, y mézclala en un balde limpio.',
        'Llévala a un laboratorio de suelos (universidad, INIA o agencia agraria) y pide que te expliquen el resultado.',
      ],
    ),
    _Tema(
      icono: Icons.autorenew_rounded,
      titulo: 'Rota tus cultivos',
      puntos: [
        'No siembres papa en el mismo terreno año tras año: las enfermedades y plagas se quedan en el suelo.',
        'Alterna con otros cultivos, como habas, arveja, tarwi, maíz, cebada o avena.',
        'Las habas, la arveja y el tarwi ayudan a mejorar la tierra para la siguiente siembra.',
      ],
    ),
    _Tema(
      icono: Icons.compost_outlined,
      titulo: 'Dale materia orgánica',
      puntos: [
        'Incorpora estiércol bien descompuesto (de cuy, oveja o vaca) o compost antes de sembrar.',
        'No uses estiércol fresco: puede quemar la semilla y traer plagas.',
        'Los restos de otros cultivos, picados y enterrados, también alimentan la tierra.',
      ],
    ),
    _Tema(
      icono: Icons.cleaning_services_outlined,
      titulo: 'Limpia la chacra',
      puntos: [
        'Saca las papas que brotan solas de la campaña anterior: guardan la rancha y la pasan al cultivo nuevo.',
        'Retira los restos de plantas enfermas; no los dejes en la chacra ni junto a la nueva siembra.',
        'Siembra semilla sana, de preferencia certificada.',
      ],
    ),
    _Tema(
      icono: Icons.water_outlined,
      titulo: 'Agua y drenaje',
      puntos: [
        'Prepara los surcos para que el agua corra y no se quede empozada: el exceso de agua favorece las enfermedades.',
        'En terrenos con pendiente, haz los surcos atravesados a la pendiente para que la lluvia no se lleve la tierra.',
      ],
    ),
    _Tema(
      icono: Icons.health_and_safety_outlined,
      titulo: 'Usa con cuidado los agroquímicos',
      puntos: [
        'Aplica solo productos registrados en SENASA y en la dosis de la etiqueta. Echar más no protege más y daña el suelo.',
        'No fumigues «por si acaso»: revisa tus plantas y aplica cuando haga falta.',
        'Lava tres veces los envases vacíos, echa esa agua en el cilindro y perfora el envase para que nadie lo vuelva a usar. No lo quemes ni lo tires al río.',
        'No laves la mochila ni los envases en acequias, ríos o manantiales.',
      ],
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF9FBF8),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: const LogotipoPlantAI(),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.black87),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(20, 20, 20, 24 + MediaQuery.of(context).padding.bottom),
        children: [
          const Text('Cuida tu suelo antes de sembrar',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.black)),
          const SizedBox(height: 6),
          const Text('Un suelo sano da plantas más fuertes, que resisten mejor las enfermedades. '
              'Toca cada tema para leerlo.',
              style: TextStyle(fontSize: 16, height: 1.4, color: Colors.black87)),
          const SizedBox(height: 18),
          for (final t in _temas) _TarjetaTema(tema: t),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF7ED),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFFED7AA)),
            ),
            child: const Text(
              'Son recomendaciones generales. Para saber cómo está tu terreno, lo más seguro es un '
              'análisis de suelo y la visita de un técnico de la agencia agraria de tu zona.',
              style: TextStyle(fontSize: 14, height: 1.4, color: Colors.black87),
            ),
          ),
        ],
      ),
    );
  }
}

class _Tema {
  final IconData icono;
  final String titulo;
  final List<String> puntos;
  const _Tema({required this.icono, required this.titulo, required this.puntos});
}

class _TarjetaTema extends StatelessWidget {
  final _Tema tema;
  const _TarjetaTema({required this.tema});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.lightGreen, width: 1.3),
      ),
      clipBehavior: Clip.antiAlias,
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
          leading: Icon(tema.icono, color: AppColors.deepGreen, size: 30),
          title: Text(tema.titulo,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.black)),
          children: [
            for (final p in tema.puntos)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 3),
                    child: Icon(Icons.check_circle, size: 18, color: AppColors.primary),
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: Text(p, style: const TextStyle(fontSize: 16, height: 1.45, color: Colors.black87))),
                ]),
              ),
          ],
        ),
      ),
    );
  }
}
