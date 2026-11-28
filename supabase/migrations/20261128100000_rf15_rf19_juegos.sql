-- =====================================================================
-- RF-14 a RF-19: Juegos (Back)
-- Back: Julián Gómez
--
-- Qué crea:
--   1. juegos             → catálogo (los mismos id que JuegosRepositorio de
--                           la app). Sirve de llave foránea: una sesión no
--                           puede apuntar a un juego que no existe.
--   2. sesiones_juegos    → RF-15 CA-8: cada partida (ánimo antes/después,
--                           duración, si se completó) y en `detalle` las
--                           métricas propias de cada juego:
--                             RF-17 memoria     {parejas, intentos, nivel}
--                             RF-18 respiración {tecnica, ciclos}
--                             RF-19 tensión     {grupos_completados, total_grupos}
--   3. resumen_juegos()   → partidas, completadas, mejor marca y cambio de
--                           ánimo promedio por juego (cierre y catálogo).
--   4. jardin_plantas + jardin_estado() / adoptar_planta() / regar_planta()
--                         → RF-16: la planta vive en el servidor (antes
--                           solo en el celular) y las gotas se calculan con
--                           los registros de ánimo (RF-08), no en la app.
-- =====================================================================


-- ---------------------------------------------------------------------
-- 1. Catálogo de juegos (RF-14)
-- ---------------------------------------------------------------------
create table public.juegos (
  id        text primary key check (id ~ '^[a-z_]{3,40}$'),
  nombre    text not null,
  objetivo  text not null check (objetivo in
              ('relajarme', 'pensar_distinto', 'conocer_emociones', 'constancia')),
  activo    boolean not null default true
);

comment on table public.juegos is
  'RF-14: catálogo de juegos. Los id coinciden con JuegosRepositorio.catalogoBase de la app.';

alter table public.juegos enable row level security;
revoke all on public.juegos from anon, authenticated;
grant select on public.juegos to authenticated;

create policy "usuarios leen el catalogo de juegos" on public.juegos
  for select to authenticated using (true);

insert into public.juegos (id, nombre, objetivo) values
  ('jardin_emocional',      'Jardín emocional',      'constancia'),
  ('respiracion_sostenida', 'Respiración sostenida', 'relajarme'),
  ('memoria_emociones',     'Memoria de emociones',  'conocer_emociones'),
  ('tension_respiracion',   'Tensión y relajación',  'relajarme'),
  ('pensar_distinto',       'Pensar distinto',       'pensar_distinto');


-- ---------------------------------------------------------------------
-- 2. Validación del detalle de cada juego
-- ---------------------------------------------------------------------
-- immutable: se usa dentro de un CHECK. Un detalle vacío siempre es válido
-- (partida abandonada antes de jugar).
create function public.juegos_detalle_valido(p_juego text, p_detalle jsonb)
returns boolean
language sql
immutable
set search_path = ''
as $$
  select case
    when p_detalle is null or jsonb_typeof(p_detalle) <> 'object' then false
    when p_detalle = '{}'::jsonb then true

    -- RF-17: parejas encontradas, intentos (dos cartas = 1) y nivel
    when p_juego = 'memoria_emociones' then
          jsonb_typeof(p_detalle -> 'parejas')  = 'number'
      and jsonb_typeof(p_detalle -> 'intentos') = 'number'
      and (p_detalle ->> 'parejas')::int  between 0 and 12
      and (p_detalle ->> 'intentos')::int between 0 and 500
      and (p_detalle ->> 'intentos')::int >= (p_detalle ->> 'parejas')::int
      and coalesce(p_detalle ->> 'nivel', 'facil') in ('facil', 'medio', 'dificil')

    -- RF-18: técnica y ciclos completos
    when p_juego = 'respiracion_sostenida' then
          p_detalle ->> 'tecnica' in ('4-7-8', 'cuadrada', 'coherente')
      and jsonb_typeof(p_detalle -> 'ciclos') = 'number'
      and (p_detalle ->> 'ciclos')::int between 0 and 60

    -- RF-19: grupos musculares tensados y relajados
    when p_juego = 'tension_respiracion' then
          jsonb_typeof(p_detalle -> 'grupos_completados') = 'number'
      and jsonb_typeof(p_detalle -> 'total_grupos')       = 'number'
      and (p_detalle ->> 'total_grupos')::int between 1 and 16
      and (p_detalle ->> 'grupos_completados')::int
            between 0 and (p_detalle ->> 'total_grupos')::int

    -- Pensar distinto: situaciones respondidas y puntos (2 por situación)
    when p_juego = 'pensar_distinto' then
          jsonb_typeof(p_detalle -> 'rondas')   = 'number'
      and jsonb_typeof(p_detalle -> 'aciertos') = 'number'
      and (p_detalle ->> 'rondas')::int between 0 and 10
      and (p_detalle ->> 'aciertos')::int between 0 and (p_detalle ->> 'rondas')::int * 2

    -- Jardín: sin métricas propias (vive en jardin_plantas)
    else true
  end;
$$;

comment on function public.juegos_detalle_valido(text, jsonb) is
  'RF-17/18/19: valida las métricas de cada juego en sesiones_juegos.detalle.';


-- ---------------------------------------------------------------------
-- 3. Sesiones de juego (RF-15 CA-8)
-- ---------------------------------------------------------------------
-- Columnas con los mismos nombres que ya usa
-- JuegosRepositorio.registrarSesionJuego() en la app.
create table public.sesiones_juegos (
  id                 uuid primary key default gen_random_uuid(),
  usuario_id         uuid not null default auth.uid()
                       references auth.users (id) on delete cascade,
  juego_id           text not null references public.juegos (id),
  animo_inicial      smallint check (animo_inicial between 1 and 5),   -- CA-1 (opcional)
  animo_final        smallint check (animo_final   between 1 and 5),   -- CA-7 (opcional)
  duracion_segundos  int not null check (duracion_segundos between 0 and 10800),
  completado         boolean not null default false,
  detalle            jsonb not null default '{}'::jsonb,
  -- Hora del celular al terminar (puede llegar tarde si no había red)
  creado_en          timestamptz not null default now(),
  recibido_en        timestamptz not null default now(),

  constraint sesiones_juegos_detalle_valido
    check (public.juegos_detalle_valido(juego_id, detalle)),
  -- No se aceptan partidas "del futuro" (reloj del celular mal puesto)
  constraint sesiones_juegos_fecha_razonable
    check (creado_en <= recibido_en + interval '1 day')
);

comment on table public.sesiones_juegos is
  'RF-15 CA-8: cada partida de un juego. detalle = métricas de RF-17/18/19.';

create index sesiones_juegos_usuario_juego_idx
  on public.sesiones_juegos (usuario_id, juego_id, creado_en desc);

alter table public.sesiones_juegos enable row level security;

-- Solo leer y crear. Una partida no se edita ni se borra (historial).
-- id y recibido_en los pone el servidor. usuario_id se acepta porque la
-- app lo envía, pero la política exige que sea el de la sesión.
revoke all on public.sesiones_juegos from anon, authenticated;
grant select on public.sesiones_juegos to authenticated;
grant insert (usuario_id, juego_id, animo_inicial, animo_final, duracion_segundos,
              completado, detalle, creado_en)
  on public.sesiones_juegos to authenticated;

create policy "cada usuario ve sus sesiones de juego"
  on public.sesiones_juegos for select to authenticated
  using ((select auth.uid()) = usuario_id);

create policy "cada usuario registra sus sesiones de juego"
  on public.sesiones_juegos for insert to authenticated
  with check ((select auth.uid()) = usuario_id);


-- ---------------------------------------------------------------------
-- 4. RPC: resumen por juego
-- ---------------------------------------------------------------------
-- mejor_marca: memoria = menos intentos en una partida completa;
-- respiración = más ciclos; tensión = más grupos completados;
-- pensar distinto = más puntos.
create function public.resumen_juegos()
returns table (
  juego_id               text,
  partidas               bigint,
  completadas            bigint,
  ultima_vez             timestamptz,
  mejor_marca            int,
  cambio_animo_promedio  numeric
)
language plpgsql
security definer
set search_path = ''
stable
as $$
declare
  v_usuario uuid := auth.uid();
begin
  if v_usuario is null then
    raise exception 'sesion_requerida';
  end if;

  return query
    select
      s.juego_id,
      count(*),
      count(*) filter (where s.completado),
      max(s.creado_en),
      case s.juego_id
        when 'memoria_emociones' then
          min((s.detalle ->> 'intentos')::int)
            filter (where s.completado and s.detalle ? 'intentos')
        when 'respiracion_sostenida' then
          max((s.detalle ->> 'ciclos')::int) filter (where s.detalle ? 'ciclos')
        when 'tension_respiracion' then
          max((s.detalle ->> 'grupos_completados')::int)
            filter (where s.detalle ? 'grupos_completados')
        when 'pensar_distinto' then
          max((s.detalle ->> 'aciertos')::int) filter (where s.detalle ? 'aciertos')
      end,
      round(avg(s.animo_final - s.animo_inicial)
              filter (where s.animo_final is not null and s.animo_inicial is not null), 2)
    from public.sesiones_juegos s
    where s.usuario_id = v_usuario
    group by s.juego_id
    order by s.juego_id;
end;
$$;

comment on function public.resumen_juegos() is
  'RF-15/17/18/19: partidas, completadas, mejor marca y cambio de ánimo promedio por juego.';

revoke execute on function public.resumen_juegos() from public, anon;
grant  execute on function public.resumen_juegos() to authenticated;


-- ---------------------------------------------------------------------
-- 5. Jardín emocional (RF-16)
-- ---------------------------------------------------------------------
create table public.jardin_plantas (
  usuario_id     uuid primary key default auth.uid()
                   references auth.users (id) on delete cascade,
  nombre         text not null check (char_length(trim(nombre)) between 1 and 20),
  tipo           text not null check (tipo in ('girasol', 'cactus', 'arbol')),
  total_riegos   int  not null default 0 check (total_riegos >= 0),
  creado_en      timestamptz not null default now(),
  ultimo_acceso  timestamptz not null default now()
);

comment on table public.jardin_plantas is
  'RF-16: la planta del usuario (una por cuenta). Se escribe solo con las RPC del jardín.';

alter table public.jardin_plantas enable row level security;
revoke all on public.jardin_plantas from anon, authenticated;
grant select on public.jardin_plantas to authenticated;

create policy "cada usuario ve su planta"
  on public.jardin_plantas for select to authenticated
  using ((select auth.uid()) = usuario_id);


-- Racha: días seguidos con registro de ánimo que terminan hoy o ayer
-- (si hoy todavía no registra, la racha de ayer sigue viva).
create function public.racha_registros(p_usuario uuid, p_hoy date)
returns int
language sql
stable
security definer
set search_path = ''
as $$
  with dias as (
    select distinct r.fecha
    from public.registros_animo r
    where r.usuario_id = p_usuario and r.fecha <= p_hoy
  ),
  grupos as (
    select fecha, fecha - (row_number() over (order by fecha))::int as grupo
    from dias
  ),
  ultimo as (
    select grupo, max(fecha) as fin, count(*)::int as largo
    from grupos group by grupo
    order by fin desc limit 1
  )
  select coalesce((select largo from ultimo where fin >= p_hoy - 1), 0);
$$;

revoke execute on function public.racha_registros(uuid, date) from public, anon, authenticated;


-- Estado completo del jardín en una sola llamada (CA-1 a CA-5).
-- Gotas (CA-2): 1 de bienvenida + 1 por cada día con registro de ánimo
-- desde que adoptó la planta, menos los riegos ya hechos.
create function public.jardin_estado(p_hoy date default null)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_usuario   uuid := auth.uid();
  v_hoy       date := coalesce(p_hoy, (now() at time zone 'America/Bogota')::date);
  v_planta    public.jardin_plantas%rowtype;
  v_ausente   boolean := false;
  v_gotas     int := 0;
begin
  if v_usuario is null then
    raise exception 'sesion_requerida';
  end if;

  select * into v_planta from public.jardin_plantas where usuario_id = v_usuario;

  if found then
    -- CA-4: "Tu jardín te estaba esperando" si pasó más de un día
    v_ausente := v_planta.ultimo_acceso < now() - interval '24 hours';

    select greatest(0, 1 + count(*)::int - v_planta.total_riegos)
      into v_gotas
      from public.registros_animo r
     where r.usuario_id = v_usuario
       and r.fecha >= (v_planta.creado_en at time zone 'America/Bogota')::date;

    update public.jardin_plantas
       set ultimo_acceso = now()
     where usuario_id = v_usuario;
  end if;

  return jsonb_build_object(
    'planta', case when v_planta.usuario_id is null then null else jsonb_build_object(
                'nombre',        v_planta.nombre,
                'tipo',          v_planta.tipo,
                'total_riegos',  v_planta.total_riegos,
                'creado_en',     v_planta.creado_en,
                'ultimo_acceso', v_planta.ultimo_acceso) end,
    'gotas_disponibles', v_gotas,
    'racha',             public.racha_registros(v_usuario, v_hoy),
    'estaba_ausente',    v_ausente
  );
end;
$$;

comment on function public.jardin_estado(date) is
  'RF-16: planta, gotas disponibles, racha de registros y si estuvo ausente más de un día.';


create function public.adoptar_planta(p_nombre text, p_tipo text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_usuario uuid := auth.uid();
begin
  if v_usuario is null then
    raise exception 'sesion_requerida';
  end if;
  if p_nombre is null or char_length(trim(p_nombre)) not between 1 and 20 then
    raise exception 'nombre_invalido' using hint = 'Entre 1 y 20 caracteres.';
  end if;
  if p_tipo is null or p_tipo not in ('girasol', 'cactus', 'arbol') then
    raise exception 'tipo_invalido';
  end if;
  if exists (select 1 from public.jardin_plantas where usuario_id = v_usuario) then
    raise exception 'ya_tiene_planta';
  end if;

  insert into public.jardin_plantas (usuario_id, nombre, tipo)
  values (v_usuario, trim(p_nombre), p_tipo);

  return public.jardin_estado(null);
end;
$$;


-- CA-2: regar gasta una gota. Bloquea la fila para que dos toques rápidos
-- no gasten la misma gota dos veces.
create function public.regar_planta(p_hoy date default null)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_usuario uuid := auth.uid();
  v_planta  public.jardin_plantas%rowtype;
  v_gotas   int;
begin
  if v_usuario is null then
    raise exception 'sesion_requerida';
  end if;

  select * into v_planta
    from public.jardin_plantas
   where usuario_id = v_usuario
   for update;

  if not found then
    raise exception 'sin_planta';
  end if;

  select greatest(0, 1 + count(*)::int - v_planta.total_riegos)
    into v_gotas
    from public.registros_animo r
   where r.usuario_id = v_usuario
     and r.fecha >= (v_planta.creado_en at time zone 'America/Bogota')::date;

  if v_gotas < 1 then
    raise exception 'sin_gotas' using hint = 'Registra tu ánimo para ganar otra gota.';
  end if;

  update public.jardin_plantas
     set total_riegos = total_riegos + 1
   where usuario_id = v_usuario;

  return public.jardin_estado(p_hoy);
end;
$$;

revoke execute on function public.jardin_estado(date)        from public, anon;
revoke execute on function public.adoptar_planta(text, text) from public, anon;
revoke execute on function public.regar_planta(date)         from public, anon;
grant  execute on function public.jardin_estado(date)        to authenticated;
grant  execute on function public.adoptar_planta(text, text) to authenticated;
grant  execute on function public.regar_planta(date)         to authenticated;
