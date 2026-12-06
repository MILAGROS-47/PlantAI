import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../design_system.dart';
import '../services/registro_actividad.dart';
import '../widgets/logotipo.dart';

class RegistroScreen extends StatefulWidget {
  const RegistroScreen({super.key});

  @override
  State<RegistroScreen> createState() => _RegistroScreenState();
}

class _RegistroScreenState extends State<RegistroScreen> {
  List<EventoRegistro>? _eventos;
  bool _soloErrores = false;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    final e = await RegistroActividad.leer();
    if (mounted) setState(() => _eventos = e);
  }

  Future<void> _copiar() async {
    final lista = _visibles;
    await Clipboard.setData(ClipboardData(text: lista.map((e) => e.comoTexto).join('\n')));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Se copiaron ${lista.length} líneas. Puedes pegarlas en un mensaje.')),
    );
  }

  Future<void> _borrar() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Borrar el registro?'),
        content: const Text('Se borrará la lista de actividades guardada en este celular.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Borrar')),
        ],
      ),
    );
    if (ok != true) return;
    await RegistroActividad.borrar();
    await _cargar();
  }

  List<EventoRegistro> get _visibles =>
      (_eventos ?? const []).where((e) => !_soloErrores || e.esError).toList();

  @override
  Widget build(BuildContext context) {
    final lista = _visibles;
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
        actions: [
          IconButton(tooltip: 'Copiar', onPressed: lista.isEmpty ? null : _copiar, icon: const Icon(Icons.copy_rounded)),
          IconButton(tooltip: 'Borrar', onPressed: (_eventos ?? []).isEmpty ? null : _borrar,
              icon: const Icon(Icons.delete_outline_rounded)),
        ],
      ),
      body: _eventos == null
          ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
          : Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Registro de actividad',
                      style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  Text('Últimas ${RegistroActividad.maximo} acciones de la app en este celular, '
                      'sin datos personales. Si algo falla, cópialo y envíalo al equipo de PlantAI.',
                      style: const TextStyle(fontSize: 14, height: 1.35, color: Colors.black87)),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Ver solo errores'),
                    value: _soloErrores,
                    activeTrackColor: AppColors.primary,
                    onChanged: (v) => setState(() => _soloErrores = v),
                  ),
                ]),
              ),
              Expanded(
                child: lista.isEmpty
                    ? const Center(child: Text('No hay actividades registradas.'))
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                        itemCount: lista.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (_, i) {
                          final e = lista[i];
                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(e.esError ? Icons.error_outline : Icons.check_circle_outline,
                                color: e.esError ? AppColors.darkAccent : AppColors.deepGreen),
                            title: Text(e.evento, style: const TextStyle(fontWeight: FontWeight.w600)),
                            subtitle: Text('${e.comoTexto.substring(0, 19)}\n${e.detalle}',
                                style: const TextStyle(fontSize: 13, height: 1.35)),
                            isThreeLine: true,
                          );
                        },
                      ),
              ),
            ]),
    );
  }
}
