-- =====================================================================
-- RF-25 (cierre): purga programada a los 30 días y aviso al iniciar sesión
--
-- 1. pg_cron ejecuta purgar_cuentas_eliminadas() todos los días. Sin esto
--    las cuentas desactivadas nunca se borraban.
-- 2. fecha_eliminacion_cuenta(correo): la usa la Edge Function
--    `bloqueo-login` para decir "tu cuenta está desactivada" en vez de un
--    error del servidor cuando Supabase responde `user_banned`.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. Purga diaria (03:17 UTC = 22:17 hora Colombia)
--
-- Supabase (local y en la nube) trae pg_cron. Si la base no lo tiene
-- (p. ej. un Postgres de pruebas), la migración sigue y solo avisa.
-- ---------------------------------------------------------------------
do $$
begin
  if not exists (select 1 from pg_available_extensions where name = 'pg_cron') then
    raise notice 'pg_cron no está disponible: la purga de RF-25 no quedó programada';
    return;
  end if;

  create extension if not exists pg_cron with schema pg_catalog;

  -- Idempotente: si ya existía (p. ej. al repetir la migración), se reemplaza.
  execute $q$
    select cron.unschedule(jobid) from cron.job where jobname = 'rf25_purgar_cuentas'
  $q$;
  execute $q$
    select cron.schedule(
      'rf25_purgar_cuentas',
      '17 3 * * *',
      'select public.purgar_cuentas_eliminadas()'
    )
  $q$;
end $$;


-- ---------------------------------------------------------------------
-- 2. Fecha de eliminación de una cuenta desactivada (para el login)
--
-- Solo service_role (la Edge Function). Devuelve null si el correo no
-- tiene una solicitud pendiente.
-- ---------------------------------------------------------------------
create function public.fecha_eliminacion_cuenta(p_correo text)
returns timestamptz
language sql
stable
security definer
set search_path = ''
as $$
  select s.fecha_ejecucion
  from public.solicitudes_eliminacion_cuenta s
  join auth.users u on u.id = s.usuario_id
  where lower(u.email) = lower(trim(p_correo))
    and not s.procesado
  order by s.solicitado_en desc
  limit 1
$$;

comment on function public.fecha_eliminacion_cuenta(text) is
  'RF-25: cuándo se borra la cuenta desactivada de ese correo (null si no hay solicitud). Solo service_role.';

revoke execute on function public.fecha_eliminacion_cuenta(text) from public, anon, authenticated;
grant  execute on function public.fecha_eliminacion_cuenta(text) to service_role;
