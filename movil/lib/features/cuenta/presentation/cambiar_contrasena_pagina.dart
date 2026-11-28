import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/tema/app_tema.dart';
import '../../../core/widgets/fondo_mindmetrics.dart';
import '../../auth/compartido/presentation/checklist_contrasena.dart';
import '../../auth/compartido/presentation/fondo_auth.dart';
import '../../auth/registro/domain/validadores_registro.dart';
import '../data/cuenta_repositorio.dart';

/// RF-24: cambiar la contraseña con la sesión iniciada (ruta
/// `Rutas.cambiarContrasena`). Usa las mismas reglas del registro (RF-03).
class CambiarContrasenaPagina extends ConsumerStatefulWidget {
  const CambiarContrasenaPagina({super.key});

  @override
  ConsumerState<CambiarContrasenaPagina> createState() =>
      _CambiarContrasenaPaginaState();
}

class _CambiarContrasenaPaginaState
    extends ConsumerState<CambiarContrasenaPagina> {
  final _form = GlobalKey<FormState>();
  final _actual = TextEditingController();
  final _nueva = TextEditingController();
  final _confirmar = TextEditingController();
  bool _ver = false;
  bool _guardando = false;
  String? _error;

  @override
  void dispose() {
    _actual.dispose();
    _nueva.dispose();
    _confirmar.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    setState(() => _error = null);
    if (!_form.currentState!.validate()) return;
    setState(() => _guardando = true);
    try {
      final cerradas = await ref
          .read(cuentaRepositorioProvider)
          .cambiarContrasena(actual: _actual.text, nueva: _nueva.text);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            cerradas > 0
                ? 'Contraseña actualizada. Cerramos la sesión en tus otros dispositivos.'
                : 'Contraseña actualizada.',
          ),
        ),
      );
      Navigator.of(context).maybePop();
    } on CuentaExcepcion catch (e) {
      if (mounted) setState(() => _error = mensajeErrorCuenta(e.tipo));
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  InputDecoration _deco(String pista) => InputDecoration(
    hintText: pista,
    suffixIcon: IconButton(
      tooltip: _ver ? 'Ocultar contraseñas' : 'Mostrar contraseñas',
      icon: Icon(
        _ver ? Icons.visibility_off_outlined : Icons.visibility_outlined,
      ),
      onPressed: () => setState(() => _ver = !_ver),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return FondoMindMetrics(
      contenido: Column(
        children: [
          const IconoCircular(Icons.lock_reset_rounded),
          const SizedBox(height: 24),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppMedidas.relleno),
              child: Form(
                key: _form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const TituloTarjeta('Cambiar contraseña'),
                    const SizedBox(height: 16),
                    CampoConEtiqueta(
                      etiqueta: 'Contraseña actual',
                      child: TextFormField(
                        controller: _actual,
                        obscureText: !_ver,
                        autofillHints: const [AutofillHints.password],
                        decoration: _deco('Tu contraseña de ahora'),
                        validator: (v) => (v == null || v.isEmpty)
                            ? 'Escribe tu contraseña actual'
                            : null,
                      ),
                    ),
                    CampoConEtiqueta(
                      etiqueta: 'Nueva contraseña',
                      child: TextFormField(
                        controller: _nueva,
                        obscureText: !_ver,
                        autofillHints: const [AutofillHints.newPassword],
                        decoration: _deco('Mínimo 8 caracteres'),
                        validator: (v) {
                          final r = ValidadoresRegistro.contrasena(v);
                          if (r != null) return r;
                          if (v == _actual.text) {
                            return 'Debe ser distinta de la actual';
                          }
                          return null;
                        },
                      ),
                    ),
                    ChecklistContrasena(controller: _nueva),
                    const SizedBox(height: 16),
                    CampoConEtiqueta(
                      etiqueta: 'Confirmar nueva contraseña',
                      child: TextFormField(
                        controller: _confirmar,
                        obscureText: !_ver,
                        decoration: _deco('Repítela'),
                        validator: (v) =>
                            ValidadoresRegistro.confirmarContrasena(
                              v,
                              _nueva.text,
                            ),
                      ),
                    ),
                    if (_error != null)
                      Text(
                        _error!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: AppColores.destructivo),
                      ),
                    const SizedBox(height: 8),
                    const Text(
                      'Por seguridad, se cerrará la sesión en tus otros dispositivos.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 13),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
      pie: BotonConLogo(
        texto: 'Guardar',
        cargando: _guardando,
        onPressed: _guardar,
      ),
    );
  }
}
