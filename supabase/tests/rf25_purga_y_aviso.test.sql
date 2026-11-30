-- =====================================================================
-- Pruebas del cierre de RF-25: purga programada y aviso en el login
-- Ejecutar con: supabase test db
-- =====================================================================
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(7);

insert into auth.users (id, email, encrypted_password, raw_app_meta_data, raw_user_meta_data)
values (
  '88888888-8888-8888-8888-888888888888',
  'Desactivada@Prueba.co',
  extensions.crypt('ClaveSegura123!', extensions.gen_salt('bf')),
  '{"provider":"email","providers":["email"]}',
  '{"nombre_completo":"Cuenta Desactivada","nickname":"desactivada_test","fecha_nacimiento":"1995-05-05","acepta_datos_sensibles":true,"version_politica":"1.0"}'
);

-- ---------------------------------------------------------------------
-- 1–2. La purga queda programada todos los días (si hay pg_cron)
-- ---------------------------------------------------------------------
create temp table _job (existe boolean, comando text);
do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    execute $q$
      insert into _job
      select true, command from cron.job where jobname = 'rf25_purgar_cuentas'
    $q$;
  else
    insert into _job values (null, null);
  end if;
end $$;

select case
  when (select existe from _job limit 1) is null
    then skip('pg_cron no está instalado en esta base', 2)
  else concat_ws(E'\n',
    ok((select count(*) = 1 from _job), '1. Hay un job rf25_purgar_cuentas'),
    is((select comando from _job limit 1),
       'select public.purgar_cuentas_eliminadas()',
       '2. El job ejecuta purgar_cuentas_eliminadas()'))
end;

-- ---------------------------------------------------------------------
-- 3–6. fecha_eliminacion_cuenta(correo)
-- ---------------------------------------------------------------------
select is(public.fecha_eliminacion_cuenta('desactivada@prueba.co'), null,
  '3. Sin solicitud devuelve null');

set local role authenticated;
set local request.jwt.claims = '{"sub":"88888888-8888-8888-8888-888888888888","role":"authenticated"}';
select public.solicitar_eliminacion_cuenta('ClaveSegura123!');
reset role;

select ok(
  public.fecha_eliminacion_cuenta('  DESACTIVADA@prueba.co ')
    between now() + interval '29 days' and now() + interval '31 days',
  '4. Con solicitud devuelve la fecha a 30 días (sin importar mayúsculas ni espacios)');

select is(public.fecha_eliminacion_cuenta('otra@prueba.co'), null,
  '5. Otro correo devuelve null');

select ok(
  not has_function_privilege('authenticated', 'public.fecha_eliminacion_cuenta(text)', 'execute')
  and not has_function_privilege('anon', 'public.fecha_eliminacion_cuenta(text)', 'execute'),
  '6. Solo service_role puede consultarla (no revela cuentas a la app)');

-- ---------------------------------------------------------------------
-- 7. La purga borra la cuenta vencida (lo que ejecuta el job)
-- ---------------------------------------------------------------------
update public.solicitudes_eliminacion_cuenta
   set fecha_ejecucion = now() - interval '1 minute'
 where usuario_id = '88888888-8888-8888-8888-888888888888';
select public.purgar_cuentas_eliminadas();
select ok(
  not exists (select 1 from auth.users where id = '88888888-8888-8888-8888-888888888888'),
  '7. Tras la purga la cuenta ya no existe');

select * from finish();
rollback;
