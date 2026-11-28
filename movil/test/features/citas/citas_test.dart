// RF-21: agendar y cancelar citas con un repositorio falso.
// flutter test test/features/citas/

import 'package:app_bienestar/features/citas/data/citas_repositorio.dart';
import 'package:app_bienestar/features/citas/presentation/citas_vista_modelo.dart';
import 'package:flutter_test/flutter_test.dart';

class CitasFalsas implements CitasRepositorio {
  final agendadas = <Cita>[];
  String? error;
  final manana = DateTime.now().add(const Duration(days: 1));

  @override
  Future<List<Psicologo>> psicologos() async => const [
    Psicologo(
      id: 'p1',
      nombre: 'Ps. Laura',
      especialidad: 'Clínica',
      modalidades: ['virtual', 'presencial'],
    ),
    Psicologo(
      id: 'p2',
      nombre: 'Ps. Andrés',
      especialidad: 'TCC',
      modalidades: ['virtual'],
    ),
  ];

  @override
  Future<List<DateTime>> horarios(String psicologoId, {int dias = 14}) async =>
      [
        DateTime(manana.year, manana.month, manana.day, 8),
        DateTime(manana.year, manana.month, manana.day, 8, 50),
        DateTime(manana.year, manana.month, manana.day + 2, 14),
      ];

  @override
  Future<void> agendar({
    required String psicologoId,
    required DateTime inicio,
    required String modalidad,
    String? motivo,
  }) async {
    if (error != null) throw CitaExcepcion(error!);
    agendadas.add(
      Cita(
        id: 'c${agendadas.length}',
        psicologo: psicologoId,
        especialidad: '',
        inicio: inicio,
        fin: inicio.add(const Duration(minutes: 50)),
        modalidad: modalidad,
        motivo: motivo,
        estado: 'pendiente',
        cancelable: true,
      ),
    );
  }

  @override
  Future<void> cancelar(String citaId) async {
    final i = agendadas.indexWhere((c) => c.id == citaId);
    final c = agendadas[i];
    agendadas[i] = Cita(
      id: c.id,
      psicologo: c.psicologo,
      especialidad: '',
      inicio: c.inicio,
      fin: c.fin,
      modalidad: c.modalidad,
      estado: 'cancelada',
      cancelable: false,
    );
  }

  @override
  Future<List<Cita>> misCitas() async => List.of(agendadas);
}

void main() {
  late CitasFalsas repo;
  late CitasVistaModelo vm;

  setUp(() async {
    repo = CitasFalsas();
    vm = CitasVistaModelo(repo);
    await vm.cargarPsicologos();
  });

  test(
    'con una sola modalidad la elige sola y muestra el primer día',
    () async {
      await vm.elegirPsicologo(vm.psicologos[1]);
      expect(vm.modalidad, 'virtual');
      expect(vm.dias, hasLength(2));
      expect(vm.diaElegido, vm.dias.first);
      expect(vm.horasDelDia, hasLength(2));
    },
  );

  test('no se puede agendar sin elegir la hora', () async {
    await vm.elegirPsicologo(vm.psicologos[0]);
    vm.elegirModalidad('presencial');
    expect(vm.puedeAgendar, isFalse);
    vm.elegirHora(vm.horasDelDia.first);
    expect(vm.puedeAgendar, isTrue);
  });

  test('agenda y la cita aparece en próximas', () async {
    await vm.elegirPsicologo(vm.psicologos[0]);
    vm.elegirModalidad('virtual');
    vm.elegirHora(vm.horasDelDia.first);
    vm.cambiarMotivo('Estrés');
    expect(await vm.agendar(), isTrue);
    await vm.cargarCitas();
    expect(vm.proximas, hasLength(1));
    expect(repo.agendadas.single.motivo, 'Estrés');
  });

  test(
    'si el cupo se ocupó, muestra el mensaje y quita la hora elegida',
    () async {
      repo.error = 'Alguien acaba de tomar ese horario. Elige otro.';
      await vm.elegirPsicologo(vm.psicologos[0]);
      vm.elegirModalidad('virtual');
      vm.elegirHora(vm.horasDelDia.first);
      expect(await vm.agendar(), isFalse);
      expect(vm.aviso, contains('horario'));
      expect(vm.horaElegida, isNull);
    },
  );

  test('cancelar pasa la cita al historial', () async {
    await vm.elegirPsicologo(vm.psicologos[0]);
    vm.elegirModalidad('virtual');
    vm.elegirHora(vm.horasDelDia.first);
    await vm.agendar();
    await vm.cargarCitas();
    await vm.cancelar(vm.proximas.single);
    expect(vm.proximas, isEmpty);
    expect(vm.historial.single.estado, 'cancelada');
  });

  test('traduce los errores del back', () {
    expect(CitaExcepcion.desde(Exception('x')).mensaje, contains('conexión'));
  });
}
