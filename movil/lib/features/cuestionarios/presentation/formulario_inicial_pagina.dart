import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/tema/app_tema.dart';
import '../../../core/widgets/fondo_mindmetrics.dart';
import '../../auth/compartido/presentation/fondo_auth.dart';
import '../../avatar/data/evaluacion_voz_repositorio.dart';
import '../../avatar/data/guion_repositorio.dart';
import '../../avatar/domain/dialogo/guion.dart';
import '../data/cuestionarios_repositorio.dart';
import '../domain/formulario_evaluacion.dart';

/// RF-20 / avatar fase 6: la evaluación inicial como formulario clásico
/// (ruta `Rutas.formularioInicial`). Es la alternativa a hablar con la
/// mascota y escribe en la misma tabla.
class FormularioInicialPagina extends ConsumerStatefulWidget {
  const FormularioInicialPagina({
    super.key,
    required this.alGuardar,
    required this.alSalir,
    this.cargarGuion,
  });

  /// Se llama al guardar (o si ya existía una evaluación).
  final VoidCallback alGuardar;
  final VoidCallback alSalir;

  /// Para pruebas: guion sin assets.
  final Future<Guion> Function()? cargarGuion;

  @override
  ConsumerState<FormularioInicialPagina> createState() =>
      _FormularioInicialPaginaState();
}

class _FormularioInicialPaginaState
    extends ConsumerState<FormularioInicialPagina> {
  FormularioEvaluacion? _form;
  String? _errorCarga;
  bool _guardando = false;
  bool _intentoGuardar = false;
  final _textos = <String, TextEditingController>{};

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    for (final c in _textos.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _cargar() async {
    try {
      final guion =
          await (widget.cargarGuion ?? const GuionRepositorio().cargar)();
      if (mounted) setState(() => _form = FormularioEvaluacion(guion));
    } catch (_) {
      if (mounted) {
        setState(() => _errorCarga = 'No se pudo abrir el formulario.');
      }
    }
  }

  Future<void> _guardar() async {
    final form = _form!;
    setState(() => _intentoGuardar = true);
    if (!form.completo) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Te faltan ${form.faltantes.length} preguntas por responder.',
          ),
        ),
      );
      return;
    }
    setState(() => _guardando = true);
    try {
      await ref
          .read(cuestionariosRepositorioProvider)
          .guardarEvaluacionInicial(form.fila());
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('¡Gracias! Estamos calculando tu resultado.'),
        ),
      );
      widget.alGuardar();
    } on EvaluacionExcepcion catch (e) {
      if (!mounted) return;
      if (e.tipo == ErrorEvaluacion.yaExiste) {
        widget.alGuardar(); // ya la había hecho (p. ej. con la mascota)
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(switch (e.tipo) {
            ErrorEvaluacion.sinConexion =>
              'Sin conexión. Tus respuestas siguen aquí: inténtalo de nuevo.',
            ErrorEvaluacion.datoInvalido =>
              'Hay una respuesta fuera de rango. Revísala.',
            _ => 'No se pudo guardar. Inténtalo más tarde.',
          }),
        ),
      );
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  Widget _pregunta(PreguntaGuion p, FormularioEvaluacion form) {
    final valor = form.respuesta(p.campo);
    final falta =
        _intentoGuardar && valor == null && p.tipo != TipoPregunta.mensaje;

    final Widget control = switch (p.tipo) {
      TipoPregunta.opcion => Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final o in p.opciones)
            ChoiceChip(
              label: Text(o.etiqueta),
              selected: valor == o.valor,
              onSelected: (_) => setState(() => form.responder(p, o.valor)),
            ),
        ],
      ),
      TipoPregunta.siNo => SegmentedButton<bool>(
        emptySelectionAllowed: true,
        segments: const [
          ButtonSegment(value: true, label: Text('Sí')),
          ButtonSegment(value: false, label: Text('No')),
        ],
        selected: {if (valor is bool) valor},
        onSelectionChanged: (s) => setState(
          () => s.isEmpty ? form.borrar(p.campo) : form.responder(p, s.first),
        ),
      ),
      TipoPregunta.escala => Wrap(
        spacing: 4,
        runSpacing: 4,
        children: [
          for (var n = (p.min ?? 1).toInt(); n <= (p.max ?? 10).toInt(); n++)
            ChoiceChip(
              label: Text('$n'),
              selected: valor == n,
              onSelected: (_) => setState(() => form.responder(p, n)),
            ),
        ],
      ),
      TipoPregunta.numero => _CampoNumero(
        controlador: _textos.putIfAbsent(p.campo, TextEditingController.new),
        unidad: p.unidad,
        alCambiar: (_) => setState(() {}),
        validar: (t) {
          if (t.trim().isEmpty) {
            form.borrar(p.campo);
            return null;
          }
          return form.responder(p, t);
        },
      ),
      TipoPregunta.mensaje => const SizedBox.shrink(),
    };

    if (p.tipo == TipoPregunta.mensaje) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(
          p.texto,
          style: const TextStyle(fontStyle: FontStyle.italic),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            p.texto,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: falta ? AppColores.destructivo : AppColores.texto,
            ),
          ),
          const SizedBox(height: 8),
          control,
          if (falta)
            const Padding(
              padding: EdgeInsets.only(top: 4),
              child: Text(
                'Responde esta pregunta',
                style: TextStyle(color: AppColores.destructivo, fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final form = _form;
    return FondoMindMetrics(
      alVolver: widget.alSalir,
      contenido: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Center(child: IconoCircular(Icons.assignment_outlined)),
          const SizedBox(height: 16),
          const TituloTarjeta('Evaluación inicial'),
          const SizedBox(height: 8),
          const Text(
            'Tus respuestas son confidenciales y nos ayudan a acompañarte mejor. '
            'Toma unos 5 minutos.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          if (_errorCarga != null)
            Text(_errorCarga!, textAlign: TextAlign.center)
          else if (form == null)
            const Center(child: CircularProgressIndicator())
          else
            Card(
              child: Padding(
                padding: const EdgeInsets.all(AppMedidas.relleno),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    LinearProgressIndicator(value: form.progreso),
                    const SizedBox(height: 6),
                    Text(
                      '${form.respondidas} de ${form.conRespuesta.length}',
                      textAlign: TextAlign.end,
                      style: const TextStyle(fontSize: 12),
                    ),
                    const SizedBox(height: 12),
                    for (final p in form.preguntas) _pregunta(p, form),
                  ],
                ),
              ),
            ),
        ],
      ),
      pie: BotonConLogo(
        texto: 'Enviar respuestas',
        cargando: _guardando,
        onPressed: form == null ? null : _guardar,
      ),
    );
  }
}

class _CampoNumero extends StatefulWidget {
  const _CampoNumero({
    required this.controlador,
    required this.unidad,
    required this.alCambiar,
    required this.validar,
  });

  final TextEditingController controlador;
  final String unidad;
  final ValueChanged<String> alCambiar;

  /// Guarda la respuesta y devuelve el error (o null).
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
        hintText: '0',
      ),
      onChanged: (t) {
        setState(() => _error = widget.validar(t));
        widget.alCambiar(t);
      },
    );
  }
}
