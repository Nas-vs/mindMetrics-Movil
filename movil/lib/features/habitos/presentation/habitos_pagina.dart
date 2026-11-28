import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/tema/app_tema.dart';
import '../../../core/widgets/fondo_mindmetrics.dart';
import '../../actividades/presentation/actividades_pagina.dart'
    show etiquetaDia;
import '../../animo/domain/registro_animo.dart' show fechaLocal;
import '../data/habitos_repositorio.dart';
import 'habitos_vista_modelo.dart';

/// RF-13: registro diario de hábitos (ruta `Rutas.habitos`).
class HabitosPagina extends ConsumerStatefulWidget {
  const HabitosPagina({super.key});

  @override
  ConsumerState<HabitosPagina> createState() => _HabitosPaginaState();
}

class _HabitosPaginaState extends ConsumerState<HabitosPagina> {
  // Se crea en initState y no con `late final _vm = …..cargar()`: cargar()
  // avisa a los oyentes al instante, y el oyente leía `_vm` mientras se
  // estaba creando → se volvía a crear sin fin (congelaba la app / ANR).
  late final HabitosVistaModelo _vm;

  @override
  void initState() {
    super.initState();
    _vm = HabitosVistaModelo(ref.read(habitosRepositorioProvider));
    _vm.addListener(_mostrarAviso);
    _vm.cargar();
  }

  @override
  void dispose() {
    _vm.dispose();
    super.dispose();
  }

  void _mostrarAviso() {
    final aviso = _vm.aviso;
    if (aviso == null || !mounted) return;
    _vm.limpiarAviso();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(aviso)));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _vm,
      builder: (context, _) => FondoMindMetrics(
        contenido: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Center(child: IconoCircular(Icons.task_alt_rounded)),
            const SizedBox(height: 16),
            const TituloTarjeta('Mis hábitos'),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  tooltip: 'Día anterior',
                  onPressed: _vm.puedeIrAtras ? () => _vm.cambiarDia(-1) : null,
                  icon: const Icon(Icons.chevron_left),
                ),
                Text(
                  etiquetaDia(_vm.fecha, fechaLocal(DateTime.now())),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                IconButton(
                  tooltip: 'Día siguiente',
                  onPressed: _vm.esHoy ? null : () => _vm.cambiarDia(1),
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
            if (_vm.cargando)
              const Padding(
                padding: EdgeInsets.only(top: 60),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_vm.error != null)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(AppMedidas.relleno),
                  child: Column(
                    children: [
                      Text(_vm.error!, textAlign: TextAlign.center),
                      TextButton(
                        onPressed: _vm.cargar,
                        child: const Text('Reintentar'),
                      ),
                    ],
                  ),
                ),
              )
            else
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    children: [
                      Text(
                        '${_vm.completados} de ${_vm.habitos.length} completados',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 8),
                      LinearProgressIndicator(
                        value: _vm.progreso,
                        minHeight: 8,
                      ),
                      const SizedBox(height: 8),
                      for (final h in _vm.habitos)
                        CheckboxListTile(
                          value: h.completado,
                          onChanged: (_) => _vm.alternar(h),
                          secondary: Icon(
                            h.iconoMaterial,
                            color: AppColores.primario,
                          ),
                          title: Text(h.nombre),
                          controlAffinity: ListTileControlAffinity.trailing,
                        ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
