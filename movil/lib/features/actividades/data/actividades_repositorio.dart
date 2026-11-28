import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../animo/domain/registro_animo.dart' show fechaLocal;
import '../../recordatorio/data/almacen_clave_valor.dart';
import '../../recordatorio/data/recordatorio_servicio.dart';
import '../domain/actividad.dart';

enum ResultadoActividad { sincronizada, pendienteSinConexion }

/// Contrato con el back de RF-12 (migraciones `rf11_calendario_emocional` y
/// `rf12_actividades`).
abstract class ActividadesRepositorio {
  /// Pendientes desde hoy (RPC `proximas_actividades`) más lo que esté en la
  /// cola sin conexión.
  Future<List<Actividad>> proximas({int limite = 30});

  /// Guarda primero en el celular y luego intenta subirla (CA-5).
  Future<ResultadoActividad> guardar(Actividad actividad);

  /// Solo con conexión (borrar sin red podría resucitar al sincronizar).
  Future<void> eliminar(String id);

  Future<void> sincronizarPendientes();
}

class ActividadesSupabase implements ActividadesRepositorio {
  ActividadesSupabase(this._db, this._almacen, {DateTime Function()? reloj})
    : _reloj = reloj ?? DateTime.now;

  final SupabaseClient _db;
  final AlmacenClaveValor _almacen;
  final DateTime Function() _reloj;

  static const _claveCola = 'rf12_cola_actividades';

  @override
  Future<List<Actividad>> proximas({int limite = 30}) async {
    final cola = await _leerCola();
    final porId = <String, Actividad>{};
    try {
      final filas = await _db.rpc(
        'proximas_actividades',
        params: {'p_limite': limite, 'p_hoy': fechaLocal(_reloj())},
      ) as List;
      for (final f in filas) {
        final a = Actividad.desdeJson(f as Map<String, dynamic>);
        porId[a.id] = a;
      }
    } catch (_) {
      if (cola.isEmpty) {
        rethrow; // sin red y sin nada guardado: que lo diga la pantalla
      }
    }
    // Lo pendiente en el celular es más nuevo que lo del servidor.
    final hoy = fechaLocal(_reloj());
    for (final a in cola.values) {
      if (a.completada || a.fecha.compareTo(hoy) < 0) {
        porId.remove(a.id);
      } else {
        porId[a.id] = a;
      }
    }
    final lista = porId.values.toList()
      ..sort((a, b) => a.momento.compareTo(b.momento));
    return lista;
  }

  @override
  Future<ResultadoActividad> guardar(Actividad actividad) async {
    final cola = await _leerCola();
    cola[actividad.id] = actividad;
    await _escribirCola(cola);
    return await _subir(actividad)
        ? ResultadoActividad.sincronizada
        : ResultadoActividad.pendienteSinConexion;
  }

  @override
  Future<void> eliminar(String id) async {
    await _db.from('actividades').delete().eq('id', id);
    await _quitar(id);
  }

  @override
  Future<void> sincronizarPendientes() async {
    for (final a in (await _leerCola()).values.toList()) {
      if (!await _subir(a)) return;
    }
  }

  /// true = ya no está en la cola (subida o rechazada por validación).
  Future<bool> _subir(Actividad a) async {
    try {
      await _db.from('actividades').upsert(a.aJson(), onConflict: 'id');
    } on PostgrestException {
      await _quitar(a.id); // rechazo de validación: reintentar no lo arregla
      rethrow;
    } catch (_) {
      return false; // sin red
    }
    await _quitar(a.id);
    return true;
  }

  Future<void> _quitar(String id) async {
    final cola = await _leerCola()
      ..remove(id);
    await _escribirCola(cola);
  }

  Future<Map<String, Actividad>> _leerCola() async {
    final t = await _almacen.leer(_claveCola);
    if (t == null || t.isEmpty) return {};
    final m = jsonDecode(t) as Map<String, dynamic>;
    return m.map(
      (k, v) => MapEntry(k, Actividad.desdeJson(v as Map<String, dynamic>)),
    );
  }

  Future<void> _escribirCola(Map<String, Actividad> cola) => _almacen.escribir(
    _claveCola,
    jsonEncode(cola.map((k, v) => MapEntry(k, v.aJson()))),
  );
}

// ---------------------------------------------------------------------
// Recordatorio de cada actividad (RF-12): notificación local
// ---------------------------------------------------------------------

abstract class RecordatoriosActividades {
  Future<bool> pedirPermiso();
  Future<void> programar(Actividad a);
  Future<void> cancelar(String idActividad);
}

/// Id de la notificación a partir del UUID. Hash FNV-1a propio (el hashCode
/// de String no está garantizado entre ejecuciones). Los ids de RF-22 son
/// AAAAMMDD (< 100 000 000), así que estos nunca chocan.
int idNotificacionActividad(String idActividad) {
  var h = 0x811c9dc5;
  for (final c in idActividad.codeUnits) {
    h = ((h ^ c) * 0x01000193) & 0x7fffffff;
  }
  return 1000000000 + h % 1000000000;
}

class RecordatoriosActividadesLocales implements RecordatoriosActividades {
  RecordatoriosActividadesLocales({
    FlutterLocalNotificationsPlugin? plugin,
    required Future<bool> Function() pedirPermisoSistema,
    DateTime Function()? reloj,
  }) : _plugin = plugin ?? FlutterLocalNotificationsPlugin(),
       _pedirPermiso = pedirPermisoSistema,
       _reloj = reloj ?? DateTime.now;

  // El plugin ya lo inicializa NotificacionesLocales en main.dart (RF-22).
  final FlutterLocalNotificationsPlugin _plugin;
  final Future<bool> Function() _pedirPermiso;
  final DateTime Function() _reloj;

  static const _detalles = NotificationDetails(
    android: AndroidNotificationDetails(
      'actividades',
      'Actividades',
      channelDescription: 'Te avisa antes de tus actividades programadas.',
    ),
    iOS: DarwinNotificationDetails(),
  );

  @override
  Future<bool> pedirPermiso() => _pedirPermiso();

  @override
  Future<void> programar(Actividad a) async {
    final cuando = a.momentoRecordatorio;
    final id = idNotificacionActividad(a.id);
    if (cuando == null || !cuando.isAfter(_reloj())) {
      await cancelar(a.id);
      return;
    }
    try {
      await _plugin.zonedSchedule(
        id: id,
        scheduledDate: tz.TZDateTime(
          tz.local,
          cuando.year,
          cuando.month,
          cuando.day,
          cuando.hour,
          cuando.minute,
        ),
        notificationDetails: _detalles,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        title: a.titulo,
        body: (a.minutosAntes ?? 0) == 0
            ? 'Es la hora de tu actividad.'
            : 'Empieza en ${a.minutosAntes} minutos.',
        payload: 'actividad',
      );
    } catch (e) {
      debugPrint('No se pudo programar el recordatorio: $e');
    }
  }

  @override
  Future<void> cancelar(String idActividad) async {
    try {
      await _plugin.cancel(id: idNotificacionActividad(idActividad));
    } catch (_) {}
  }
}

final actividadesRepositorioProvider = Provider<ActividadesRepositorio>(
  (_) => ActividadesSupabase(Supabase.instance.client, AlmacenSeguro()),
);

/// El permiso del sistema se pide con el mismo servicio de RF-22.
final recordatoriosActividadesProvider = Provider<RecordatoriosActividades>(
  (ref) => RecordatoriosActividadesLocales(
    pedirPermisoSistema: ref
        .read(recordatorioServicioProvider)
        .notificaciones
        .pedirPermiso,
  ),
);
