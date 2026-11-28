import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/tema/app_tema.dart';
import '../../../core/widgets/fondo_mindmetrics.dart';
import '../../animo/domain/registro_animo.dart' show fechaLocal;
import '../../auth/compartido/presentation/fondo_auth.dart';
import '../data/actividades_repositorio.dart';
import '../domain/actividad.dart';
import 'actividades_vista_modelo.dart';

/// RF-12: registrar y completar actividades (ruta `Rutas.actividades`).
class ActividadesPagina extends ConsumerStatefulWidget {
  const ActividadesPagina({super.key});

  @override
  ConsumerState<ActividadesPagina> createState() => _ActividadesPaginaState();
}

class _ActividadesPaginaState extends ConsumerState<ActividadesPagina> {
  // Se crea en initState y no con `late final _vm = …..cargar()`: cargar()
  // avisa a los oyentes al instante, y el oyente leía `_vm` mientras se
  // estaba creando → se volvía a crear sin fin (congelaba la app / ANR).
  late final ActividadesVistaModelo _vm;

  @override
  void initState() {
    super.initState();
    _vm = ActividadesVistaModelo(
      ref.read(actividadesRepositorioProvider),
      ref.read(recordatoriosActividadesProvider),
    );
    _vm.addListener(_mostrarAviso);
    _vm.cargar();
  }

  @override
  void dispose() {
    _vm.dispose();
    super.dispose();
  }

  void _mostrarAviso() {
    final aviso = _vm.aviso;
    if (aviso == null || !mounted) return;
    _vm.limpiarAviso();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(aviso)));
  }

  Future<void> _abrirFormulario([Actividad? existente]) async {
    final resultado = await showModalBottomSheet<Actividad>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => Theme(
        data: AppTema.claro(),
        child: FormularioActividad(
          inicial: existente ?? _vm.nueva(),
          hoy: _vm.hoy,
        ),
      ),
    );
    if (resultado != null) await _vm.guardar(resultado);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _vm,
      builder: (context, _) => FondoMindMetrics(
        contenido: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Center(child: IconoCircular(Icons.event_note_rounded)),
            const SizedBox(height: 16),
            const TituloTarjeta('Mis actividades'),
            const SizedBox(height: 16),
            if (_vm.cargando)
              const Padding(
                padding: EdgeInsets.only(top: 60),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_vm.error != null)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(AppMedidas.relleno),
                  child: Column(
                    children: [
                      Text(_vm.error!, textAlign: TextAlign.center),
                      TextButton(
                        onPressed: _vm.cargar,
                        child: const Text('Reintentar'),
                      ),
                    ],
                  ),
                ),
              )
            else if (_vm.actividades.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(AppMedidas.relleno),
                  child: Text(
                    'No tienes actividades pendientes.\n'
                    'Planear pequeñas metas ayuda a tu bienestar.',
                    textAlign: TextAlign.center,
                  ),
                ),
              )
            else
              for (final dia in _vm.porDia.entries) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 12, 4, 6),
                  child: Text(
                    etiquetaDia(dia.key, _vm.hoy),
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      color: AppColores.grafico2,
                    ),
                  ),
                ),
                for (final a in dia.value)
                  Card(
                    child: ListTile(
                      leading: Checkbox(
                        value: a.completada,
                        onChanged: (_) => _vm.alternarCompletada(a),
                      ),
                      title: Text(a.titulo),
                      subtitle: Text(
                        [
                          a.categoria.etiqueta,
                          if (a.hora != null) a.hora!,
                          if (a.tieneRecordatorio)
                            '🔔 ${a.minutosAntes ?? 0} min antes',
                        ].join(' · '),
                      ),
                      trailing: PopupMenuButton<String>(
                        onSelected: (op) => op == 'editar'
                            ? _abrirFormulario(a)
                            : _vm.eliminar(a),
                        itemBuilder: (_) => const [
                          PopupMenuItem(value: 'editar', child: Text('Editar')),
                          PopupMenuItem(
                            value: 'eliminar',
                            child: Text('Eliminar'),
                          ),
                        ],
                      ),
                      onTap: () => _abrirFormulario(a),
                    ),
                  ),
              ],
          ],
        ),
        pie: BotonConLogo(
          texto: 'Nueva actividad',
          cargando: _vm.guardando,
          onPressed: _vm.cargando ? null : () => _abrirFormulario(),
        ),
      ),
    );
  }
}

/// "Hoy", "Mañana" o "Lunes 30 de noviembre".
String etiquetaDia(String fecha, String hoy) {
  if (fecha == hoy) return 'Hoy';
  final p = hoy.split('-').map(int.parse).toList();
  if (fecha == fechaLocal(DateTime(p[0], p[1], p[2] + 1))) return 'Mañana';
  const dias = [
    'Lunes',
    'Martes',
    'Miércoles',
    'Jueves',
    'Viernes',
    'Sábado',
    'Domingo',
  ];
  const meses = [
    'enero',
    'febrero',
    'marzo',
    'abril',
    'mayo',
    'junio',
    'julio',
    'agosto',
    'septiembre',
    'octubre',
    'noviembre',
    'diciembre',
  ];
  final f = fecha.split('-').map(int.parse).toList();
  final d = DateTime(f[0], f[1], f[2]);
  return '${dias[d.weekday - 1]} ${d.day} de ${meses[d.month - 1]}';
}

/// Formulario de crear o editar (hoja inferior). Devuelve la actividad con
/// los cambios, o null si cancela.
class FormularioActividad extends StatefulWidget {
  const FormularioActividad({
    super.key,
    required this.inicial,
    required this.hoy,
  });

  final Actividad inicial;
  final String hoy;

  @override
  State<FormularioActividad> createState() => _FormularioActividadState();
}

class _FormularioActividadState extends State<FormularioActividad> {
  final _form = GlobalKey<FormState>();
  late final _titulo = TextEditingController(text: widget.inicial.titulo);
  late Actividad _a = widget.inicial;

  bool get _esNueva => widget.inicial.titulo.isEmpty;

  @override
  void dispose() {
    _titulo.dispose();
    super.dispose();
  }

  Future<void> _elegirFecha() async {
    final p = _a.fecha.split('-').map(int.parse).toList();
    final h = widget.hoy.split('-').map(int.parse).toList();
    final hoy = DateTime(h[0], h[1], h[2]);
    final actual = DateTime(p[0], p[1], p[2]);
    final elegida = await showDatePicker(
      context: context,
      initialDate: actual.isBefore(hoy) ? hoy : actual,
      firstDate: hoy,
      lastDate: hoy.add(const Duration(days: 365)),
    );
    if (elegida != null) {
      setState(() => _a = _a.copyWith(fecha: fechaLocal(elegida)));
    }
  }

  Future<void> _elegirHora() async {
    final p = _a.hora?.split(':').map(int.parse).toList();
    final elegida = await showTimePicker(
      context: context,
      initialTime: p == null
          ? const TimeOfDay(hour: 8, minute: 0)
          : TimeOfDay(hour: p[0], minute: p[1]),
    );
    if (elegida != null) {
      setState(() => _a = _a.copyWith(hora: () => horaTexto(elegida)));
    }
  }

  void _guardar() {
    if (!_form.currentState!.validate()) return;
    Navigator.pop(context, _a.copyWith(titulo: _titulo.text.trim()));
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: AppMedidas.relleno,
        right: AppMedidas.relleno,
        top: AppMedidas.relleno,
        bottom: MediaQuery.viewInsetsOf(context).bottom + AppMedidas.relleno,
      ),
      child: Form(
        key: _form,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              TituloTarjeta(_esNueva ? 'Nueva actividad' : 'Editar actividad'),
              const SizedBox(height: 16),
              CampoConEtiqueta(
                etiqueta: '¿Qué vas a hacer?',
                child: TextFormField(
                  controller: _titulo,
                  maxLength: Actividad.maxTitulo,
                  textCapitalization: TextCapitalization.sentences,
                  validator: Actividad.validarTitulo,
                  decoration: const InputDecoration(
                    hintText: 'Ej. Caminar 20 minutos',
                  ),
                ),
              ),
              const Text(
                'Categoría',
                style: TextStyle(fontWeight: FontWeight.w500),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final c in CategoriaActividad.values)
                    ChoiceChip(
                      avatar: Icon(c.icono, size: 18),
                      label: Text(c.etiqueta),
                      selected: _a.categoria == c,
                      onSelected: (_) =>
                          setState(() => _a = _a.copyWith(categoria: c)),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _elegirFecha,
                      icon: const Icon(Icons.calendar_today_outlined),
                      label: Text(etiquetaDia(_a.fecha, widget.hoy)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _elegirHora,
                      icon: const Icon(Icons.schedule),
                      label: Text(_a.hora ?? 'Sin hora'),
                    ),
                  ),
                ],
              ),
              if (_a.hora != null)
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => setState(
                      () => _a = _a.copyWith(
                        hora: () => null,
                        tieneRecordatorio: false,
                        minutosAntes: () => null,
                      ),
                    ),
                    child: const Text('Quitar hora'),
                  ),
                ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Recordármelo'),
                subtitle: Text(
                  _a.hora == null
                      ? 'Elige una hora para activar el recordatorio'
                      : 'Te llega una notificación antes',
                ),
                value: _a.tieneRecordatorio,
                onChanged: _a.hora == null
                    ? null
                    : (v) => setState(
                        () => _a = _a.copyWith(
                          tieneRecordatorio: v,
                          minutosAntes: () =>
                              v ? (_a.minutosAntes ?? 15) : null,
                        ),
                      ),
              ),
              if (_a.tieneRecordatorio)
                DropdownButtonFormField<int>(
                  initialValue: _a.minutosAntes ?? 15,
                  decoration: const InputDecoration(
                    labelText: '¿Cuánto antes?',
                  ),
                  items: [
                    for (final m in Actividad.minutosPermitidos)
                      DropdownMenuItem(
                        value: m,
                        child: Text(
                          m == 0
                              ? 'A la hora'
                              : m < 60
                              ? '$m minutos'
                              : '${m ~/ 60} h',
                        ),
                      ),
                  ],
                  onChanged: (m) =>
                      setState(() => _a = _a.copyWith(minutosAntes: () => m)),
                ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _guardar,
                child: Text(_esNueva ? 'Guardar' : 'Actualizar'),
              ),
              EnlaceAuth(
                texto: 'Cancelar',
                secundario: true,
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
