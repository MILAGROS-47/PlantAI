import 'package:flutter/material.dart';
import 'package:plantai/design_system.dart';

class Aviso {
  final IconData icono;
  final String titulo;
  final String mensaje;
  final Color color;
  const Aviso({required this.icono, required this.titulo, required this.mensaje, this.color = AppColors.darkAccent});
}

Future<void> mostrarNotificaciones(BuildContext context, {List<Aviso> avisos = const []}) {
  return showModalBottomSheet(
    context: context,
    backgroundColor: Colors.white,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Notificaciones', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            if (avisos.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Row(children: [
                  Icon(Icons.notifications_off_outlined, color: Colors.grey, size: 28),
                  SizedBox(width: 12),
                  Expanded(
                    child: Text('No tienes notificaciones nuevas.\nAquí verás las alertas de helada o lluvia para tu zona.',
                        style: TextStyle(fontSize: 15, color: Colors.black54, height: 1.4)),
                  ),
                ]),
              )
            else
              for (final a in avisos)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(a.icono, color: a.color, size: 30),
                  title: Text(a.titulo, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                  subtitle: Text(a.mensaje, style: const TextStyle(fontSize: 14)),
                ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: TextButton(
                onPressed: () => Navigator.pop(ctx),
                style: TextButton.styleFrom(minimumSize: const Size(48, 48), foregroundColor: AppColors.deepGreen),
                child: const Text('Cerrar', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

Future<void> mostrarInfo(BuildContext context, {required IconData icono, required String titulo, required String texto}) {
  return showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      icon: Icon(icono, color: AppColors.deepGreen, size: 36),
      title: Text(titulo, textAlign: TextAlign.center),
      content: SingleChildScrollView(
        child: Text(texto, style: const TextStyle(fontSize: 15, height: 1.45)),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
          child: const Text('Entendido', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        ),
      ],
    ),
  );
}
