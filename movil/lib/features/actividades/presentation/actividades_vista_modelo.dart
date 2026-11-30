import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;
import 'package:uuid/uuid.dart';

import '../../animo/domain/registro_animo.dart' show fechaLocal;
import '../data/actividades_repositorio.dart';
import '../domain/actividad.dart';

/// Estado de la pantalla de actividades (RF-12).
class ActividadesVistaModelo extends ChangeNotifier {
  ActividadesVistaModelo(
    this._repo,
    this._recordatorios, {
    DateTime Function()? reloj,
  }) : _reloj = reloj ?? DateTime.now;

  final ActividadesRepositorio _repo;
  final RecordatoriosActividades _recordatorios;
  final DateTime Function() _reloj;

  bool cargando = true;
  bool guardando = false;
  String? error;
  String? aviso;
  List<Actividad> actividades = const [];
  bool _destruido = false;

  String get hoy => fechaLocal(_reloj());

  /// Agrupadas por día, en orden (para los encabezados de la lista).
  Map<String, List<Actividad>> get porDia {
    final m = <String, List<Actividad>>{};
    for (final a in actividades) {
      m.putIfAbsent(a.fecha, () => []).add(a);
    }
    return m;
  }

  Future<void> cargar() async {
    cargando = true;
    error = null;
    _avisar();
    try {
      await _repo.sincronizarPendientes();
    } catch (_) {}
    try {
      actividades = await _repo.proximas();
    } catch (_) {
      error = 'No pudimos cargar tus actividades. Revisa tu conexión.';
    }
    cargando = false;
    _avisar();
  }

  /// Una actividad nueva lista para el formulario.
  Actividad nueva() => Actividad(
    id: const Uuid().v4(),
    titulo: '',
    categoria: CategoriaActividad.bienestar,
    fecha: hoy,
    actualizadoEnCliente: _reloj(),
  );

  /// Crea o edita. true = guardada (en el servidor o en la cola).
  Future<bool> guardar(Actividad a) async {
    if (Actividad.validarTitulo(a.titulo) != null) return false;
    guardando = true;
    _avisar();
    final conMarca = a.copyWith(actualizadoEnCliente: _reloj());
    try {
      final sinPermiso =
          conMarca.tieneRecordatorio && !await _recordatorios.pedirPermiso();
      final r = await _repo.guardar(conMarca);
      if (!sinPermiso) await _recordatorios.programar(conMarca);
      _reemplazar(conMarca);
      aviso = sinPermiso
          ? 'Sin permiso de notificaciones: la actividad se guardó sin aviso.'
          : r == ResultadoActividad.sincronizada
          ? 'Actividad guardada'
          : 'Sin conexión: la guardamos en el celular y se enviará después';
      return true;
    } on PostgrestException {
      aviso = 'No se pudo guardar: revisa los datos.';
      return false;
    } finally {
      guardando = false;
      _avisar();
    }
  }

  /// CA: marcar como hecha. Las hechas salen de "próximas".
  Future<void> alternarCompletada(Actividad a) async {
    final cambiada = a.copyWith(
      completada: !a.completada,
      actualizadoEnCliente: _reloj(),
    );
    actividades = [
      for (final x in actividades)
        if (x.id != a.id) x,
    ];
    _avisar();
    try {
      await _repo.guardar(cambiada);
      await _recordatorios.programar(cambiada); // completada → se cancela
      aviso = '¡Bien hecho! "${a.titulo}" completada';
    } catch (_) {
      aviso = 'No se pudo actualizar la actividad';
      _reemplazar(a);
    }
    _avisar();
  }

  Future<void> eliminar(Actividad a) async {
    try {
      await _repo.eliminar(a.id);
      await _recordatorios.cancelar(a.id);
      actividades = [
        for (final x in actividades)
          if (x.id != a.id) x,
      ];
      aviso = 'Actividad eliminada';
    } catch (_) {
      aviso = 'Para eliminar necesitas conexión';
    }
    _avisar();
  }

  void limpiarAviso() => aviso = null;

  void _reemplazar(Actividad a) {
    final lista = [
      for (final x in actividades)
        if (x.id != a.id) x,
    ];
    if (!a.completada && a.fecha.compareTo(hoy) >= 0) lista.add(a);
    lista.sort((x, y) => x.momento.compareTo(y.momento));
    actividades = lista;
  }

  void _avisar() {
    if (!_destruido) notifyListeners();
  }

  @override
  void dispose() {
    _destruido = true;
    super.dispose();
  }
}
