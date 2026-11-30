import 'package:flutter/foundation.dart';

import '../../animo/domain/registro_animo.dart' show fechaLocal;
import '../data/citas_repositorio.dart';

/// Estado de "Mis citas" y de "Agendar cita" (RF-21).
class CitasVistaModelo extends ChangeNotifier {
  CitasVistaModelo(this._repo);

  final CitasRepositorio _repo;

  bool cargando = true;
  String? error;
  String? aviso;
  List<Cita> citas = const [];

  // ---- Agendar
  List<Psicologo> psicologos = const [];
  Psicologo? psicologo;
  String? modalidad;
  bool cargandoHorarios = false;
  List<DateTime> horarios = const [];
  String? diaElegido; // AAAA-MM-DD
  DateTime? horaElegida;
  String motivo = '';
  bool agendando = false;

  static const maxMotivo = 300;
  bool _destruido = false;

  List<Cita> get proximas =>
      citas.where((c) => c.activa && c.fin.isAfter(DateTime.now())).toList();
  List<Cita> get historial =>
      citas.where((c) => !proximas.contains(c)).toList();

  /// Días que tienen al menos un cupo, en orden.
  List<String> get dias {
    final s = <String>{for (final h in horarios) fechaLocal(h)};
    return s.toList()..sort();
  }

  List<DateTime> get horasDelDia => diaElegido == null
      ? const []
      : horarios.where((h) => fechaLocal(h) == diaElegido).toList();

  bool get puedeAgendar =>
      psicologo != null &&
      modalidad != null &&
      horaElegida != null &&
      !agendando &&
      motivo.length <= maxMotivo;

  Future<void> cargarCitas() async {
    cargando = true;
    error = null;
    _avisar();
    try {
      citas = await _repo.misCitas();
    } catch (_) {
      error = 'No pudimos cargar tus citas. Revisa tu conexión.';
    }
    cargando = false;
    _avisar();
  }

  Future<void> cargarPsicologos() async {
    cargando = true;
    error = null;
    _avisar();
    try {
      psicologos = await _repo.psicologos();
    } catch (_) {
      error = 'No pudimos cargar los profesionales. Revisa tu conexión.';
    }
    cargando = false;
    _avisar();
  }

  Future<void> elegirPsicologo(Psicologo p) async {
    psicologo = p;
    modalidad = p.modalidades.length == 1 ? p.modalidades.first : null;
    diaElegido = null;
    horaElegida = null;
    horarios = const [];
    cargandoHorarios = true;
    _avisar();
    try {
      horarios = await _repo.horarios(p.id);
      diaElegido = dias.isEmpty ? null : dias.first;
    } catch (_) {
      aviso = 'No pudimos cargar los horarios';
    }
    cargandoHorarios = false;
    _avisar();
  }

  void elegirModalidad(String m) {
    modalidad = m;
    _avisar();
  }

  void elegirDia(String d) {
    diaElegido = d;
    horaElegida = null;
    _avisar();
  }

  void elegirHora(DateTime h) {
    horaElegida = h;
    _avisar();
  }

  void cambiarMotivo(String m) {
    motivo = m;
    _avisar();
  }

  /// true = agendada.
  Future<bool> agendar() async {
    if (!puedeAgendar) return false;
    agendando = true;
    _avisar();
    try {
      await _repo.agendar(
        psicologoId: psicologo!.id,
        inicio: horaElegida!,
        modalidad: modalidad!,
        motivo: motivo,
      );
      aviso = 'Cita agendada. Te esperamos.';
      return true;
    } on CitaExcepcion catch (e) {
      aviso = e.mensaje;
      // El cupo pudo haberse ocupado: se recargan los horarios.
      if (psicologo != null) {
        try {
          horarios = await _repo.horarios(psicologo!.id);
          horaElegida = null;
        } catch (_) {}
      }
      return false;
    } finally {
      agendando = false;
      _avisar();
    }
  }

  Future<void> cancelar(Cita c) async {
    try {
      await _repo.cancelar(c.id);
      aviso = 'Cita cancelada';
      await cargarCitas();
    } on CitaExcepcion catch (e) {
      aviso = e.mensaje;
      _avisar();
    }
  }

  void limpiarAviso() => aviso = null;

  void _avisar() {
    if (!_destruido) notifyListeners();
  }

  @override
  void dispose() {
    _destruido = true;
    super.dispose();
  }
}
