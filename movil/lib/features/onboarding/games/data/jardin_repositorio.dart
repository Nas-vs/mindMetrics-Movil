import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/planta.dart';

/// Repositorio para la persistencia y lógica del Jardín Emocional (RF-16).
class JardinRepositorio {
  JardinRepositorio([this._cliente]);

  final SupabaseClient? _cliente;
  static const _clavePlanta = 'jardin_planta_activa';

  /// Catálogo clínico de frases amables al tocar la planta (CA-6).
  static const List<String> mensajesDeAnimo = [
    'Cuidarte cada día es tu mayor fortaleza.',
    'Paso a paso, como crecen las flores.',
    'Hoy es un buen día para ser amable contigo mismo.',
    'Incluso los días nublados ayudan a crecer.',
    'Tu bienestar florece a tu propio ritmo.',
    'Gracias por dedicarte este momento hoy.',
    'Tus emociones tienen un lugar seguro aquí.',
    'La constancia riega la calma interior.',
  ];

  /// CA-1: Lee la planta guardada en el dispositivo (o null si es la primera vez).
  Future<Planta?> obtenerPlanta() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonStr = prefs.getString(_clavePlanta);
      if (jsonStr == null) return null;

      final map = jsonDecode(jsonStr) as Map<String, dynamic>;
      return Planta.fromMap(map);
    } catch (_) {
      return null;
    }
  }

  /// CA-1 y CA-3: Guarda o actualiza la planta en almacenamiento local.
  Future<void> guardarPlanta(Planta planta) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonStr = jsonEncode(planta.toMap());
      await prefs.setString(_clavePlanta, jsonStr);
    } catch (_) {}
  }

  /// CA-2: Calcula cuántas gotas de agua tiene disponibles el usuario.
  /// Cada registro de ánimo otorga 1 gota.
  Future<int> obtenerGotasDisponibles(int totalRiegosRealizados) async {
    int diasRegistrados = 0;
    final cliente = _cliente;
    final usuario = cliente?.auth.currentUser;

    if (cliente != null && usuario != null) {
      try {
        final respuesta = await cliente
            .from('registros_animo')
            .select('fecha')
            .eq('usuario_id', usuario.id);
        diasRegistrados = (respuesta as List).length;
      } catch (_) {}
    }

    // Regla amable: 1 gota de bienvenida + días registrados - riegos hechos
    final gotasTotales = max(1, diasRegistrados + 1);
    final disponibles = gotasTotales - totalRiegosRealizados;
    return max(0, disponibles);
  }

  /// CA-5: Calcula los días de racha del usuario y las decoraciones desbloqueadas.
  Future<int> obtenerDiasRacha() async {
    final cliente = _cliente;
    final usuario = cliente?.auth.currentUser;
    if (cliente == null || usuario == null) {
      return 7; // Racha de demostración si no hay red
    }

    try {
      final respuesta = await cliente
          .from('registros_animo')
          .select('fecha')
          .eq('usuario_id', usuario.id)
          .order('fecha', ascending: false)
          .limit(30);

      final lista = respuesta as List;
      return lista.isNotEmpty ? lista.length : 1;
    } catch (_) {
      return 1;
    }
  }

  // -------------------------------------------------------------------
  // Back de RF-16 (migración 20261128100000_rf15_rf19_juegos): la planta y
  // las gotas viven en el servidor. Si no hay sesión o red, se usa la copia
  // local de arriba para que el jardín siga funcionando.
  // -------------------------------------------------------------------

  /// CA-1 a CA-5 en una llamada: planta, gotas, racha y si estuvo ausente.
  /// Null = no se pudo consultar el servidor.
  Future<EstadoJardin?> estadoServidor() async {
    final cliente = _cliente;
    if (cliente == null || cliente.auth.currentUser == null) return null;
    try {
      final r = await cliente.rpc('jardin_estado', params: {'p_hoy': _hoy()});
      final estado = EstadoJardin.desdeJson(r as Map<String, dynamic>);
      final planta = estado.planta;
      if (planta != null) {
        await guardarPlanta(planta); // copia local
        return estado;
      }
      // La planta se adoptó antes de existir el back (solo en el celular):
      // se sube con el mismo nombre y tipo.
      final local = await obtenerPlanta();
      if (local != null) {
        final subida = await cliente.rpc(
          'adoptar_planta',
          params: {'p_nombre': local.nombre, 'p_tipo': local.tipo.name},
        );
        return EstadoJardin.desdeJson(subida as Map<String, dynamic>);
      }
      return estado;
    } catch (_) {
      return null;
    }
  }

  /// CA-1: adopta la planta en el servidor. Null = sin conexión.
  Future<EstadoJardin?> adoptarEnServidor(
    TipoPlanta tipo,
    String nombre,
  ) async {
    final cliente = _cliente;
    if (cliente == null || cliente.auth.currentUser == null) return null;
    try {
      final r = await cliente.rpc(
        'adoptar_planta',
        params: {'p_nombre': nombre, 'p_tipo': tipo.name},
      );
      return EstadoJardin.desdeJson(r as Map<String, dynamic>);
    } on PostgrestException catch (e) {
      // Ya tenía planta (p. ej. adoptada en otro celular): se usa esa.
      if (e.message.contains('ya_tiene_planta')) return estadoServidor();
      return null;
    } catch (_) {
      return null;
    }
  }

  /// CA-2: riega en el servidor (gasta una gota). Null = sin conexión.
  Future<EstadoJardin?> regarEnServidor() async {
    final cliente = _cliente;
    if (cliente == null || cliente.auth.currentUser == null) return null;
    try {
      final r = await cliente.rpc('regar_planta', params: {'p_hoy': _hoy()});
      final estado = EstadoJardin.desdeJson(r as Map<String, dynamic>);
      if (estado.planta != null) await guardarPlanta(estado.planta!);
      return estado;
    } on PostgrestException {
      // sin_gotas o sin_planta: se devuelve el estado real del servidor.
      return estadoServidor();
    } catch (_) {
      return null;
    }
  }

  static String _hoy() {
    final d = DateTime.now();
    return '${d.year.toString().padLeft(4, '0')}-'
        '${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  /// CA-4: Revisa si el usuario pasó más de un día sin ingresar ("Tu jardín te estaba esperando").
  bool estabaAusente(Planta? planta) {
    if (planta == null) return false;
    final horasSinEntrar = DateTime.now()
        .difference(planta.ultimoAcceso)
        .inHours;
    return horasSinEntrar >= 24;
  }

  /// CA-6: Elige un mensaje de ánimo aleatorio del catálogo.
  String obtenerMensajeAleatorio() {
    final random = Random();
    return mensajesDeAnimo[random.nextInt(mensajesDeAnimo.length)];
  }
}

/// Respuesta de `jardin_estado`, `adoptar_planta` y `regar_planta`.
class EstadoJardin {
  const EstadoJardin({
    required this.planta,
    required this.gotasDisponibles,
    required this.racha,
    required this.estabaAusente,
  });

  final Planta? planta;
  final int gotasDisponibles;
  final int racha;
  final bool estabaAusente;

  factory EstadoJardin.desdeJson(Map<String, dynamic> j) {
    final p = j['planta'] as Map<String, dynamic>?;
    return EstadoJardin(
      planta: p == null
          ? null
          : Planta(
              id: 'servidor',
              nombre: p['nombre'] as String,
              tipo: TipoPlanta.values.byName(p['tipo'] as String),
              totalRiegos: (p['total_riegos'] as num).toInt(),
              fechaCreacion: DateTime.parse(p['creado_en'] as String).toLocal(),
              ultimoAcceso: DateTime.parse(p['ultimo_acceso'] as String)
                  .toLocal(),
            ),
      gotasDisponibles: (j['gotas_disponibles'] as num?)?.toInt() ?? 0,
      racha: (j['racha'] as num?)?.toInt() ?? 0,
      estabaAusente: j['estaba_ausente'] as bool? ?? false,
    );
  }
}
