import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../animo/domain/registro_animo.dart' show fechaLocal;

class Psicologo {
  const Psicologo({
    required this.id,
    required this.nombre,
    required this.especialidad,
    this.descripcion,
    required this.modalidades,
  });

  final String id;
  final String nombre;
  final String especialidad;
  final String? descripcion;

  /// 'presencial' y/o 'virtual'
  final List<String> modalidades;

  factory Psicologo.desdeJson(Map<String, dynamic> j) => Psicologo(
    id: j['id'] as String,
    nombre: j['nombre'] as String,
    especialidad: j['especialidad'] as String,
    descripcion: j['descripcion'] as String?,
    modalidades: [for (final m in j['modalidades'] as List) m as String],
  );
}

class Cita {
  const Cita({
    required this.id,
    required this.psicologo,
    required this.especialidad,
    required this.inicio,
    required this.fin,
    required this.modalidad,
    this.motivo,
    required this.estado,
    required this.cancelable,
  });

  final String id;
  final String psicologo;
  final String especialidad;
  final DateTime inicio;
  final DateTime fin;
  final String modalidad;
  final String? motivo;

  /// 'pendiente' | 'confirmada' | 'cancelada' | 'completada'
  final String estado;
  final bool cancelable;

  bool get activa => estado == 'pendiente' || estado == 'confirmada';

  factory Cita.desdeJson(Map<String, dynamic> j) => Cita(
    id: j['id'] as String,
    psicologo: j['psicologo'] as String,
    especialidad: j['especialidad'] as String? ?? '',
    inicio: DateTime.parse(j['inicio'] as String).toLocal(),
    fin: DateTime.parse(j['fin'] as String).toLocal(),
    modalidad: j['modalidad'] as String,
    motivo: j['motivo'] as String?,
    estado: j['estado'] as String,
    cancelable: j['cancelable'] as bool? ?? false,
  );
}

/// Error del back traducido a un texto para el usuario.
class CitaExcepcion implements Exception {
  const CitaExcepcion(this.mensaje);
  final String mensaje;

  @override
  String toString() => mensaje;

  /// Los códigos son los `raise exception` de la migración de RF-21.
  static CitaExcepcion desde(Object e) {
    final texto = e is PostgrestException ? e.message : e.toString();
    if (texto.contains('cupo_ocupado')) {
      return const CitaExcepcion(
        'Alguien acaba de tomar ese horario. Elige otro.',
      );
    }
    if (texto.contains('limite_citas')) {
      return const CitaExcepcion(
        'Ya tienes 2 citas activas. Cancela una para agendar otra.',
      );
    }
    if (texto.contains('muy_pronto')) {
      return const CitaExcepcion(
        'Agenda con al menos 2 horas de anticipación.',
      );
    }
    if (texto.contains('muy_tarde_para_cancelar')) {
      return const CitaExcepcion(
        'Ya no se puede cancelar: faltan menos de 2 horas.',
      );
    }
    if (texto.contains('fuera_de_horario') ||
        texto.contains('modalidad_no_disponible')) {
      return const CitaExcepcion('Ese horario ya no está disponible.');
    }
    if (e is PostgrestException) {
      return CitaExcepcion('No se pudo completar: $texto');
    }
    return const CitaExcepcion('Sin conexión. Inténtalo de nuevo.');
  }
}

/// Contrato con el back de RF-21 (migración 20261128110000_rf21_citas).
abstract class CitasRepositorio {
  Future<List<Psicologo>> psicologos();
  Future<List<DateTime>> horarios(String psicologoId, {int dias = 14});
  Future<void> agendar({
    required String psicologoId,
    required DateTime inicio,
    required String modalidad,
    String? motivo,
  });
  Future<void> cancelar(String citaId);
  Future<List<Cita>> misCitas();
}

class CitasSupabase implements CitasRepositorio {
  CitasSupabase(this._db);
  final SupabaseClient _db;

  @override
  Future<List<Psicologo>> psicologos() async {
    final filas = await _db
        .from('psicologos')
        .select('id, nombre, especialidad, descripcion, modalidades')
        .order('nombre');
    return [for (final f in filas) Psicologo.desdeJson(f)];
  }

  @override
  Future<List<DateTime>> horarios(String psicologoId, {int dias = 14}) async {
    final filas = await _db.rpc(
      'horarios_disponibles',
      params: {
        'p_psicologo': psicologoId,
        'p_desde': fechaLocal(DateTime.now()),
        'p_dias': dias,
      },
    ) as List;
    return [
      for (final f in filas)
        DateTime.parse((f as Map<String, dynamic>)['inicio'] as String)
            .toLocal(),
    ];
  }

  @override
  Future<void> agendar({
    required String psicologoId,
    required DateTime inicio,
    required String modalidad,
    String? motivo,
  }) async {
    try {
      await _db.rpc(
        'agendar_cita',
        params: {
          'p_psicologo': psicologoId,
          'p_inicio': inicio.toUtc().toIso8601String(),
          'p_modalidad': modalidad,
          'p_motivo': (motivo?.trim().isEmpty ?? true) ? null : motivo!.trim(),
        },
      );
    } catch (e) {
      throw CitaExcepcion.desde(e);
    }
  }

  @override
  Future<void> cancelar(String citaId) async {
    try {
      await _db.rpc('cancelar_cita', params: {'p_id': citaId});
    } catch (e) {
      throw CitaExcepcion.desde(e);
    }
  }

  @override
  Future<List<Cita>> misCitas() async {
    final r = await _db.rpc('mis_citas') as List;
    return [for (final c in r) Cita.desdeJson(c as Map<String, dynamic>)];
  }
}

final citasRepositorioProvider = Provider<CitasRepositorio>(
  (_) => CitasSupabase(Supabase.instance.client),
);
