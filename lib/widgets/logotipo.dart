import 'package:flutter/material.dart';

class LogotipoPlantAI extends StatelessWidget {
  final double height;
  const LogotipoPlantAI({super.key, this.height = 30});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'PlantAI',
      image: true,
      child: Image.asset(
        'assets/images/logotipo_plantai.png',
        height: height,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
      ),
    );
  }
}

class LogotipoEnTarjeta extends StatelessWidget {
  final double height;
  const LogotipoEnTarjeta({super.key, this.height = 44});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 12, offset: Offset(0, 4))],
      ),
      child: LogotipoPlantAI(height: height),
    );
  }
}
