-- =====================================================================
-- Pruebas de RF-21: Agendar cita con psicólogo (pgTAP)
-- Ejecutar con: supabase test db
-- =====================================================================
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(27);

insert into auth.users (id, email, raw_user_meta_data) values
  ('11111111-1111-1111-1111-111111111111', 'ana@prueba.co',
   '{"nombre_completo":"Ana Prueba","nickname":"ana","fecha_nacimiento":"1995-05-05",
     "acepta_datos_sensibles":true,"version_politica":"1.0"}'),
  ('22222222-2222-2222-2222-222222222222', 'beto@prueba.co',
   '{"nombre_completo":"Beto Prueba","nickname":"beto","fecha_nacimiento":"1995-05-05",
     "acepta_datos_sensibles":true,"version_politica":"1.0"}');

-- El próximo lunes que esté al menos a 3 días: 08:00 y 08:50 hora Colombia
-- (Laura Méndez atiende los lunes de 8 a 12 en cupos de 50 min).
create temp table t_cupo as
select ((d + time '08:00') at time zone 'America/Bogota') as c1,
       ((d + time '08:50') at time zone 'America/Bogota') as c2,
       ((d + time '09:40') at time zone 'America/Bogota') as c3,
       ((d + time '08:10') at time zone 'America/Bogota') as fuera,
       ((d + 1 + time '08:00') at time zone 'America/Bogota') as martes
from (select g::date as d
        from generate_series((now() at time zone 'America/Bogota')::date + 3,
                             (now() at time zone 'America/Bogota')::date + 9,
                             interval '1 day') g
       where extract(isodow from g) = 1 limit 1) x;
grant select on t_cupo to authenticated;

-- ---------------------------------------------------------------------
-- Estructura
-- ---------------------------------------------------------------------
select has_table('public', 'citas', 'existe la tabla citas');
select ok((select relrowsecurity from pg_class where oid = 'public.citas'::regclass), 'citas tiene RLS');
select is((select count(*)::int from public.psicologos where activo), 2, 'hay psicólogos de ejemplo');

set local role authenticated;
set local request.jwt.claims to '{"sub":"11111111-1111-1111-1111-111111111111","role":"authenticated"}';

select throws_ok(
  $$ insert into public.citas (psicologo_id, inicio, fin, modalidad)
     values ('c1000000-0000-4000-8000-000000000001', now() + interval '3 days',
             now() + interval '3 days 1 hour', 'virtual') $$,
  '42501', null, 'no se insertan citas directo: solo con agendar_cita');

-- ---------------------------------------------------------------------
-- Cupos disponibles
-- ---------------------------------------------------------------------
select ok(
  (select c1 from t_cupo) in (select inicio from public.horarios_disponibles(
     'c1000000-0000-4000-8000-000000000001', null, 14)),
  'el lunes a las 8:00 aparece como cupo libre');

select is(
  (select count(*)::int from public.horarios_disponibles(
     'c1000000-0000-4000-8000-000000000001', (select (c1 at time zone 'America/Bogota')::date from t_cupo), 1)),
  4, 'de 8 a 12 en cupos de 50 min caben 4 cupos');

select throws_ok(
  $$ select * from public.horarios_disponibles('c1000000-0000-4000-8000-000000000001', null, 31) $$,
  'rango_invalido', 'máximo 30 días');

-- ---------------------------------------------------------------------
-- Agendar
-- ---------------------------------------------------------------------
select is(
  public.agendar_cita('c1000000-0000-4000-8000-000000000001', (select c1 from t_cupo),
                      'virtual', 'Estrés por parciales') ->> 'estado',
  'pendiente', 'agenda la cita y queda pendiente');

select is(
  (select fin - inicio from public.citas limit 1), interval '50 minutes',
  'la cita dura lo que dice el horario');

select ok(
  (select c1 from t_cupo) not in (select inicio from public.horarios_disponibles(
     'c1000000-0000-4000-8000-000000000001', null, 14)),
  'el cupo reservado ya no aparece');

select throws_ok(
  $$ select public.agendar_cita('c1000000-0000-4000-8000-000000000001',
                                (select fuera from t_cupo), 'virtual') $$,
  'fuera_de_horario', 'solo en el inicio exacto de un cupo');

select throws_ok(
  $$ select public.agendar_cita('c1000000-0000-4000-8000-000000000001',
                                (select martes from t_cupo), 'virtual') $$,
  'fuera_de_horario', 'no atiende ese día');

select throws_ok(
  $$ select public.agendar_cita('c1000000-0000-4000-8000-000000000002',
                                (select c1 from t_cupo), 'presencial') $$,
  'modalidad_no_disponible', 'Andrés Rivas solo atiende virtual');

select throws_ok(
  $$ select public.agendar_cita('c1000000-0000-4000-8000-000000000001',
                                now() + interval '30 minutes', 'virtual') $$,
  'muy_pronto', 'mínimo 2 horas de anticipación');

-- Beto intenta el mismo cupo
set local request.jwt.claims to '{"sub":"22222222-2222-2222-2222-222222222222","role":"authenticated"}';
select throws_ok(
  $$ select public.agendar_cita('c1000000-0000-4000-8000-000000000001',
                                (select c1 from t_cupo), 'virtual') $$,
  'cupo_ocupado', 'no hay doble reserva del mismo cupo');
select is((select count(*)::int from public.citas), 0, 'Beto no ve las citas de Ana');
select is(jsonb_array_length(public.mis_citas()), 0, 'mis_citas de Beto está vacío');

-- Límite de citas activas
set local request.jwt.claims to '{"sub":"11111111-1111-1111-1111-111111111111","role":"authenticated"}';
select lives_ok(
  $$ select public.agendar_cita('c1000000-0000-4000-8000-000000000001',
                                (select c2 from t_cupo), 'presencial') $$,
  'agenda una segunda cita');
select throws_ok(
  $$ select public.agendar_cita('c1000000-0000-4000-8000-000000000001',
                                (select c3 from t_cupo), 'virtual') $$,
  'limite_citas', 'máximo 2 citas activas');

-- ---------------------------------------------------------------------
-- Mis citas y cancelar
-- ---------------------------------------------------------------------
select is(jsonb_array_length(public.mis_citas()), 2, 'mis_citas trae las 2 citas');
select is(public.mis_citas() -> 0 ->> 'psicologo', 'Ps. Laura Méndez', 'incluye el nombre del psicólogo');

select is(
  public.cancelar_cita((select id from public.citas where inicio = (select c1 from t_cupo))) ->> 'estado',
  'cancelada', 'cancela una cita futura');

select throws_ok(
  $$ select public.cancelar_cita((select id from public.citas where inicio = (select c1 from t_cupo))) $$,
  'cita_no_cancelable', 'no se cancela dos veces');

select ok(
  (select c1 from t_cupo) in (select inicio from public.horarios_disponibles(
     'c1000000-0000-4000-8000-000000000001', null, 14)),
  'al cancelar, el cupo vuelve a quedar libre');

select isnt((select cancelado_en from public.citas where inicio = (select c1 from t_cupo)), null,
  'la cancelación queda con fecha');

-- RF-25: al desactivar la cuenta se cancelan las citas activas
reset role;
update auth.users set encrypted_password = extensions.crypt('Clave123', extensions.gen_salt('bf'))
 where id = '11111111-1111-1111-1111-111111111111';
set local role authenticated;
set local request.jwt.claims to '{"sub":"11111111-1111-1111-1111-111111111111","role":"authenticated"}';
select lives_ok($$ select public.solicitar_eliminacion_cuenta('Clave123') $$,
  'RF-25 puede cancelar las citas al eliminar la cuenta');
select is((select count(*)::int from public.citas where estado in ('pendiente','confirmada')), 0,
  'RF-25: no quedan citas activas');

reset role;
select * from finish();
rollback;
