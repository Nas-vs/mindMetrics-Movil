-- =====================================================================
-- Pruebas de RF-14 (back): catálogo de juegos en la base
-- Ejecutar con: supabase test db
-- =====================================================================
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(6);

select has_column('public', 'juegos', 'descripcion_corta', 'juegos tiene descripcion_corta');
select has_column('public', 'juegos', 'duracion_aproximada', 'juegos tiene duracion_aproximada');
select has_column('public', 'juegos', 'orden', 'juegos tiene orden');

select results_eq(
  $$ select id from public.juegos where activo order by orden $$,
  $$ values ('jardin_emocional'), ('respiracion_sostenida'), ('memoria_emociones'),
            ('tension_respiracion'), ('pensar_distinto') $$,
  'Los 5 juegos de la app, en orden');

select throws_ok(
  $$ update public.juegos set descripcion_corta = '' where id = 'pensar_distinto' $$,
  '23514', null, 'La descripción no puede quedar vacía');

set local role authenticated;
select is(
  (select count(*)::int from public.juegos where descripcion_corta is not null),
  5, 'Un usuario con sesión lee el catálogo completo');
reset role;

select * from finish();
rollback;
