// Pruebas de la lógica de los juegos RF-17, RF-18 y RF-19 (sin widgets).
// flutter test test/features/onboarding/games/mecanicas_logica_test.dart

import 'dart:math';

import 'package:app_bienestar/features/onboarding/games/domain/memoria_juego.dart';
import 'package:app_bienestar/features/onboarding/games/domain/pensar_distinto.dart';
import 'package:app_bienestar/features/onboarding/games/domain/respiracion.dart';
import 'package:app_bienestar/features/onboarding/games/domain/sesion_juego.dart';
import 'package:app_bienestar/features/onboarding/games/domain/juego.dart';
import 'package:app_bienestar/features/onboarding/games/presentation/viewmodels/ejecucion_juego_viewmodel.dart';
import 'package:app_bienestar/features/onboarding/games/data/juegos_repositorio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:app_bienestar/features/onboarding/games/domain/tension_relajacion.dart';

/// Índices de las dos cartas de cada emoción del tablero.
Map<int, List<int>> parejas(MemoriaJuego j) {
  final m = <int, List<int>>{};
  for (var i = 0; i < j.cartas.length; i++) {
    m.putIfAbsent(j.cartas[i], () => []).add(i);
  }
  return m;
}

void main() {
  group('RF-17 Memoria de emociones', () {
    test('reparte cada emoción dos veces según el nivel', () {
      for (final nivel in NivelMemoria.values) {
        final j = MemoriaJuego(nivel: nivel, azar: Random(1));
        expect(j.cartas.length, nivel.parejas * 2);
        expect(parejas(j).values.every((l) => l.length == 2), isTrue);
      }
    });

    test('dos cartas iguales quedan descubiertas y cuentan un intento', () {
      final j = MemoriaJuego(azar: Random(2));
      final par = parejas(j).values.first;
      expect(j.voltear(par[0]), ResultadoVolteo.primera);
      expect(j.voltear(par[1]), ResultadoVolteo.pareja);
      expect(j.parejasEncontradas, 1);
      expect(j.intentos, 1);
      expect(j.estaDescubierta(par[0]), isTrue);
      expect(
        j.ultimaPareja,
        isNotNull,
        reason: 'muestra el significado de la emoción',
      );
    });

    test('dos distintas se muestran y luego se ocultan', () {
      final j = MemoriaJuego(azar: Random(3));
      final ps = parejas(j).values.toList();
      j.voltear(ps[0][0]);
      expect(j.voltear(ps[1][0]), ResultadoVolteo.noPareja);
      expect(j.esperandoOcultar, isTrue);
      expect(
        j.voltear(ps[2][0]),
        ResultadoVolteo.ignorado,
        reason: 'no se voltea una tercera mientras se ven dos',
      );
      j.ocultarNoPareja();
      expect(j.estaVisible(ps[0][0]), isFalse);
      expect(j.intentos, 1);
    });

    test('no se puede voltear la misma carta dos veces', () {
      final j = MemoriaJuego(azar: Random(4));
      j.voltear(0);
      expect(j.voltear(0), ResultadoVolteo.ignorado);
    });

    test(
      'al encontrar todas termina y el detalle cumple el CHECK del back',
      () {
        final j = MemoriaJuego(azar: Random(5));
        final ps = parejas(j).values.toList();
        ResultadoVolteo? ultimo;
        for (final p in ps) {
          j.voltear(p[0]);
          ultimo = j.voltear(p[1]);
        }
        expect(ultimo, ResultadoVolteo.terminado);
        expect(j.terminado, isTrue);
        expect(j.detalle(), {'parejas': 6, 'intentos': 6, 'nivel': 'facil'});
        final d = j.detalle();
        expect((d['intentos']! as int) >= (d['parejas']! as int), isTrue);
      },
    );
  });

  group('RF-18 Respiración sostenida', () {
    test('4-7-8: inhala 4 s, sostiene 7 s y exhala 8 s', () {
      const g = GuiaRespiracion(
        TecnicaRespiracion.cuatroSieteOcho,
        ciclosObjetivo: 2,
      );
      expect(g.estadoEn(Duration.zero).fase.tipo, TipoFaseRespiracion.inhalar);
      expect(
        g.estadoEn(const Duration(seconds: 4)).fase.tipo,
        TipoFaseRespiracion.sostener,
      );
      expect(
        g.estadoEn(const Duration(seconds: 11)).fase.tipo,
        TipoFaseRespiracion.exhalar,
      );
      expect(g.estadoEn(const Duration(seconds: 19)).ciclosCompletos, 1);
      expect(
        g.estadoEn(const Duration(seconds: 19)).fase.tipo,
        TipoFaseRespiracion.inhalar,
      );
    });

    test('cuenta regresiva y escala del círculo', () {
      const g = GuiaRespiracion(TecnicaRespiracion.cuadrada);
      final e = g.estadoEn(const Duration(milliseconds: 1000));
      expect(e.segundosRestantes, 3);
      expect(e.escala, closeTo(0.25, 0.001), reason: 'crece al inhalar');
      expect(
        g.estadoEn(const Duration(seconds: 5)).escala,
        1,
        reason: 'sostiene lleno',
      );
      expect(
        g.estadoEn(const Duration(seconds: 13)).escala,
        0,
        reason: 'pausa vacío',
      );
    });

    test('termina al completar los ciclos y el detalle trae la técnica', () {
      const g = GuiaRespiracion(
        TecnicaRespiracion.coherente,
        ciclosObjetivo: 3,
      );
      expect(g.duracionTotal, const Duration(seconds: 30));
      final fin = g.estadoEn(const Duration(seconds: 31));
      expect(fin.terminado, isTrue);
      expect(fin.ciclosCompletos, 3);
      expect(g.detalle(fin.ciclosCompletos), {
        'tecnica': 'coherente',
        'ciclos': 3,
      });
    });

    test('las claves de las técnicas son las que acepta el back', () {
      expect(TecnicaRespiracion.values.map((t) => t.clave).toSet(), {
        '4-7-8',
        'cuadrada',
        'coherente',
      });
    });
  });

  group('RF-19 Tensión y relajación', () {
    test('cada grupo: tensar, soltar y descanso (menos el último)', () {
      final r = RutinaTension(
        segundosTensar: 5,
        segundosSoltar: 10,
        segundosDescanso: 5,
      );
      expect(r.pasos.length, r.grupos.length * 3 - 1);
      expect(r.duracionTotal, Duration(seconds: 7 * 15 + 6 * 5));
    });

    test('cuenta un grupo como completado al terminar de soltar', () {
      final r = RutinaTension();
      expect(
        r.estadoEn(const Duration(seconds: 3)).paso.etapa,
        EtapaTension.tensar,
      );
      expect(
        r.estadoEn(const Duration(seconds: 6)).paso.etapa,
        EtapaTension.soltar,
      );
      expect(r.estadoEn(const Duration(seconds: 14)).gruposCompletados, 0);
      expect(r.estadoEn(const Duration(seconds: 16)).gruposCompletados, 1);
      expect(
        r.estadoEn(const Duration(seconds: 16)).paso.etapa,
        EtapaTension.descanso,
      );
    });

    test('saltar lleva al inicio del grupo siguiente', () {
      final r = RutinaTension();
      expect(r.inicioDelGrupo(0), Duration.zero);
      expect(r.inicioDelGrupo(1), const Duration(seconds: 20));
      expect(r.estadoEn(r.inicioDelGrupo(2)).paso.grupo, 2);
    });

    test('al final reporta todos los grupos (detalle válido para el back)', () {
      final r = RutinaTension();
      final fin = r.estadoEn(r.duracionTotal);
      expect(fin.terminado, isTrue);
      expect(r.detalle(fin.gruposCompletados), {
        'grupos_completados': 7,
        'total_grupos': 7,
      });
    });
  });

  group('RF-15 sesión con detalle', () {
    test(
      'finalizar con detalle lo guarda en la sesión; cortar = no completado',
      () {
        final vm = EjecucionJuegoViewModel(
          juego: JuegosRepositorio.catalogoBase.firstWhere(
            (j) => j.id == 'memoria_emociones',
          ),
        );
        vm.comenzarJuego();
        vm.finalizarJuego(
          detalle: {'parejas': 2, 'intentos': 5, 'nivel': 'facil'},
          completo: false,
        );
        final SesionJuego s = vm.generarSesion();
        expect(s.detalle['intentos'], 5);
        expect(s.completado, isFalse);
        vm.dispose();
      },
    );

    test('reiniciar cambia el intento (la mecánica se crea de nuevo)', () {
      final vm = EjecucionJuegoViewModel(
        juego: JuegosRepositorio.catalogoBase.first.copyWith(),
      );
      vm.comenzarJuego();
      final antes = vm.intento;
      vm.reiniciarJuego();
      expect(vm.intento, antes + 1);
      expect(vm.detalle, isEmpty);
      vm.dispose();
    });

    test('los juegos con mecánica tienen id en el catálogo', () {
      final ids = JuegosRepositorio.catalogoBase.map((Juego j) => j.id).toSet();
      expect(
        ids.containsAll([
          'memoria_emociones',
          'respiracion_sostenida',
          'tension_respiracion',
        ]),
        isTrue,
      );
    });
  });

  group('Pensar distinto', () {
    test(
      'cada ejercicio del banco tiene exactamente una alternativa equilibrada',
      () {
        for (final e in PensarDistintoJuego.banco) {
          expect(
            e.alternativas.where((a) => a.equilibrada),
            hasLength(1),
            reason: e.pensamiento,
          );
        }
      },
    );

    test('ofrece 4 trampas distintas e incluye la correcta', () {
      final j = PensarDistintoJuego(azar: Random(1));
      final ops = j.opcionesDistorsion();
      expect(ops.toSet(), hasLength(4));
      expect(ops, contains(j.actual.distorsion));
      expect(
        j.opcionesDistorsion(),
        ops,
        reason: 'mismo orden durante la ronda',
      );
    });

    test('2 puntos por ronda perfecta y detalle válido para el back', () {
      final j = PensarDistintoJuego(rondas: 3, azar: Random(2));
      while (!j.terminado) {
        expect(j.elegirDistorsion(j.actual.distorsion), isTrue);
        final correcta = j.actual.alternativas.indexWhere((a) => a.equilibrada);
        expect(j.elegirAlternativa(correcta), isTrue);
        j.siguiente();
      }
      expect(j.aciertos, 6);
      expect(j.detalle(), {'rondas': 3, 'aciertos': 6});
    });

    test('terminar a mitad de una ronda cuenta esa ronda (el back exige aciertos ≤ rondas × 2)', () {
      final j = PensarDistintoJuego(rondas: 5, azar: Random(4));
      expect(j.detalle(), {'rondas': 0, 'aciertos': 0}, reason: 'sin jugar');
      j.elegirDistorsion(j.actual.distorsion);
      j.elegirAlternativa(
        j.actual.alternativas.indexWhere((a) => a.equilibrada),
      );
      // Sale con "Terminar" sin pasar a la siguiente situación.
      final d = j.detalle();
      expect(d, {'rondas': 1, 'aciertos': 2});
      expect((d['aciertos']! as int) <= (d['rondas']! as int) * 2, isTrue);
    });

    test('equivocarse no suma pero deja seguir', () {
      final j = PensarDistintoJuego(rondas: 1, azar: Random(3));
      final mala = Distorsion.values.firstWhere(
        (d) => d != j.actual.distorsion,
      );
      expect(j.elegirDistorsion(mala), isFalse);
      expect(j.paso, PasoReencuadre.reencuadrar);
      final incorrecta = j.actual.alternativas.indexWhere(
        (a) => !a.equilibrada,
      );
      expect(j.elegirAlternativa(incorrecta), isFalse);
      j.siguiente();
      expect(j.terminado, isTrue);
      expect(j.aciertos, 0);
    });
  });
}
