import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../domain/juego.dart';
import '../../domain/memoria_juego.dart';
import '../../domain/pensar_distinto.dart';
import '../../domain/respiracion.dart';
import '../../domain/tension_relajacion.dart';

/// Lo que cada juego le avisa a la pantalla común de RF-15.
///
/// [completo] = el usuario llegó al final (no lo cortó con "Terminar").
typedef AlTerminarJuego = void Function(
  Map<String, Object> detalle,
  bool completo,
);

/// Devuelve la mecánica del juego o null si el juego todavía no tiene una
/// propia (se usa la vista genérica de RF-15).
Widget? mecanicaPara(
  Juego juego, {
  required bool pausado,
  required AlTerminarJuego alTerminar,
}) => switch (juego.id) {
  'memoria_emociones' => MemoriaEmocionesMecanica(alTerminar: alTerminar),
  'respiracion_sostenida' => RespiracionMecanica(
    pausado: pausado,
    alTerminar: alTerminar,
  ),
  'tension_respiracion' => TensionRelajacionMecanica(
    pausado: pausado,
    alTerminar: alTerminar,
  ),
  'pensar_distinto' => PensarDistintoMecanica(alTerminar: alTerminar),
  _ => null,
};

// =====================================================================
// RF-17: Memoria de emociones
// =====================================================================
class MemoriaEmocionesMecanica extends StatefulWidget {
  const MemoriaEmocionesMecanica({
    super.key,
    required this.alTerminar,
    this.juego,
  });

  final AlTerminarJuego alTerminar;

  /// Para pruebas: un tablero con orden fijo.
  final MemoriaJuego? juego;

  @override
  State<MemoriaEmocionesMecanica> createState() =>
      _MemoriaEmocionesMecanicaState();
}

class _MemoriaEmocionesMecanicaState extends State<MemoriaEmocionesMecanica> {
  late MemoriaJuego _juego = widget.juego ?? MemoriaJuego();
  Timer? _ocultar;
  bool _empezo = false;

  @override
  void dispose() {
    _ocultar?.cancel();
    super.dispose();
  }

  void _cambiarNivel(NivelMemoria nivel) {
    if (_empezo) return;
    setState(() => _juego = MemoriaJuego(nivel: nivel));
  }

  void _tocar(int i) {
    final r = _juego.voltear(i);
    if (r == ResultadoVolteo.ignorado) return;
    setState(() => _empezo = true);
    if (r == ResultadoVolteo.noPareja) {
      _ocultar = Timer(const Duration(milliseconds: 900), () {
        if (!mounted) return;
        setState(_juego.ocultarNoPareja);
      });
    } else if (r == ResultadoVolteo.terminado) {
      _ocultar = Timer(const Duration(milliseconds: 1200), () {
        if (mounted) widget.alTerminar(_juego.detalle(), true);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final pareja = _juego.ultimaPareja;
    return Column(
      children: [
        if (!_empezo)
          Wrap(
            spacing: 8,
            children: [
              for (final n in NivelMemoria.values)
                ChoiceChip(
                  label: Text(n.etiqueta),
                  selected: _juego.nivel == n,
                  onSelected: (_) => _cambiarNivel(n),
                ),
            ],
          )
        else
          Text(
            'Parejas: ${_juego.parejasEncontradas}/${_juego.nivel.parejas}'
            '   ·   Intentos: ${_juego.intentos}',
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              color: AppColors.textDark,
            ),
          ),
        const SizedBox(height: 12),
        Expanded(
          child: GridView.builder(
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: _juego.nivel.columnas,
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
            ),
            itemCount: _juego.cartas.length,
            itemBuilder: (_, i) => _Carta(
              emocion: _juego.emocionDe(i),
              visible: _juego.estaVisible(i),
              descubierta: _juego.estaDescubierta(i),
              alTocar: () => _tocar(i),
            ),
          ),
        ),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 250),
          child: pareja == null
              ? const SizedBox(height: 56)
              : Container(
                  key: ValueKey(
                    pareja.id + _juego.parejasEncontradas.toString(),
                  ),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    '${pareja.emoji} ${pareja.nombre}: ${pareja.significado}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: AppColors.textDark),
                  ),
                ),
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: () =>
              widget.alTerminar(_juego.detalle(), _juego.terminado),
          child: const Text('Terminar'),
        ),
      ],
    );
  }
}

class _Carta extends StatelessWidget {
  const _Carta({
    required this.emocion,
    required this.visible,
    required this.descubierta,
    required this.alTocar,
  });

  final EmocionCarta emocion;
  final bool visible;
  final bool descubierta;
  final VoidCallback alTocar;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: visible ? emocion.nombre : 'Carta boca abajo',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: alTocar,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          decoration: BoxDecoration(
            color: visible ? Colors.white : AppColors.primaryTeal,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: descubierta ? const Color(0xFF15803D) : Colors.transparent,
              width: 2,
            ),
          ),
          alignment: Alignment.center,
          child: visible
              ? FittedBox(
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          emocion.emoji,
                          style: const TextStyle(fontSize: 30),
                        ),
                        Text(
                          emocion.nombre,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                )
              : const Icon(
                  Icons.psychology_rounded,
                  color: Colors.white70,
                  size: 28,
                ),
        ),
      ),
    );
  }
}

// =====================================================================
// Reloj común de RF-18 y RF-19: cuenta solo mientras no está en pausa
// =====================================================================
mixin _RelojPausable<T extends StatefulWidget> on State<T> {
  static const _tic = Duration(milliseconds: 100);
  Timer? _timer;
  Duration transcurrido = Duration.zero;
  bool corriendo = false;

  bool get pausadoExterno;
  void alTic();

  void iniciarReloj() {
    corriendo = true;
    _timer?.cancel();
    _timer = Timer.periodic(_tic, (_) {
      if (!mounted || pausadoExterno || !corriendo) return;
      setState(() => transcurrido += _tic);
      alTic();
    });
  }

  void detenerReloj() {
    corriendo = false;
    _timer?.cancel();
    _timer = null;
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}

// =====================================================================
// RF-18: Respiración sostenida
// =====================================================================
class RespiracionMecanica extends StatefulWidget {
  const RespiracionMecanica({
    super.key,
    required this.pausado,
    required this.alTerminar,
  });

  final bool pausado;
  final AlTerminarJuego alTerminar;

  @override
  State<RespiracionMecanica> createState() => _RespiracionMecanicaState();
}

class _RespiracionMecanicaState extends State<RespiracionMecanica>
    with _RelojPausable<RespiracionMecanica> {
  TecnicaRespiracion _tecnica = TecnicaRespiracion.cuatroSieteOcho;
  int _ciclos = 4;
  bool _terminado = false;

  GuiaRespiracion get _guia =>
      GuiaRespiracion(_tecnica, ciclosObjetivo: _ciclos);

  @override
  bool get pausadoExterno => widget.pausado;

  @override
  void alTic() {
    final e = _guia.estadoEn(transcurrido);
    if (e.terminado && !_terminado) {
      _terminado = true;
      detenerReloj();
      widget.alTerminar(_guia.detalle(e.ciclosCompletos), true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!corriendo && transcurrido == Duration.zero) return _configuracion();

    final e = _guia.estadoEn(transcurrido);
    final tamano = 120 + 120 * e.escala;
    return Column(
      children: [
        Text(
          _tecnica.nombre,
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            color: AppColors.textDark,
          ),
        ),
        Text(
          'Ciclo ${(e.ciclosCompletos + 1).clamp(1, _ciclos)} de $_ciclos',
          style: const TextStyle(color: AppColors.textMuted),
        ),
        Expanded(
          child: Center(
            child: Semantics(
              liveRegion: true,
              label:
                  '${e.fase.tipo.indicacion}, ${e.segundosRestantes} segundos',
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 100),
                width: tamano,
                height: tamano,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.primaryTeal.withValues(
                    alpha: 0.25 + 0.5 * e.escala,
                  ),
                ),
                alignment: Alignment.center,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      e.fase.tipo.indicacion,
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textDark,
                      ),
                    ),
                    Text(
                      '${e.segundosRestantes}',
                      style: const TextStyle(
                        fontSize: 34,
                        color: AppColors.textDark,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        TextButton(
          onPressed: () {
            detenerReloj();
            widget.alTerminar(_guia.detalle(e.ciclosCompletos), false);
          },
          child: const Text('Terminar'),
        ),
      ],
    );
  }

  Widget _configuracion() {
    return ListView(
      children: [
        const Text(
          'Elige una técnica',
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: AppColors.textDark,
          ),
        ),
        const SizedBox(height: 8),
        for (final t in TecnicaRespiracion.values)
          Card(
            color: t == _tecnica ? const Color(0xFFE0F2F1) : Colors.white,
            child: ListTile(
              title: Text(t.nombre),
              subtitle: Text(t.descripcion),
              trailing: Text('${t.segundosPorCiclo}s'),
              selected: t == _tecnica,
              onTap: () => setState(() => _tecnica = t),
            ),
          ),
        const SizedBox(height: 12),
        const Text('Ciclos', style: TextStyle(fontWeight: FontWeight.w700)),
        Wrap(
          spacing: 8,
          children: [
            for (final c in const [3, 4, 6, 8])
              ChoiceChip(
                label: Text('$c'),
                selected: c == _ciclos,
                onSelected: (_) => setState(() => _ciclos = c),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'Duración: ${_guia.duracionTotal.inMinutes} min '
          '${_guia.duracionTotal.inSeconds % 60} s',
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: AppColors.primaryTeal),
          onPressed: () => setState(iniciarReloj),
          icon: const Icon(Icons.play_arrow_rounded),
          label: const Text('Empezar a respirar'),
        ),
      ],
    );
  }
}

// =====================================================================
// RF-19: Tensión y relajación
// =====================================================================
class TensionRelajacionMecanica extends StatefulWidget {
  const TensionRelajacionMecanica({
    super.key,
    required this.pausado,
    required this.alTerminar,
  });

  final bool pausado;
  final AlTerminarJuego alTerminar;

  @override
  State<TensionRelajacionMecanica> createState() =>
      _TensionRelajacionMecanicaState();
}

class _TensionRelajacionMecanicaState extends State<TensionRelajacionMecanica>
    with _RelojPausable<TensionRelajacionMecanica> {
  final _rutina = RutinaTension();
  bool _terminado = false;

  /// Grupos que se saltaron antes de soltar: no cuentan como completados.
  final Set<int> _saltados = {};

  int _completados(EstadoTension e) => (e.gruposCompletados - _saltados.length)
      .clamp(0, _rutina.grupos.length)
      .toInt();

  @override
  bool get pausadoExterno => widget.pausado;

  @override
  void initState() {
    super.initState();
    iniciarReloj();
  }

  @override
  void alTic() {
    final e = _rutina.estadoEn(transcurrido);
    if (e.terminado && !_terminado) {
      _terminado = true;
      detenerReloj();
      widget.alTerminar(_rutina.detalle(_completados(e)), _saltados.isEmpty);
    }
  }

  void _saltar(EstadoTension e) {
    final grupoActual = e.paso.grupo;
    // En el descanso el grupo ya se soltó: ese sí cuenta.
    if (e.paso.etapa != EtapaTension.descanso) _saltados.add(grupoActual);
    final siguiente = grupoActual + 1;
    setState(() {
      transcurrido = siguiente >= _rutina.grupos.length
          ? _rutina.duracionTotal
          : _rutina.inicioDelGrupo(siguiente);
    });
    alTic();
  }

  @override
  Widget build(BuildContext context) {
    final e = _rutina.estadoEn(transcurrido);
    final grupo = _rutina.grupos[e.paso.grupo];
    final tensando = e.paso.etapa == EtapaTension.tensar;
    return Column(
      children: [
        LinearProgressIndicator(
          value: _completados(e) / _rutina.grupos.length,
          color: AppColors.primaryTeal,
          backgroundColor: Colors.white,
        ),
        const SizedBox(height: 6),
        Text(
          'Grupo ${e.paso.grupo + 1} de ${_rutina.grupos.length}: ${grupo.nombre}',
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            color: AppColors.textDark,
          ),
        ),
        Expanded(
          child: Semantics(
            liveRegion: true,
            label:
                '${e.paso.etapa.indicacion} ${grupo.nombre}, ${e.segundosRestantes} segundos',
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                AnimatedScale(
                  duration: const Duration(milliseconds: 300),
                  scale: tensando ? 1.25 : 1,
                  child: Text(
                    grupo.emoji,
                    style: const TextStyle(fontSize: 72),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  e.paso.etapa.indicacion,
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    color: tensando
                        ? const Color(0xFFC2410C)
                        : AppColors.primaryTeal,
                  ),
                ),
                Text(
                  '${e.segundosRestantes}',
                  style: const TextStyle(fontSize: 30),
                ),
                const SizedBox(height: 8),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(
                    tensando ? grupo.comoTensar : e.paso.etapa.ayuda,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: AppColors.textMuted),
                  ),
                ),
              ],
            ),
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            TextButton(
              onPressed: () {
                detenerReloj();
                widget.alTerminar(_rutina.detalle(_completados(e)), false);
              },
              child: const Text('Terminar'),
            ),
            TextButton.icon(
              onPressed: () => _saltar(e),
              icon: const Icon(Icons.skip_next_rounded),
              label: const Text('Siguiente grupo'),
            ),
          ],
        ),
      ],
    );
  }
}

// =====================================================================
// Pensar distinto: reconocer la trampa del pensamiento y reencuadrarla
// =====================================================================
class PensarDistintoMecanica extends StatefulWidget {
  const PensarDistintoMecanica({
    super.key,
    required this.alTerminar,
    this.juego,
  });

  final AlTerminarJuego alTerminar;

  /// Para pruebas: rondas fijas.
  final PensarDistintoJuego? juego;

  @override
  State<PensarDistintoMecanica> createState() => _PensarDistintoMecanicaState();
}

class _PensarDistintoMecanicaState extends State<PensarDistintoMecanica> {
  late final PensarDistintoJuego _j = widget.juego ?? PensarDistintoJuego();

  static const _verde = Color(0xFF15803D);
  static const _rojo = Color(0xFFB91C1C);

  void _siguiente() {
    setState(_j.siguiente);
    if (_j.terminado) widget.alTerminar(_j.detalle(), true);
  }

  Widget _tarjeta({required Widget child, Color color = Colors.white}) =>
      Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(16),
        ),
        child: child,
      );

  @override
  Widget build(BuildContext context) {
    if (_j.terminado) return const Center(child: CircularProgressIndicator());
    final e = _j.actual;
    return ListView(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Situación ${_j.ronda + 1} de ${_j.rondas}',
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                color: AppColors.textDark,
              ),
            ),
            Text(
              '⭐ ${_j.aciertos}',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ],
        ),
        const SizedBox(height: 10),
        _tarjeta(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                e.situacion,
                style: const TextStyle(color: AppColors.textMuted),
              ),
              const SizedBox(height: 6),
              Text(
                e.pensamiento,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  fontStyle: FontStyle.italic,
                  color: AppColors.textDark,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (_j.paso == PasoReencuadre.identificar) ...[
          const Text(
            '1. ¿Qué trampa del pensamiento ves aquí?',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          for (final d in _j.opcionesDistorsion())
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  backgroundColor: Colors.white,
                  alignment: Alignment.centerLeft,
                  padding: const EdgeInsets.all(12),
                ),
                onPressed: () => setState(() => _j.elegirDistorsion(d)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      d.nombre,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    Text(d.explicacion, style: const TextStyle(fontSize: 12)),
                  ],
                ),
              ),
            ),
        ] else ...[
          _tarjeta(
            color: _j.acertoDistorsion!
                ? const Color(0xFFDCFCE7)
                : const Color(0xFFFEE2E2),
            child: Text(
              _j.acertoDistorsion!
                  ? '✅ ¡Bien! Es «${e.distorsion.nombre}»: ${e.distorsion.explicacion}'
                  : '💡 Es «${e.distorsion.nombre}»: ${e.distorsion.explicacion}',
              style: TextStyle(color: _j.acertoDistorsion! ? _verde : _rojo),
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            '2. ¿Cuál es una forma más equilibrada de pensarlo?',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          for (final i in _j.ordenAlternativas())
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _OpcionAlternativa(
                alternativa: e.alternativas[i],
                elegida: _j.alternativaElegida == i,
                revelar: _j.paso == PasoReencuadre.retroalimentacion,
                alTocar: _j.paso == PasoReencuadre.reencuadrar
                    ? () => setState(() => _j.elegirAlternativa(i))
                    : null,
              ),
            ),
          if (_j.paso == PasoReencuadre.retroalimentacion)
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primaryTeal,
              ),
              onPressed: _siguiente,
              child: Text(
                _j.ronda + 1 == _j.rondas
                    ? 'Ver mi resultado'
                    : 'Siguiente situación',
              ),
            ),
        ],
        TextButton(
          onPressed: () => widget.alTerminar(_j.detalle(), false),
          child: const Text('Terminar'),
        ),
      ],
    );
  }
}

class _OpcionAlternativa extends StatelessWidget {
  const _OpcionAlternativa({
    required this.alternativa,
    required this.elegida,
    required this.revelar,
    required this.alTocar,
  });

  final Alternativa alternativa;
  final bool elegida;
  final bool revelar;
  final VoidCallback? alTocar;

  @override
  Widget build(BuildContext context) {
    final borde = !revelar
        ? Colors.black12
        : alternativa.equilibrada
        ? const Color(0xFF15803D)
        : elegida
        ? const Color(0xFFB91C1C)
        : Colors.black12;
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: alTocar,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: borde, width: revelar ? 2 : 1),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(alternativa.texto),
              if (revelar && (elegida || alternativa.equilibrada)) ...[
                const SizedBox(height: 6),
                Text(
                  '${alternativa.equilibrada ? '✅' : '❌'} ${alternativa.porQue}',
                  style: TextStyle(
                    fontSize: 12,
                    color: alternativa.equilibrada
                        ? const Color(0xFF15803D)
                        : const Color(0xFFB91C1C),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
