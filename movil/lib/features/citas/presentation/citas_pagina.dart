import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/tema/app_tema.dart';
import '../../../core/widgets/fondo_mindmetrics.dart';
import '../../actividades/presentation/actividades_pagina.dart'
    show etiquetaDia;
import '../../animo/domain/registro_animo.dart' show fechaLocal;
import '../../auth/compartido/presentation/fondo_auth.dart';
import '../data/citas_repositorio.dart';
import 'citas_vista_modelo.dart';

String _hora(DateTime d) {
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '$h:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'a. m.' : 'p. m.'}';
}

String _cuando(DateTime d) =>
    '${etiquetaDia(fechaLocal(d), fechaLocal(DateTime.now()))}, ${_hora(d)}';

/// RF-21: mis citas (ruta `Rutas.citas`).
class CitasPagina extends ConsumerStatefulWidget {
  const CitasPagina({super.key});

  @override
  ConsumerState<CitasPagina> createState() => _CitasPaginaState();
}

class _CitasPaginaState extends ConsumerState<CitasPagina> {
  // Se crea en initState y no con `late final _vm = …..cargar()`: cargar()
  // avisa a los oyentes al instante, y el oyente leía `_vm` mientras se
  // estaba creando → se volvía a crear sin fin (congelaba la app / ANR).
  late final CitasVistaModelo _vm;

  @override
  void initState() {
    super.initState();
    _vm = CitasVistaModelo(ref.read(citasRepositorioProvider));
    _vm.addListener(_mostrarAviso);
    _vm.cargarCitas();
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

  Future<void> _agendar() async {
    final agendada = await Navigator.of(
      context,
    ).push<bool>(MaterialPageRoute(builder: (_) => const AgendarCitaPagina()));
    if (agendada == true) await _vm.cargarCitas();
  }

  Future<void> _confirmarCancelar(Cita c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Cancelar la cita?'),
        content: Text('${c.psicologo}\n${_cuando(c.inicio)}'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('No'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColores.destructivo,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Sí, cancelar'),
          ),
        ],
      ),
    );
    if (ok == true) await _vm.cancelar(c);
  }

  Widget _tarjeta(Cita c) => Card(
    child: ListTile(
      leading: Icon(
        c.modalidad == 'virtual'
            ? Icons.videocam_outlined
            : Icons.location_on_outlined,
        color: c.activa ? AppColores.primario : AppColores.sobreAtenuado,
      ),
      title: Text(c.psicologo),
      subtitle: Text(
        [
          _cuando(c.inicio),
          c.modalidad == 'virtual' ? 'Virtual' : 'Presencial',
          if (!c.activa) c.estado[0].toUpperCase() + c.estado.substring(1),
        ].join(' · '),
      ),
      trailing: c.cancelable
          ? IconButton(
              tooltip: 'Cancelar cita',
              icon: const Icon(Icons.event_busy_outlined),
              onPressed: () => _confirmarCancelar(c),
            )
          : null,
    ),
  );

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _vm,
      builder: (context, _) => FondoMindMetrics(
        contenido: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Center(child: IconoCircular(Icons.support_agent_rounded)),
            const SizedBox(height: 16),
            const TituloTarjeta('Citas con psicólogo'),
            const SizedBox(height: 16),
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
                        onPressed: _vm.cargarCitas,
                        child: const Text('Reintentar'),
                      ),
                    ],
                  ),
                ),
              )
            else ...[
              if (_vm.proximas.isEmpty)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(AppMedidas.relleno),
                    child: Text(
                      'No tienes citas próximas.\nHablar con un profesional es una forma de cuidarte.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                )
              else ...[
                const Text(
                  'Próximas',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                for (final c in _vm.proximas) _tarjeta(c),
              ],
              if (_vm.historial.isNotEmpty) ...[
                const SizedBox(height: 12),
                const Text(
                  'Historial',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                for (final c in _vm.historial) _tarjeta(c),
              ],
            ],
            const SizedBox(height: 12),
            const Text(
              'Si estás en peligro o en crisis, no esperes la cita: llama a la línea 106 o al 123.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13),
            ),
          ],
        ),
        pie: BotonConLogo(
          texto: 'Agendar cita',
          onPressed: _vm.cargando ? null : _agendar,
        ),
      ),
    );
  }
}

/// RF-21: elegir profesional, modalidad, día y hora.
class AgendarCitaPagina extends ConsumerStatefulWidget {
  const AgendarCitaPagina({super.key});

  @override
  ConsumerState<AgendarCitaPagina> createState() => _AgendarCitaPaginaState();
}

class _AgendarCitaPaginaState extends ConsumerState<AgendarCitaPagina> {
  // Se crea en initState y no con `late final _vm = …..cargar()`: cargar()
  // avisa a los oyentes al instante, y el oyente leía `_vm` mientras se
  // estaba creando → se volvía a crear sin fin (congelaba la app / ANR).
  late final CitasVistaModelo _vm;

  @override
  void initState() {
    super.initState();
    _vm = CitasVistaModelo(ref.read(citasRepositorioProvider));
    _vm.addListener(_mostrarAviso);
    _vm.cargarPsicologos();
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

  Future<void> _agendar() async {
    final ok = await _vm.agendar();
    if (ok && mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _vm,
      builder: (context, _) {
        final p = _vm.psicologo;
        return FondoMindMetrics(
          contenido: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const TituloTarjeta('Agendar cita'),
              const SizedBox(height: 12),
              if (_vm.cargando)
                const Center(child: CircularProgressIndicator())
              else if (_vm.error != null)
                Text(_vm.error!, textAlign: TextAlign.center)
              else ...[
                const Text(
                  '1. Elige el profesional',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                for (final ps in _vm.psicologos)
                  Card(
                    color: ps.id == p?.id ? AppColores.acento : null,
                    child: ListTile(
                      title: Text(ps.nombre),
                      subtitle: Text(
                        [
                          ps.especialidad,
                          if (ps.descripcion != null) ps.descripcion!,
                        ].join('\n'),
                      ),
                      isThreeLine: ps.descripcion != null,
                      trailing: ps.id == p?.id
                          ? const Icon(
                              Icons.check_circle,
                              color: AppColores.primario,
                            )
                          : null,
                      onTap: () => _vm.elegirPsicologo(ps),
                    ),
                  ),
                if (p != null) ...[
                  const SizedBox(height: 12),
                  const Text(
                    '2. Modalidad',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final m in p.modalidades)
                        ChoiceChip(
                          label: Text(
                            m == 'virtual' ? 'Virtual' : 'Presencial',
                          ),
                          selected: _vm.modalidad == m,
                          onSelected: (_) => _vm.elegirModalidad(m),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    '3. Día y hora',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  if (_vm.cargandoHorarios)
                    const Padding(
                      padding: EdgeInsets.all(12),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (_vm.dias.isEmpty)
                    const Text(
                      'No hay horarios libres en las próximas 2 semanas.',
                    )
                  else ...[
                    SizedBox(
                      height: 48,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          for (final d in _vm.dias)
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: ChoiceChip(
                                label: Text(
                                  etiquetaDia(d, fechaLocal(DateTime.now())),
                                ),
                                selected: _vm.diaElegido == d,
                                onSelected: (_) => _vm.elegirDia(d),
                              ),
                            ),
                        ],
                      ),
                    ),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final h in _vm.horasDelDia)
                          ChoiceChip(
                            label: Text(_hora(h)),
                            selected: _vm.horaElegida == h,
                            onSelected: (_) => _vm.elegirHora(h),
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 12),
                  TextField(
                    maxLength: CitasVistaModelo.maxMotivo,
                    maxLines: 3,
                    onChanged: _vm.cambiarMotivo,
                    decoration: const InputDecoration(
                      labelText: 'Motivo (opcional)',
                      hintText: 'Cuéntale brevemente qué te gustaría hablar',
                    ),
                  ),
                ],
              ],
            ],
          ),
          pie: BotonConLogo(
            texto: 'Confirmar cita',
            cargando: _vm.agendando,
            onPressed: _vm.puedeAgendar ? _agendar : null,
          ),
        );
      },
    );
  }
}
