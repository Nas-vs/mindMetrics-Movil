// Formulario de evaluación inicial (el de la web) en la app: por secciones
// y sin poder avanzar con preguntas vacías.
// flutter test test/features/cuestionarios/formulario_inicial_pagina_test.dart

import 'package:app_bienestar/features/cuestionarios/data/cuestionarios_repositorio.dart';
import 'package:app_bienestar/features/cuestionarios/domain/encuesta_diaria.dart';
import 'package:app_bienestar/features/cuestionarios/presentation/formulario_inicial_pagina.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Repo implements CuestionariosRepositorio {
  Map<String, Object>? guardada;

  @override
  Future<void> guardarEvaluacionInicial(Map<String, Object> fila) async =>
      guardada = fila;

  @override
  Future<EstadoCuestionarios> estado() => throw UnimplementedError();

  @override
  Future<EncuestaDiaria> guardarEncuestaDiaria(EncuestaDiaria e) =>
      throw UnimplementedError();
}

void main() {
  late _Repo repo;
  late int guardados;
  late int salidas;

  Future<void> abrir(WidgetTester tester, {bool obligatoria = true}) async {
    repo = _Repo();
    guardados = 0;
    salidas = 0;
    await tester.binding.setSurfaceSize(const Size(420, 2600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [cuestionariosRepositorioProvider.overrideWithValue(repo)],
        child: MaterialApp(
          home: FormularioInicialPagina(
            obligatoria: obligatoria,
            alGuardar: () => guardados++,
            alSalir: () => salidas++,
          ),
        ),
      ),
    );
    await tester.pump();
  }

  Future<void> tocar(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.tap(f);
    await tester.pump();
  }

  Future<void> siguiente(WidgetTester tester) async {
    final boton = find.text('Siguiente').evaluate().isNotEmpty
        ? find.text('Siguiente')
        : find.text('Enviar');
    await tocar(tester, boton);
    await tester.pump(const Duration(milliseconds: 50));
  }

  testWidgets('no avanza con preguntas vacías y marca cuáles faltan', (
    tester,
  ) async {
    await abrir(tester);
    expect(find.textContaining('Paso 1 de 4'), findsOneWidget);

    await siguiente(tester);
    expect(find.textContaining('Paso 1 de 4'), findsOneWidget);
    expect(find.text('Te faltan 3 preguntas en esta sección.'), findsOneWidget);
    expect(find.text('Este campo es obligatorio'), findsNWidgets(3));

    await tocar(tester, find.widgetWithText(ChoiceChip, 'Femenino'));
    await tocar(tester, find.widgetWithText(ChoiceChip, 'Soltero/a'));
    await siguiente(tester);
    expect(find.textContaining('Paso 1 de 4'), findsOneWidget);
    expect(find.text('Te falta 1 pregunta en esta sección.'), findsOneWidget);
    expect(find.text('Este campo es obligatorio'), findsOneWidget);

    await tocar(tester, find.widgetWithText(ChoiceChip, 'Estudiante'));
    await siguiente(tester);
    expect(find.textContaining('Paso 2 de 4'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('llenándolo todo envía la fila con canal formulario', (
    tester,
  ) async {
    await abrir(tester);

    // 1. Sobre ti
    await tocar(tester, find.widgetWithText(ChoiceChip, 'Masculino'));
    await tocar(tester, find.widgetWithText(ChoiceChip, 'Noviazgo'));
    await tocar(tester, find.widgetWithText(ChoiceChip, 'Independiente'));
    await siguiente(tester);

    // 2. Hábitos: sueño, trabajo, pantalla, actividad física
    final campos = find.byType(TextField);
    expect(campos, findsNWidgets(4));
    for (final (i, valor) in ['7,5', '40', '6', '3'].indexed) {
      await tester.enterText(campos.at(i), valor);
      await tester.pump();
    }
    await siguiente(tester);
    expect(find.textContaining('Paso 3 de 4'), findsOneWidget);

    // 3. Escalas (5) + concentración + apoyo
    final sietes = find.widgetWithText(ChoiceChip, '7');
    expect(sietes, findsNWidgets(5));
    for (var i = 0; i < 5; i++) {
      await tocar(tester, sietes.at(i));
    }
    await tocar(tester, find.widgetWithText(ChoiceChip, 'Ocasional'));
    await tocar(tester, find.widgetWithText(ChoiceChip, 'Moderado'));
    await siguiente(tester);
    expect(find.textContaining('Paso 4 de 4'), findsOneWidget);

    // 4. Antecedentes: 4 sí/no + tratamiento
    final noes = find.text('No');
    expect(noes, findsNWidgets(4));
    for (var i = 0; i < 4; i++) {
      await tocar(tester, noes.at(i));
    }
    await tocar(
      tester,
      find.widgetWithText(ChoiceChip, 'No, nunca he tenido tratamiento'),
    );
    await siguiente(tester);
    await tester.pump(const Duration(milliseconds: 50));

    expect(guardados, 1);
    final fila = repo.guardada!;
    expect(fila['canal'], 'formulario');
    expect(
      fila.length,
      20,
    ); // 19 respuestas + canal (la edad la pone el servidor)
    expect(fila['hr_sueno'], 7.5);
    expect(fila['estres_financ'], 7);
    expect(fila['uso_sustancias'], false);
    expect(fila['tratamiento_previo'], 'ninguno');
  });

  testWidgets('obligatoria: ofrece cambiar a la mascota y cerrar sesión', (
    tester,
  ) async {
    await abrir(tester);
    expect(find.text('Cerrar sesión'), findsOneWidget);
    await tocar(tester, find.text('Prefiero responder conversando'));
    expect(salidas, 1);
  });

  testWidgets('ya hecha (desde Cuestionarios): sin esas opciones', (
    tester,
  ) async {
    await abrir(tester, obligatoria: false);
    expect(find.text('Cerrar sesión'), findsNothing);
    expect(find.text('Prefiero responder conversando'), findsNothing);
  });
}
