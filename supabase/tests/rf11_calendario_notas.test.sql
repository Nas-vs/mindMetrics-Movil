-- =====================================================================
-- Pruebas de RF-11 (ampliación): notas y cosas importantes (pgTAP)
-- Ejecutar con: supabase test db
-- =====================================================================
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(12);

insert into auth.users (id, email, raw_user_meta_data) values
  ('11111111-1111-1111-1111-111111111111', 'ana@prueba.co',
   '{"nombre_completo":"Ana Prueba","nickname":"ana","fecha_nacimiento":"1995-05-05",
     "acepta_datos_sensibles":true,"version_politica":"1.0"}'),
  ('22222222-2222-2222-2222-222222222222', 'beto@prueba.co',
   '{"nombre_completo":"Beto Prueba","nickname":"beto","fecha_nacimiento":"1995-05-05",
     "acepta_datos_sensibles":true,"version_politica":"1.0"}');

select has_table('public', 'notas_calendario', 'existe notas_calendario');

set local role authenticated;
set local request.jwt.claims to '{"sub":"11111111-1111-1111-1111-111111111111","role":"authenticated"}';

select lives_ok(
  $$ insert into public.notas_calendario (fecha, texto) values ('2026-11-20', 'Hoy fue un buen día') $$,
  'agrega una nota a un día');

select lives_ok(
  $$ insert into public.notas_calendario (fecha, tipo, texto)
     values ('2026-11-30', 'importante', 'Parcial de bases de datos'),
            ('2026-11-30', 'nota', 'Repasar normalización') $$,
  'agrega una cosa importante (también a días futuros)');

select throws_ok(
  $$ insert into public.notas_calendario (fecha, texto) values ('2026-11-20', '   ') $$,
  '23514', null, 'la nota no puede estar vacía');

select throws_ok(
  $$ insert into public.notas_calendario (fecha, tipo, texto) values ('2026-11-20', 'otro', 'x') $$,
  '23514', null, 'solo tipos nota o importante');

select throws_ok(
  $$ insert into public.notas_calendario (usuario_id, fecha, texto)
     values ('22222222-2222-2222-2222-222222222222', '2026-11-20', 'x') $$,
  '42501', null, 'no puede escribir a nombre de otro');

select results_eq(
  $$ select fecha, notas, importantes from public.notas_mes(2026, 11) $$,
  $$ values ('2026-11-20'::date, 1, 0), ('2026-11-30'::date, 1, 1) $$,
  'notas_mes cuenta notas e importantes por día');

select lives_ok(
  $$ update public.notas_calendario set texto = 'Hoy fue un día excelente' where fecha = '2026-11-20' $$,
  'edita su nota');

select is((select texto from public.notas_calendario where fecha = '2026-11-20'),
  'Hoy fue un día excelente', 'el cambio quedó guardado');

-- Límite de 20 por día
select throws_ok(
  $$ insert into public.notas_calendario (fecha, texto)
     select '2026-11-21', 'nota ' || g from generate_series(1, 21) g $$,
  'P0001', 'limite_notas_dia', 'máximo 20 notas por día');

-- Aislamiento
set local request.jwt.claims to '{"sub":"22222222-2222-2222-2222-222222222222","role":"authenticated"}';
select is((select count(*)::int from public.notas_calendario), 0, 'Beto no ve las notas de Ana');
select lives_ok(
  $$ delete from public.notas_calendario $$,
  'borrar sin notas propias no afecta las de otros');

reset role;
select * from finish();
rollback;
