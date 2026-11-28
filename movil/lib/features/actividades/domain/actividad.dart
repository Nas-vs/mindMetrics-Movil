import 'package:flutter/material.dart';

/// Categorías permitidas por el CHECK de `public.actividades` (RF-11/RF-12).
enum CategoriaActividad {
  salud('salud', 'Salud', Icons.favorite_outline),
  ejercicio('ejercicio', 'Ejercicio', Icons.fitness_center),
  estudio('estudio', 'Estudio', Icons.menu_book_outlined),
  trabajo('trabajo', 'Trabajo', Icons.work_outline),
  ocio('ocio', 'Ocio', Icons.sports_esports_outlined),
  social('social', 'Social', Icons.people_outline),
  bienestar('bienestar', 'Bienestar', Icons.self_improvement),
  otro('otro', 'Otro', Icons.more_horiz);

  const CategoriaActividad(this.clave, this.etiqueta, this.icono);
  final String clave;
  final String etiqueta;
  final IconData icono;

  static CategoriaActividad deClave(String? c) =>
      values.firstWhere((v) => v.clave == c, orElse: () => otro);
}

/// RF-12: actividad programada por el usuario.
///
/// El [id] lo genera el celular (UUID) para poder crearla sin conexión
/// (CA-5); [actualizadoEnCliente] resuelve conflictos: el back descarta una
/// edición más vieja que la guardada (trigger `a_rechazar_edicion_vieja`).
class Actividad {
  const Actividad({
    required this.id,
    required this.titulo,
    required this.categoria,
    required this.fecha,
    this.hora,
    this.tieneRecordatorio = false,
    this.minutosAntes,
    this.completada = false,
    required this.actualizadoEnCliente,
  });

  final String id;
  final String titulo;
  final CategoriaActividad categoria;

  /// Día local AAAA-MM-DD.
  final String fecha;

  /// HH:MM o null si es "en cualquier momento del día".
  final String? hora;
  final bool tieneRecordatorio;
  final int? minutosAntes;
  final bool completada;
  final DateTime actualizadoEnCliente;

  static const maxTitulo = 100;
  static const minutosPermitidos = [0, 5, 10, 15, 30, 60, 120];

  /// Fecha y hora local de la actividad (las 00:00 si no tiene hora).
  DateTime get momento {
    final p = fecha.split('-').map(int.parse).toList();
    final h = hora?.split(':').map(int.parse).toList() ?? const [0, 0];
    return DateTime(p[0], p[1], p[2], h[0], h[1]);
  }

  /// Cuándo debe sonar el recordatorio, o null si no aplica.
  DateTime? get momentoRecordatorio {
    if (!tieneRecordatorio || completada || hora == null) return null;
    return momento.subtract(Duration(minutes: minutosAntes ?? 0));
  }

  Actividad copyWith({
    String? titulo,
    CategoriaActividad? categoria,
    String? fecha,
    String? Function()? hora,
    bool? tieneRecordatorio,
    int? Function()? minutosAntes,
    bool? completada,
    DateTime? actualizadoEnCliente,
  }) => Actividad(
    id: id,
    titulo: titulo ?? this.titulo,
    categoria: categoria ?? this.categoria,
    fecha: fecha ?? this.fecha,
    hora: hora != null ? hora() : this.hora,
    tieneRecordatorio: tieneRecordatorio ?? this.tieneRecordatorio,
    minutosAntes: minutosAntes != null ? minutosAntes() : this.minutosAntes,
    completada: completada ?? this.completada,
    actualizadoEnCliente: actualizadoEnCliente ?? this.actualizadoEnCliente,
  );

  /// Fila para `upsert` en `public.actividades` (usuario_id lo pone el back).
  Map<String, dynamic> aJson() => {
    'id': id,
    'titulo': titulo.trim(),
    'categoria': categoria.clave,
    'fecha': fecha,
    'hora': hora,
    'tiene_recordatorio': tieneRecordatorio,
    // CHECK: los minutos solo con recordatorio
    'recordatorio_minutos_antes': tieneRecordatorio
        ? (minutosAntes ?? 0)
        : null,
    'completada': completada,
    'actualizado_en_cliente': actualizadoEnCliente.toUtc().toIso8601String(),
  };

  factory Actividad.desdeJson(Map<String, dynamic> j) {
    final hora = j['hora'] as String?;
    return Actividad(
      id: j['id'] as String,
      titulo: j['titulo'] as String,
      categoria: CategoriaActividad.deClave(j['categoria'] as String?),
      fecha: j['fecha'] as String,
      // Postgres devuelve "18:00:00"; la app usa "18:00".
      hora: hora?.substring(0, 5),
      tieneRecordatorio: j['tiene_recordatorio'] as bool? ?? false,
      minutosAntes: (j['recordatorio_minutos_antes'] as num?)?.toInt(),
      completada: j['completada'] as bool? ?? false,
      actualizadoEnCliente:
          DateTime.tryParse(j['actualizado_en_cliente'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
    );
  }

  /// Validación de la pantalla (los mismos límites que la tabla).
  static String? validarTitulo(String? t) {
    final v = t?.trim() ?? '';
    if (v.isEmpty) return 'Escribe qué vas a hacer';
    if (v.length > maxTitulo) return 'Máximo $maxTitulo caracteres';
    return null;
  }
}

/// HH:MM de un TimeOfDay.
String horaTexto(TimeOfDay t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
