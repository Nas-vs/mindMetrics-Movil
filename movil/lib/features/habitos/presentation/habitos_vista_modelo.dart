import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../animo/domain/registro_animo.dart' show fechaLocal;
import '../data/habitos_repositorio.dart';

/// Estado de la pantalla de hábitos del día (RF-13).
class HabitosVistaModelo extends ChangeNotifier {
  HabitosVistaModelo(this._repo, {DateTime Function()? reloj})
    : _reloj = reloj ?? DateTime.now;

  final HabitosRepositorio _repo;
  final DateTime Function() _reloj;

  /// Días hacia atrás que se pueden completar (olvidó marcar ayer).
  static const diasAtras = 6;

  bool cargando = true;
  String? error;
  String? aviso;
  List<HabitoDia> habitos = const [];
  late DateTime _dia = _soloFecha(_reloj());
  bool _destruido = false;

  DateTime get dia => _dia;
  String get fecha => fechaLocal(_dia);
  bool get esHoy => _dia == _soloFecha(_reloj());
  bool get puedeIrAtras =>
      _soloFecha(_reloj()).difference(_dia).inDays < diasAtras;

  int get completados => habitos.where((h) => h.completado).length;
  double get progreso => habitos.isEmpty ? 0 : completados / habitos.length;

  static DateTime _soloFecha(DateTime d) => DateTime(d.year, d.month, d.day);

  Future<void> cargar() async {
    cargando = true;
    error = null;
    _avisar();
    try {
      await _repo.sincronizarPendientes();
    } catch (_) {}
    try {
      habitos = await _repo.delDia(fecha);
    } catch (_) {
      error = 'No pudimos cargar tus hábitos. Revisa tu conexión.';
    }
    cargando = false;
    _avisar();
  }

  Future<void> cambiarDia(int deltaDias) async {
    final nuevo = DateTime(_dia.year, _dia.month, _dia.day + deltaDias);
    final hoy = _soloFecha(_reloj());
    if (nuevo.isAfter(hoy) || hoy.difference(nuevo).inDays > diasAtras) return;
    _dia = nuevo;
    await cargar();
  }

  /// Marca o desmarca al instante (optimista) y luego lo guarda.
  Future<void> alternar(HabitoDia h) async {
    final nuevo = h.conCompletado(!h.completado);
    habitos = [for (final x in habitos) x.id == h.id ? nuevo : x];
    _avisar();
    try {
      final enServidor = await _repo.marcar(
        CambioHabito(fecha, h.id, nuevo.completado, _reloj()),
      );
      if (!enServidor) aviso = 'Sin conexión: se guardará cuando vuelva la red';
      if (nuevo.completado && completados == habitos.length) {
        aviso = '¡Cumpliste todos tus hábitos del día! 🎉';
      }
    } on PostgrestException {
      habitos = [for (final x in habitos) x.id == h.id ? h : x];
      aviso = 'No se pudo guardar el hábito';
    }
    _avisar();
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
