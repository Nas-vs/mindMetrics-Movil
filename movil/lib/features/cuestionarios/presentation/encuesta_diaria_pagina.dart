import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;
import 'package:uuid/uuid.dart';

import '../../../core/tema/app_tema.dart';
import '../../../core/widgets/fondo_mindmetrics.dart';
import '../../animo/domain/registro_animo.dart' show fechaLocal;
import '../../auth/compartido/presentation/fondo_auth.dart';
import '../data/cuestionarios_repositorio.dart';
import '../domain/encuesta_diaria.dart';

/// RF-20: encuesta diaria de hábitos y estrés (ruta `Rutas.encuestaDiaria`).
/// Alimenta al motor: el nivel se recalcula con los últimos 7 días.
class EncuestaDiariaPagina extends ConsumerStatefulWidget {
  const EncuestaDiariaPagina({super.key, this.existente});

  /// La de hoy, si ya la respondió (se edita: una por día).
  final EncuestaDiaria? existente;

  @override
  ConsumerState<EncuestaDiariaPagina> createState() =>
      _EncuestaDiariaPaginaState();
}

class _EncuestaDiariaPaginaState extends ConsumerState<EncuestaDiariaPagina> {
  late EncuestaDiaria _e =
      widget.existente ??
      EncuestaDiaria(id: const Uuid().v4(), fecha: fechaLocal(DateTime.now()));
  bool _guardando = false;

  Future<void> _guardar() async {
    setState(() => _guardando = true);
    try {
      await ref
          .read(cuestionariosRepositorioProvider)
          .guardarEncuestaDiaria(_e);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Encuesta guardada. Actualizaremos tu resultado.'),
        ),
      );
      Navigator.of(context).pop(true);
    } on PostgrestException {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Revisa las horas: no pueden pasar de 24.'),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Sin conexión. Inténtalo de nuevo.')),
        );
      }
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  Widget _horas(
    String titulo,
    double valor,
    ValueChanged<double> cambiar, {
    double max = 24,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        '$titulo: ${valor.toStringAsFixed(valor % 1 == 0 ? 0 : 1)} h',
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      Slider(
        value: valor.clamp(0, max).toDouble(),
        max: max,
        divisions: (max * 2).toInt(),
        label: valor.toStringAsFixed(1),
        onChanged: (v) => setState(() => cambiar(v)),
      ),
    ],
  );

  Widget _escala(String titulo, int valor, ValueChanged<int> cambiar) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        '$titulo: $valor / 10',
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      Slider(
        value: valor.toDouble(),
        min: 1,
        max: 10,
        divisions: 9,
        label: '$valor',
        onChanged: (v) => setState(() => cambiar(v.round())),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    return FondoMindMetrics(
      contenido: Column(
        children: [
          const IconoCircular(Icons.today_rounded),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppMedidas.relleno),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TituloTarjeta(
                    widget.existente == null
                        ? '¿Cómo fue tu día?'
                        : 'Edita tu día',
                  ),
                  const SizedBox(height: 12),
                  _horas(
                    'Dormiste',
                    _e.hrSueno,
                    (v) => _e = _e.copyWith(hrSueno: v),
                  ),
                  _horas(
                    'Trabajaste o estudiaste',
                    _e.hrTrabajo,
                    (v) => _e = _e.copyWith(hrTrabajo: v),
                  ),
                  _horas(
                    'Pantallas (sin contar trabajo)',
                    _e.hrPantalla,
                    (v) => _e = _e.copyWith(hrPantalla: v),
                  ),
                  _horas(
                    'Actividad física',
                    _e.hrActFis,
                    (v) => _e = _e.copyWith(hrActFis: v),
                    max: 12,
                  ),
                  if (!_e.horasValidas)
                    const Text(
                      'Sueño + trabajo + actividad física no pueden pasar de 24 horas.',
                      style: TextStyle(color: AppColores.destructivo),
                    ),
                  const Divider(),
                  _escala(
                    'Estrés por el trabajo',
                    _e.estresLaboral,
                    (v) => _e = _e.copyWith(estresLaboral: v),
                  ),
                  _escala(
                    'Estrés por los estudios',
                    _e.estresAcademico,
                    (v) => _e = _e.copyWith(estresAcademico: v),
                  ),
                  _escala(
                    'Estrés por el dinero',
                    _e.estresFinanc,
                    (v) => _e = _e.copyWith(estresFinanc: v),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Compartí con otras personas'),
                    value: _e.interaccionSocial,
                    onChanged: (v) =>
                        setState(() => _e = _e.copyWith(interaccionSocial: v)),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Me di un tiempo para mí'),
                    value: _e.autocuidado,
                    onChanged: (v) =>
                        setState(() => _e = _e.copyWith(autocuidado: v)),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      pie: BotonConLogo(
        texto: 'Guardar',
        cargando: _guardando,
        onPressed: _e.horasValidas ? _guardar : null,
      ),
    );
  }
}
