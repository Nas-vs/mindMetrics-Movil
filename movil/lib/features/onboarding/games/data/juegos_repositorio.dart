import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/juego.dart';
import '../domain/sesion_juego.dart';

/// Repositorio del catálogo de juegos (RF-14).
class JuegosRepositorio {
  JuegosRepositorio([this._cliente]);

  final SupabaseClient? _cliente;

  /// Catálogo oficial con los juegos incluidos en la app (CA-1 y CA-4).
  static const List<Juego> catalogoBase = [
    Juego(
      id: 'jardin_emocional',
      nombre: 'Jardín emocional',
      descripcionCorta:
          'Cuida tu planta diaria y cultiva hábitos de bienestar.',
      duracionAproximada: '2 - 3 min',
      objetivo: ObjetivoJuego.constancia,
      icono: Icons.local_florist_rounded,
      colorFondo: Color(0xFFE8F5E9),
    ),
    Juego(
      id: 'respiracion_sostenida',
      nombre: 'Respiración sostenida',
      descripcionCorta:
          'Técnicas de desactivación biológica para recobrar la calma.',
      duracionAproximada: '3 - 5 min',
      objetivo: ObjetivoJuego.relajarme,
      icono: Icons.air_rounded,
      colorFondo: Color(0xFFE0F2F1),
    ),
    Juego(
      id: 'memoria_emociones',
      nombre: 'Memoria de emociones',
      descripcionCorta:
          'Encuentra parejas de emociones y aprende a identificarlas.',
      duracionAproximada: '4 - 6 min',
      objetivo: ObjetivoJuego.conocerEmociones,
      icono: Icons.grid_view_rounded,
      colorFondo: Color(0xFFFFEBEE),
    ),
    Juego(
      id: 'tension_respiracion',
      nombre: 'Tensión y relajación',
      descripcionCorta:
          'Tensa y relaja grupos musculares para soltar el estrés.',
      duracionAproximada: '5 - 7 min',
      objetivo: ObjetivoJuego.relajarme,
      icono: Icons.accessibility_new_rounded,
      colorFondo: Color(0xFFEDE7F6),
    ),
    Juego(
      id: 'pensar_distinto',
      nombre: 'Pensar distinto',
      descripcionCorta:
          'Reencuadra distorsiones cognitivas con ejercicios prácticos.',
      duracionAproximada: '3 - 5 min',
      objetivo: ObjetivoJuego.pensarDistinto,
      icono: Icons.psychology_alt_rounded,
      colorFondo: Color(0xFFF3E5F5),
    ),
  ];

  /// Valor de `juegos.objetivo` en la base → enum de la app.
  static const _objetivos = {
    'relajarme': ObjetivoJuego.relajarme,
    'pensar_distinto': ObjetivoJuego.pensarDistinto,
    'conocer_emociones': ObjetivoJuego.conocerEmociones,
    'constancia': ObjetivoJuego.constancia,
  };

  /// RF-14 (back): combina las filas de la tabla `juegos` con el catálogo
  /// de la app.
  ///
  /// - La base manda en nombre, descripción, duración, objetivo, orden y
  ///   si el juego está activo.
  /// - La app pone el ícono y el color, y solo muestra juegos cuya mecánica
  ///   existe (un id que la app no conoce se ignora).
  /// - Si la base no trae filas utilizables se usa [catalogoBase].
  static List<Juego> combinarCatalogo(List<Map<String, dynamic>> filas) {
    final porId = {for (final j in catalogoBase) j.id: j};
    final conocidas = filas.where((f) => porId.containsKey(f['id'])).toList();
    // Sin filas, o una base de otra versión que no comparte ningún id.
    if (conocidas.isEmpty) return catalogoBase;

    final activas = conocidas.where((f) => f['activo'] != false).toList()
      ..sort(
        (a, b) =>
            ((a['orden'] as num?) ?? 99).compareTo((b['orden'] as num?) ?? 99),
      );
    return [
      for (final f in activas)
        porId[f['id']]!.copyWith(
          nombre: f['nombre'] as String?,
          descripcionCorta: f['descripcion_corta'] as String?,
          duracionAproximada: f['duracion_aproximada'] as String?,
          objetivo: _objetivos[f['objetivo']],
        ),
    ];
  }

  /// RF-14 (back): catálogo desde la tabla `juegos`. Sin sesión, sin red o
  /// con error, el de la app ([catalogoBase]) para que el catálogo nunca
  /// quede vacío por un fallo.
  Future<List<Juego>> catalogo() async {
    final cliente = _cliente;
    if (cliente == null || cliente.auth.currentUser == null) {
      return catalogoBase;
    }
    try {
      final filas = await cliente
          .from('juegos')
          .select(
            'id, nombre, descripcion_corta, duracion_aproximada, objetivo, orden, activo',
          )
          .order('orden');
      return combinarCatalogo(List<Map<String, dynamic>>.from(filas));
    } catch (_) {
      return catalogoBase;
    }
  }

  /// CA-3: Lee el último registro de ánimo para calcular la recomendación.
  Future<int?> obtenerUltimoNivelAnimo() async {
    final cliente = _cliente;
    final usuario = cliente?.auth.currentUser;
    if (cliente == null || usuario == null) return null;

    try {
      final fila = await cliente
          .from('registros_animo')
          .select('nivel')
          .eq('usuario_id', usuario.id)
          .order('fecha', ascending: false)
          .limit(1)
          .maybeSingle();

      return fila?['nivel'] as int?;
    } catch (_) {
      return null;
    }
  }

  /// CA-3: Regla clínica de recomendación según el ánimo (escala 1 a 5).
  String _determinarJuegoRecomendado(int? nivel) {
    return switch (nivel) {
      1 ||
      2 => 'respiracion_sostenida', // Ánimo bajo o estrés → Relajación y calma
      3 => 'memoria_emociones', // Ánimo neutro → Conocer y explorar emociones
      4 ||
      5 => 'jardin_emocional', // Ánimo positivo → Mantener hábito y constancia
      _ => 'jardin_emocional', // Sin registro previo → Bienvenida al jardín
    };
  }

  /// Retorna la lista de juegos con el recomendado en primer lugar (CA-1, CA-3).
  Future<List<Juego>> obtenerJuegos({ObjetivoJuego? filtro}) async {
    final ultimoNivel = await obtenerUltimoNivelAnimo();
    final idRecomendado = _determinarJuegoRecomendado(ultimoNivel);

    // Marcar el recomendado
    var juegos = (await catalogo()).map((j) {
      return j.id == idRecomendado ? j.copyWith(recomendado: true) : j;
    }).toList();

    // Ordenar: el recomendado siempre primero (CA-3)
    juegos.sort((a, b) {
      if (a.recomendado && !b.recomendado) return -1;
      if (!a.recomendado && b.recomendado) return 1;
      return 0;
    });

    // Aplicar filtro si el usuario seleccionó un chip (CA-2)
    if (filtro != null) {
      juegos = juegos.where((j) => j.objetivo == filtro).toList();
    }

    return juegos;
  }

  /// CA-8: Guarda la sesión de juego en `sesiones_juegos`
  /// (migración 20261128100000_rf15_rf19_juegos).
  Future<void> registrarSesionJuego(SesionJuego sesion) async {
    final cliente = _cliente;
    final usuario = cliente?.auth.currentUser;
    if (cliente == null || usuario == null) return;

    try {
      await cliente.from('sesiones_juegos').insert({
        'usuario_id': usuario.id,
        'juego_id': sesion.juegoId,
        'animo_inicial': sesion.animoInicial,
        'animo_final': sesion.animoFinal,
        'duracion_segundos': sesion.duracionSegundos,
        'completado': sesion.completado,
        'detalle': sesion.detalle,
        'creado_en': sesion.fecha.toUtc().toIso8601String(),
      });
    } catch (e) {
      // Sin conexión o rechazo del servidor: la partida no se guarda, pero
      // no se interrumpe al usuario al cerrar el juego.
      debugPrint('No se pudo guardar la sesión de juego: $e');
    }
  }
}
