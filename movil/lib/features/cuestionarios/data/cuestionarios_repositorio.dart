import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../animo/domain/registro_animo.dart' show fechaLocal;
import '../../avatar/data/evaluacion_voz_repositorio.dart';
import '../domain/encuesta_diaria.dart';

/// Nivel actual con lo que se le muestra al usuario (avatar fase 6).
class NivelActual {
  const NivelActual({
    required this.nivel,
    required this.etiqueta,
    required this.origen,
    required this.calculadoEn,
    required this.titulo,
    required this.mensaje,
    required this.sugerirCita,
    required this.mostrarLineasAyuda,
  });

  final int nivel;
  final String etiqueta;
  final String origen;
  final DateTime calculadoEn;
  final String titulo;
  final String mensaje;
  final bool sugerirCita;
  final bool mostrarLineasAyuda;

  factory NivelActual.desdeJson(Map<String, dynamic> j) => NivelActual(
    nivel: (j['nivel'] as num).toInt(),
    etiqueta: j['etiqueta'] as String,
    origen: j['origen'] as String,
    calculadoEn: DateTime.parse(j['calculado_en'] as String).toLocal(),
    titulo: j['titulo'] as String? ?? '',
    mensaje: j['mensaje'] as String? ?? '',
    sugerirCita: j['sugerir_cita'] as bool? ?? false,
    mostrarLineasAyuda: j['mostrar_lineas_ayuda'] as bool? ?? false,
  );
}

class PuntoHistorial {
  const PuntoHistorial(this.nivel, this.origen, this.calculadoEn);
  final int nivel;
  final String origen;
  final DateTime calculadoEn;
}

/// Respuesta de `estado_cuestionarios` (migración rf20_cuestionarios_resultado).
class EstadoCuestionarios {
  const EstadoCuestionarios({
    this.canalEvaluacionInicial,
    this.encuestaHoy,
    this.nivelActual,
    this.calculando = false,
    this.historial = const [],
  });

  /// null = todavía no hizo la evaluación inicial.
  final String? canalEvaluacionInicial;
  final EncuestaDiaria? encuestaHoy;
  final NivelActual? nivelActual;

  /// Ya respondió pero el motor aún no devuelve el nivel.
  final bool calculando;
  final List<PuntoHistorial> historial;

  bool get hizoEvaluacionInicial => canalEvaluacionInicial != null;

  factory EstadoCuestionarios.desdeJson(Map<String, dynamic> j) {
    final ev = j['evaluacion_inicial'] as Map<String, dynamic>?;
    final hoy = j['encuesta_hoy'] as Map<String, dynamic>?;
    final nivel = j['nivel_actual'] as Map<String, dynamic>?;
    return EstadoCuestionarios(
      canalEvaluacionInicial: ev?['canal'] as String?,
      encuestaHoy: hoy == null ? null : EncuestaDiaria.desdeJson(hoy),
      nivelActual: nivel == null ? null : NivelActual.desdeJson(nivel),
      calculando: j['calculando'] as bool? ?? false,
      historial: [
        for (final h in (j['historial'] as List? ?? const []))
          PuntoHistorial(
            ((h as Map<String, dynamic>)['nivel'] as num).toInt(),
            h['origen'] as String,
            DateTime.parse(h['calculado_en'] as String).toLocal(),
          ),
      ],
    );
  }
}

/// RF-20: cuestionarios (evaluación inicial por formulario y encuesta
/// diaria) y resultado del motor.
abstract class CuestionariosRepositorio {
  Future<EstadoCuestionarios> estado();

  /// Fila de `evaluaciones_iniciales` con canal = 'formulario'.
  Future<void> guardarEvaluacionInicial(Map<String, Object> fila);

  Future<EncuestaDiaria> guardarEncuestaDiaria(EncuestaDiaria e);
}

class CuestionariosSupabase implements CuestionariosRepositorio {
  CuestionariosSupabase(this._db) : _evaluacion = EvaluacionVozRepositorio(_db);

  final SupabaseClient _db;

  /// El mismo insert que usa el avatar: así formulario y voz no se separan.
  final EvaluacionVozRepositorio _evaluacion;

  @override
  Future<EstadoCuestionarios> estado() async {
    final r = await _db.rpc(
      'estado_cuestionarios',
      params: {'p_hoy': fechaLocal(DateTime.now())},
    );
    return EstadoCuestionarios.desdeJson(r as Map<String, dynamic>);
  }

  @override
  Future<void> guardarEvaluacionInicial(Map<String, Object> fila) =>
      _evaluacion.guardar({...fila, 'canal': 'formulario'});

  @override
  Future<EncuestaDiaria> guardarEncuestaDiaria(EncuestaDiaria e) async {
    final r = await _db.rpc(
      'guardar_encuesta_diaria',
      params: e.parametrosRpc(),
    );
    return EncuestaDiaria.desdeJson(r as Map<String, dynamic>);
  }
}

final cuestionariosRepositorioProvider = Provider<CuestionariosRepositorio>(
  (_) => CuestionariosSupabase(Supabase.instance.client),
);
