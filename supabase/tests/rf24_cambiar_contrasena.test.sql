-- =====================================================================
-- Pruebas de RF-24: Cambiar contraseña (pgTAP)
-- Ejecutar con: supabase test db
-- =====================================================================
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(11);

insert into auth.users (id, email, encrypted_password, raw_user_meta_data) values
  ('11111111-1111-1111-1111-111111111111', 'ana@prueba.co',
   extensions.crypt('Actual123', extensions.gen_salt('bf')),
   '{"nombre_completo":"Ana Prueba","nickname":"ana","fecha_nacimiento":"1995-05-05",
     "acepta_datos_sensibles":true,"version_politica":"1.0"}');

insert into auth.sessions (id, user_id, created_at, updated_at) values
  ('a0000000-0000-4000-8000-000000000001', '11111111-1111-1111-1111-111111111111', now(), now()),
  ('a0000000-0000-4000-8000-000000000002', '11111111-1111-1111-1111-111111111111', now(), now()),
  ('a0000000-0000-4000-8000-000000000003', '11111111-1111-1111-1111-111111111111', now(), now());

insert into public.dispositivos_confiables (usuario_id, dispositivo_id)
values ('11111111-1111-1111-1111-111111111111', 'otro_celular');

select throws_ok($$ select public.verificar_contrasena_actual('Actual123') $$,
  '42501', 'sesion_requerida', 'sin sesión no se verifica');

set local role authenticated;
set local request.jwt.claims to
  '{"sub":"11111111-1111-1111-1111-111111111111","role":"authenticated","session_id":"a0000000-0000-4000-8000-000000000001"}';

select is(public.verificar_contrasena_actual('Actual123'), true, 'reconoce la contraseña actual');
select is(public.verificar_contrasena_actual('Otra123'), false, 'rechaza una contraseña incorrecta');
select throws_ok($$ select public.verificar_contrasena_actual('') $$,
  '22023', 'contrasena_requerida', 'la contraseña actual es obligatoria');

-- 4 fallos más (5 en total) bloquean
do $$ begin
  for i in 1..4 loop perform public.verificar_contrasena_actual('Mal' || i); end loop;
end $$;
select throws_ok($$ select public.verificar_contrasena_actual('Actual123') $$,
  'P0001', 'demasiados_intentos', '5 fallos en 15 minutos bloquean, aunque ahora sea la correcta');

select throws_ok($$ select * from public.intentos_cambio_contrasena $$,
  '42501', null, 'la app no lee la tabla de intentos');

-- Pasan 15 minutos
reset role;
update public.intentos_cambio_contrasena set intentado_en = now() - interval '16 minutes';
set local role authenticated;
set local request.jwt.claims to
  '{"sub":"11111111-1111-1111-1111-111111111111","role":"authenticated","session_id":"a0000000-0000-4000-8000-000000000001"}';

select is(public.verificar_contrasena_actual('Actual123'), true, 'después de 15 minutos se desbloquea');

reset role;
select is((select count(*)::int from public.intentos_cambio_contrasena), 0,
  'al acertar se limpian los fallos');

-- Cerrar las demás sesiones
set local role authenticated;
set local request.jwt.claims to
  '{"sub":"11111111-1111-1111-1111-111111111111","role":"authenticated","session_id":"a0000000-0000-4000-8000-000000000001"}';
select is(public.cerrar_otras_sesiones(), 2, 'cierra las 2 sesiones de otros celulares');

reset role;
select is((select array_agg(id)::text from auth.sessions where user_id = '11111111-1111-1111-1111-111111111111'),
  '{a0000000-0000-4000-8000-000000000001}', 'conserva la sesión actual');
select is((select count(*)::int from public.dispositivos_confiables
           where usuario_id = '11111111-1111-1111-1111-111111111111'), 0,
  'olvida los dispositivos confiables');

select * from finish();
rollback;
