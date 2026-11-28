import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../recordatorio/data/almacen_clave_valor.dart';

/// Hábito del catálogo con su estado en un día (RF-13).
class HabitoDia {
  const HabitoDia({
    required this.id,
    required this.nombre,
    required this.icono,
    required this.completado,
  });

  final int id;
  final String nombre;

  /// Nombre del ícono de Material que guarda la tabla `habitos`.
  final String icono;
  final bool completado;

  HabitoDia conCompletado(bool v) =>
      HabitoDia(id: id, nombre: nombre, icono: icono, completado: v);

  factory HabitoDia.desdeJson(Map<String, dynamic> j) => HabitoDia(
    id: (j['id'] as num).toInt(),
    nombre: j['nombre'] as String,
    icono: j['icono'] as String? ?? '',
    completado: j['completado'] as bool? ?? false,
  );

  /// Los íconos del catálogo de la migración de RF-13.
  IconData get iconoMaterial => switch (icono) {
    'water_drop' => Icons.water_drop_outlined,
    'bedtime' => Icons.bedtime_outlined,
    'fitness_center' => Icons.fitness_center,
    'self_improvement' => Icons.self_improvement,
    'menu_book' => Icons.menu_book_outlined,
    'restaurant' => Icons.restaurant,
    'phonelink_off' => Icons.phonelink_off,
    'park' => Icons.park_outlined,
    _ => Icons.check_circle_outline,
  };
}

/// Cambio pendiente de subir (sin conexión).
class CambioHabito {
  const CambioHabito(this.fecha, this.habitoId, this.completado, this.cuando);
  final String fecha;
  final int habitoId;
  final bool completado;
  final DateTime cuando;

  String get clave => '$fecha#$habitoId';

  Map<String, dynamic> aJson() => {
    'fecha': fecha,
    'habito_id': habitoId,
    'completado': completado,
    'cuando': cuando.toUtc().toIso8601String(),
  };

  factory CambioHabito.desdeJson(Map<String, dynamic> j) => CambioHabito(
    j['fecha'] as String,
    (j['habito_id'] as num).toInt(),
    j['completado'] as bool,
    DateTime.parse(j['cuando'] as String),
  );
}

/// Contrato con el back de RF-13 (`detalle_dia`, `marcar_habito`).
abstract class HabitosRepositorio {
  /// Todos los hábitos activos con su estado en [fecha] (AAAA-MM-DD).
  Future<List<HabitoDia>> delDia(String fecha);

  /// true = quedó en el servidor; false = quedó en la cola del celular.
  Future<bool> marcar(CambioHabito cambio);

  Future<void> sincronizarPendientes();
}

class HabitosSupabase implements HabitosRepositorio {
  HabitosSupabase(this._db, this._almacen);

  final SupabaseClient _db;
  final AlmacenClaveValor _almacen;
  static const _claveCola = 'rf13_cola_habitos';

  @override
  Future<List<HabitoDia>> delDia(String fecha) async {
    final cola = await _leerCola();
    final r = await _db.rpc(
      'detalle_dia',
      params: {'p_fecha': fecha},
    ) as Map<String, dynamic>;
    final lista = <HabitoDia>[];
    for (final h in (r['habitos'] as List? ?? const [])) {
      final habito = HabitoDia.desdeJson(h as Map<String, dynamic>);
      // Lo pendiente en el celular es más nuevo que lo del servidor.
      final pendiente = cola['$fecha#${habito.id}'];
      lista.add(
        pendiente == null ? habito : habito.conCompletado(pendiente.completado),
      );
    }
    return lista;
  }

  @override
  Future<bool> marcar(CambioHabito cambio) async {
    final cola = await _leerCola();
    cola[cambio.clave] = cambio;
    await _escribirCola(cola);
    return _subir(cambio);
  }

  @override
  Future<void> sincronizarPendientes() async {
    for (final c in (await _leerCola()).values.toList()) {
      if (!await _subir(c)) return;
    }
  }

  Future<bool> _subir(CambioHabito c) async {
    try {
      await _db.rpc(
        'marcar_habito',
        params: {
          'p_fecha': c.fecha,
          'p_habito_id': c.habitoId,
          'p_completado': c.completado,
          // "Gana el más reciente": un cambio viejo no pisa uno nuevo.
          'p_actualizado_en': c.cuando.toUtc().toIso8601String(),
        },
      );
    } on PostgrestException {
      await _quitar(c.clave); // fecha_futura / habito_invalido: no se reintenta
      rethrow;
    } catch (_) {
      return false;
    }
    await _quitar(c.clave);
    return true;
  }

  Future<void> _quitar(String clave) async {
    final cola = await _leerCola()
      ..remove(clave);
    await _escribirCola(cola);
  }

  Future<Map<String, CambioHabito>> _leerCola() async {
    final t = await _almacen.leer(_claveCola);
    if (t == null || t.isEmpty) return {};
    final m = jsonDecode(t) as Map<String, dynamic>;
    return m.map(
      (k, v) => MapEntry(k, CambioHabito.desdeJson(v as Map<String, dynamic>)),
    );
  }

  Future<void> _escribirCola(Map<String, CambioHabito> cola) =>
      _almacen.escribir(
        _claveCola,
        jsonEncode(cola.map((k, v) => MapEntry(k, v.aJson()))),
      );
}

final habitosRepositorioProvider = Provider<HabitosRepositorio>(
  (_) => HabitosSupabase(Supabase.instance.client, AlmacenSeguro()),
);
