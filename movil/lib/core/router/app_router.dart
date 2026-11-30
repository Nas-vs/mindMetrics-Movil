import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/consentimiento/presentation/consentimiento_pagina.dart';
import '../../features/auth/inicio_sesion/presentation/inicio_sesion_pagina.dart';
import '../../features/auth/recuperar_contrasena/presentation/recuperar_contrasena_pagina.dart';
import '../../features/auth/recuperar_contrasena/presentation/restablecer_contrasena_pagina.dart';
import '../../features/auth/registro/presentation/registro_pagina.dart';
import '../../features/auth/verificacion/domain/argumentos_verificacion.dart';
import '../../features/auth/verificacion/presentation/verificacion_pagina.dart';
import '../../features/animo/presentation/registro_animo_pagina.dart';
import '../../features/avatar/presentation/conversacion_pagina.dart';
import '../../features/bienvenida/data/estado_bienvenida.dart';
import '../../features/bienvenida/presentation/bienvenida_pagina.dart';
import '../../features/actividades/presentation/actividades_pagina.dart';
import '../../features/calendario/calendario_emocional.dart';
import '../../features/citas/presentation/citas_pagina.dart';
import '../../features/cuenta/presentation/cambiar_contrasena_pagina.dart';
import '../../features/cuenta/presentation/eliminar_cuenta_pagina.dart';
import '../../features/cuestionarios/domain/encuesta_diaria.dart';
import '../../features/cuestionarios/presentation/cuestionarios_pagina.dart';
import '../../features/cuestionarios/presentation/encuesta_diaria_pagina.dart';
import '../../features/cuestionarios/presentation/formulario_inicial_pagina.dart';
import '../../features/habitos/presentation/habitos_pagina.dart';
import '../../features/onboarding/games/presentation/viewmodels/games_viewmodel.dart';
import '../../features/onboarding/games/presentation/views/games_view.dart';
import '../../features/onboarding/home/presentation/viewmodels/home_viewmodel.dart';
import '../../features/onboarding/home/presentation/views/home_view.dart';
import '../../features/onboarding/profile/presentation/viewmodels/profile_viewmodel.dart';
import '../../features/onboarding/profile/presentation/views/profile_view.dart';
import '../../features/onboarding/shell/presentation/views/main_shell_view.dart';
import '../../features/recordatorio/presentation/recordatorio_pagina.dart';
import '../widgets/con_view_model.dart';
import 'estado_evaluacion_inicial.dart';
import 'estado_recuperacion.dart';
import 'rutas.dart';

/// Router de la app (RF-10).
///
/// [haySesion] se inyecta para poder probar el router sin Supabase.
/// [refrescar] vuelve a evaluar el redirect cuando cambia la sesión
/// (ej. al cerrar sesión se envía al usuario a /login).
/// [recuperacion] lleva el estado del enlace de recuperación (RF-06); es
/// opcional para que las pruebas que no lo usan sigan igual.
/// [evaluacionInicial] lleva al avatar a quien no ha hecho la encuesta
/// inicial; [apodo] es el nickname con el que lo saluda (RF-07). Ambos son
/// opcionales por la misma razón.
GoRouter crearRouter({
  required bool Function() haySesion,
  Listenable? refrescar,
  EstadoRecuperacion? recuperacion,
  EstadoEvaluacionInicial? evaluacionInicial,
  EstadoBienvenida? bienvenida,
  String? Function()? apodo,
  String rutaInicial = Rutas.inicio,
}) {
  // Navigator raíz: las pantallas de profundidad se apilan aquí, ENCIMA del
  // shell, por eso no muestran la barra inferior (CA-2).
  final navegadorRaiz = GlobalKey<NavigatorState>(debugLabel: 'raiz');

  return GoRouter(
    navigatorKey: navegadorRaiz,
    initialLocation: rutaInicial,
    refreshListenable: Listenable.merge([
      refrescar,
      recuperacion,
      evaluacionInicial,
      bienvenida,
    ]),
    redirect: (_, estado) => redirigirPorSesion(
      estado.matchedLocation,
      haySesion: haySesion(),
      recuperando: recuperacion?.activa ?? false,
      enlaceInvalido: recuperacion?.enlaceInvalido ?? false,
      encuestaInicialPendiente: evaluacionInicial?.pendiente ?? false,
      bienvenidaPendiente: bienvenida?.pendiente ?? false,
    ),
    routes: [
      GoRoute(
        // RF-01: al terminar o saltar, se guarda la marca y sigue a RF-02.
        path: Rutas.bienvenida,
        builder: (context, _) => BienvenidaPagina(
          onTerminar: () {
            bienvenida?.completar();
            context.go(Rutas.consentimiento);
          },
        ),
      ),
      GoRoute(
        // RF-04. `extra` opcional: aviso al llegar (ej. desde RF-05 CA-7).
        path: Rutas.login,
        builder: (context, estado) => InicioSesionPagina(
          mensajeInicial: estado.extra is String
              ? estado.extra! as String
              : null,
          onOlvidoContrasena: () => context.go(Rutas.recuperarContrasena),
        ),
      ),
      GoRoute(
        // RF-06: pedir el enlace por correo. También muestra el aviso de
        // enlace vencido o usado (CA-7).
        path: Rutas.recuperarContrasena,
        builder: (_, _) => RecuperarContrasenaPagina(
          enlaceInvalido: recuperacion?.enlaceInvalido ?? false,
          onAvisoMostrado: recuperacion?.limpiarEnlaceInvalido,
        ),
      ),
      GoRoute(
        // RF-06: nueva contraseña. Solo se llega con la sesión temporal del
        // enlace (ver redirigirPorSesion).
        path: Rutas.restablecerContrasena,
        builder: (_, _) => const RestablecerContrasenaPagina(),
      ),
      GoRoute(
        // RF-02: consentimiento informado antes de crear la cuenta.
        path: Rutas.consentimiento,
        builder: (context, _) =>
            ConsentimientoPagina(onVolver: () => context.go(Rutas.login)),
      ),
      GoRoute(
        path: Rutas.registro,
        redirect: (_, estado) {
          final version = estado.extra;
          if (version is String && version.isNotEmpty) return null;
          return Rutas.consentimiento;
        },
        builder: (context, estado) => RegistroPagina(
          versionPolitica: estado.extra! as String,
          onIniciarSesion: () => context.go(Rutas.login),
        ),
      ),
      GoRoute(
        // RF-05. Desde el registro llega el correo (String); desde el login,
        // un ArgumentosVerificacion. Sin datos (ej. al reiniciar la app, o
        // cuando el router se reevalúa al crearse la sesión) no hay a quién
        // verificar: con sesión se va al Inicio y sin sesión al login.
        path: Rutas.verificacion,
        redirect: (_, estado) {
          if (ArgumentosVerificacion.desdeExtra(estado.extra) != null) {
            return null;
          }
          return haySesion() ? Rutas.inicio : Rutas.login;
        },
        builder: (_, estado) => VerificacionPagina(
          argumentos: ArgumentosVerificacion.desdeExtra(estado.extra)!,
        ),
      ),

      // CA-1: Inicio, Juegos y Perfil son ramas del shell → muestran la barra.
      // indexedStack conserva el estado de cada pestaña al cambiar entre ellas.
      StatefulShellRoute.indexedStack(
        builder: (_, _, navigationShell) =>
            MainShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Rutas.inicio,
                builder: (_, _) => ConViewModel<HomeViewModel>(
                  crear: HomeViewModel.new,
                  builder: (_, vm) => HomeView(viewModel: vm),
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Rutas.juegos,
                builder: (_, _) => ConViewModel<GamesViewModel>(
                  crear: GamesViewModel.new,
                  builder: (_, vm) => GamesView(viewModel: vm),
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: Rutas.perfil,
                builder: (_, _) => ConViewModel<ProfileViewModel>(
                  crear: ProfileViewModel.new,
                  builder: (_, vm) => ProfileView(viewModel: vm),
                ),
              ),
            ],
          ),
        ],
      ),

      // CA-2: pantallas de profundidad en el navigator raíz → sin barra.
      // Las siguientes (ej. detalle de juego, RF-15) se agregan igual.
      GoRoute(
        path: Rutas.encuesta,
        parentNavigatorKey: navegadorRaiz,
        builder: (_, _) => const RegistroAnimoPagina(), // RF-08
      ),
      GoRoute(
        // RF-11: calendario emocional del mes.
        path: Rutas.calendario,
        parentNavigatorKey: navegadorRaiz,
        builder: (_, _) => const CalendarioPagina(),
      ),
      GoRoute(
        // RF-22: activar el recordatorio diario y elegir la hora.
        path: Rutas.recordatorio,
        parentNavigatorKey: navegadorRaiz,
        builder: (_, _) => const RecordatorioPagina(),
      ),
      GoRoute(
        // Avatar conversacional: la encuesta inicial hablando con la mascota.
        // Se llega por redirect (encuesta pendiente), así que al salir se
        // navega al Inicio en vez de hacer pop.
        path: Rutas.avatar,
        parentNavigatorKey: navegadorRaiz,
        builder: (context, _) => ConversacionPagina(
          preguntarPersonaje: true, // Nimbus o Plip
          apodo: apodo?.call(),
          alSalir: (resultado) {
            switch (resultado) {
              case ResultadoConversacion.guardada:
                // Fase 6: al terminar se muestra el resultado.
                evaluacionInicial?.marcarCompleta();
                context.go(Rutas.cuestionarios);
              case ResultadoConversacion.formulario:
                // Fase 6: prefiere el formulario clásico (sigue pendiente).
                context.go(Rutas.formularioInicial);
              case ResultadoConversacion.cancelada:
                // La evaluación es obligatoria: si no quiere conversar,
                // la otra opción es el formulario.
                context.go(
                  (evaluacionInicial?.pendiente ?? false)
                      ? Rutas.formularioInicial
                      : Rutas.inicio,
                );
            }
          },
        ),
      ),
      GoRoute(
        // Evaluación inicial con el formulario de la web (obligatoria: la
        // otra opción es la mascota).
        path: Rutas.formularioInicial,
        parentNavigatorKey: navegadorRaiz,
        builder: (context, _) => FormularioInicialPagina(
          obligatoria: evaluacionInicial?.pendiente ?? false,
          alGuardar: () {
            evaluacionInicial?.marcarCompleta();
            context.go(Rutas.cuestionarios);
          },
          alSalir: () {
            if (evaluacionInicial?.pendiente ?? false) {
              context.go(Rutas.avatar); // no hay salida sin llenarla
            } else if (context.canPop()) {
              context.pop();
            } else {
              context.go(Rutas.inicio);
            }
          },
        ),
      ),
      GoRoute(
        // RF-20 + fase 6: resultado, evaluación inicial y encuesta diaria.
        path: Rutas.cuestionarios,
        parentNavigatorKey: navegadorRaiz,
        builder: (_, _) => const CuestionariosPagina(),
      ),
      GoRoute(
        // RF-20: encuesta diaria. `extra` = la de hoy si se va a editar.
        path: Rutas.encuestaDiaria,
        parentNavigatorKey: navegadorRaiz,
        builder: (_, estado) => EncuestaDiariaPagina(
          existente: estado.extra is EncuestaDiaria
              ? estado.extra! as EncuestaDiaria
              : null,
        ),
      ),
      GoRoute(
        // RF-12: actividades.
        path: Rutas.actividades,
        parentNavigatorKey: navegadorRaiz,
        builder: (_, _) => const ActividadesPagina(),
      ),
      GoRoute(
        // RF-13: hábitos del día.
        path: Rutas.habitos,
        parentNavigatorKey: navegadorRaiz,
        builder: (_, _) => const HabitosPagina(),
      ),
      GoRoute(
        // RF-21: citas con psicólogo.
        path: Rutas.citas,
        parentNavigatorKey: navegadorRaiz,
        builder: (_, _) => const CitasPagina(),
      ),
      GoRoute(
        // RF-24: cambiar contraseña.
        path: Rutas.cambiarContrasena,
        parentNavigatorKey: navegadorRaiz,
        builder: (_, _) => const CambiarContrasenaPagina(),
      ),
      GoRoute(
        // RF-25: eliminar cuenta.
        path: Rutas.eliminarCuenta,
        parentNavigatorKey: navegadorRaiz,
        builder: (_, _) => const EliminarCuentaPagina(),
      ),
    ],
  );
}

/// Regla de protección de rutas.
///
/// - Recuperando contraseña (RF-06): con la sesión temporal del enlace solo
///   se permite /restablecer-contrasena.
/// - Enlace de recuperación inválido (RF-06 CA-7): sin sesión, se muestra
///   /recuperar-contrasena con el aviso.
/// - Primera vez en el celular y sin sesión (RF-01): /bienvenida.
/// - Sin sesión, cualquier ruta que no sea pública lleva a /login (RF-04).
/// - Con sesión, /login lleva al Inicio (ya entró: p. ej. al verificar el
///   código de RF-05 o al entrar desde un celular conocido). Las demás rutas
///   públicas no se redirigen, para no interrumpir el flujo de registro y
///   verificación.
/// - Con sesión y la evaluación inicial pendiente, /login y las rutas
///   privadas llevan a /avatar. Es obligatoria: solo se puede estar en
///   /avatar (la mascota) o en /formulario-inicial (el formulario de la web)
///   hasta que una de las dos la guarde.
String? redirigirPorSesion(
  String ubicacion, {
  required bool haySesion,
  bool recuperando = false,
  bool enlaceInvalido = false,
  bool encuestaInicialPendiente = false,
  bool bienvenidaPendiente = false,
}) {
  if (haySesion && recuperando) {
    return ubicacion == Rutas.restablecerContrasena
        ? null
        : Rutas.restablecerContrasena;
  }
  if (!haySesion && enlaceInvalido) {
    return ubicacion == Rutas.recuperarContrasena
        ? null
        : Rutas.recuperarContrasena;
  }
  if (!haySesion && bienvenidaPendiente) {
    return ubicacion == Rutas.bienvenida ? null : Rutas.bienvenida;
  }
  if (haySesion) {
    final destino = encuestaInicialPendiente ? Rutas.avatar : Rutas.inicio;
    if (ubicacion == Rutas.login) return destino;
    if (!encuestaInicialPendiente ||
        ubicacion == Rutas.avatar ||
        ubicacion == Rutas.formularioInicial) {
      return null;
    }
    return Rutas.publicas.contains(ubicacion) ? null : Rutas.avatar;
  }
  if (Rutas.publicas.contains(ubicacion)) return null;
  return Rutas.login;
}

/// Convierte un Stream (ej. `supabase.auth.onAuthStateChange`) en un
/// Listenable para `refreshListenable` del router.
class RefrescoPorStream extends ChangeNotifier {
  RefrescoPorStream(Stream<Object?> stream) {
    // onError: Supabase también emite errores por este stream (p. ej. un
    // enlace vencido); el router solo necesita saber que algo cambió.
    _suscripcion = stream.listen(
      (_) => notifyListeners(),
      onError: (Object _) => notifyListeners(),
    );
  }

  late final StreamSubscription<Object?> _suscripcion;

  @override
  void dispose() {
    _suscripcion.cancel();
    super.dispose();
  }
}
