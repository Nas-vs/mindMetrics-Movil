import '../../avatar/domain/dialogo/guion.dart';

/// Formulario clásico de la evaluación inicial (RF-20 / avatar fase 6).
///
/// Usa el MISMO guion que la mascota (`assets/guiones/encuesta_inicial_v1.json`):
/// mismas preguntas, mismos valores y mismos rangos. Así la fila que arma
/// el formulario es idéntica a la de la voz salvo por `canal` (lo verifica
/// la prueba de concordancia de la fase 7).
class FormularioEvaluacion {
  FormularioEvaluacion(this.guion);

  final Guion guion;
  final Map<String, Object> _respuestas = {};

  List<PreguntaGuion> get preguntas => guion.preguntas;
  List<PreguntaGuion> get conRespuesta => guion.preguntasConRespuesta.toList();

  Object? respuesta(String campo) => _respuestas[campo];

  int get respondidas =>
      conRespuesta.where((p) => _respuestas.containsKey(p.campo)).length;
  double get progreso =>
      conRespuesta.isEmpty ? 0 : respondidas / conRespuesta.length;
  bool get completo => respondidas == conRespuesta.length;

  /// Campos que faltan, en el orden del guion.
  List<String> get faltantes => [
    for (final p in conRespuesta)
      if (!_respuestas.containsKey(p.campo)) p.campo,
  ];

  /// Guarda la respuesta si es válida para la pregunta. Devuelve el error
  /// para mostrar, o null si quedó guardada.
  String? responder(PreguntaGuion p, Object? valor) {
    final error = validar(p, valor);
    if (error == null) {
      _respuestas[p.campo] = _normalizar(p, valor!);
    } else {
      _respuestas.remove(p.campo);
    }
    return error;
  }

  void borrar(String campo) => _respuestas.remove(campo);

  static String? validar(PreguntaGuion p, Object? valor) {
    if (valor == null) return 'Responde esta pregunta';
    return switch (p.tipo) {
      TipoPregunta.opcion =>
        p.opciones.any((o) => o.valor == valor) ? null : 'Elige una opción',
      TipoPregunta.siNo => valor is bool ? null : 'Responde sí o no',
      TipoPregunta.escala || TipoPregunta.numero => _validarNumero(p, valor),
      TipoPregunta.mensaje => null,
    };
  }

  static String? _validarNumero(PreguntaGuion p, Object valor) {
    final n = valor is num
        ? valor
        : num.tryParse('$valor'.replaceAll(',', '.'));
    if (n == null) return 'Escribe un número';
    if (p.min != null && n < p.min!) return 'Mínimo ${p.min}';
    if (p.max != null && n > p.max!) return 'Máximo ${p.max}';
    if (p.tipo == TipoPregunta.escala && n != n.roundToDouble()) {
      return 'Elige un número entero';
    }
    return null;
  }

  static Object _normalizar(PreguntaGuion p, Object valor) => switch (p.tipo) {
    TipoPregunta.escala =>
      (valor is num ? valor : num.parse('$valor'.replaceAll(',', '.'))).round(),
    // numeric(3,1) / numeric(4,1): una cifra decimal
    TipoPregunta.numero =>
      ((valor is num ? valor : num.parse('$valor'.replaceAll(',', '.'))) * 10)
              .round() /
          10,
    _ => valor,
  };

  /// Fila para `insert` en `evaluaciones_iniciales` (canal = formulario).
  Map<String, Object> fila() {
    if (!completo) {
      throw StateError('Faltan respuestas: ${faltantes.join(', ')}');
    }
    return {'canal': 'formulario', ..._respuestas};
  }
}
