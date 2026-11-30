import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/tema/app_tema.dart';
import '../../../core/widgets/fondo_mindmetrics.dart';
import '../../auth/compartido/presentation/fondo_auth.dart';
import '../../auth/sesion/data/sesion_repositorio.dart';
import '../../avatar/data/evaluacion_voz_repositorio.dart';
import '../data/cuestionarios_repositorio.dart';
import '../domain/formulario_evaluacion.dart';

/// Evaluación inicial con el formulario de la web (ruta
/// `Rutas.formularioInicial`). Es la alternativa a conversar con la mascota
/// y escribe en la misma tabla (`canal = 'formulario'`).
///
/// Va por secciones, igual que la web. Todas las preguntas son
/// obligatorias: no se pasa a la siguiente sección ni se envía con
/// preguntas sin responder.
class FormularioInicialPagina extends ConsumerStatefulWidget {
  const FormularioInicialPagina({
    super.key,
    required this.alGuardar,
    required this.alSalir,
    this.obligatoria = false,
  });

  /// Se llama al guardar (o si ya existía una evaluación).
  final VoidCallback alGuardar;

  /// Flecha de regreso. Si es obligatoria, el router lleva a la mascota.
  final VoidCallback alSalir;

  /// La evaluación aún no está hecha: se muestra cómo cambiar a la mascota
  /// y cómo cerrar sesión, porque no hay otra salida.
  final bool obligatoria;

  @override
  ConsumerState<FormularioInicialPagina> createState() =>
      _FormularioInicialPaginaState();
}

class _FormularioInicialPaginaState
    extends ConsumerState<FormularioInicialPagina> {
  final _form = FormularioEvaluacion();
  final _textos = <String, TextEditingController>{};
  final _arriba = GlobalKey();

  int _paso = 0;
  bool _guardando = false;

  /// Secciones en las que ya se intentó avanzar: ahí se marcan los vacíos.
  final _marcarVacios = <int>{};

  int get _ultimo => _form.secciones.length - 1;

  @override
  void dispose() {
    for (final c in _textos.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _aviso(String texto) {
    ScaffoldMessenger.of(context)
      ..removeCurrentSnackBar() // el aviso nuevo sale de una vez
      ..showSnackBar(SnackBar(content: Text(texto)));
  }

  void _irA(int paso) {
    setState(() => _paso = paso);
    // Al cambiar de sección se vuelve a la primera pregunta.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final arriba = _arriba.currentContext;
      if (arriba != null && arriba.mounted) {
        Scrollable.ensureVisible(arriba);
      }
    });
  }

  /// "Siguiente": solo avanza si la sección está completa.
  void _siguiente() {
    final faltan = _form.faltantesDe(_paso).length;
    if (faltan > 0) {
      setState(() => _marcarVacios.add(_paso));
      _aviso(
        faltan == 1
            ? 'Te falta 1 pregunta en esta sección.'
            : 'Te faltan $faltan preguntas en esta sección.',
      );
      return;
    }
    if (_paso < _ultimo) {
      _irA(_paso + 1);
    } else {
      _guardar();
    }
  }

  void _anterior() {
    if (_paso > 0) {
      _irA(_paso - 1);
    } else {
      widget.alSalir();
    }
  }

  Future<void> _guardar() async {
    // Por si quedó algo vacío en una sección anterior.
    final primeraIncompleta = [
      for (var i = 0; i <= _ultimo; i++)
        if (!_form.seccionCompleta(i)) i,
    ].firstOrNull;
    if (primeraIncompleta != null) {
      setState(() => _marcarVacios.add(primeraIncompleta));
      _irA(primeraIncompleta);
      _aviso('Hay preguntas sin responder en esta sección.');
      return;
    }

    setState(() => _guardando = true);
    try {
      await ref
          .read(cuestionariosRepositorioProvider)
          .guardarEvaluacionInicial(_form.fila());
      if (!mounted) return;
      _aviso('¡Gracias! Estamos calculando tu resultado.');
      widget.alGuardar();
    } on EvaluacionExcepcion catch (e) {
      if (!mounted) return;
      if (e.tipo == ErrorEvaluacion.yaExiste) {
        widget.alGuardar(); // ya la había hecho (p. ej. con la mascota)
        return;
      }
      _aviso(switch (e.tipo) {
        ErrorEvaluacion.sinConexion =>
          'Sin conexión. Tus respuestas siguen aquí: inténtalo de nuevo.',
        ErrorEvaluacion.datoInvalido =>
          'Hay una respuesta fuera de rango. Revísala.',
        _ => 'No se pudo guardar. Inténtalo más tarde.',
      });
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _cerrarSesion() async {
    // El router lleva al inicio de sesión cuando cambia la sesión.
    await ref.read(sesionRepositorioProvider).cerrarSesion();
  }

  // ---------------------------------------------------------------- widgets

  Widget _control(CampoEvaluacion c) {
    final valor = _form.respuesta(c.campo);
    return switch (c.tipo) {
      TipoCampo.opcion => Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final o in c.opciones)
            ChoiceChip(
              label: Text(o.etiqueta),
              selected: valor == o.valor,
              onSelected: (_) =>
                  setState(() => _form.responder(c.campo, o.valor)),
            ),
        ],
      ),
      TipoCampo.siNo => SegmentedButton<bool>(
        emptySelectionAllowed: true,
        showSelectedIcon: false,
        segments: const [
          ButtonSegment(value: true, label: Text('Sí')),
          ButtonSegment(value: false, label: Text('No')),
        ],
        selected: {if (valor is bool) valor},
        onSelectionChanged: (s) => setState(
          () => s.isEmpty
              ? _form.borrar(c.campo)
              : _form.responder(c.campo, s.first),
        ),
      ),
      TipoCampo.escala => Wrap(
        spacing: 4,
        runSpacing: 4,
        children: [
          for (var n = (c.min ?? 1).toInt(); n <= (c.max ?? 10).toInt(); n++)
            ChoiceChip(
              label: Text('$n'),
              selected: valor == n,
              onSelected: (_) => setState(() => _form.responder(c.campo, n)),
            ),
        ],
      ),
      TipoCampo.numero => _CampoNumero(
        key: ValueKey(c.campo),
        controlador: _textos.putIfAbsent(c.campo, TextEditingController.new),
        unidad: c.unidad,
        validar: (t) {
          final error = _form.responder(c.campo, t);
          setState(() {});
          // Vacío: solo se avisa al intentar avanzar.
          return t.trim().isEmpty ? null : error;
        },
      ),
    };
  }

  Widget _pregunta(CampoEvaluacion c) {
    final falta =
        _marcarVacios.contains(_paso) && _form.respuesta(c.campo) == null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text.rich(
            TextSpan(
              text: c.pregunta,
              children: const [
                TextSpan(
                  text: ' *',
                  style: TextStyle(color: AppColores.destructivo),
                ),
              ],
            ),
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: falta ? AppColores.destructivo : AppColores.texto,
            ),
          ),
          if (c.ayuda != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                c.ayuda!,
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColores.sobreAtenuado,
                ),
              ),
            ),
          const SizedBox(height: 8),
          _control(c),
          if (falta)
            const Padding(
              padding: EdgeInsets.only(top: 4),
              child: Text(
                'Este campo es obligatorio',
                style: TextStyle(color: AppColores.destructivo, fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final seccion = _form.secciones[_paso];
    final total = _form.secciones.length;

    return PopScope(
      // El botón atrás del sistema hace lo mismo que "Anterior".
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_guardando) _anterior();
      },
      child: FondoMindMetrics(
        alVolver: _guardando ? () {} : _anterior,
        contenido: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              key: _arriba,
              child: const IconoCircular(Icons.assignment_outlined),
            ),
            const SizedBox(height: 16),
            const TituloTarjeta('Registro inicial'),
            const SizedBox(height: 8),
            const Text(
              'Tus respuestas son confidenciales y nos ayudan a acompañarte '
              'mejor. Todas las preguntas son obligatorias.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(AppMedidas.relleno),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Paso ${_paso + 1} de $total · ${seccion.titulo}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: AppColores.primario,
                      ),
                    ),
                    const SizedBox(height: 6),
                    LinearProgressIndicator(value: _form.progreso),
                    const SizedBox(height: 4),
                    Text(
                      '${_form.respondidas} de ${_form.campos.length} respondidas',
                      textAlign: TextAlign.end,
                      style: const TextStyle(fontSize: 12),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      seccion.indicacion,
                      style: const TextStyle(fontStyle: FontStyle.italic),
                    ),
                    if (_paso == 0)
                      const Padding(
                        padding: EdgeInsets.only(top: 4),
                        child: Text(
                          'Tu edad la tomamos de la fecha de nacimiento '
                          'de tu registro.',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColores.sobreAtenuado,
                          ),
                        ),
                      ),
                    const SizedBox(height: 16),
                    for (final c in seccion.campos) _pregunta(c),
                  ],
                ),
              ),
            ),
            if (widget.obligatoria) ...[
              const SizedBox(height: 12),
              TextButton.icon(
                onPressed: _guardando ? null : widget.alSalir,
                icon: const Icon(Icons.record_voice_over_outlined),
                label: const Text('Prefiero responder conversando'),
              ),
              TextButton(
                onPressed: _guardando ? null : _cerrarSesion,
                child: const Text('Cerrar sesión'),
              ),
            ],
          ],
        ),
        pie: Row(
          children: [
            if (_paso > 0) ...[
              Expanded(
                child: OutlinedButton(
                  onPressed: _guardando ? null : _anterior,
                  child: const Text('Anterior'),
                ),
              ),
              const SizedBox(width: 12),
            ],
            Expanded(
              flex: 2,
              child: _paso < _ultimo
                  ? FilledButton(
                      onPressed: _siguiente,
                      child: const Text('Siguiente'),
                    )
                  : BotonConLogo(
                      texto: 'Enviar',
                      cargando: _guardando,
                      onPressed: _siguiente,
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CampoNumero extends StatefulWidget {
  const _CampoNumero({
    super.key,
    required this.controlador,
    required this.unidad,
    required this.validar,
  });

  final TextEditingController controlador;
  final String unidad;

  /// Guarda la respuesta y devuelve el error a mostrar (o null).
  final String? Function(String) validar;

  @override
  State<_CampoNumero> createState() => _CampoNumeroState();
}

class _CampoNumeroState extends State<_CampoNumero> {
  String? _error;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: widget.controlador,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(
        suffixText: widget.unidad,
        errorText: _error,
        hintText: 'Ej. 7,5',
      ),
      onChanged: (t) {
        final error = widget.validar(t);
        setState(() => _error = error);
      },
    );
  }
}
