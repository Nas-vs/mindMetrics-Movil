// RF-14 (back): el catálogo de juegos se arma con la tabla `juegos`.
// flutter test test/features/onboarding/games/catalogo_back_test.dart

import 'package:app_bienestar/features/onboarding/games/data/juegos_repositorio.dart';
import 'package:app_bienestar/features/onboarding/games/domain/juego.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> fila(
  String id, {
  int orden = 1,
  bool activo = true,
  String? nombre,
  String? descripcion,
  String objetivo = 'relajarme',
}) => {
  'id': id,
  'nombre': nombre ?? id,
  'descripcion_corta': descripcion ?? 'Descripción de $id',
  'duracion_aproximada': '1 - 2 min',
  'objetivo': objetivo,
  'orden': orden,
  'activo': activo,
};

void main() {
  test(
    'la base manda en textos, objetivo y orden; la app pone ícono y color',
    () {
      final juegos = JuegosRepositorio.combinarCatalogo([
        fila('pensar_distinto', orden: 1, nombre: 'Pensar diferente'),
        fila('jardin_emocional', orden: 2, objetivo: 'constancia'),
      ]);

      expect(juegos.map((j) => j.id), ['pensar_distinto', 'jardin_emocional']);
      expect(juegos.first.nombre, 'Pensar diferente');
      expect(juegos.first.objetivo, ObjetivoJuego.relajarme);
      expect(juegos.first.descripcionCorta, 'Descripción de pensar_distinto');
      final base = JuegosRepositorio.catalogoBase.firstWhere(
        (j) => j.id == 'pensar_distinto',
      );
      expect(juegos.first.icono, base.icono);
      expect(juegos.first.colorFondo, base.colorFondo);
    },
  );

  test('un juego apagado en la base (activo = false) no aparece', () {
    final juegos = JuegosRepositorio.combinarCatalogo([
      fila('jardin_emocional', orden: 1),
      fila('memoria_emociones', orden: 2, activo: false),
    ]);
    expect(juegos.map((j) => j.id), ['jardin_emocional']);
  });

  test('un id sin mecánica en la app se ignora', () {
    final juegos = JuegosRepositorio.combinarCatalogo([
      fila('juego_futuro', orden: 1),
      fila('jardin_emocional', orden: 2),
    ]);
    expect(juegos.map((j) => j.id), ['jardin_emocional']);
  });

  test('sin filas utilizables usa el catálogo de la app', () {
    expect(
      JuegosRepositorio.combinarCatalogo(const []),
      JuegosRepositorio.catalogoBase,
    );
    expect(
      JuegosRepositorio.combinarCatalogo([fila('otro_juego')]),
      JuegosRepositorio.catalogoBase,
    );
  });

  test(
    'sin sesión (pruebas, sin Supabase) usa el catálogo de la app',
    () async {
      expect(
        await JuegosRepositorio().catalogo(),
        JuegosRepositorio.catalogoBase,
      );
    },
  );
}
