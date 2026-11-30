/// Grupo muscular de la rutina de tensión y relajación (RF-19).
class GrupoMuscular {
  const GrupoMuscular(this.nombre, this.emoji, this.comoTensar);
  final String nombre;
  final String emoji;
  final String comoTensar;
}

enum EtapaTension {
  tensar('Tensa', 'Aprieta con fuerza, sin llegar al dolor, mientras inhalas.'),
  soltar('Suelta', 'Exhala despacio y nota cómo se va la tensión.'),
  descanso('Respira', 'Respira con calma antes del siguiente grupo.');

  const EtapaTension(this.indicacion, this.ayuda);
  final String indicacion;
  final String ayuda;
}

class PasoTension {
  const PasoTension(this.grupo, this.etapa, this.segundos);
  final int grupo;
  final EtapaTension etapa;
  final int segundos;
}

class EstadoTension {
  const EstadoTension({
    required this.paso,
    required this.segundosRestantes,
    required this.progresoPaso,
    required this.gruposCompletados,
    required this.terminado,
  });

  final PasoTension paso;
  final int segundosRestantes;
  final double progresoPaso;
  final int gruposCompletados;
  final bool terminado;
}

/// Relajación muscular progresiva guiada (RF-19): por cada grupo muscular se
/// tensa unos segundos al inhalar, se suelta al exhalar y se descansa
/// respirando. Lógica pura, igual que [GuiaRespiracion].
class RutinaTension {
  RutinaTension({
    this.segundosTensar = 5,
    this.segundosSoltar = 10,
    this.segundosDescanso = 5,
    List<GrupoMuscular>? grupos,
  }) : grupos = grupos ?? gruposPorDefecto {
    for (var g = 0; g < this.grupos.length; g++) {
      _pasos
        ..add(PasoTension(g, EtapaTension.tensar, segundosTensar))
        ..add(PasoTension(g, EtapaTension.soltar, segundosSoltar));
      if (g < this.grupos.length - 1) {
        _pasos.add(PasoTension(g, EtapaTension.descanso, segundosDescanso));
      }
    }
  }

  final int segundosTensar;
  final int segundosSoltar;
  final int segundosDescanso;
  final List<GrupoMuscular> grupos;
  final List<PasoTension> _pasos = [];

  static const gruposPorDefecto = [
    GrupoMuscular('Manos', '✊', 'Cierra los puños.'),
    GrupoMuscular('Brazos', '💪', 'Dobla los codos y aprieta los bíceps.'),
    GrupoMuscular('Hombros', '🤷', 'Sube los hombros hacia las orejas.'),
    GrupoMuscular('Cara', '😖', 'Arruga la frente y aprieta los ojos.'),
    GrupoMuscular(
      'Abdomen',
      '🫁',
      'Mete el abdomen como si te fueran a tocar.',
    ),
    GrupoMuscular('Piernas', '🦵', 'Estira las piernas y aprieta los muslos.'),
    GrupoMuscular('Pies', '🦶', 'Encoge los dedos de los pies.'),
  ];

  List<PasoTension> get pasos => List.unmodifiable(_pasos);

  Duration get duracionTotal =>
      Duration(seconds: _pasos.fold(0, (s, p) => s + p.segundos));

  /// Un grupo cuenta como completado cuando termina su "soltar".
  EstadoTension estadoEn(Duration transcurrido) {
    var ms = transcurrido.inMilliseconds;
    if (ms < 0) ms = 0;
    var completados = 0;
    for (final paso in _pasos) {
      final pasoMs = paso.segundos * 1000;
      if (ms < pasoMs) {
        return EstadoTension(
          paso: paso,
          segundosRestantes: ((pasoMs - ms) / 1000).ceil(),
          progresoPaso: ms / pasoMs,
          gruposCompletados: completados,
          terminado: false,
        );
      }
      ms -= pasoMs;
      if (paso.etapa == EtapaTension.soltar) completados++;
    }
    return EstadoTension(
      paso: _pasos.last,
      segundosRestantes: 0,
      progresoPaso: 1,
      gruposCompletados: grupos.length,
      terminado: true,
    );
  }

  /// Tiempo en que empieza el grupo siguiente (botón "Saltar").
  Duration inicioDelGrupo(int grupo) {
    var s = 0;
    for (final paso in _pasos) {
      if (paso.grupo == grupo && paso.etapa == EtapaTension.tensar) break;
      s += paso.segundos;
    }
    return Duration(seconds: s);
  }

  /// Lo que se guarda en `sesiones_juegos.detalle` (RF-19).
  Map<String, Object> detalle(int gruposCompletados) => {
    'grupos_completados': gruposCompletados,
    'total_grupos': grupos.length,
  };
}
