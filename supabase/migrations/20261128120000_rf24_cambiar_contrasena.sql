-- =====================================================================
-- RF-24: Cambiar contraseña con la sesión iniciada (Back)
-- Back: Julián Gómez
--
-- Flujo en la app:
--   1. verificar_contrasena_actual(p_contrasena)  → confirma que es el dueño.
--      Cuenta los fallos: 5 en 15 minutos bloquean el cambio 15 minutos.
--   2. supabase.auth.updateUser(password: nueva)  → Auth guarda el hash y
--      aplica las reglas de config.toml (mínimo 8, mayúscula, minúscula,
--      número) y rechaza la misma contraseña (same_password).
--   3. cerrar_otras_sesiones()                     → cierra los demás
--      celulares y olvida los dispositivos confiables, pero conserva la
--      sesión actual (a diferencia de RF-06).
--
-- El trigger de RF-06 (al_cambiar_contrasena) también limpia los bloqueos
-- de inicio de sesión cuando cambia el hash.
-- =====================================================================

create table public.intentos_cambio_contrasena (
  id            bigint generated always as identity primary key,
  usuario_id    uuid not null references auth.users (id) on delete cascade,
  intentado_en  timestamptz not null default now()
);

comment on table public.intentos_cambio_contrasena is
  'RF-24: fallos al confirmar la contraseña actual (límite de intentos).';

create index intentos_cambio_contrasena_usuario_idx
  on public.intentos_cambio_contrasena (usuario_id, intentado_en desc);

alter table public.intentos_cambio_contrasena enable row level security;
revoke all on public.intentos_cambio_contrasena from anon, authenticated;


create function public.verificar_contrasena_actual(p_contrasena text)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_usuario  uuid := auth.uid();
  v_hash     text;
  v_fallos   int;
begin
  if v_usuario is null then
    raise exception 'sesion_requerida' using errcode = '42501';
  end if;
  if p_contrasena is null or p_contrasena = '' then
    raise exception 'contrasena_requerida' using errcode = '22023';
  end if;

  select count(*) into v_fallos
    from public.intentos_cambio_contrasena
   where usuario_id = v_usuario
     and intentado_en > now() - interval '15 minutes';

  if v_fallos >= 5 then
    raise exception 'demasiados_intentos' using errcode = 'P0001',
      hint = 'Espera 15 minutos antes de intentarlo de nuevo.';
  end if;

  select u.encrypted_password into v_hash from auth.users u where u.id = v_usuario;

  if v_hash is not null and extensions.crypt(p_contrasena, v_hash) = v_hash then
    delete from public.intentos_cambio_contrasena where usuario_id = v_usuario;
    return true;
  end if;

  -- El fallo se guarda aunque la función devuelva false (no hay excepción
  -- que deshaga el insert).
  insert into public.intentos_cambio_contrasena (usuario_id) values (v_usuario);
  return false;
end;
$$;

comment on function public.verificar_contrasena_actual(text) is
  'RF-24: true si la contraseña es la actual. 5 fallos en 15 min → demasiados_intentos.';


-- Cierra las demás sesiones. El id de la sesión actual viaja en el JWT
-- (claim session_id) que GoTrue firma, así que no se puede falsear.
create function public.cerrar_otras_sesiones()
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_usuario  uuid := auth.uid();
  v_actual   uuid := nullif(auth.jwt() ->> 'session_id', '')::uuid;
  v_cerradas int;
begin
  if v_usuario is null then
    raise exception 'sesion_requerida' using errcode = '42501';
  end if;

  delete from auth.sessions s
   where s.user_id = v_usuario
     and (v_actual is null or s.id <> v_actual);
  get diagnostics v_cerradas = row_count;

  -- Los demás celulares tendrán que verificar el código de RF-05 otra vez
  delete from public.dispositivos_confiables where usuario_id = v_usuario;

  return v_cerradas;
end;
$$;

comment on function public.cerrar_otras_sesiones() is
  'RF-24: cierra las sesiones de otros dispositivos y conserva la actual (claim session_id).';

revoke execute on function public.verificar_contrasena_actual(text) from public, anon;
revoke execute on function public.cerrar_otras_sesiones()           from public, anon;
grant  execute on function public.verificar_contrasena_actual(text) to authenticated;
grant  execute on function public.cerrar_otras_sesiones()           to authenticated;
