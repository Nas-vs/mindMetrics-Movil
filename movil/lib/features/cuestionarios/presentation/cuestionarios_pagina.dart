import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/router/rutas.dart';
import '../../../core/tema/app_tema.dart';
import '../../../core/widgets/fondo_mindmetrics.dart';
import '../data/cuestionarios_repositorio.dart';

/// RF-20 + avatar fase 6 (ruta `Rutas.cuestionarios`):
/// - Resultado del motor con su mensaje y acciones según el nivel.
/// - Evaluación inicial: con la mascota (voz) o con el formulario clásico.
/// - Encuesta diaria del día.
/// - Historial de niveles.
class CuestionariosPagina extends ConsumerStatefulWidget {
  const CuestionariosPagina({super.key});

  @override
  ConsumerState<CuestionariosPagina> createState() =>
      _CuestionariosPaginaState();
}

class _CuestionariosPaginaState extends ConsumerState<CuestionariosPagina> {
  EstadoCuestionarios? _estado;
  String? _error;
  bool _cargando = true;
  Timer? _sondeo;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    _sondeo?.cancel();
    super.dispose();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = _estado == null;
      _error = null;
    });
    try {
      final e = await ref.read(cuestionariosRepositorioProvider).estado();
      if (!mounted) return;
      setState(() => _estado = e);
      // Mientras el motor calcula, se vuelve a preguntar cada 5 s (máx. 1 min).
      _sondeo?.cancel();
      if (e.calculando) {
        var veces = 0;
        _sondeo = Timer.periodic(const Duration(seconds: 5), (t) async {
          veces++;
          if (veces > 12 || !mounted) {
            t.cancel();
            return;
          }
          try {
            final n = await ref.read(cuestionariosRepositorioProvider).estado();
            if (!mounted) return;
            setState(() => _estado = n);
            if (!n.calculando) t.cancel();
          } catch (_) {
            /* se intenta en el siguiente */
          }
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'No pudimos cargar tus cuestionarios. Revisa tu conexión.',
        );
      }
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _abrir(String ruta, {Object? extra}) async {
    await context.push(ruta, extra: extra);
    if (mounted) await _cargar();
  }

  void _volver() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(Rutas.inicio);
    }
  }

  @override
  Widget build(BuildContext context) {
    final e = _estado;
    return FondoMindMetrics(
      alVolver: _volver,
      contenido: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Center(child: IconoCircular(Icons.insights_rounded)),
          const SizedBox(height: 16),
          const TituloTarjeta('Mi bienestar'),
          const SizedBox(height: 16),
          if (_cargando)
            const Center(child: CircularProgressIndicator())
          else if (_error != null)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(AppMedidas.relleno),
                child: Column(
                  children: [
                    Text(_error!, textAlign: TextAlign.center),
                    TextButton(
                      onPressed: _cargar,
                      child: const Text('Reintentar'),
                    ),
                  ],
                ),
              ),
            )
          else if (e != null) ...[
            _Resultado(estado: e, alAgendar: () => _abrir(Rutas.citas)),
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(AppMedidas.relleno),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Evaluación inicial',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    if (e.hizoEvaluacionInicial)
                      Text(
                        e.canalEvaluacionInicial == 'voz'
                            ? '✅ La respondiste conversando con la mascota.'
                            : '✅ La respondiste con el formulario.',
                      )
                    else ...[
                      const Text(
                        'Todavía no la haces. Elige cómo prefieres responder:',
                      ),
                      const SizedBox(height: 8),
                      FilledButton.icon(
                        onPressed: () => _abrir(Rutas.avatar),
                        icon: const Icon(Icons.record_voice_over_outlined),
                        label: const Text('Conversar con la mascota'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => _abrir(Rutas.formularioInicial),
                        icon: const Icon(Icons.assignment_outlined),
                        label: const Text('Responder el formulario'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            Card(
              child: ListTile(
                leading: const Icon(
                  Icons.today_rounded,
                  color: AppColores.primario,
                ),
                title: const Text('Encuesta de hoy'),
                subtitle: Text(
                  e.encuestaHoy == null
                      ? 'Sueño, trabajo, pantallas y estrés del día (1 minuto)'
                      : 'Ya la respondiste. Toca para editarla.',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _abrir(Rutas.encuestaDiaria, extra: e.encuestaHoy),
              ),
            ),
            if (e.historial.length > 1) ...[
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(AppMedidas.relleno),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'Historial',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 8),
                      _Historial(puntos: e.historial),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

Color colorNivel(int nivel) => switch (nivel) {
  1 => const Color(0xFF15803D),
  2 => const Color(0xFF4D7C0F),
  3 => const Color(0xFFB45309),
  4 => const Color(0xFFC2410C),
  _ => const Color(0xFFB91C1C),
};

class _Resultado extends StatelessWidget {
  const _Resultado({required this.estado, required this.alAgendar});

  final EstadoCuestionarios estado;
  final VoidCallback alAgendar;

  static const _lineas = [
    // Las mismas del guion de la mascota (crisis.lineas)
    ('Línea 106 · Cali', '106', '24 horas, todos los días'),
    ('Línea 192 opción 4 · Ministerio de Salud', '192', 'Nacional, gratuita'),
    ('Emergencias', '123', '24 horas'),
  ];

  Future<void> _llamar(BuildContext context, String numero) async {
    final ok = await launchUrl(Uri(scheme: 'tel', path: numero))
        .catchError((_) => false);
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Marca el $numero desde tu teléfono.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final n = estado.nivelActual;
    if (n == null) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(AppMedidas.relleno),
          child: Column(
            children: [
              if (estado.calculando) ...[
                const CircularProgressIndicator(),
                const SizedBox(height: 12),
                const Text(
                  'Estamos calculando tu resultado…',
                  textAlign: TextAlign.center,
                ),
              ] else
                const Text(
                  'Responde la evaluación inicial para ver tu resultado.',
                  textAlign: TextAlign.center,
                ),
            ],
          ),
        ),
      );
    }
    final color = colorNivel(n.nivel);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppMedidas.relleno),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: color,
                  child: Text(
                    '${n.nivel}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    n.titulo,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: color,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(n.mensaje),
            const SizedBox(height: 6),
            Text(
              'Nivel ${n.nivel} de 5 · ${n.origen == 'encuesta_diaria' ? 'con tus registros diarios' : 'con tu evaluación inicial'}'
              '${estado.calculando ? ' · actualizando…' : ''}',
              style: const TextStyle(
                fontSize: 12,
                color: AppColores.sobreAtenuado,
              ),
            ),
            if (n.sugerirCita) ...[
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: alAgendar,
                icon: const Icon(Icons.support_agent_rounded),
                label: const Text('Agendar cita con psicólogo'),
              ),
            ],
            if (n.mostrarLineasAyuda) ...[
              const SizedBox(height: 12),
              const Text(
                'Líneas de ayuda',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              for (final (nombre, numero, horario) in _lineas)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(
                    Icons.call_outlined,
                    color: AppColores.destructivo,
                  ),
                  title: Text(nombre),
                  subtitle: Text(horario),
                  trailing: TextButton(
                    onPressed: () => _llamar(context, numero),
                    child: Text('Llamar $numero'),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Barras del 1 al 5 de los últimos niveles (de más viejo a más nuevo).
class _Historial extends StatelessWidget {
  const _Historial({required this.puntos});
  final List<PuntoHistorial> puntos;

  @override
  Widget build(BuildContext context) {
    final orden = puntos.reversed.take(14).toList();
    return SizedBox(
      height: 90,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final p in orden)
            Expanded(
              child: Semantics(
                label:
                    'Nivel ${p.nivel} el ${p.calculadoEn.day}/${p.calculadoEn.month}',
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Container(
                        height: 14.0 * p.nivel,
                        decoration: BoxDecoration(
                          color: colorNivel(p.nivel),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${p.calculadoEn.day}',
                        style: const TextStyle(fontSize: 10),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
