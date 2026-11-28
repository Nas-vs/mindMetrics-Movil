-- =====================================================================
-- RF-11 (ampliación): calendario interactivo — notas y cosas importantes
-- Back: Julián Gómez
--
-- El calendario ya muestra el ánimo (RF-08) y las actividades (RF-12).
-- Ahora cada día puede tener además:
--   - notas      (tipo = 'nota'):       lo que el usuario quiera escribir del día.
--   - importante (tipo = 'importante'): fechas para no olvidar (examen,
--                                       cumpleaños, cita…); se resaltan en el mes.
--
-- RPC notas_mes(p_anio, p_mes) → cuántas notas e importantes tiene cada día
-- (para pintar los marcadores sin traer los textos).
-- RF-25 (eliminar cuenta) las borra en cascada con auth.users.
-- =====================================================================

create table public.notas_calendario (
  id              uuid primary key default gen_random_uuid(),
  usuario_id      uuid not null default auth.uid()
                    references auth.users (id) on delete cascade,
  fecha           date not null,
  tipo            text not null default 'nota' check (tipo in ('nota', 'importante')),
  texto           text not null check (char_length(trim(texto)) between 1 and 500),
  creado_en       timestamptz not null default now(),
  actualizado_en  timestamptz not null default now()
);

comment on table public.notas_calendario is
  'RF-11: notas y cosas importantes que el usuario agrega a un día del calendario.';

create index notas_calendario_usuario_fecha_idx
  on public.notas_calendario (usuario_id, fecha);

-- Máximo 20 por día: evita abusos sin limitar el uso normal
create function public.notas_calendario_limite()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if (select count(*) from public.notas_calendario
      where usuario_id = new.usuario_id and fecha = new.fecha) >= 20 then
    raise exception 'limite_notas_dia' using errcode = 'P0001';
  end if;
  return new;
end;
$$;

create trigger notas_calendario_antes_de_insertar
  before insert on public.notas_calendario
  for each row execute function public.notas_calendario_limite();

create function public.notas_calendario_tocar()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.actualizado_en := now();
  new.usuario_id := old.usuario_id; -- no se cambia de dueño
  return new;
end;
$$;

create trigger notas_calendario_antes_de_actualizar
  before update on public.notas_calendario
  for each row execute function public.notas_calendario_tocar();

revoke execute on function public.notas_calendario_limite() from public, anon, authenticated;
revoke execute on function public.notas_calendario_tocar()  from public, anon, authenticated;

alter table public.notas_calendario enable row level security;
revoke all on public.notas_calendario from anon, authenticated;
grant select, delete on public.notas_calendario to authenticated;
grant insert (id, fecha, tipo, texto) on public.notas_calendario to authenticated;
grant update (fecha, tipo, texto)     on public.notas_calendario to authenticated;

create policy "cada usuario gestiona sus notas" on public.notas_calendario
  for all to authenticated
  using ((select auth.uid()) = usuario_id)
  with check ((select auth.uid()) = usuario_id);


create function public.notas_mes(p_anio int, p_mes int)
returns table (fecha date, notas int, importantes int)
language plpgsql
security definer
set search_path = ''
stable
as $$
declare
  v_inicio date;
begin
  if auth.uid() is null then
    raise exception 'sesion_requerida';
  end if;
  if p_mes is null or p_mes not between 1 and 12 or p_anio is null or p_anio not between 2000 and 2100 then
    raise exception 'mes_invalido';
  end if;
  v_inicio := make_date(p_anio, p_mes, 1);

  return query
    select n.fecha,
           (count(*) filter (where n.tipo = 'nota'))::int,
           (count(*) filter (where n.tipo = 'importante'))::int
    from public.notas_calendario n
    where n.usuario_id = auth.uid()
      and n.fecha >= v_inicio
      and n.fecha < (v_inicio + interval '1 month')::date
    group by n.fecha
    order by n.fecha;
end;
$$;

comment on function public.notas_mes(int, int) is
  'RF-11: cuántas notas y cosas importantes tiene cada día del mes (marcadores del calendario).';

revoke execute on function public.notas_mes(int, int) from public, anon;
grant  execute on function public.notas_mes(int, int) to authenticated;
