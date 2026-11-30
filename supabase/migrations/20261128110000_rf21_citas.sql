-- =====================================================================
-- RF-21: Agendar cita con psicólogo (Back)
-- Back: Julián Gómez
--
-- Qué crea:
--   1. psicologos            → profesionales que atienden (solo lectura).
--   2. psicologo_horarios    → franjas semanales de atención.
--   3. citas                 → las citas del usuario. Los estados
--                              'pendiente' | 'confirmada' | 'cancelada' |
--                              'completada' son los que ya usa RF-25 al
--                              desactivar la cuenta.
--   4. RPC horarios_disponibles() → cupos libres de los próximos días.
--   5. RPC agendar_cita()          → reserva un cupo (sin doble reserva).
--   6. RPC cancelar_cita()         → cancela hasta 2 horas antes.
--   7. RPC mis_citas()             → próximas e historial, con el psicólogo.
--
-- Las horas se manejan en la zona de Colombia (America/Bogota) y se
-- guardan como timestamptz.
-- =====================================================================


-- ---------------------------------------------------------------------
-- 1. Psicólogos y horarios
-- ---------------------------------------------------------------------
create table public.psicologos (
  id            uuid primary key default gen_random_uuid(),
  nombre        text not null check (char_length(nombre) between 3 and 80),
  especialidad  text not null,
  descripcion   text check (char_length(descripcion) <= 300),
  modalidades   text[] not null default array['virtual']
                  check (modalidades <@ array['presencial', 'virtual']
                         and cardinality(modalidades) >= 1),
  activo        boolean not null default true
);

comment on table public.psicologos is 'RF-21: profesionales con los que el usuario puede agendar.';

create table public.psicologo_horarios (
  psicologo_id   uuid not null references public.psicologos (id) on delete cascade,
  dia_semana     smallint not null check (dia_semana between 1 and 7), -- 1 = lunes (ISO)
  hora_inicio    time not null,
  hora_fin       time not null,
  duracion_min   smallint not null default 50 check (duracion_min between 15 and 120),
  primary key (psicologo_id, dia_semana, hora_inicio),
  check (hora_fin > hora_inicio)
);

comment on table public.psicologo_horarios is
  'RF-21: franjas semanales de atención; se parten en cupos de duracion_min.';

alter table public.psicologos         enable row level security;
alter table public.psicologo_horarios enable row level security;
revoke all on public.psicologos, public.psicologo_horarios from anon, authenticated;
grant select on public.psicologos, public.psicologo_horarios to authenticated;

create policy "usuarios ven psicologos activos" on public.psicologos
  for select to authenticated using (activo);
create policy "usuarios ven horarios" on public.psicologo_horarios
  for select to authenticated using (true);

-- Profesionales de ejemplo (ficticios). Producción: reemplazar por los reales.
insert into public.psicologos (id, nombre, especialidad, descripcion, modalidades) values
  ('c1000000-0000-4000-8000-000000000001', 'Ps. Laura Méndez', 'Psicología clínica',
   'Ansiedad, estrés académico y manejo de emociones.', array['virtual', 'presencial']),
  ('c1000000-0000-4000-8000-000000000002', 'Ps. Andrés Rivas', 'Terapia cognitivo-conductual',
   'Estado de ánimo, hábitos de sueño y autoestima.', array['virtual']);

insert into public.psicologo_horarios (psicologo_id, dia_semana, hora_inicio, hora_fin) values
  ('c1000000-0000-4000-8000-000000000001', 1, '08:00', '12:00'),
  ('c1000000-0000-4000-8000-000000000001', 3, '14:00', '18:00'),
  ('c1000000-0000-4000-8000-000000000001', 5, '08:00', '12:00'),
  ('c1000000-0000-4000-8000-000000000002', 2, '09:00', '13:00'),
  ('c1000000-0000-4000-8000-000000000002', 4, '15:00', '19:00'),
  ('c1000000-0000-4000-8000-000000000002', 6, '08:00', '11:00');


-- ---------------------------------------------------------------------
-- 2. Citas
-- ---------------------------------------------------------------------
create table public.citas (
  id             uuid primary key default gen_random_uuid(),
  usuario_id     uuid not null default auth.uid()
                   references auth.users (id) on delete cascade,
  psicologo_id   uuid not null references public.psicologos (id),
  inicio         timestamptz not null,
  fin            timestamptz not null,
  modalidad      text not null check (modalidad in ('presencial', 'virtual')),
  motivo         text check (char_length(motivo) <= 300),
  estado         text not null default 'pendiente'
                   check (estado in ('pendiente', 'confirmada', 'cancelada', 'completada')),
  creado_en      timestamptz not null default now(),
  cancelado_en   timestamptz,
  check (fin > inicio)
);

comment on table public.citas is
  'RF-21: citas con psicólogo. Solo se escriben con las RPC agendar_cita y cancelar_cita.';

-- Sin doble reserva: un cupo activo por psicólogo y hora, y el usuario no
-- puede tener dos citas activas a la misma hora.
create unique index citas_cupo_unico
  on public.citas (psicologo_id, inicio)
  where estado in ('pendiente', 'confirmada');
create unique index citas_usuario_hora_unica
  on public.citas (usuario_id, inicio)
  where estado in ('pendiente', 'confirmada');
create index citas_usuario_inicio_idx on public.citas (usuario_id, inicio desc);

-- cancelado_en lo pone el servidor, también cuando RF-25 cancela las citas
-- al desactivar la cuenta (ese UPDATE solo cambia el estado).
create function public.citas_marcar_cancelacion()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.estado = 'cancelada' and old.estado <> 'cancelada' then
    new.cancelado_en := now();
  elsif new.estado <> 'cancelada' then
    new.cancelado_en := null;
  end if;
  return new;
end;
$$;

create trigger citas_antes_de_actualizar
  before update of estado on public.citas
  for each row execute function public.citas_marcar_cancelacion();

revoke execute on function public.citas_marcar_cancelacion() from public, anon, authenticated;

alter table public.citas enable row level security;
revoke all on public.citas from anon, authenticated;
grant select on public.citas to authenticated;

create policy "cada usuario ve sus citas" on public.citas
  for select to authenticated using ((select auth.uid()) = usuario_id);


-- ---------------------------------------------------------------------
-- 3. RPC: cupos libres
-- ---------------------------------------------------------------------
-- Genera los cupos de los próximos p_dias días (máx. 30) y quita los que ya
-- están reservados y los que empiezan en menos de 2 horas.
create function public.horarios_disponibles(
  p_psicologo  uuid,
  p_desde      date default null,
  p_dias       int  default 14
)
returns table (inicio timestamptz, fin timestamptz)
language plpgsql
security definer
set search_path = ''
stable
as $$
declare
  v_desde date := coalesce(p_desde, (now() at time zone 'America/Bogota')::date);
begin
  if auth.uid() is null then
    raise exception 'sesion_requerida';
  end if;
  if p_dias is null or p_dias not between 1 and 30 then
    raise exception 'rango_invalido' using hint = 'Entre 1 y 30 días.';
  end if;
  if not exists (select 1 from public.psicologos p where p.id = p_psicologo and p.activo) then
    raise exception 'psicologo_invalido';
  end if;

  return query
    with dias as (
      select d::date as dia
      from generate_series(v_desde, v_desde + (p_dias - 1), interval '1 day') d
    ),
    cupos as (
      select ((dia + h.hora_inicio + make_interval(mins => n * h.duracion_min))
                at time zone 'America/Bogota') as ini,
             ((dia + h.hora_inicio + make_interval(mins => (n + 1) * h.duracion_min))
                at time zone 'America/Bogota') as fn,
             h.hora_fin, dia, h.hora_inicio, h.duracion_min, n
      from dias
      join public.psicologo_horarios h
        on h.psicologo_id = p_psicologo
       and h.dia_semana = extract(isodow from dias.dia)
      cross join lateral generate_series(
        0,
        floor(extract(epoch from (h.hora_fin - h.hora_inicio)) / 60 / h.duracion_min)::int - 1
      ) n
    )
    select c.ini, c.fn
    from cupos c
    where c.ini >= now() + interval '2 hours'
      and not exists (
        select 1 from public.citas ci
        where ci.psicologo_id = p_psicologo
          and ci.inicio = c.ini
          and ci.estado in ('pendiente', 'confirmada')
      )
    order by c.ini;
end;
$$;

comment on function public.horarios_disponibles(uuid, date, int) is
  'RF-21: cupos libres de un psicólogo desde p_desde durante p_dias días (máx. 30).';


-- ---------------------------------------------------------------------
-- 4. RPC: agendar
-- ---------------------------------------------------------------------
create function public.agendar_cita(
  p_psicologo  uuid,
  p_inicio     timestamptz,
  p_modalidad  text,
  p_motivo     text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_usuario  uuid := auth.uid();
  v_fin      timestamptz;
  v_cita     public.citas%rowtype;
  v_local    timestamp;
  v_horario  public.psicologo_horarios%rowtype;
begin
  if v_usuario is null then
    raise exception 'sesion_requerida';
  end if;
  if p_psicologo is null or p_inicio is null or p_modalidad is null then
    raise exception 'datos_incompletos';
  end if;
  if p_motivo is not null and char_length(p_motivo) > 300 then
    raise exception 'motivo_muy_largo';
  end if;
  if p_inicio < now() + interval '2 hours' then
    raise exception 'muy_pronto' using hint = 'Agenda con al menos 2 horas de anticipación.';
  end if;
  if p_inicio > now() + interval '60 days' then
    raise exception 'muy_lejos';
  end if;
  if not exists (
    select 1 from public.psicologos p
    where p.id = p_psicologo and p.activo and p_modalidad = any (p.modalidades)
  ) then
    raise exception 'modalidad_no_disponible';
  end if;

  -- El inicio debe caer exactamente en un cupo de su horario
  v_local := p_inicio at time zone 'America/Bogota';
  select * into v_horario
  from public.psicologo_horarios h
  where h.psicologo_id = p_psicologo
    and h.dia_semana = extract(isodow from v_local)
    and v_local::time >= h.hora_inicio
    and v_local::time + make_interval(mins => h.duracion_min) <= h.hora_fin
    and (extract(epoch from (v_local::time - h.hora_inicio)) / 60)::int % h.duracion_min = 0
    and extract(second from v_local) = 0;

  if not found then
    raise exception 'fuera_de_horario';
  end if;

  -- Máximo 2 citas activas a futuro por usuario
  if (select count(*) from public.citas c
      where c.usuario_id = v_usuario and c.estado in ('pendiente', 'confirmada')
        and c.inicio > now()) >= 2 then
    raise exception 'limite_citas' using hint = 'Tienes 2 citas activas.';
  end if;

  v_fin := p_inicio + make_interval(mins => v_horario.duracion_min);

  begin
    insert into public.citas (usuario_id, psicologo_id, inicio, fin, modalidad, motivo)
    values (v_usuario, p_psicologo, p_inicio, v_fin, p_modalidad, nullif(trim(p_motivo), ''))
    returning * into v_cita;
  exception when unique_violation then
    raise exception 'cupo_ocupado' using errcode = 'P0001';
  end;

  return to_jsonb(v_cita) - 'usuario_id';
end;
$$;

comment on function public.agendar_cita(uuid, timestamptz, text, text) is
  'RF-21: reserva un cupo libre. Errores: muy_pronto, fuera_de_horario, cupo_ocupado, limite_citas.';


-- ---------------------------------------------------------------------
-- 5. RPC: cancelar
-- ---------------------------------------------------------------------
create function public.cancelar_cita(p_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_cita public.citas%rowtype;
begin
  if auth.uid() is null then
    raise exception 'sesion_requerida';
  end if;

  select * into v_cita from public.citas
   where id = p_id and usuario_id = auth.uid()
   for update;

  if not found then
    raise exception 'cita_no_encontrada';
  end if;
  if v_cita.estado not in ('pendiente', 'confirmada') then
    raise exception 'cita_no_cancelable';
  end if;
  if v_cita.inicio < now() + interval '2 hours' then
    raise exception 'muy_tarde_para_cancelar';
  end if;

  update public.citas
     set estado = 'cancelada'
   where id = p_id
  returning * into v_cita;

  return to_jsonb(v_cita) - 'usuario_id';
end;
$$;


-- ---------------------------------------------------------------------
-- 6. RPC: mis citas (con el nombre del psicólogo)
-- ---------------------------------------------------------------------
create function public.mis_citas()
returns jsonb
language plpgsql
security definer
set search_path = ''
stable
as $$
begin
  if auth.uid() is null then
    raise exception 'sesion_requerida';
  end if;

  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'id',           c.id,
             'psicologo_id', c.psicologo_id,
             'psicologo',    p.nombre,
             'especialidad', p.especialidad,
             'inicio',       c.inicio,
             'fin',          c.fin,
             'modalidad',    c.modalidad,
             'motivo',       c.motivo,
             'estado',       c.estado,
             'cancelable',   c.estado in ('pendiente', 'confirmada')
                             and c.inicio >= now() + interval '2 hours'
           ) order by (c.inicio < now()), c.inicio)
    from public.citas c
    join public.psicologos p on p.id = c.psicologo_id
    where c.usuario_id = auth.uid()
  ), '[]'::jsonb);
end;
$$;

revoke execute on function public.horarios_disponibles(uuid, date, int)          from public, anon;
revoke execute on function public.agendar_cita(uuid, timestamptz, text, text)    from public, anon;
revoke execute on function public.cancelar_cita(uuid)                            from public, anon;
revoke execute on function public.mis_citas()                                    from public, anon;
grant  execute on function public.horarios_disponibles(uuid, date, int)          to authenticated;
grant  execute on function public.agendar_cita(uuid, timestamptz, text, text)    to authenticated;
grant  execute on function public.cancelar_cita(uuid)                            to authenticated;
grant  execute on function public.mis_citas()                                    to authenticated;
