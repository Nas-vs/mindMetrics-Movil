import 'dart:math';

/// Emoción que aparece en una carta del juego de memoria (RF-17).
class EmocionCarta {
  const EmocionCarta(this.id, this.emoji, this.nombre, this.significado);

  final String id;
  final String emoji;
  final String nombre;

  /// Se muestra al encontrar la pareja: el objetivo del juego es aprender a
  /// reconocer la emoción, no solo memorizar.
  final String significado;
}

/// Dificultad: cuántas parejas hay en el tablero.
enum NivelMemoria {
  facil('facil', 'Fácil', 6, 3),
  medio('medio', 'Medio', 8, 4),
  dificil('dificil', 'Difícil', 10, 4);

  const NivelMemoria(this.clave, this.etiqueta, this.parejas, this.columnas);

  /// Valor que se guarda en `sesiones_juegos.detalle.nivel`.
  final String clave;
  final String etiqueta;
  final int parejas;
  final int columnas;
}

/// Resultado de voltear una carta.
enum ResultadoVolteo { ignorado, primera, pareja, noPareja, terminado }

/// Lógica pura del juego de memoria de emociones (RF-17). Sin Flutter,
/// para poder probarla con pruebas unitarias.
///
/// Reglas:
/// - Se voltean dos cartas por intento.
/// - Si son la misma emoción quedan descubiertas (pareja).
/// - Si no, la pantalla las muestra un momento y llama a [ocultarNoPareja].
/// - Mientras hay dos cartas sin pareja visibles no se puede voltear otra.
class MemoriaJuego {
  MemoriaJuego({this.nivel = NivelMemoria.facil, Random? azar})
    : cartas = _repartir(nivel, azar ?? Random());

  final NivelMemoria nivel;

  /// Índice en [catalogo] de la emoción de cada carta del tablero.
  final List<int> cartas;

  final Set<int> _descubiertas = {};
  final List<int> _volteadas = [];
  int _intentos = 0;
  EmocionCarta? _ultimaPareja;

  static const catalogo = [
    EmocionCarta(
      'alegria',
      '😄',
      'Alegría',
      'Aparece cuando algo sale bien. Disfrútala y compártela.',
    ),
    EmocionCarta(
      'tristeza',
      '😢',
      'Tristeza',
      'Señala una pérdida. Está bien sentirla y pedir compañía.',
    ),
    EmocionCarta(
      'enojo',
      '😠',
      'Enojo',
      'Avisa que algo parece injusto. Respira antes de actuar.',
    ),
    EmocionCarta(
      'miedo',
      '😨',
      'Miedo',
      'Te protege de un peligro. Pregúntate si el peligro es real.',
    ),
    EmocionCarta(
      'calma',
      '😌',
      'Calma',
      'El cuerpo descansa. La respiración lenta te ayuda a volver aquí.',
    ),
    EmocionCarta(
      'sorpresa',
      '😲',
      'Sorpresa',
      'Algo inesperado pasó. Dura poco y abre paso a otra emoción.',
    ),
    EmocionCarta(
      'ansiedad',
      '😰',
      'Ansiedad',
      'Preocupación por el futuro. Enfocarte en el presente la reduce.',
    ),
    EmocionCarta(
      'gratitud',
      '🥰',
      'Gratitud',
      'Reconocer lo bueno que tienes. Escribirlo la fortalece.',
    ),
    EmocionCarta(
      'verguenza',
      '😳',
      'Vergüenza',
      'Temor a ser juzgado. Háblate como le hablarías a un amigo.',
    ),
    EmocionCarta(
      'cansancio',
      '😴',
      'Cansancio',
      'El cuerpo pide pausa. Dormir bien también cuida tu ánimo.',
    ),
  ];

  static List<int> _repartir(NivelMemoria nivel, Random azar) {
    final ids = List<int>.generate(catalogo.length, (i) => i)..shuffle(azar);
    final elegidas = ids.take(nivel.parejas);
    return [...elegidas, ...elegidas]..shuffle(azar);
  }

  int get intentos => _intentos;
  int get parejasEncontradas => _descubiertas.length ~/ 2;
  bool get terminado => parejasEncontradas == nivel.parejas;

  /// Dos cartas sin pareja a la vista: la pantalla debe esperar y ocultar.
  bool get esperandoOcultar => _volteadas.length == 2;

  /// La emoción de la última pareja encontrada (para mostrar su significado).
  EmocionCarta? get ultimaPareja => _ultimaPareja;

  EmocionCarta emocionDe(int indice) => catalogo[cartas[indice]];

  bool estaVisible(int indice) =>
      _descubiertas.contains(indice) || _volteadas.contains(indice);

  bool estaDescubierta(int indice) => _descubiertas.contains(indice);

  ResultadoVolteo voltear(int indice) {
    if (terminado ||
        esperandoOcultar ||
        indice < 0 ||
        indice >= cartas.length ||
        estaVisible(indice)) {
      return ResultadoVolteo.ignorado;
    }

    _volteadas.add(indice);
    if (_volteadas.length == 1) return ResultadoVolteo.primera;

    _intentos++;
    final a = _volteadas[0];
    final b = _volteadas[1];
    if (cartas[a] == cartas[b]) {
      _descubiertas.addAll([a, b]);
      _volteadas.clear();
      _ultimaPareja = catalogo[cartas[a]];
      return terminado ? ResultadoVolteo.terminado : ResultadoVolteo.pareja;
    }
    return ResultadoVolteo.noPareja;
  }

  void ocultarNoPareja() {
    if (esperandoOcultar) _volteadas.clear();
  }

  /// Lo que se guarda en `sesiones_juegos.detalle` (RF-17).
  Map<String, Object> detalle() => {
    'parejas': parejasEncontradas,
    'intentos': _intentos,
    'nivel': nivel.clave,
  };
}
