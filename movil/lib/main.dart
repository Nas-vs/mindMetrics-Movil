import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/router/app_router.dart';
import 'core/router/estado_evaluacion_inicial.dart';
import 'core/router/estado_recuperacion.dart';
import 'core/router/rutas.dart';
import 'features/bienvenida/data/estado_bienvenida.dart';
import 'features/recordatorio/data/notificaciones_servicio.dart';
import 'features/recordatorio/data/recordatorio_servicio.dart';
import 'features/onboarding/core/constants/app_colors.dart';

/// Supabase local (`supabase start`). El emulador de Android ve el host en
/// 10.0.2.2; el simulador de iOS y la web usan 127.0.0.1.
/// Se pueden sobrescribir con --dart-define=SUPABASE_URL=... / SUPABASE_ANON_KEY=...
const _urlDefinida = String.fromEnvironment('SUPABASE_URL');
const _anonKey = String.fromEnvironment(
  'SUPABASE_ANON_KEY',
  // Anon key pública por defecto del Supabase CLI local (no es un secreto).
  defaultValue: 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZS1kZW1vIiwicm9sZSI6ImFub24iLCJleHAiOjE5ODM4MTI5OTZ9.CRXP1A7WOeoJeXxjNni43kdQwgnWNReilDMblYTn_I0',
);

String get _supabaseUrl {
  if (_urlDefinida.isNotEmpty) return _urlDefinida;
  // En web no existe dart:io Platform (lanzaría UnsupportedError).
  if (kIsWeb) return 'http://127.0.0.1:54321';
  return Platform.isAndroid
      ? 'http://10.0.2.2:54321'
      : 'http://127.0.0.1:54321';
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(url: _supabaseUrl, publishableKey: _anonKey);

  // RF-01 CA-4: ¿ya se vio la bienvenida en este celular?
  final bienvenida = await EstadoBienvenida.cargar();

  final cliente = Supabase.instance.client;
  final auth = cliente.auth;
  final router = crearRouter(
    haySesion: () => auth.currentSession != null,
    refrescar: RefrescoPorStream(auth.onAuthStateChange),
    // RF-06: enlace de recuperación de contraseña (mindmetrics://...).
    recuperacion: EstadoRecuperacion(auth.onAuthStateChange),
    // Encuesta inicial pendiente → el avatar la hace al entrar.
    evaluacionInicial: EstadoEvaluacionInicial.supabase(cliente),
    bienvenida: bienvenida,
    // RF-07: el nickname viaja en la sesión (app_metadata), sin consulta.
    apodo: () => auth.currentUser?.appMetadata['nickname'] as String?,
  );

  // RF-22: recordatorio diario. Tocar la notificación abre el registro de
  // ánimo (CA-4), con la app abierta o cerrada.
  final notificaciones = NotificacionesLocales();
  final abrioDesdeNotificacion = await notificaciones.inicializar(
    alTocar: () => router.push(Rutas.encuesta),
  );
  final recordatorio = RecordatorioServicio.real(
    notificaciones: notificaciones,
  );
  if (auth.currentSession != null) unawaited(recordatorio.reprogramar());
  auth.onAuthStateChange.listen((cambio) {
    if (cambio.event == AuthChangeEvent.signedIn) {
      unawaited(recordatorio.reprogramar());
    } else if (cambio.event == AuthChangeEvent.signedOut) {
      unawaited(recordatorio.cancelarTodo());
    }
  });

  runApp(
    ProviderScope(
      overrides: [recordatorioServicioProvider.overrideWithValue(recordatorio)],
      child: MyApp(router: router),
    ),
  );

  if (abrioDesdeNotificacion) {
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => router.push(Rutas.encuesta),
    );
  }
}

class MyApp extends StatelessWidget {
  const MyApp({super.key, required this.router});

  final GoRouter router;

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'MindMetrics',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: AppColors.primary),
        scaffoldBackgroundColor: AppColors.background,
      ),
      routerConfig: router,
      // Español: selector de fechas, botones y fechas de Material
      // (antes salían en inglés: "Sat, Nov 15").
      locale: const Locale('es', 'CO'),
      supportedLocales: const [Locale('es', 'CO'), Locale('es')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
    );
  }
}
