/// Evaluación inicial como formulario: la misma del registro inicial de la
/// web (`formulario/forms.py` → `EvaluacionInicialForm` y la plantilla
/// `evaluacion_inicial.html` del repo Mindmetrics-dev/mindMetrics).
///
/// - Mismas 4 secciones, mismas preguntas y mismas opciones que la web.
/// - Todos los campos son obligatorios (`CAMPOS_REQUERIDOS` de la web).
/// - La edad NO se pregunta: la calcula el servidor con la fecha de
///   nacimiento del registro (RF-03).
/// - Los valores son exactamente los de los CHECK de `evaluaciones_iniciales`
///   y los que entiende `agente/mapper.py`, así que la fila es idéntica a la
///   que arma la mascota salvo por `canal` (prueba de concordancia).
library;

enum TipoCampo { opcion, siNo, escala, numero }

class OpcionCampo {
  const OpcionCampo(this.valor, this.etiqueta);
  final String valor;
  final String etiqueta;
}

class CampoEvaluacion {
  const CampoEvaluacion({
    required this.campo,
    required this.pregunta,
    required this.tipo,
    this.opciones = const [],
    this.min,
    this.max,
    this.unidad = '',
    this.ayuda,
  });

  /// Columna de `evaluaciones_iniciales`.
  final String campo;
  final String pregunta;
  final TipoCampo tipo;
  final List<OpcionCampo> opciones;
  final num? min;
  final num? max;
  final String unidad;

  /// Texto bajo la pregunta (p. ej. qué significa 1 y 10).
  final String? ayuda;
}

class SeccionEvaluacion {
  const SeccionEvaluacion({
    required this.titulo,
    required this.indicacion,
    required this.campos,
  });

  final String titulo;

  /// La frase que la web pone antes del grupo de preguntas.
  final String indicacion;
  final List<CampoEvaluacion> campos;
}

const _escala = 'Donde 1 es nada y 10 es extremo';

/// Las 4 secciones de la web, en el mismo orden.
const seccionesEvaluacion = <SeccionEvaluacion>[
  SeccionEvaluacion(
    titulo: 'Sobre ti',
    indicacion: 'Cuéntanos un poco sobre ti:',
    campos: [
      CampoEvaluacion(
        campo: 'genero',
        pregunta: '¿Con qué género te identificas?',
        tipo: TipoCampo.opcion,
        opciones: [
          OpcionCampo('femenino', 'Femenino'),
          OpcionCampo('masculino', 'Masculino'),
          OpcionCampo('no_binario', 'No binario'),
          OpcionCampo('otro', 'Otro'),
        ],
      ),
      CampoEvaluacion(
        campo: 'estado_relacion',
        pregunta: '¿Cuál es tu estado civil o de pareja actual?',
        tipo: TipoCampo.opcion,
        opciones: [
          OpcionCampo('soltero', 'Soltero/a'),
          OpcionCampo('noviazgo', 'Noviazgo'),
          OpcionCampo('union libre', 'Unión libre'),
          OpcionCampo('casado', 'Casado/a'),
          OpcionCampo('poliamor', 'Poliamor'),
          OpcionCampo('divorciado', 'Divorciado/a'),
          OpcionCampo('viudo', 'Viudo/a'),
        ],
      ),
      CampoEvaluacion(
        campo: 'situacion_trabajo',
        pregunta: '¿Cuál es tu situación laboral o académica actual?',
        tipo: TipoCampo.opcion,
        opciones: [
          OpcionCampo('estudiante', 'Estudiante'),
          OpcionCampo('empleado tiempo completo', 'Empleado tiempo completo'),
          OpcionCampo('empleado medio tiempo', 'Empleado medio tiempo'),
          OpcionCampo('independiente', 'Independiente'),
          OpcionCampo('contrato temporal', 'Contrato temporal'),
          OpcionCampo('desempleado', 'Desempleado/a'),
          OpcionCampo('pensionado', 'Pensionado/a'),
        ],
      ),
    ],
  ),
  SeccionEvaluacion(
    titulo: 'Tus hábitos',
    indicacion: 'Sobre tus hábitos de vida habituales:',
    campos: [
      CampoEvaluacion(
        campo: 'hr_sueno',
        pregunta: '¿Cuántas horas duermes en promedio cada día?',
        tipo: TipoCampo.numero,
        min: 0,
        max: 24,
        unidad: 'h al día',
      ),
      CampoEvaluacion(
        campo: 'hr_trabajo',
        pregunta: '¿Cuántas horas trabajas o estudias por semana?',
        tipo: TipoCampo.numero,
        min: 0,
        max: 168,
        unidad: 'h a la semana',
      ),
      CampoEvaluacion(
        campo: 'hr_pantalla',
        pregunta: '¿Cuántas horas al día pasas frente a pantallas en total?',
        tipo: TipoCampo.numero,
        min: 0,
        max: 24,
        unidad: 'h al día',
      ),
      CampoEvaluacion(
        // La plantilla web dice "al día", pero el mapper la compara contra
        // 150 min SEMANALES (ver CONTRATO_MOTOR.md); aquí se pide por semana.
        campo: 'hr_act_fis',
        pregunta: '¿Cuántas horas dedicas a la actividad física por semana?',
        tipo: TipoCampo.numero,
        min: 0,
        max: 168,
        unidad: 'h a la semana',
      ),
    ],
  ),
  SeccionEvaluacion(
    titulo: 'Cómo te sientes',
    indicacion: 'En una escala de 1 a 10, donde 1 es nada y 10 es extremo:',
    campos: [
      CampoEvaluacion(
        campo: 'estres_laboral',
        pregunta: '¿Qué nivel de estrés laboral sueles experimentar?',
        tipo: TipoCampo.escala,
        min: 1,
        max: 10,
        ayuda: _escala,
      ),
      CampoEvaluacion(
        campo: 'estres_academico',
        pregunta: '¿Qué nivel de estrés académico sueles experimentar?',
        tipo: TipoCampo.escala,
        min: 1,
        max: 10,
        ayuda: _escala,
      ),
      CampoEvaluacion(
        campo: 'estres_financ',
        pregunta: '¿Qué nivel de estrés financiero sueles experimentar?',
        tipo: TipoCampo.escala,
        min: 1,
        max: 10,
        ayuda: _escala,
      ),
      CampoEvaluacion(
        campo: 'satisfaccion_laboral',
        pregunta:
            '¿Qué tan satisfecho/a estás con tu trabajo o estudio actual?',
        tipo: TipoCampo.escala,
        min: 1,
        max: 10,
        ayuda: '1 = nada satisfecho/a · 10 = muy satisfecho/a',
      ),
      CampoEvaluacion(
        campo: 'dificultad_concentra',
        pregunta:
            '¿Qué tanta dificultad tienes para concentrarte habitualmente?',
        tipo: TipoCampo.opcion,
        opciones: [
          OpcionCampo('ninguno', 'Ninguna'),
          OpcionCampo('ocasional', 'Ocasional'),
          OpcionCampo('frecuente', 'Frecuente / severa'),
        ],
      ),
      CampoEvaluacion(
        campo: 'cambio_emocional',
        pregunta: '¿Qué tanto experimentas cambios emocionales bruscos?',
        tipo: TipoCampo.escala,
        min: 1,
        max: 10,
        ayuda: _escala,
      ),
      CampoEvaluacion(
        campo: 'apoyo_percibido',
        pregunta: '¿Qué tanto apoyo social sientes que recibes de tu círculo cercano?',
        tipo: TipoCampo.opcion,
        opciones: [
          OpcionCampo('excelente', 'Excelente'),
          OpcionCampo('alto', 'Alto'),
          OpcionCampo('moderado', 'Moderado'),
          OpcionCampo('intermitente', 'Intermitente'),
          OpcionCampo('poco', 'Poco'),
          OpcionCampo('nulo', 'Nulo / sin apoyo'),
        ],
      ),
    ],
  ),
  SeccionEvaluacion(
    titulo: 'Tus antecedentes',
    indicacion: 'Sobre tus antecedentes:',
    campos: [
      CampoEvaluacion(
        campo: 'uso_sustancias',
        pregunta:
            '¿Consumes alcohol, tabaco u otras sustancias de manera regular?',
        tipo: TipoCampo.siNo,
      ),
      CampoEvaluacion(
        campo: 'diagnostico_previo',
        pregunta: '¿Has recibido alguna vez un diagnóstico psicológico o psiquiátrico?',
        tipo: TipoCampo.siNo,
      ),
      CampoEvaluacion(
        campo: 'tratamiento_previo',
        pregunta:
            '¿Has recibido tratamiento psicológico o psiquiátrico previamente?',
        tipo: TipoCampo.opcion,
        opciones: [
          OpcionCampo('ninguno', 'No, nunca he tenido tratamiento'),
          OpcionCampo(
            'adherente',
            'Sí, actualmente en tratamiento (con seguimiento)',
          ),
          OpcionCampo('abandono', 'Tuve tratamiento pero lo abandoné'),
        ],
      ),
      CampoEvaluacion(
        campo: 'historial_panico',
        pregunta: '¿Has tenido crisis de pánico o ansiedad aguda alguna vez?',
        tipo: TipoCampo.siNo,
      ),
      CampoEvaluacion(
        campo: 'historial_familiar',
        pregunta: '¿Tienes antecedentes familiares de salud mental?',
        tipo: TipoCampo.siNo,
      ),
    ],
  ),
];

/// Respuestas del formulario y sus reglas (sin Flutter, para probarlo).
class FormularioEvaluacion {
  FormularioEvaluacion([this.secciones = seccionesEvaluacion]);

  final List<SeccionEvaluacion> secciones;
  final Map<String, Object> _respuestas = {};

  List<CampoEvaluacion> get campos => [for (final s in secciones) ...s.campos];

  CampoEvaluacion campo(String nombre) =>
      campos.firstWhere((c) => c.campo == nombre);

  Object? respuesta(String campo) => _respuestas[campo];

  int get respondidas =>
      campos.where((c) => _respuestas.containsKey(c.campo)).length;
  double get progreso => campos.isEmpty ? 0 : respondidas / campos.length;
  bool get completo => respondidas == campos.length;

  /// Campos sin responder, en orden.
  List<String> get faltantes => [
    for (final c in campos)
      if (!_respuestas.containsKey(c.campo)) c.campo,
  ];

  /// Campos sin responder de una sección (no deja avanzar si hay alguno).
  List<String> faltantesDe(int seccion) => [
    for (final c in secciones[seccion].campos)
      if (!_respuestas.containsKey(c.campo)) c.campo,
  ];

  bool seccionCompleta(int seccion) => faltantesDe(seccion).isEmpty;

  /// Guarda la respuesta si es válida. Devuelve el error para mostrar, o
  /// null si quedó guardada. Una respuesta inválida borra la anterior.
  String? responder(String nombre, Object? valor) {
    final c = campo(nombre);
    final error = validar(c, valor);
    if (error == null) {
      _respuestas[nombre] = _normalizar(c, valor!);
    } else {
      _respuestas.remove(nombre);
    }
    return error;
  }

  void borrar(String campo) => _respuestas.remove(campo);

  static String? validar(CampoEvaluacion c, Object? valor) {
    if (valor == null || (valor is String && valor.trim().isEmpty)) {
      return 'Este campo es obligatorio';
    }
    return switch (c.tipo) {
      TipoCampo.opcion =>
        c.opciones.any((o) => o.valor == valor) ? null : 'Elige una opción',
      TipoCampo.siNo => valor is bool ? null : 'Responde sí o no',
      TipoCampo.escala || TipoCampo.numero => _validarNumero(c, valor),
    };
  }

  static num? _numero(Object valor) =>
      valor is num ? valor : num.tryParse('$valor'.trim().replaceAll(',', '.'));

  static String? _validarNumero(CampoEvaluacion c, Object valor) {
    final n = _numero(valor);
    if (n == null) return 'Escribe un número';
    if (c.min != null && n < c.min!) return 'Mínimo ${c.min}';
    if (c.max != null && n > c.max!) return 'Máximo ${c.max}';
    if (c.tipo == TipoCampo.escala && n != n.roundToDouble()) {
      return 'Elige un número entero';
    }
    return null;
  }

  static Object _normalizar(CampoEvaluacion c, Object valor) =>
      switch (c.tipo) {
        TipoCampo.escala => _numero(valor)!.round(),
        // numeric(3,1) / numeric(4,1): una cifra decimal
        TipoCampo.numero => (_numero(valor)! * 10).round() / 10,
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
