// RF-12 (actividades) y RF-13 (hábitos): modelo y vista-modelo con
// repositorios falsos. flutter test test/features/actividades/

import 'package:app_bienestar/features/actividades/data/actividades_repositorio.dart';
import 'package:app_bienestar/features/actividades/domain/actividad.dart';
import 'package:app_bienestar/features/actividades/presentation/actividades_pagina.dart'
    show etiquetaDia;
import 'package:app_bienestar/features/actividades/presentation/actividades_vista_modelo.dart';
import 'package:app_bienestar/features/habitos/data/habitos_repositorio.dart';
import 'package:app_bienestar/features/habitos/presentation/habitos_vista_modelo.dart';
import 'package:flutter_test/flutter_test.dart';

class ActividadesFalsas implements ActividadesRepositorio {
  final servidor = <String, Actividad>{};
  bool sinRed = false;

  @override
  Future<List<Actividad>> proximas({int limite = 30}) async =>
      servidor.values.where((a) => !a.completada).toList();

  @override
  Future<ResultadoActividad> guardar(Actividad a) async {
    if (sinRed) return ResultadoActividad.pendienteSinConexion;
    servidor[a.id] = a;
    return ResultadoActividad.sincronizada;
  }

  @override
  Future<void> eliminar(String id) async {
    if (sinRed) throw Exception('sin red');
    servidor.remove(id);
  }

  @override
  Future<void> sincronizarPendientes() async {}
}

class RecordatoriosFalsos implements RecordatoriosActividades {
  final programados = <String, DateTime?>{};
  bool permiso = true;

  @override
  Future<bool> pedirPermiso() async => permiso;

  @override
  Future<void> programar(Actividad a) async {
    final cuando = a.momentoRecordatorio;
    if (cuando == null) {
      programados.remove(a.id);
    } else {
      programados[a.id] = cuando;
    }
  }

  @override
  Future<void> cancelar(String id) async => programados.remove(id);
}

class HabitosFalsos implements HabitosRepositorio {
  final marcados = <String, bool>{};
  bool sinRed = false;

  @override
  Future<List<HabitoDia>> delDia(String fecha) async => [
    for (var i = 1; i <= 3; i++)
      HabitoDia(
        id: i,
        nombre: 'H$i',
        icono: 'park',
        completado: marcados['$fecha#$i'] ?? false,
      ),
  ];

  @override
  Future<bool> marcar(CambioHabito c) async {
    marcados[c.clave] = c.completado;
    return !sinRed;
  }

  @override
  Future<void> sincronizarPendientes() async {}
}

void main() {
  final ahora = DateTime(2026, 11, 28, 9, 0);

  group('RF-12 modelo', () {
    test('ida y vuelta con la fila de la tabla (hora sin segundos)', () {
      final a = Actividad.desdeJson({
        'id': 'a1',
        'titulo': 'Caminar',
        'categoria': 'ejercicio',
        'fecha': '2026-11-28',
        'hora': '18:00:00',
        'tiene_recordatorio': true,
        'recordatorio_minutos_antes': 30,
        'completada': false,
        'actualizado_en_cliente': '2026-11-28T14:00:00Z',
      });
      expect(a.hora, '18:00');
      expect(a.momentoRecordatorio, DateTime(2026, 11, 28, 17, 30));
      expect(a.aJson()['recordatorio_minutos_antes'], 30);
    });

    test('sin recordatorio no envía minutos (CHECK de la tabla)', () {
      final a = Actividad(
        id: 'a',
        titulo: 'x',
        categoria: CategoriaActividad.otro,
        fecha: '2026-11-28',
        hora: '10:00',
        minutosAntes: 15,
        actualizadoEnCliente: ahora,
      );
      expect(a.aJson()['recordatorio_minutos_antes'], isNull);
      expect(a.momentoRecordatorio, isNull);
    });

    test('valida el título', () {
      expect(Actividad.validarTitulo('  '), isNotNull);
      expect(Actividad.validarTitulo('a' * 101), isNotNull);
      expect(Actividad.validarTitulo('Leer'), isNull);
    });

    test(
      'ids de notificación estables y fuera del rango de RF-22 (AAAAMMDD)',
      () {
        final id = idNotificacionActividad('3f1c-uuid');
        expect(id, idNotificacionActividad('3f1c-uuid'));
        expect(id, greaterThanOrEqualTo(1000000000));
        expect(id, lessThan(2147483647));
      },
    );

    test('etiquetas de día', () {
      expect(etiquetaDia('2026-11-28', '2026-11-28'), 'Hoy');
      expect(etiquetaDia('2026-11-29', '2026-11-28'), 'Mañana');
      expect(etiquetaDia('2026-11-30', '2026-11-28'), 'Lunes 30 de noviembre');
    });
  });

  group('RF-12 vista-modelo', () {
    late ActividadesFalsas repo;
    late RecordatoriosFalsos recordatorios;
    late ActividadesVistaModelo vm;

    setUp(() async {
      repo = ActividadesFalsas();
      recordatorios = RecordatoriosFalsos();
      vm = ActividadesVistaModelo(repo, recordatorios, reloj: () => ahora);
      await vm.cargar();
    });

    test('crea una actividad con recordatorio y lo programa', () async {
      final a = vm.nueva().copyWith(
        titulo: 'Meditar',
        hora: () => '20:00',
        tieneRecordatorio: true,
        minutosAntes: () => 10,
      );
      expect(await vm.guardar(a), isTrue);
      expect(vm.actividades.single.titulo, 'Meditar');
      expect(recordatorios.programados[a.id], DateTime(2026, 11, 28, 19, 50));
    });

    test('sin conexión queda guardada en el celular (CA-5)', () async {
      repo.sinRed = true;
      await vm.guardar(vm.nueva().copyWith(titulo: 'Leer'));
      expect(vm.actividades, hasLength(1));
      expect(vm.aviso, contains('Sin conexión'));
    });

    test(
      'completarla la quita de próximas y cancela el recordatorio',
      () async {
        final a = vm.nueva().copyWith(
          titulo: 'Correr',
          hora: () => '18:00',
          tieneRecordatorio: true,
        );
        await vm.guardar(a);
        await vm.alternarCompletada(vm.actividades.single);
        expect(vm.actividades, isEmpty);
        expect(recordatorios.programados.containsKey(a.id), isFalse);
        expect(repo.servidor[a.id]!.completada, isTrue);
      },
    );

    test('no guarda sin título', () async {
      expect(await vm.guardar(vm.nueva()), isFalse);
    });

    test('eliminar sin red avisa y no la quita', () async {
      await vm.guardar(vm.nueva().copyWith(titulo: 'Leer'));
      repo.sinRed = true;
      await vm.eliminar(vm.actividades.single);
      expect(vm.actividades, hasLength(1));
      expect(vm.aviso, contains('conexión'));
    });
  });

  group('RF-13 hábitos', () {
    late HabitosFalsos repo;
    late HabitosVistaModelo vm;

    setUp(() async {
      repo = HabitosFalsos();
      vm = HabitosVistaModelo(repo, reloj: () => ahora);
      await vm.cargar();
    });

    test('marca un hábito al instante y lo guarda', () async {
      await vm.alternar(vm.habitos.first);
      expect(vm.habitos.first.completado, isTrue);
      expect(repo.marcados['2026-11-28#1'], isTrue);
      expect(vm.completados, 1);
    });

    test('felicita al completar todos', () async {
      for (final h in List.of(vm.habitos)) {
        await vm.alternar(h);
      }
      expect(vm.progreso, 1);
      expect(vm.aviso, contains('todos'));
    });

    test('puede ir a días anteriores pero no al futuro', () async {
      expect(vm.esHoy, isTrue);
      await vm.cambiarDia(1);
      expect(vm.fecha, '2026-11-28');
      await vm.cambiarDia(-1);
      expect(vm.fecha, '2026-11-27');
      for (var i = 0; i < 10; i++) {
        await vm.cambiarDia(-1);
      }
      expect(vm.fecha, '2026-11-22', reason: 'máximo 6 días atrás');
    });

    test('sin red avisa que se guardará después', () async {
      repo.sinRed = true;
      await vm.alternar(vm.habitos.first);
      expect(vm.aviso, contains('Sin conexión'));
    });
  });
}
