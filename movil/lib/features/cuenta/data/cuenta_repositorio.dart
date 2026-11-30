import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Errores de RF-24 y RF-25. La UI solo conoce estos valores.
enum ErrorCuenta {
  contrasenaIncorrecta,
  demasiadosIntentos,
  mismaContrasena,
  contrasenaDebil,
  sinConexion,
  servidor,
}

class CuentaExcepcion implements Exception {
  const CuentaExcepcion(this.tipo);
  final ErrorCuenta tipo;

  @override
  String toString() => 'CuentaExcepcion($tipo)';
}

String mensajeErrorCuenta(ErrorCuenta e) => switch (e) {
  ErrorCuenta.contrasenaIncorrecta => 'La contraseña actual no es correcta.',
  ErrorCuenta.demasiadosIntentos =>
    'Demasiados intentos fallidos. Espera 15 minutos y vuelve a intentarlo.',
  ErrorCuenta.mismaContrasena =>
    'La nueva contraseña debe ser distinta de la actual.',
  ErrorCuenta.contrasenaDebil =>
    'La nueva contraseña no cumple los requisitos.',
  ErrorCuenta.sinConexion =>
    'Sin conexión. Revisa tu internet e inténtalo de nuevo.',
  ErrorCuenta.servidor => 'Ocurrió un error. Inténtalo más tarde.',
};

/// RF-24 (cambiar contraseña) y RF-25 (eliminar cuenta).
class CuentaRepositorio {
  CuentaRepositorio(this._db);
  final SupabaseClient _db;

  /// RF-24: 1) confirma la actual, 2) Auth cambia la contraseña con las
  /// reglas de config.toml, 3) cierra las sesiones de otros celulares.
  /// Devuelve cuántas sesiones se cerraron.
  Future<int> cambiarContrasena({
    required String actual,
    required String nueva,
  }) async {
    try {
      final ok = await _db.rpc(
        'verificar_contrasena_actual',
        params: {'p_contrasena': actual},
      );
      if (ok != true) {
        throw const CuentaExcepcion(ErrorCuenta.contrasenaIncorrecta);
      }
      await _db.auth.updateUser(UserAttributes(password: nueva));
    } catch (e) {
      throw CuentaExcepcion(_traducir(e));
    }
    try {
      final n = await _db.rpc('cerrar_otras_sesiones');
      return (n as num?)?.toInt() ?? 0;
    } catch (_) {
      return 0; // la contraseña ya cambió; esto es complementario
    }
  }

  /// RF-25: desactiva la cuenta ya y la borra en 30 días (back de Samuel).
  /// Después cierra la sesión de este celular. Devuelve la fecha de borrado.
  Future<DateTime?> eliminarCuenta(String contrasena) async {
    DateTime? fecha;
    try {
      final r = await _db.rpc(
        'solicitar_eliminacion_cuenta',
        params: {'p_contrasena': contrasena},
      ) as Map<String, dynamic>;
      fecha = DateTime.tryParse(r['fecha_ejecucion'] as String? ?? '')
          ?.toLocal();
    } catch (e) {
      throw CuentaExcepcion(_traducir(e));
    }
    // El back ya borró las sesiones del servidor: solo falta la local.
    try {
      await _db.auth.signOut(scope: SignOutScope.local);
    } catch (_) {}
    return fecha;
  }

  static ErrorCuenta _traducir(Object e) {
    if (e is CuentaExcepcion) return e.tipo;
    if (e is SocketException ||
        e is TimeoutException ||
        e is AuthRetryableFetchException) {
      return ErrorCuenta.sinConexion;
    }
    if (e is AuthException) {
      if (e.code == 'same_password') return ErrorCuenta.mismaContrasena;
      if (e.code == 'weak_password') return ErrorCuenta.contrasenaDebil;
      return ErrorCuenta.servidor;
    }
    if (e is PostgrestException) {
      if (e.message.contains('contrasena_incorrecta')) {
        return ErrorCuenta.contrasenaIncorrecta;
      }
      if (e.message.contains('demasiados_intentos')) {
        return ErrorCuenta.demasiadosIntentos;
      }
      return ErrorCuenta.servidor;
    }
    final t = e.toString();
    if (t.contains('SocketException') || t.contains('ClientException')) {
      return ErrorCuenta.sinConexion;
    }
    return ErrorCuenta.servidor;
  }
}

final cuentaRepositorioProvider = Provider<CuentaRepositorio>(
  (_) => CuentaRepositorio(Supabase.instance.client),
);
