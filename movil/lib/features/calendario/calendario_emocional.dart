import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/tema/app_tema.dart';
import '../../core/widgets/fondo_mindmetrics.dart';
import '../actividades/domain/actividad.dart' as act;
import '../animo/domain/registro_animo.dart';
import 'dia_calendario_hoja.dart';

// ---------------------------------------------------------------------------
// Datos (back de Samuel: 20261110225333_rf11_calendario_emocional.sql)
// ---------------------------------------------------------------------------

class DiaCalendario {
  const DiaCalendario({
    required this.fecha,
    this.nivel,
    this.totalActividades = 0,
    this.notas = 0,
    this.importantes = 0,
  });
  final DateTime fecha;
  final int? nivel; // null = sin registro ese día
  final int totalActividades;
  final int notas;
  final int importantes;

  DiaCalendario conNotas(int notas, int importantes) => DiaCalendario(
    fecha: fecha,
    nivel: nivel,
    totalActividades: totalActividades,
    notas: notas,
    importantes: importantes,
  );
}

/// Nota o "cosa importante" de un día (tabla `notas_calendario`).
class NotaDia {
  const NotaDia({required this.id, required this.tipo, required this.texto});
  final String id;

  /// 'nota' | 'importante'
  final String tipo;
  final String texto;
  bool get importante => tipo == 'importante';
}

abstract class CalendarioRepositorio {
  Future<List<DiaCalendario>> mes(int anio, int mes);

  // ---- Interactivo: notas y cosas importantes
  Future<List<NotaDia>> notasDe(DateTime dia);
  Future<void> agregarNota(
    DateTime dia, {
    required String texto,
    bool importante = false,
  });
  Future<void> editarNota(String id, String texto);
  Future<void> eliminarNota(String id);

  /// Actividades del día (RF-12), completas para poder editarlas.
  Future<List<act.Actividad>> actividadesDe(DateTime dia);
}

class CalendarioSupabase implements CalendarioRepositorio {
  CalendarioSupabase(this._db);
  final SupabaseClient _db;

  @override
  Future<List<DiaCalendario>> mes(int anio, int mes) async {
    final filas = await _db.rpc(
      'obtener_resumen_calendario_mes',
      params: {'p_anio': anio, 'p_mes': mes},
    ) as List;
    final porDia = <String, DiaCalendario>{
      for (final f in filas.cast<Map<String, dynamic>>())
        f['fecha'] as String: DiaCalendario(
          fecha: DateTime.parse(f['fecha'] as String),
          nivel: (f['nivel_animo'] as num?)?.toInt(),
          totalActividades: (f['total_actividades'] as num).toInt(),
        ),
    };
    // Marcadores de notas (migración rf11_calendario_notas)
    final notas = await _db.rpc(
      'notas_mes',
      params: {'p_anio': anio, 'p_mes': mes},
    ) as List;
    for (final n in notas.cast<Map<String, dynamic>>()) {
      final clave = n['fecha'] as String;
      final base = porDia[clave] ?? DiaCalendario(fecha: DateTime.parse(clave));
      porDia[clave] = base.conNotas(
        (n['notas'] as num).toInt(),
        (n['importantes'] as num).toInt(),
      );
    }
    return porDia.values.toList();
  }

  @override
  Future<List<NotaDia>> notasDe(DateTime dia) async {
    final filas = await _db
        .from('notas_calendario')
        .select('id, tipo, texto')
        .eq('fecha', fechaLocal(dia))
        .order(
          'tipo',
          ascending: false,
        ) // 'nota' < 'importante': importantes primero
        .order('creado_en');
    return [
      for (final f in filas)
        NotaDia(
          id: f['id'] as String,
          tipo: f['tipo'] as String,
          texto: f['texto'] as String,
        ),
    ];
  }

  @override
  Future<void> agregarNota(
    DateTime dia, {
    required String texto,
    bool importante = false,
  }) => _db.from('notas_calendario').insert({
    'fecha': fechaLocal(dia),
    'tipo': importante ? 'importante' : 'nota',
    'texto': texto.trim(),
  });

  @override
  Future<void> editarNota(String id, String texto) =>
      _db.from('notas_calendario').update({'texto': texto.trim()}).eq('id', id);

  @override
  Future<void> eliminarNota(String id) =>
      _db.from('notas_calendario').delete().eq('id', id);

  @override
  Future<List<act.Actividad>> actividadesDe(DateTime dia) async {
    final filas = await _db
        .from('actividades')
        .select(
          'id, titulo, categoria, fecha, hora, tiene_recordatorio, '
          'recordatorio_minutos_antes, completada, actualizado_en_cliente',
        )
        .eq('fecha', fechaLocal(dia))
        .order('hora', nullsFirst: true);
    return [for (final f in filas) act.Actividad.desdeJson(f)];
  }
}

final calendarioRepositorioProvider = Provider<CalendarioRepositorio>(
  (_) => CalendarioSupabase(Supabase.instance.client),
);

// ---------------------------------------------------------------------------
// ViewModel
// ---------------------------------------------------------------------------

class CalendarioVistaModelo extends ChangeNotifier {
  CalendarioVistaModelo(this._repo, {DateTime? hoy})
    : mesVisible = DateTime(
        (hoy ?? DateTime.now()).year,
        (hoy ?? DateTime.now()).month,
      );

  final CalendarioRepositorio _repo;
  DateTime mesVisible;
  bool cargando = true;
  String? error;
  Map<int, DiaCalendario> dias = {}; // día del mes → datos
  bool _destruido = false;

  Future<void> cargar() async {
    cargando = true;
    error = null;
    _avisar();
    try {
      final lista = await _repo.mes(mesVisible.year, mesVisible.month);
      dias = {for (final d in lista) d.fecha.day: d};
    } catch (_) {
      error = 'No pudimos cargar el calendario. Revisa tu conexión.';
      dias = {};
    }
    cargando = false;
    _avisar();
  }

  void cambiarMes(int delta) {
    mesVisible = DateTime(mesVisible.year, mesVisible.month + delta);
    cargar();
  }

  CalendarioRepositorio get repositorio => _repo;

  void _avisar() {
    if (!_destruido) notifyListeners();
  }

  @override
  void dispose() {
    _destruido = true;
    super.dispose();
  }
}

// ---------------------------------------------------------------------------
// Pantalla
// ---------------------------------------------------------------------------

/// Color por nivel (1 rojo … 5 verde). Se acompaña de emoji para no
/// depender solo del color (accesibilidad).
Color colorNivel(int nivel) => const [
  Color(0xFFEF4444),
  Color(0xFFF59E0B),
  Color(0xFFFACC15),
  Color(0xFF84CC16),
  Color(0xFF22C55E),
][nivel - 1];

class CalendarioPagina extends ConsumerStatefulWidget {
  const CalendarioPagina({super.key});

  @override
  ConsumerState<CalendarioPagina> createState() => _CalendarioPaginaState();
}

class _CalendarioPaginaState extends ConsumerState<CalendarioPagina> {
  late final CalendarioVistaModelo _vm;

  @override
  void initState() {
    super.initState();
    _vm = CalendarioVistaModelo(ref.read(calendarioRepositorioProvider));
    _vm.cargar();
  }

  static const _meses = [
    'Enero',
    'Febrero',
    'Marzo',
    'Abril',
    'Mayo',
    'Junio',
    'Julio',
    'Agosto',
    'Septiembre',
    'Octubre',
    'Noviembre',
    'Diciembre',
  ];

  @override
  void dispose() {
    _vm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _vm,
      builder: (context, _) {
        final m = _vm.mesVisible;
        return FondoMindMetrics(
          contenido: Column(
            children: [
              const IconoCircular(Icons.calendar_month_rounded),
              const SizedBox(height: 24),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(AppMedidas.margenPantalla),
                  child: Column(
                    children: [
                      const TituloTarjeta('Calendario emocional'),
                      const SizedBox(height: 4),
                      Text(
                        'Toca un día para escribir notas, marcar algo importante o agregar actividades.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          IconButton(
                            tooltip: 'Mes anterior',
                            icon: const Icon(
                              Icons.chevron_left,
                              color: AppColores.primario,
                            ),
                            onPressed: () => _vm.cambiarMes(-1),
                          ),
                          Text(
                            '${_meses[m.month - 1]} ${m.year}',
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(
                                  color: AppColores.texto,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                          IconButton(
                            tooltip: 'Mes siguiente',
                            icon: const Icon(
                              Icons.chevron_right,
                              color: AppColores.primario,
                            ),
                            onPressed: () => _vm.cambiarMes(1),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      const _CabeceraSemana(),
                      if (_vm.cargando)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 80),
                          child: CircularProgressIndicator(),
                        )
                      else if (_vm.error != null)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 40),
                          child: Text(_vm.error!, textAlign: TextAlign.center),
                        )
                      else
                        _Cuadricula(vm: _vm, alTocar: _abrirDia),
                      const Divider(height: 24, color: AppColores.borde),
                      const _Leyenda(),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// Hoja interactiva del día: ánimo, cosas importantes, notas,
  /// actividades y hábitos. Al cerrarla se actualizan los marcadores.
  Future<void> _abrirDia(DateTime dia, DiaCalendario? datos) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useRootNavigator: true,
      backgroundColor: AppColores.tarjeta,
      builder: (_) => DiaCalendarioHoja(
        dia: dia,
        nivel: datos?.nivel,
        repositorio: _vm.repositorio,
      ),
    );
    if (mounted) await _vm.cargar();
  }
}

class _CabeceraSemana extends StatelessWidget {
  const _CabeceraSemana();
  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (final d in const ['L', 'M', 'M', 'J', 'V', 'S', 'D'])
        Expanded(
          child: Center(
            child: Text(d, style: Theme.of(context).textTheme.labelMedium),
          ),
        ),
    ],
  );
}

class _Cuadricula extends StatelessWidget {
  const _Cuadricula({required this.vm, required this.alTocar});
  final CalendarioVistaModelo vm;
  final void Function(DateTime, DiaCalendario?) alTocar;

  @override
  Widget build(BuildContext context) {
    final primero = vm.mesVisible;
    final vacios = primero.weekday - 1; // la semana empieza el lunes
    final totalDias = DateTime(primero.year, primero.month + 1, 0).day;
    final hoy = DateTime.now();

    return GridView.builder(
      shrinkWrap: true, // va dentro de la tarjeta, que ya se desplaza
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.only(top: 4),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 7,
      ),
      itemCount: vacios + totalDias,
      itemBuilder: (context, i) {
        if (i < vacios) return const SizedBox.shrink();
        final n = i - vacios + 1;
        final fecha = DateTime(primero.year, primero.month, n);
        final datos = vm.dias[n];
        final nivel = datos?.nivel;
        final esHoy = DateUtils.isSameDay(fecha, hoy);
        return InkWell(
          customBorder: const CircleBorder(),
          onTap: () => alTocar(fecha, datos),
          child: Semantics(
            label:
                '$n${nivel == null ? '' : ', ánimo ${NivelAnimo.de(nivel).etiqueta}'}'
                '${(datos?.totalActividades ?? 0) > 0 ? ', con actividades' : ''}'
                '${(datos?.notas ?? 0) > 0 ? ', con notas' : ''}'
                '${(datos?.importantes ?? 0) > 0 ? ', con algo importante' : ''}',
            child: Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  margin: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: nivel == null
                        ? null
                        : colorNivel(nivel).withValues(alpha: .35),
                    border: esHoy
                        ? Border.all(color: AppColores.primario, width: 2)
                        : null,
                  ),
                  alignment: Alignment.center,
                  child: Text('$n'),
                ),
                // Marcadores: punto = actividades, lápiz = notas, estrella = importante
                Positioned(
                  bottom: 3,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if ((datos?.totalActividades ?? 0) > 0)
                        Container(
                          width: 5,
                          height: 5,
                          margin: const EdgeInsets.symmetric(horizontal: 1),
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: AppColores.grafico2,
                          ),
                        ),
                      if ((datos?.notas ?? 0) > 0)
                        const Icon(
                          Icons.edit_note,
                          size: 10,
                          color: AppColores.grafico2,
                        ),
                    ],
                  ),
                ),
                if ((datos?.importantes ?? 0) > 0)
                  const Positioned(
                    top: 0,
                    right: 2,
                    child: Icon(
                      Icons.star_rounded,
                      size: 13,
                      color: Color(0xFFF59E0B),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _Leyenda extends StatelessWidget {
  const _Leyenda();
  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 12,
    runSpacing: 4,
    alignment: WrapAlignment.center,
    children: [
      for (final n in NivelAnimo.todos)
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(radius: 6, backgroundColor: colorNivel(n.valor)),
            const SizedBox(width: 4),
            Text(n.etiqueta, style: Theme.of(context).textTheme.labelSmall),
          ],
        ),
      for (final (icono, color, texto) in const [
        (Icons.star_rounded, Color(0xFFF59E0B), 'Importante'),
        (Icons.edit_note, AppColores.grafico2, 'Nota'),
        (Icons.circle, AppColores.grafico2, 'Actividad'),
      ])
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icono, size: icono == Icons.circle ? 7 : 14, color: color),
            const SizedBox(width: 4),
            Text(texto, style: Theme.of(context).textTheme.labelSmall),
          ],
        ),
    ],
  );
}
