// Dibuja las pantallas nuevas con repositorios falsos. Atrapa errores que
// solo aparecen al construir la página (por ejemplo, la vista-modelo creada
// con `late final _vm = …..cargar()`, que se recreaba sin fin y congelaba
// la app en el celular).
// flutter test test/features/paginas_nuevas_test.dart

import 'package:app_bienestar/features/actividades/data/actividades_repositorio.dart';
import 'package:app_bienestar/features/actividades/domain/actividad.dart';
import 'package:app_bienestar/features/actividades/presentation/actividades_pagina.dart';
import 'package:app_bienestar/features/citas/data/citas_repositorio.dart';
import 'package:app_bienestar/features/citas/presentation/citas_pagina.dart';
import 'package:app_bienestar/features/habitos/data/habitos_repositorio.dart';
import 'package:app_bienestar/features/habitos/presentation/habitos_pagina.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Actividades implements ActividadesRepositorio {
  @override
  Future<List<Actividad>> proximas({int limite = 30}) async => [
    Actividad(
      id: 'a1',
      titulo: 'Caminar',
      categoria: CategoriaActividad.ejercicio,
      fecha: '2099-01-01',
      actualizadoEnCliente: DateTime(2026),
    ),
  ];
  @override
  Future<ResultadoActividad> guardar(Actividad a) async =>
      ResultadoActividad.sincronizada;
  @override
  Future<void> eliminar(String id) async {}
  @override
  Future<void> sincronizarPendientes() async {}
}

class _Recordatorios implements RecordatoriosActividades {
  @override
  Future<bool> pedirPermiso() async => true;
  @override
  Future<void> programar(Actividad a) async {}
  @override
  Future<void> cancelar(String id) async {}
}

class _Habitos implements HabitosRepositorio {
  @override
  Future<List<HabitoDia>> delDia(String fecha) async => const [
    HabitoDia(
      id: 1,
      nombre: 'Tomar agua',
      icono: 'water_drop',
      completado: false,
    ),
  ];
  @override
  Future<bool> marcar(CambioHabito c) async => true;
  @override
  Future<void> sincronizarPendientes() async {}
}

class _Citas implements CitasRepositorio {
  @override
  Future<List<Psicologo>> psicologos() async => const [
    Psicologo(
      id: 'p1',
      nombre: 'Ps. Laura',
      especialidad: 'Clínica',
      modalidades: ['virtual'],
    ),
  ];
  @override
  Future<List<DateTime>> horarios(String psicologoId, {int dias = 14}) async =>
      [DateTime.now().add(const Duration(days: 1))];
  @override
  Future<void> agendar({
    required String psicologoId,
    required DateTime inicio,
    required String modalidad,
    String? motivo,
  }) async {}
  @override
  Future<void> cancelar(String citaId) async {}
  @override
  Future<List<Cita>> misCitas() async => const [];
}

Future<void> _dibujar(WidgetTester tester, Widget pagina) async {
  await tester.binding.setSurfaceSize(const Size(400, 900));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        actividadesRepositorioProvider.overrideWithValue(_Actividades()),
        recordatoriosActividadesProvider.overrideWithValue(_Recordatorios()),
        habitosRepositorioProvider.overrideWithValue(_Habitos()),
        citasRepositorioProvider.overrideWithValue(_Citas()),
      ],
      child: MaterialApp(home: pagina),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

void main() {
  testWidgets('RF-12: Mis actividades se dibuja y muestra la actividad', (
    tester,
  ) async {
    await _dibujar(tester, const ActividadesPagina());
    expect(find.text('Caminar'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('RF-13: Mis hábitos se dibuja y muestra el hábito', (
    tester,
  ) async {
    await _dibujar(tester, const HabitosPagina());
    expect(find.text('Tomar agua'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('RF-21: Citas se dibuja sin citas', (tester) async {
    await _dibujar(tester, const CitasPagina());
    expect(find.textContaining('No tienes citas'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('RF-21: Agendar cita carga los psicólogos', (tester) async {
    await _dibujar(tester, const AgendarCitaPagina());
    expect(find.text('Ps. Laura'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
