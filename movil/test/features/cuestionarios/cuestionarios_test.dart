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

  group('Formulario de evaluación inicial (el de la web)', () {
    test('tiene las 4 secciones de la web y las mismas 19 preguntas que la mascota', () {
      final f = FormularioEvaluacion();
      expect(f.secciones.map((s) => s.titulo), [
        'Sobre ti',
        'Tus hábitos',
        'Cómo te sientes',
        'Tus antecedentes',
      ]);
      expect(f.campos.length, 19);
      expect(
        f.campos.map((c) => c.campo).toSet(),
        guion.preguntasConRespuesta.map((p) => p.campo).toSet(),
      );
    });

    test('las opciones son las mismas de la mascota (valores del CHECK)', () {
      final f = FormularioEvaluacion();
      for (final c in f.campos.where((c) => c.tipo == TipoCampo.opcion)) {
        expect(
          c.opciones.map((o) => o.valor).toSet(),
          pregunta(guion, c.campo).opciones.map((o) => o.valor).toSet(),
          reason: c.campo,
        );
      }
    });

    test('valida opciones, rangos y escalas', () {
      final f = FormularioEvaluacion();
      expect(f.responder('genero', 'otro_valor'), isNotNull);
      expect(f.responder('genero', 'femenino'), isNull);
      expect(f.responder('hr_sueno', '25'), isNotNull, reason: 'máx. 24');
      expect(f.responder('hr_sueno', '6,5'), isNull, reason: 'acepta coma');
      expect(f.respuesta('hr_sueno'), 6.5);
      expect(f.responder('hr_trabajo', '45'), isNull, reason: 'semanal');
      expect(f.responder('estres_laboral', 11), isNotNull);
      expect(f.responder('estres_laboral', 7), isNull);
      expect(f.responder('uso_sustancias', 'si'), isNotNull);
      expect(f.responder('uso_sustancias', false), isNull);
      expect(f.responder('hr_pantalla', ' '), isNotNull, reason: 'vacío');
    });

    test('todo es obligatorio: no se completa una sección ni se arma la fila con vacíos', () {
      final f = FormularioEvaluacion();
      expect(f.seccionCompleta(0), isFalse);
      expect(f.faltantesDe(0), [
        'genero',
        'estado_relacion',
        'situacion_trabajo',
      ]);
      f.responder('genero', 'femenino');
      f.responder('estado_relacion', 'soltero');
      expect(f.seccionCompleta(0), isFalse);
      f.responder('situacion_trabajo', 'estudiante');
      expect(f.seccionCompleta(0), isTrue);
      expect(f.completo, isFalse);
      expect(f.fila, throwsStateError);
    });

    test(
      'una respuesta inválida borra la anterior (no queda un valor viejo)',
      () {
        final f = FormularioEvaluacion();
        f.responder('hr_sueno', '7');
        f.responder('hr_sueno', '30');
        expect(f.respuesta('hr_sueno'), isNull);
      },
    );

    test('fase 7: con las mismas respuestas, la fila es igual a la de la voz (solo cambia canal)', () {
      final escenario = (cargarCasos('casos_sesion.json')['escenarios'] as List)
          .cast<Map<String, dynamic>>()
          .firstWhere((e) => e['nombre'] == 'camino feliz por voz');
      final voz = {
        'canal': 'voz',
        ...(escenario['respuestas'] as Map<String, dynamic>),
      };

      final f = FormularioEvaluacion();
      for (final c in f.campos) {
        expect(f.responder(c.campo, voz[c.campo]), isNull, reason: c.campo);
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
