import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

import '../../core/router/rutas.dart';
import '../../core/tema/app_tema.dart';
import '../actividades/data/actividades_repositorio.dart';
import '../actividades/domain/actividad.dart';
import '../actividades/presentation/actividades_pagina.dart'
    show FormularioActividad;
import '../animo/domain/registro_animo.dart';
import '../habitos/data/habitos_repositorio.dart';
import 'calendario_emocional.dart' show CalendarioRepositorio, NotaDia;

/// RF-11 interactivo: todo lo de un día en una hoja.
///  - Ánimo (RF-08): se ve; si es hoy, se puede registrar.
///  - Cosas importantes y notas: agregar, editar y borrar.
///  - Actividades (RF-12): marcar como hechas y agregar nuevas.
///  - Hábitos (RF-13): marcarlos (hoy y hasta 6 días atrás).
class DiaCalendarioHoja extends ConsumerStatefulWidget {
  const DiaCalendarioHoja({
    super.key,
    required this.dia,
    required this.nivel,
    required this.repositorio,
  });

  final DateTime dia;
  final int? nivel;
  final CalendarioRepositorio repositorio;

  @override
  ConsumerState<DiaCalendarioHoja> createState() => _DiaCalendarioHojaState();
}

class _DiaCalendarioHojaState extends ConsumerState<DiaCalendarioHoja> {
  static const _meses = [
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
  static const _dorado = Color(0xFFF59E0B);

  List<NotaDia> _notas = const [];
  List<Actividad> _actividades = const [];
  List<HabitoDia> _habitos = const [];
  bool _cargando = true;
  String? _error;

  DateTime get _hoy {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  bool get _esHoy => DateUtils.isSameDay(widget.dia, _hoy);
  bool get _esFuturo => widget.dia.isAfter(_hoy);
  bool get _habitosEditables =>
      !_esFuturo && _hoy.difference(widget.dia).inDays <= 6;
  String get _fecha => fechaLocal(widget.dia);

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final r = await Future.wait([
        widget.repositorio.notasDe(widget.dia),
        widget.repositorio.actividadesDe(widget.dia),
        _habitosEditables
            ? ref.read(habitosRepositorioProvider).delDia(_fecha)
            : Future.value(const <HabitoDia>[]),
      ]);
      if (!mounted) return;
      setState(() {
        _notas = r[0] as List<NotaDia>;
        _actividades = r[1] as List<Actividad>;
        _habitos = r[2] as List<HabitoDia>;
        _cargando = false;
        _error = null;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _cargando = false;
          _error = 'No pudimos cargar este día. Revisa tu conexión.';
        });
      }
    }
  }

  void _aviso(String t) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(t)));

  // ---------------------------------------------------------------- notas
  Future<void> _editarNota({NotaDia? nota, required bool importante}) async {
    final texto = await showDialog<String>(
      context: context,
      builder: (_) => _DialogoNota(
        titulo: nota != null
            ? (importante ? 'Editar cosa importante' : 'Editar nota')
            : (importante ? 'Algo importante este día' : 'Nueva nota'),
        pista: importante
            ? 'Ej. Parcial de cálculo, cumpleaños de mamá…'
            : '¿Qué quieres recordar de este día?',
        inicial: nota?.texto ?? '',
      ),
    );
    if (texto == null || texto.trim().isEmpty) return;
    try {
      if (nota == null) {
        await widget.repositorio.agregarNota(
          widget.dia,
          texto: texto,
          importante: importante,
        );
      } else {
        await widget.repositorio.editarNota(nota.id, texto);
      }
      await _cargar();
    } catch (_) {
      _aviso('No se pudo guardar. Revisa tu conexión.');
    }
  }

  Future<void> _borrarNota(NotaDia n) async {
    try {
      await widget.repositorio.eliminarNota(n.id);
      await _cargar();
    } catch (_) {
      _aviso('No se pudo borrar. Revisa tu conexión.');
    }
  }

  // ----------------------------------------------------------- actividades
  Future<void> _nuevaActividad() async {
    final nueva = await showModalBottomSheet<Actividad>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => Theme(
        data: AppTema.claro(),
        child: FormularioActividad(
          inicial: Actividad(
            id: const Uuid().v4(),
            titulo: '',
            categoria: CategoriaActividad.bienestar,
            fecha: _fecha,
            actualizadoEnCliente: DateTime.now(),
          ),
          hoy: fechaLocal(_hoy),
        ),
      ),
    );
    if (nueva == null) return;
    await _guardarActividad(nueva);
  }

  Future<void> _guardarActividad(Actividad a) async {
    try {
      final conMarca = a.copyWith(actualizadoEnCliente: DateTime.now());
      final r = await ref
          .read(actividadesRepositorioProvider)
          .guardar(conMarca);
      await ref.read(recordatoriosActividadesProvider).programar(conMarca);
      if (r == ResultadoActividad.pendienteSinConexion) {
        _aviso('Sin conexión: se guardará cuando vuelva la red');
      }
      await _cargar();
    } catch (_) {
      _aviso('No se pudo guardar la actividad');
    }
  }

  // --------------------------------------------------------------- hábitos
  Future<void> _alternarHabito(HabitoDia h) async {
    setState(
      () => _habitos = [
        for (final x in _habitos)
          x.id == h.id ? x.conCompletado(!x.completado) : x,
      ],
    );
    try {
      await ref
          .read(habitosRepositorioProvider)
          .marcar(CambioHabito(_fecha, h.id, !h.completado, DateTime.now()));
    } catch (_) {
      _aviso('No se pudo guardar el hábito');
      await _cargar();
    }
  }

  // ------------------------------------------------------------------ UI
  Widget _titulo(String t, {Widget? accion}) => Padding(
    padding: const EdgeInsets.only(top: 16, bottom: 4),
    child: Row(
      children: [
        Expanded(
          child: Text(
            t,
            style: const TextStyle(
              fontWeight: FontWeight.w800,
              color: AppColores.grafico2,
            ),
          ),
        ),
        if (accion != null) accion,
      ],
    ),
  );

  Widget _vacio(String t) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Text(t, style: const TextStyle(color: AppColores.sobreAtenuado)),
  );

  @override
  Widget build(BuildContext context) {
    final importantes = _notas.where((n) => n.importante).toList();
    final notas = _notas.where((n) => !n.importante).toList();

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      builder: (context, scroll) => ListView(
        controller: scroll,
        padding: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          24 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          Text(
            '${widget.dia.day} de ${_meses[widget.dia.month - 1]}${_esHoy ? ' · hoy' : ''}',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              color: AppColores.grafico2,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          // ---- Ánimo
          Row(
            children: [
              Expanded(
                child: Text(
                  widget.nivel == null
                      ? 'Sin registro de ánimo'
                      : 'Ánimo: ${NivelAnimo.de(widget.nivel!).emoji} ${NivelAnimo.de(widget.nivel!).etiqueta}',
                ),
              ),
              if (_esHoy)
                TextButton(
                  onPressed: () {
                    final router = GoRouter.of(
                      context,
                    ); // antes de cerrar la hoja
                    Navigator.pop(context);
                    router.push(Rutas.encuesta);
                  },
                  child: Text(widget.nivel == null ? 'Registrar' : 'Editar'),
                ),
            ],
          ),
          if (_cargando)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_error != null)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Text(_error!, textAlign: TextAlign.center),
                  TextButton(
                    onPressed: _cargar,
                    child: const Text('Reintentar'),
                  ),
                ],
              ),
            )
          else ...[
            // ---- Cosas importantes
            _titulo(
              '⭐ Cosas importantes',
              accion: IconButton(
                tooltip: 'Agregar algo importante',
                icon: const Icon(Icons.add_circle_outline, color: _dorado),
                onPressed: () => _editarNota(importante: true),
              ),
            ),
            if (importantes.isEmpty)
              _vacio('Marca aquí exámenes, cumpleaños, citas…'),
            for (final n in importantes)
              _ItemNota(
                nota: n,
                alEditar: () => _editarNota(nota: n, importante: true),
                alBorrar: () => _borrarNota(n),
              ),

            // ---- Notas
            _titulo(
              '📝 Notas del día',
              accion: IconButton(
                tooltip: 'Agregar nota',
                icon: const Icon(
                  Icons.add_circle_outline,
                  color: AppColores.primario,
                ),
                onPressed: () => _editarNota(importante: false),
              ),
            ),
            if (notas.isEmpty)
              _vacio(
                'Escribe cómo te fue, qué aprendiste o algo que quieras recordar.',
              ),
            for (final n in notas)
              _ItemNota(
                nota: n,
                alEditar: () => _editarNota(nota: n, importante: false),
                alBorrar: () => _borrarNota(n),
              ),

            // ---- Actividades
            _titulo(
              '📌 Actividades',
              accion: _esHoy || _esFuturo
                  ? IconButton(
                      tooltip: 'Agregar actividad',
                      icon: const Icon(
                        Icons.add_circle_outline,
                        color: AppColores.primario,
                      ),
                      onPressed: _nuevaActividad,
                    )
                  : null,
            ),
            if (_actividades.isEmpty)
              _vacio(
                _esHoy || _esFuturo
                    ? 'Nada programado. Toca + para planear algo.'
                    : 'No hubo actividades.',
              ),
            for (final a in _actividades)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: a.completada,
                onChanged: (v) =>
                    _guardarActividad(a.copyWith(completada: v ?? false)),
                title: Text(
                  a.titulo,
                  style: TextStyle(
                    decoration: a.completada
                        ? TextDecoration.lineThrough
                        : null,
                  ),
                ),
                subtitle: Text(
                  [
                    a.categoria.etiqueta,
                    if (a.hora != null) a.hora!,
                  ].join(' · '),
                ),
              ),

            // ---- Hábitos
            if (_habitosEditables && _habitos.isNotEmpty) ...[
              _titulo(
                '✅ Hábitos (${_habitos.where((h) => h.completado).length}/${_habitos.length})',
              ),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final h in _habitos)
                    FilterChip(
                      avatar: Icon(h.iconoMaterial, size: 16),
                      label: Text(h.nombre),
                      selected: h.completado,
                      onSelected: (_) => _alternarHabito(h),
                    ),
                ],
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _ItemNota extends StatelessWidget {
  const _ItemNota({
    required this.nota,
    required this.alEditar,
    required this.alBorrar,
  });
  final NotaDia nota;
  final VoidCallback alEditar;
  final VoidCallback alBorrar;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Material(
      color: nota.importante ? const Color(0xFFFEF3C7) : AppColores.secundario,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        dense: true,
        title: Text(nota.texto),
        onTap: alEditar,
        trailing: IconButton(
          tooltip: 'Borrar',
          icon: const Icon(Icons.delete_outline),
          onPressed: alBorrar,
        ),
      ),
    ),
  );
}

class _DialogoNota extends StatefulWidget {
  const _DialogoNota({
    required this.titulo,
    required this.pista,
    required this.inicial,
  });
  final String titulo;
  final String pista;
  final String inicial;

  @override
  State<_DialogoNota> createState() => _DialogoNotaState();
}

class _DialogoNotaState extends State<_DialogoNota> {
  late final _c = TextEditingController(text: widget.inicial);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.titulo),
    content: TextField(
      controller: _c,
      autofocus: true,
      maxLength: 500,
      maxLines: 4,
      minLines: 1,
      textCapitalization: TextCapitalization.sentences,
      decoration: InputDecoration(hintText: widget.pista),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancelar'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, _c.text),
        child: const Text('Guardar'),
      ),
    ],
  );
}
