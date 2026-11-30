import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/rutas.dart';
import '../../../core/tema/app_tema.dart';
import '../../../core/widgets/fondo_mindmetrics.dart';
import '../../auth/compartido/presentation/fondo_auth.dart';
import '../data/cuenta_repositorio.dart';

/// RF-25: eliminar la cuenta (ruta `Rutas.eliminarCuenta`).
///
/// El back (Samuel) la desactiva de inmediato, cierra todas las sesiones,
/// cancela las citas y la borra del todo en 30 días.
class EliminarCuentaPagina extends ConsumerStatefulWidget {
  const EliminarCuentaPagina({super.key});

  @override
  ConsumerState<EliminarCuentaPagina> createState() =>
      _EliminarCuentaPaginaState();
}

class _EliminarCuentaPaginaState extends ConsumerState<EliminarCuentaPagina> {
  final _contrasena = TextEditingController();
  bool _entiendo = false;
  bool _ver = false;
  bool _eliminando = false;
  String? _error;

  @override
  void dispose() {
    _contrasena.dispose();
    super.dispose();
  }

  bool get _puede => _entiendo && _contrasena.text.isNotEmpty && !_eliminando;

  Future<void> _eliminar() async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(
          Icons.warning_amber_rounded,
          color: AppColores.destructivo,
        ),
        title: const Text('¿Eliminar tu cuenta?'),
        content: const Text(
          'Tu cuenta se desactiva ahora y se borra en 30 días. No podrás volver a entrar.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColores.destructivo,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirmar != true || !mounted) return;

    setState(() {
      _eliminando = true;
      _error = null;
    });
    final router = GoRouter.of(context);
    try {
      await ref
          .read(cuentaRepositorioProvider)
          .eliminarCuenta(_contrasena.text);
      // Sin sesión el router ya lleva al login; se pasa el aviso para que
      // el usuario sepa qué pasó.
      router.go(
        Rutas.login,
        extra: 'Tu cuenta fue desactivada y se eliminará en 30 días.',
      );
    } on CuentaExcepcion catch (e) {
      if (mounted) {
        setState(() {
          _eliminando = false;
          _error = mensajeErrorCuenta(e.tipo);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return FondoMindMetrics(
      contenido: Column(
        children: [
          Container(
            width: 96,
            height: 96,
            decoration: const BoxDecoration(
              color: AppColores.destructivo,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.person_remove_rounded,
              size: 52,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 24),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppMedidas.relleno),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const TituloTarjeta('Eliminar cuenta'),
                  const SizedBox(height: 12),
                  const Text(
                    'Esto pasará:',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  for (final t in const [
                    'Tu cuenta se desactiva de inmediato y se cierra la sesión en todos tus dispositivos.',
                    'Se cancelan tus citas pendientes con psicólogo.',
                    'En 30 días se borran para siempre tus registros de ánimo, hábitos, actividades, juegos y evaluaciones.',
                    'Si cambias de opinión antes de los 30 días, escríbenos al soporte.',
                  ])
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('•  '),
                          Expanded(child: Text(t)),
                        ],
                      ),
                    ),
                  const SizedBox(height: 16),
                  CampoConEtiqueta(
                    etiqueta: 'Escribe tu contraseña para confirmar',
                    child: TextField(
                      controller: _contrasena,
                      obscureText: !_ver,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        suffixIcon: IconButton(
                          tooltip: _ver ? 'Ocultar' : 'Mostrar',
                          icon: Icon(
                            _ver
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                          ),
                          onPressed: () => setState(() => _ver = !_ver),
                        ),
                      ),
                    ),
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _entiendo,
                    onChanged: (v) => setState(() => _entiendo = v ?? false),
                    title: const Text(
                      'Entiendo que mi cuenta y mis datos se eliminarán.',
                    ),
                  ),
                  if (_error != null)
                    Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppColores.destructivo),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
      pie: FilledButton(
        style: FilledButton.styleFrom(backgroundColor: AppColores.destructivo),
        onPressed: _puede ? _eliminar : null,
        child: _eliminando
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(color: Colors.white),
              )
            : const Text('Eliminar mi cuenta'),
      ),
    );
  }
}
