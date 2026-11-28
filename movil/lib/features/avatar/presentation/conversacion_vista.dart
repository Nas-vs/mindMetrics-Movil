import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/evaluacion_voz_repositorio.dart';
import '../domain/dialogo/guion.dart';
import '../domain/personaje_avatar.dart';
import 'avatar_controlador.dart';
import 'avatar_mascota.dart';
import 'conversacion_controlador.dart';

/// Pantalla de conversación (sin lógica): avatar, subtítulo, historial,
/// opciones, entrada de texto, ayuda en crisis y estados de micrófono.
///
/// La usan la página real (`ConversacionPagina`) y el banco de pruebas.
class ConversacionVista extends StatefulWidget {
  const ConversacionVista({
    super.key,
    required this.conversacion,
    required this.avatar,
    required this.personaje,
    this.alTerminar,
  });

  final ConversacionControlador conversacion;
  final AvatarControlador avatar;
  final PersonajeAvatar personaje;

  /// Contenido al final cuando la evaluación quedó guardada.
  final WidgetBuilder? alTerminar;

  @override
  State<ConversacionVista> createState() => _ConversacionVistaState();
}

class _ConversacionVistaState extends State<ConversacionVista> {
  final _texto = TextEditingController();
  final _scroll = ScrollController();

  /// Mensajes y estado ya mostrados: si cambia cualquiera, se baja al final
  /// (p. ej. la ayuda de crisis aparece DESPUÉS del último mensaje y debe
  /// quedar a la vista).
  (int, EstadoConversacion)? _vistoHasta;

  ConversacionControlador get _c => widget.conversacion;

  @override
  void dispose() {
    _texto.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _enviar() {
    final t = _texto.text;
    _texto.clear();
    _c.responderTexto(t);
  }

  void _bajarSiHayNuevos() {
    final ahora = (_c.historial.length, _c.estado);
    if (ahora == _vistoHasta) return;
    _vistoHasta = ahora;
    WidgetsBinding.instance.addPostFrameCallback((_) => _irAlFinal());
  }

  Future<void> _irAlFinal() async {
    if (!_scroll.hasClients) return;
    await _scroll.animateTo(
      _scroll.position.maxScrollExtent,
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
    );
    // El ListView mide sus hijos al llegar a ellos: si al bajar apareció
    // más contenido (la tarjeta de crisis es alta), el final se movió.
    if (!mounted || !_scroll.hasClients) return;
    final p = _scroll.position;
    if (p.pixels < p.maxScrollExtent) _scroll.jumpTo(p.maxScrollExtent);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _c,
      builder: (context, _) {
        _bajarSiHayNuevos();
        final turno = _c.turno;
        final estado = _c.estado;
        final abierta = _c.sesion.esperaRespuesta;
        final delAvatar = _c.historial.where((m) => m.deAvatar);
        final ultimo = delAvatar.isEmpty ? null : delAvatar.last;

        // Con el teclado abierto la mascota se encoge para que la pregunta y
        // la caja de texto quepan siempre (antes se desbordaba: la franja
        // amarilla y negra de "BOTTOM OVERFLOWED").
        final teclado = MediaQuery.viewInsetsOf(context).bottom > 0;
        final ultimaRespuesta =
            _c.historial.isNotEmpty && !_c.historial.last.deAvatar
            ? _c.historial.last.texto
            : null;

        return Column(
          children: [
            LinearProgressIndicator(value: turno?.progreso ?? 0),
            Expanded(
              child: SingleChildScrollView(
                controller: _scroll,
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: AnimatedSize(
                        duration: const Duration(milliseconds: 200),
                        child: AvatarMascota(
                          personaje: widget.personaje,
                          controlador: widget.avatar,
                          tamano: teclado ? 72 : 150,
                        ),
                      ),
                    ),
                    if (ultimo != null)
                      // La pregunta en un recuadro: es lo único que se lee
                      // (el historial tipo chat se quitó)
                      Container(
                        margin: const EdgeInsets.only(top: 8),
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.surface,
                          borderRadius: BorderRadius.circular(18),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x22000000),
                              blurRadius: 10,
                              offset: Offset(0, 3),
                            ),
                          ],
                        ),
                        child: Text(
                          ultimo.texto,
                          key: const ValueKey('subtitulo'),
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                    if (turno != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          '${(turno.progreso * 100).round()} % completado',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    if (ultimaRespuesta != null && abierta)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          'Tu respuesta: «$ultimaRespuesta»',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    const SizedBox(height: 8),
                    Center(
                      child: _EstadoMicrofono(
                        estado: estado,
                        onSeguir: _c.seguir,
                      ),
                    ),
                    if (turno != null && turno.opciones.isNotEmpty && abierta)
                      Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final o in turno.opciones)
                            ActionChip(
                              label: Text(o.etiqueta),
                              onPressed: () => _c.elegir(o),
                            ),
                        ],
                      ),
                    if (estado == EstadoConversacion.crisis)
                      _AyudaCrisis(lineas: _c.lineasCrisis),
                    if (estado == EstadoConversacion.error)
                      _ErrorGuardado(
                        error: _c.error,
                        onReintentar: _c.reintentarGuardado,
                      ),
                    if (estado == EstadoConversacion.terminada &&
                        widget.alTerminar != null)
                      widget.alTerminar!(context),
                  ],
                ),
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const ValueKey('entrada'),
                        controller: _texto,
                        enabled: abierta,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => _enviar(),
                        decoration: const InputDecoration(
                          hintText: 'También puedes escribir…',
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Enviar',
                      onPressed: abierta ? _enviar : null,
                      icon: const Icon(Icons.send),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _EstadoMicrofono extends StatelessWidget {
  const _EstadoMicrofono({required this.estado, required this.onSeguir});

  final EstadoConversacion estado;
  final VoidCallback onSeguir;

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    return switch (estado) {
      EstadoConversacion.escuchando => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Chip(
          key: const ValueKey('escuchando'),
          avatar: Icon(Icons.mic, color: esquema.primary),
          label: const Text('Te escucho…'),
        ),
      ),
      EstadoConversacion.pausada => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: FilledButton.tonalIcon(
          key: const ValueKey('seguir'),
          onPressed: onSeguir,
          icon: const Icon(Icons.mic),
          label: const Text('Toca para seguir hablando'),
        ),
      ),
      EstadoConversacion.guardando => const Padding(
        padding: EdgeInsets.only(bottom: 6),
        child: Text('Guardando tus respuestas…'),
      ),
      _ => const SizedBox(height: 6),
    };
  }
}

/// Líneas de ayuda con botón para llamar.
class _AyudaCrisis extends StatelessWidget {
  const _AyudaCrisis({required this.lineas});

  final List<LineaAyuda> lineas;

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
    return Card(
      key: const ValueKey('ayuda_crisis'),
      color: Theme.of(context).colorScheme.tertiary,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'No estás solo. Puedes hablar ahora con alguien:',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            for (final l in lineas)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: FilledButton.tonalIcon(
                  onPressed: () => _llamar(context, l.numero),
                  icon: const Icon(Icons.call),
                  label: Text(
                    '${l.nombre} · ${l.numero}\n${l.horario}',
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ErrorGuardado extends StatelessWidget {
  const _ErrorGuardado({required this.error, required this.onReintentar});

  final Object? error;
  final Future<void> Function() onReintentar;

  String get _mensaje => switch (error) {
    EvaluacionExcepcion(tipo: ErrorEvaluacion.yaExiste) =>
      'Ya tienes una evaluación inicial registrada.',
    EvaluacionExcepcion(tipo: ErrorEvaluacion.sinConexion) =>
      'No hay conexión. Tus respuestas siguen aquí: inténtalo de nuevo.',
    EvaluacionExcepcion(tipo: ErrorEvaluacion.sinPermiso) =>
      'Tu sesión venció. Vuelve a iniciar sesión e inténtalo de nuevo.',
    _ => 'No se pudieron guardar tus respuestas. Inténtalo de nuevo.',
  };

  @override
  Widget build(BuildContext context) {
    final yaExiste =
        error is EvaluacionExcepcion &&
        (error! as EvaluacionExcepcion).tipo == ErrorEvaluacion.yaExiste;
    return Card(
      key: const ValueKey('error_guardado'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(_mensaje),
            if (!yaExiste) ...[
              const SizedBox(height: 8),
              FilledButton(
                onPressed: onReintentar,
                child: const Text('Reintentar'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
