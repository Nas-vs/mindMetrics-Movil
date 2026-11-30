import 'dart:math';

/// "Trampas del pensamiento" (distorsiones cognitivas) de la terapia
/// cognitivo-conductual, explicadas en lenguaje sencillo.
enum Distorsion {
  catastrofizar(
    'Catastrofizar',
    'Imaginar que va a pasar lo peor, aunque sea poco probable.',
  ),
  todoONada(
    'Todo o nada',
    'Ver las cosas solo en blanco o negro, sin puntos medios.',
  ),
  leerLaMente(
    'Leer la mente',
    'Creer que sabes lo que otros piensan de ti, sin pruebas.',
  ),
  generalizar(
    'Generalizar',
    'Sacar una regla de un solo hecho: "siempre", "nunca", "todo".',
  ),
  etiquetar(
    'Etiquetarte',
    'Ponerte un nombre negativo por un error ("soy un fracaso").',
  ),
  filtroNegativo(
    'Filtro negativo',
    'Fijarte solo en lo malo e ignorar lo bueno que pasó.',
  );

  const Distorsion(this.nombre, this.explicacion);
  final String nombre;
  final String explicacion;
}

class Alternativa {
  const Alternativa(
    this.texto, {
    this.equilibrada = false,
    required this.porQue,
  });
  final String texto;

  /// La respuesta correcta: realista y amable (no negativa ni de positivismo forzado).
  final bool equilibrada;
  final String porQue;
}

class EjercicioReencuadre {
  const EjercicioReencuadre({
    required this.situacion,
    required this.pensamiento,
    required this.distorsion,
    required this.alternativas,
  });

  final String situacion;
  final String pensamiento;
  final Distorsion distorsion;
  final List<Alternativa> alternativas;
}

enum PasoReencuadre { identificar, reencuadrar, retroalimentacion }

/// Lógica del juego "Pensar distinto": por cada situación, 1) reconocer la
/// trampa del pensamiento y 2) elegir una forma más equilibrada de verlo.
/// Cada paso acertado suma 1 punto (máx. 2 por ronda). Sin Flutter.
class PensarDistintoJuego {
  PensarDistintoJuego({this.rondas = 5, Random? azar})
    : assert(rondas >= 1 && rondas <= banco.length),
      _ejercicios = (List.of(
        banco,
      )..shuffle(azar ?? Random())).take(rondas).toList();

  final int rondas;
  final List<EjercicioReencuadre> _ejercicios;

  int _ronda = 0;
  PasoReencuadre _paso = PasoReencuadre.identificar;
  int _aciertos = 0;
  bool? _acertoDistorsion;
  bool? _acertoAlternativa;
  int? _alternativaElegida;

  int get ronda => _ronda;
  int get aciertos => _aciertos;
  int get maximo => rondas * 2;
  PasoReencuadre get paso => _paso;
  EjercicioReencuadre get actual => _ejercicios[_ronda];
  bool get terminado => _ronda >= rondas;
  bool? get acertoDistorsion => _acertoDistorsion;
  bool? get acertoAlternativa => _acertoAlternativa;
  int? get alternativaElegida => _alternativaElegida;

  /// 4 opciones: la correcta y 3 distintas, en orden aleatorio.
  List<Distorsion> opcionesDistorsion() {
    final otras =
        Distorsion.values.where((d) => d != actual.distorsion).toList()
          ..shuffle(Random(_ronda * 31 + actual.pensamiento.length));
    return [actual.distorsion, ...otras.take(3)]..shuffle(Random(_ronda + 7));
  }

  /// Paso 1. Devuelve si acertó; con o sin acierto se pasa al paso 2.
  bool elegirDistorsion(Distorsion d) {
    if (_paso != PasoReencuadre.identificar || terminado) return false;
    _acertoDistorsion = d == actual.distorsion;
    if (_acertoDistorsion!) _aciertos++;
    _paso = PasoReencuadre.reencuadrar;
    return _acertoDistorsion!;
  }

  /// Paso 2. Devuelve si eligió la alternativa equilibrada.
  bool elegirAlternativa(int indice) {
    if (_paso != PasoReencuadre.reencuadrar || terminado) return false;
    _alternativaElegida = indice;
    _acertoAlternativa = actual.alternativas[indice].equilibrada;
    if (_acertoAlternativa!) _aciertos++;
    _paso = PasoReencuadre.retroalimentacion;
    return _acertoAlternativa!;
  }

  void siguiente() {
    if (_paso != PasoReencuadre.retroalimentacion) return;
    _ronda++;
    _paso = PasoReencuadre.identificar;
    _acertoDistorsion = null;
    _acertoAlternativa = null;
    _alternativaElegida = null;
  }

  /// Para que la correcta no quede siempre en el mismo lugar.
  /// Mismo orden durante toda la ronda (semilla fija por ronda).
  List<int> ordenAlternativas() =>
      List<int>.generate(actual.alternativas.length, (i) => i)
        ..shuffle(Random(_ronda * 13 + 3));

  String get mensajeFinal {
    final p = maximo == 0 ? 0 : _aciertos / maximo;
    if (p >= 0.8) {
      return '¡Excelente! Reconoces muy bien las trampas del pensamiento.';
    }
    if (p >= 0.5) {
      return 'Vas muy bien. Con práctica, detectarlas se vuelve automático.';
    }
    return 'Buen comienzo. Reconocer estas trampas es una habilidad que se entrena.';
  }

  /// Rondas jugadas: las terminadas más la actual si ya respondió algo en
  /// ella (al salir con "Terminar" a mitad de una situación, sus aciertos
  /// cuentan y la ronda también; si no, el back rechaza aciertos > rondas × 2).
  int get rondasJugadas =>
      (_ronda + (_paso == PasoReencuadre.identificar ? 0 : 1))
          .clamp(0, rondas)
          .toInt();

  /// Lo que se guarda en `sesiones_juegos.detalle`.
  Map<String, Object> detalle() => {
    'rondas': rondasJugadas,
    'aciertos': _aciertos,
  };

  // ---------------------------------------------------------------------
  // Banco de ejercicios (situaciones de estudiantes y jóvenes trabajadores).
  // Revisar con el psicólogo del equipo.
  // ---------------------------------------------------------------------
  static const banco = [
    EjercicioReencuadre(
      situacion: 'Te fue mal en un parcial.',
      pensamiento:
          '"Voy a perder la materia y me van a sacar de la universidad."',
      distorsion: Distorsion.catastrofizar,
      alternativas: [
        Alternativa(
          'Me fue mal en este parcial. Todavía quedan notas y puedo pedir asesoría.',
          equilibrada: true,
          porQue:
              'Reconoce el problema sin exagerarlo y propone algo concreto.',
        ),
        Alternativa(
          'No importa, seguro el profesor lo pone fácil después.',
          porQue: 'Es positivismo sin base: evita el problema en lugar de enfrentarlo.',
        ),
        Alternativa(
          'Ya sabía que no sirvo para esta carrera.',
          porQue: 'Sigue siendo una conclusión extrema a partir de un solo resultado.',
        ),
      ],
    ),
    EjercicioReencuadre(
      situacion: 'Un amigo no te respondió el mensaje en todo el día.',
      pensamiento: '"Seguro está bravo conmigo o ya no le caigo bien."',
      distorsion: Distorsion.leerLaMente,
      alternativas: [
        Alternativa(
          'Le caigo mal a todo el mundo.',
          porQue: 'Generaliza y empeora la interpretación.',
        ),
        Alternativa(
          'No sé por qué no ha respondido; puede estar ocupado. Si me preocupa, le pregunto.',
          equilibrada: true,
          porQue: 'Separa lo que sabes de lo que supones y abre la puerta a preguntar.',
        ),
        Alternativa(
          'Mejor no le vuelvo a escribir nunca.',
          porQue: 'Toma una decisión basada en una suposición.',
        ),
      ],
    ),
    EjercicioReencuadre(
      situacion: 'Olvidaste entregar una tarea.',
      pensamiento: '"Soy un desastre, no sirvo para nada."',
      distorsion: Distorsion.etiquetar,
      alternativas: [
        Alternativa(
          'Cometí un error. Puedo escribirle al profesor y usar una agenda para la próxima.',
          equilibrada: true,
          porQue: 'Juzga la acción, no a la persona, y busca una solución.',
        ),
        Alternativa(
          'Es culpa del profesor por no recordarnos.',
          porQue: 'Cambia la culpa de lugar, pero no ayuda a resolverlo.',
        ),
        Alternativa(
          'Siempre me pasa lo mismo, no tengo remedio.',
          porQue: 'Sigue siendo una etiqueta, ahora con un "siempre".',
        ),
      ],
    ),
    EjercicioReencuadre(
      situacion: 'En la exposición se te olvidó una parte.',
      pensamiento: '"La exposición fue un fracaso total."',
      distorsion: Distorsion.todoONada,
      alternativas: [
        Alternativa(
          'Nadie se dio cuenta, así que no pasó nada.',
          porQue: 'Puede no ser cierto y no te deja aprender del error.',
        ),
        Alternativa(
          'Fue horrible, nunca más vuelvo a exponer.',
          porQue: 'Mantiene el todo o nada y te hace evitar retos.',
        ),
        Alternativa(
          'Olvidé una parte, pero expliqué bien lo demás. La próxima practico con notas.',
          equilibrada: true,
          porQue: 'Ve los matices: hubo partes buenas y algo para mejorar.',
        ),
      ],
    ),
    EjercicioReencuadre(
      situacion: 'Tuviste una discusión con tu pareja.',
      pensamiento: '"Siempre peleamos, nunca vamos a estar bien."',
      distorsion: Distorsion.generalizar,
      alternativas: [
        Alternativa(
          'Hoy discutimos. También hemos tenido muchos días buenos; podemos hablarlo con calma.',
          equilibrada: true,
          porQue: 'Cambia el "siempre/nunca" por lo que de verdad pasó.',
        ),
        Alternativa(
          'Las parejas perfectas nunca discuten.',
          porQue: 'Es una idea poco realista que aumenta la presión.',
        ),
        Alternativa(
          'Si hoy peleamos es porque todo está mal.',
          porQue: 'Sigue sacando una regla general de un solo hecho.',
        ),
      ],
    ),
    EjercicioReencuadre(
      situacion: 'Tu jefe te felicitó por tres cosas y te corrigió una.',
      pensamiento: '"Solo piensa en lo que hice mal."',
      distorsion: Distorsion.filtroNegativo,
      alternativas: [
        Alternativa(
          'Las felicitaciones fueron por compromiso.',
          porQue: 'Descarta lo positivo sin pruebas.',
        ),
        Alternativa(
          'Hice bien tres cosas y tengo una por mejorar. Eso es retroalimentación útil.',
          equilibrada: true,
          porQue: 'Incluye lo bueno y lo que se puede mejorar.',
        ),
        Alternativa(
          'Soy el mejor del equipo, la corrección no importa.',
          porQue: 'Se va al otro extremo e ignora la parte útil.',
        ),
      ],
    ),
    EjercicioReencuadre(
      situacion: 'Te duele la cabeza desde ayer.',
      pensamiento: '"Seguro es algo grave."',
      distorsion: Distorsion.catastrofizar,
      alternativas: [
        Alternativa(
          'Mejor no pienso en eso y ya.',
          porQue: 'Evitar el tema no responde la preocupación.',
        ),
        Alternativa(
          'Lo más probable es que sea cansancio o falta de agua. Si sigue, consulto al médico.',
          equilibrada: true,
          porQue: 'Considera lo probable y tiene un plan si persiste.',
        ),
        Alternativa(
          'Ya busqué en internet y es lo peor.',
          porQue: 'Busca confirmar el miedo en lugar de evaluarlo.',
        ),
      ],
    ),
    EjercicioReencuadre(
      situacion: 'Nadie habló contigo en una reunión nueva.',
      pensamiento: '"Todos piensan que soy aburrido."',
      distorsion: Distorsion.leerLaMente,
      alternativas: [
        Alternativa(
          'No sé qué piensan. Quizás también estaban nerviosos; puedo saludar a alguien.',
          equilibrada: true,
          porQue: 'Reconoce que no sabe lo que piensan y propone actuar.',
        ),
        Alternativa(
          'Soy aburrido, por eso nadie me habla.',
          porQue: 'Convierte la suposición en una etiqueta.',
        ),
        Alternativa(
          'Ellos son los aburridos, no yo.',
          porQue: 'Sigue suponiendo lo que piensan los demás.',
        ),
      ],
    ),
  ];
}
