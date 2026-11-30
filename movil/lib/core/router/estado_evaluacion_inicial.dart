import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../features/recordatorio/data/almacen_clave_valor.dart';

/// Si el usuario de la sesión ya hizo la evaluación inicial (con la mascota
/// o con el formulario). Es OBLIGATORIA: mientras esté pendiente el router
/// solo deja abrir /avatar y /formulario-inicial.
enum SituacionEvaluacion {
  /// Sin sesión o consultando por primera vez: no se redirige.
  desconocida,

  /// No hay fila en `evaluaciones_iniciales` (o no se pudo confirmar).
  pendiente,

  /// Ya existe la fila (una por usuario).
  completa,
}

/// Estado de la evaluación inicial que necesita el router.
///
/// - Se recalcula solo cuando cambia el USUARIO de la sesión (iniciar o
///   cerrar sesión); los refrescos de token no consultan la base.
/// - Falla cerrado: si la consulta falla (sin red, servidor caído) queda
///   `pendiente` y se reintenta cada [reintento] hasta poder confirmar.
/// - Recuerda en el celular a quién ya se le confirmó, así quien ya la hizo
///   entra directo aunque abra la app sin internet.
class EstadoEvaluacionInicial extends ChangeNotifier {
  EstadoEvaluacionInicial({
    required this._usuarioActual,
    required this._yaTieneEvaluacion,
    Stream<Object?>? cambiosDeSesion,
    this._almacen,
    this.reintento = const Duration(seconds: 10),
  }) {
    _suscripcion = cambiosDeSesion?.listen(
      (_) => revisar(),
      onError: (Object _) {},
    );
    revisar();
  }

  /// Versión de la app: lee la sesión de Supabase y consulta
  /// `evaluaciones_iniciales` (pasa por RLS).
  factory EstadoEvaluacionInicial.supabase(
    SupabaseClient cliente, {
    AlmacenClaveValor? almacen,
  }) => EstadoEvaluacionInicial(
    usuarioActual: () => cliente.auth.currentUser?.id,
    cambiosDeSesion: cliente.auth.onAuthStateChange,
    almacen: almacen ?? AlmacenSeguro(),
    yaTieneEvaluacion: (id) async {
      final fila = await cliente
          .from('evaluaciones_iniciales')
          .select('id')
          .eq('usuario_id', id)
          .limit(1)
          .maybeSingle();
      return fila != null;
    },
  );

  final String? Function() _usuarioActual;
  final Future<bool> Function(String usuarioId) _yaTieneEvaluacion;
  final AlmacenClaveValor? _almacen;

  /// Cada cuánto se vuelve a consultar si la consulta falló.
  final Duration reintento;

  StreamSubscription<Object?>? _suscripcion;
  Timer? _temporizador;

  String? _usuario;
  SituacionEvaluacion _situacion = SituacionEvaluacion.desconocida;

  SituacionEvaluacion get situacion => _situacion;

  /// `true` mientras no se haya confirmado que ya la hizo.
  bool get pendiente => _situacion == SituacionEvaluacion.pendiente;

  static String _clave(String usuario) =>
      'evaluacion_inicial_completa_$usuario';

  /// Vuelve a consultar si cambió el usuario de la sesión.
  Future<void> revisar() async {
    final usuario = _usuarioActual();
    if (usuario == _usuario) return;
    _usuario = usuario;
    _temporizador?.cancel();
    _cambiar(SituacionEvaluacion.desconocida);
    if (usuario == null) return;

    // Ya confirmada antes en este celular: no hace falta preguntar.
    try {
      if (await _almacen?.leer(_clave(usuario)) == '1') {
        if (_usuario == usuario) _cambiar(SituacionEvaluacion.completa);
        return;
      }
    } catch (_) {}

    await _consultar(usuario);
  }

  Future<void> _consultar(String usuario) async {
    SituacionEvaluacion nueva;
    var fallo = false;
    try {
      nueva = await _yaTieneEvaluacion(usuario)
          ? SituacionEvaluacion.completa
          : SituacionEvaluacion.pendiente;
    } catch (_) {
      // Sin red o error del servidor: no se deja pasar sin confirmar.
      nueva = SituacionEvaluacion.pendiente;
      fallo = true;
    }
    // Mientras se consultaba pudo cerrar sesión o entrar otro usuario.
    if (_usuario != usuario) return;

    if (nueva == SituacionEvaluacion.completa) await _recordar(usuario);
    _cambiar(nueva);

    _temporizador?.cancel();
    if (fallo) {
      _temporizador = Timer(reintento, () {
        if (_usuario == usuario && _situacion != SituacionEvaluacion.completa) {
          _consultar(usuario);
        }
      });
    }
  }

  Future<void> _recordar(String usuario) async {
    try {
      await _almacen?.escribir(_clave(usuario), '1');
    } catch (_) {}
  }

  /// La mascota o el formulario guardaron la evaluación.
  void marcarCompleta() {
    _temporizador?.cancel();
    final usuario = _usuario;
    if (usuario != null) unawaited(_recordar(usuario));
    _cambiar(SituacionEvaluacion.completa);
  }

  void _cambiar(SituacionEvaluacion s) {
    if (s == _situacion) return;
    _situacion = s;
    notifyListeners();
  }

  @override
  void dispose() {
    _temporizador?.cancel();
    _suscripcion?.cancel();
    super.dispose();
  }
}
