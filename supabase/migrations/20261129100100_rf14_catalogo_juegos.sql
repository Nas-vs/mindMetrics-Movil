-- =====================================================================
-- RF-14 (back): el catálogo de juegos sale de la base
--
-- La tabla `juegos` (migración 20261128100000) solo tenía id, nombre,
-- objetivo y activo. Se agregan los textos que muestra la tarjeta y el
-- orden, para que la app lea el catálogo de aquí: cambiar un texto,
-- reordenar o apagar un juego (activo = false) ya no exige publicar otra
-- versión de la app. El ícono y el color siguen en la app (presentación),
-- y un juego nuevo necesita su mecánica en la app antes de aparecer.
-- =====================================================================

alter table public.juegos
  add column descripcion_corta   text,
  add column duracion_aproximada text,
  add column orden               smallint;

update public.juegos j
set descripcion_corta   = v.descripcion,
    duracion_aproximada = v.duracion,
    orden               = v.orden
from (values
  ('jardin_emocional',      'Cuida tu planta diaria y cultiva hábitos de bienestar.',        '2 - 3 min', 1),
  ('respiracion_sostenida', 'Técnicas de desactivación biológica para recobrar la calma.',   '3 - 5 min', 2),
  ('memoria_emociones',     'Encuentra parejas de emociones y aprende a identificarlas.',    '4 - 6 min', 3),
  ('tension_respiracion',   'Tensa y relaja grupos musculares para soltar el estrés.',       '5 - 7 min', 4),
  ('pensar_distinto',       'Reencuadra distorsiones cognitivas con ejercicios prácticos.',  '3 - 5 min', 5)
) as v(id, descripcion, duracion, orden)
where j.id = v.id;

alter table public.juegos
  alter column descripcion_corta   set not null,
  alter column duracion_aproximada set not null,
  alter column orden               set not null,
  add constraint juegos_descripcion_corta_valida
    check (char_length(descripcion_corta) between 1 and 140),
  add constraint juegos_duracion_valida
    check (char_length(duracion_aproximada) between 1 and 20),
  add constraint juegos_orden_valido check (orden between 1 and 99);

comment on column public.juegos.orden is
  'RF-14: posición en el catálogo (el recomendado del día siempre va primero).';
