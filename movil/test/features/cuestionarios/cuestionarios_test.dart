// RF-20 y avatar fases 6/7: formulario clásico, encuesta diaria y
// concordancia voz ↔ formulario.
// flutter test test/features/cuestionarios/

import 'package:app_bienestar/features/avatar/domain/dialogo/guion.dart';
import 'package:app_bienestar/features/cuestionarios/data/cuestionarios_repositorio.dart';
import 'package:app_bienestar/features/cuestionarios/domain/encuesta_diaria.dart';
import 'package:app_bienestar/features/cuestionarios/domain/formulario_evaluacion.dart';
import 'package:flutter_test/flutter_test.dart';

import '../avatar/dialogo/apoyo.dart';

void main() {
  late Guion guion;
  setUpAll(() => guion = cargarGuion());

  group('Formulario de evaluación inicial', () {
    test('tiene las mismas preguntas que la conversación con la mascota', () {
      final f = FormularioEvaluacion(guion);
      expect(
        f.conRespuesta.map((p) => p.campo).toList(),
        guion.preguntasConRespuesta.map((p) => p.campo).toList(),
      );
      expect(f.conRespuesta.length, 19);
    });

    test('valida opciones, rangos y escalas', () {
      final f = FormularioEvaluacion(guion);
      expect(f.responder(pregunta(guion, 'genero'), 'otro_valor'), isNotNull);
      expect(f.responder(pregunta(guion, 'genero'), 'femenino'), isNull);
      expect(
        f.responder(pregunta(guion, 'hr_sueno'), '25'),
        isNotNull,
        reason: 'máx. 24',
      );
      expect(
        f.responder(pregunta(guion, 'hr_sueno'), '6,5'),
        isNull,
        reason: 'acepta coma',
      );
      expect(f.respuesta('hr_sueno'), 6.5);
      expect(f.responder(pregunta(guion, 'estres_laboral'), 11), isNotNull);
      expect(f.responder(pregunta(guion, 'estres_laboral'), 7), isNull);
      expect(f.responder(pregunta(guion, 'uso_sustancias'), 'si'), isNotNull);
      expect(f.responder(pregunta(guion, 'uso_sustancias'), false), isNull);
    });

    test('no arma la fila si faltan respuestas', () {
      final f = FormularioEvaluacion(guion);
      expect(f.completo, isFalse);
      expect(f.faltantes.first, 'genero');
      expect(f.fila, throwsStateError);
    });

    test('fase 7: con las mismas respuestas, la fila es igual a la de la voz (solo cambia canal)', () {
      // Respuestas que produce la conversación del caso "camino feliz por voz"
      final escenario = (cargarCasos('casos_sesion.json')['escenarios'] as List)
          .cast<Map<String, dynamic>>()
          .firstWhere((e) => e['nombre'] == 'camino feliz por voz');
      final voz = {
        'canal': 'voz',
        ...(escenario['respuestas'] as Map<String, dynamic>),
      };

      final f = FormularioEvaluacion(guion);
      for (final p in f.conRespuesta) {
        expect(f.responder(p, voz[p.campo]), isNull, reason: p.campo);
      }
      final formulario = f.fila();

      expect(formulario['canal'], 'formulario');
      expect({...formulario}..remove('canal'), {...voz}..remove('canal'));
    });
  });

  group('Encuesta diaria', () {
    test(
      'sueño + trabajo + ejercicio no pueden pasar de 24 h (CHECK de la tabla)',
      () {
        const e = EncuestaDiaria(id: 'x', fecha: '2026-11-28');
        expect(e.horasValidas, isTrue);
        expect(
          e.copyWith(hrSueno: 10, hrTrabajo: 12, hrActFis: 3).horasValidas,
          isFalse,
        );
      },
    );

    test('envía los parámetros de guardar_encuesta_diaria', () {
      final p = const EncuestaDiaria(
        id: 'x',
        fecha: '2026-11-28',
      ).parametrosRpc();
      expect(
        p.keys,
        containsAll([
          'p_id',
          'p_fecha',
          'p_hr_sueno',
          'p_estres_financ',
          'p_canal',
        ]),
      );
      expect(p['p_canal'], 'formulario');
    });

    test('lee la fila que devuelve el back', () {
      final e = EncuestaDiaria.desdeJson({
        'id': 'a',
        'fecha': '2026-11-28',
        'hr_sueno': 7,
        'hr_trabajo': 8.5,
        'hr_pantalla': 3,
        'hr_act_fis': 1,
        'estres_laboral': 5,
        'estres_academico': 6,
        'estres_financ': 3,
        'interaccion_social': true,
        'autocuidado': false,
      });
      expect(e.hrTrabajo, 8.5);
      expect(e.autocuidado, isFalse);
    });
  });

  group('Estado y resultado (fase 6)', () {
    test('interpreta estado_cuestionarios', () {
      final e = EstadoCuestionarios.desdeJson({
        'evaluacion_inicial': {
          'canal': 'voz',
          'creado_en': '2026-11-28T10:00:00Z',
        },
        'encuesta_hoy': null,
        'nivel_actual': {
          'nivel': 4,
          'etiqueta': 'alto',
          'origen': 'evaluacion_inicial',
          'calculado_en': '2026-11-28T10:01:00Z',
          'titulo': 'Te recomendamos apoyo',
          'mensaje': '...',
          'sugerir_cita': true,
          'mostrar_lineas_ayuda': true,
        },
        'calculando': false,
        'historial': [
          {
            'nivel': 4,
            'etiqueta': 'alto',
            'origen': 'evaluacion_inicial',
            'calculado_en': '2026-11-28T10:01:00Z',
          },
        ],
      });
      expect(e.hizoEvaluacionInicial, isTrue);
      expect(e.nivelActual!.sugerirCita, isTrue);
      expect(e.historial.single.nivel, 4);
    });

    test('sin evaluación ni nivel', () {
      final e = EstadoCuestionarios.desdeJson({
        'evaluacion_inicial': null,
        'encuesta_hoy': null,
        'nivel_actual': null,
        'calculando': false,
        'historial': [],
      });
      expect(e.hizoEvaluacionInicial, isFalse);
      expect(e.nivelActual, isNull);
    });
  });
}
