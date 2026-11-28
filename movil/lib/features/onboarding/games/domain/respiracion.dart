/// Fase de un ciclo de respiración (RF-18).
enum TipoFaseRespiracion {
  inhalar('Inhala'),
  sostener('Sostén'),
  exhalar('Exhala'),
  pausa('Pausa');

  const TipoFaseRespiracion(this.indicacion);
  final String indicacion;
}

class FaseRespiracion {
  const FaseRespiracion(this.tipo, this.segundos);
  final TipoFaseRespiracion tipo;
  final int segundos;
}

/// Técnicas de respiración guiada (RF-18). La [clave] es la que valida el
/// back (`juegos_detalle_valido`).
enum TecnicaRespiracion {
  cuatroSieteOcho(
    '4-7-8',
    'Respiración 4-7-8',
    'Para dormir o bajar la ansiedad. La exhalación larga activa la calma.',
    [
      FaseRespiracion(TipoFaseRespiracion.inhalar, 4),
      FaseRespiracion(TipoFaseRespiracion.sostener, 7),
      FaseRespiracion(TipoFaseRespiracion.exhalar, 8),
    ],
  ),
  cuadrada(
    'cuadrada',
    'Respiración cuadrada',
    'Cuatro tiempos iguales. Ayuda a concentrarte antes de algo importante.',
    [
      FaseRespiracion(TipoFaseRespiracion.inhalar, 4),
      FaseRespiracion(TipoFaseRespiracion.sostener, 4),
      FaseRespiracion(TipoFaseRespiracion.exhalar, 4),
      FaseRespiracion(TipoFaseRespiracion.pausa, 4),
    ],
  ),
  coherente(
    'coherente',
    'Respiración coherente',
    'Cinco segundos al entrar y cinco al salir. Equilibra el ritmo del corazón.',
    [
      FaseRespiracion(TipoFaseRespiracion.inhalar, 5),
      FaseRespiracion(TipoFaseRespiracion.exhalar, 5),
    ],
  );

  const TecnicaRespiracion(
    this.clave,
    this.nombre,
    this.descripcion,
    this.fases,
  );

  final String clave;
  final String nombre;
  final String descripcion;
  final List<FaseRespiracion> fases;

  int get segundosPorCiclo => fases.fold(0, (s, f) => s + f.segundos);
}

/// Dónde va la guía en un instante dado.
class EstadoRespiracion {
  const EstadoRespiracion({
    required this.fase,
    required this.segundosRestantes,
    required this.progresoFase,
    required this.ciclosCompletos,
    required this.terminado,
  });

  final FaseRespiracion fase;

  /// Cuenta regresiva de la fase (3, 2, 1…).
  final int segundosRestantes;

  /// 0 a 1 dentro de la fase (para animar el círculo).
  final double progresoFase;
  final int ciclosCompletos;
  final bool terminado;

  /// Tamaño del círculo entre 0 y 1: crece al inhalar, se queda al
  /// sostener y se encoge al exhalar.
  double get escala => switch (fase.tipo) {
    TipoFaseRespiracion.inhalar => progresoFase,
    TipoFaseRespiracion.sostener => 1,
    TipoFaseRespiracion.exhalar => 1 - progresoFase,
    TipoFaseRespiracion.pausa => 0,
  };
}

/// Lógica pura de la guía de respiración: dado el tiempo transcurrido
/// (sin contar las pausas), dice en qué fase va. La pantalla solo mide el
/// tiempo; así se prueba sin temporizadores.
class GuiaRespiracion {
  const GuiaRespiracion(this.tecnica, {this.ciclosObjetivo = 4})
    : assert(ciclosObjetivo > 0);

  final TecnicaRespiracion tecnica;
  final int ciclosObjetivo;

  Duration get duracionTotal =>
      Duration(seconds: tecnica.segundosPorCiclo * ciclosObjetivo);

  EstadoRespiracion estadoEn(Duration transcurrido) {
    final ms = transcurrido.inMilliseconds
        .clamp(0, duracionTotal.inMilliseconds)
        .toInt();
    final cicloMs = tecnica.segundosPorCiclo * 1000;
    final ciclos = ms ~/ cicloMs;

    if (ciclos >= ciclosObjetivo) {
      final ultima = tecnica.fases.last;
      return EstadoRespiracion(
        fase: ultima,
        segundosRestantes: 0,
        progresoFase: 1,
        ciclosCompletos: ciclosObjetivo,
        terminado: true,
      );
    }

    var dentro = ms % cicloMs;
    for (final fase in tecnica.fases) {
      final faseMs = fase.segundos * 1000;
      if (dentro < faseMs) {
        return EstadoRespiracion(
          fase: fase,
          segundosRestantes: ((faseMs - dentro) / 1000).ceil(),
          progresoFase: dentro / faseMs,
          ciclosCompletos: ciclos,
          terminado: false,
        );
      }
      dentro -= faseMs;
    }
    // No se alcanza: las fases suman exactamente un ciclo.
    return EstadoRespiracion(
      fase: tecnica.fases.first,
      segundosRestantes: tecnica.fases.first.segundos,
      progresoFase: 0,
      ciclosCompletos: ciclos,
      terminado: false,
    );
  }

  /// Lo que se guarda en `sesiones_juegos.detalle` (RF-18).
  Map<String, Object> detalle(int ciclosCompletos) => {
    'tecnica': tecnica.clave,
    'ciclos': ciclosCompletos,
  };
}
