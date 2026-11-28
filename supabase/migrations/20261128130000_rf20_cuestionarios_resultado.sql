-- =====================================================================
-- RF-20: Responder cuestionarios + Avatar fase 6 (resultado y respaldo)
-- Back: Julián Gómez · Juliana Pérez
--
-- Las tablas ya existen (migración del motor, 20261108120000):
--   evaluaciones_iniciales → encuesta inicial, canal 'formulario' | 'voz'
--   encuestas_diarias      → encuesta diaria (RPC guardar_encuesta_diaria)
--   niveles_riesgo         → lo que calcula el motor
--
-- Esta migración agrega lo que necesita la pantalla de cuestionarios y la
-- de resultado, en una sola llamada:
--   estado_cuestionarios(p_hoy) → si ya hizo la inicial (y por qué canal),
--                                 la encuesta de hoy, el nivel actual y el
--                                 historial reciente.
--   recursos_por_nivel          → qué se le muestra según el nivel (fase 6;
--                                 decisión pendiente 3 del contrato).
-- =====================================================================

create table public.recursos_por_nivel (
  nivel         smallint primary key check (nivel between 1 and 5),
  titulo        text not null,
  mensaje       text not null,
  sugerir_cita  boolean not null default false,
  mostrar_lineas_ayuda boolean not null default false
);

comment on table public.recursos_por_nivel is
  'Fase 6 del avatar: mensaje y acciones que ve el usuario según su nivel de riesgo.';

alter table public.recursos_por_nivel enable row level security;
revoke all on public.recursos_por_nivel from anon, authenticated;
grant select on public.recursos_por_nivel to authenticated;
create policy "usuarios leen recursos" on public.recursos_por_nivel
  for select to authenticated using (true);

-- Textos provisionales: revisarlos con el psicólogo del equipo.
insert into public.recursos_por_nivel values
  (1, 'Vas muy bien',
      'Tus respuestas muestran un bienestar estable. Sigue con tus rutinas y tus registros diarios.',
      false, false),
  (2, 'Bienestar estable',
      'Hay pocas señales de riesgo. Los juegos de relajación y tus hábitos te ayudan a mantenerte así.',
      false, false),
  (3, 'Atención moderada',
      'Algunas áreas necesitan cuidado. Prueba los ejercicios de respiración y, si quieres, habla con un profesional.',
      true, false),
  (4, 'Te recomendamos apoyo',
      'Tus respuestas muestran un riesgo alto. Hablar con un psicólogo puede ayudarte mucho.',
      true, true),
  (5, 'Busca apoyo hoy',
      'Tus respuestas muestran un riesgo crítico. No tienes que pasar por esto solo: agenda una cita o llama a una línea de ayuda.',
      true, true);


create function public.estado_cuestionarios(p_hoy date default null)
returns jsonb
language plpgsql
security definer
set search_path = ''
stable
as $$
declare
  v_usuario uuid := auth.uid();
  v_hoy     date := coalesce(p_hoy, (now() at time zone 'America/Bogota')::date);
begin
  if v_usuario is null then
    raise exception 'sesion_requerida';
  end if;

  return jsonb_build_object(
    'evaluacion_inicial', (
      select jsonb_build_object('canal', e.canal, 'creado_en', e.creado_en)
      from public.evaluaciones_iniciales e
      where e.usuario_id = v_usuario
    ),
    'encuesta_hoy', (
      select to_jsonb(d) - 'usuario_id'
      from public.encuestas_diarias d
      where d.usuario_id = v_usuario and d.fecha = v_hoy
    ),
    'nivel_actual', (
      select jsonb_build_object(
               'nivel',        n.nivel,
               'etiqueta',     n.etiqueta,
               'origen',       n.origen,
               'calculado_en', n.calculado_en,
               'titulo',       r.titulo,
               'mensaje',      r.mensaje,
               'sugerir_cita', r.sugerir_cita,
               'mostrar_lineas_ayuda', r.mostrar_lineas_ayuda)
      from public.niveles_riesgo n
      join public.recursos_por_nivel r on r.nivel = n.nivel
      where n.usuario_id = v_usuario
      order by n.calculado_en desc, n.id desc
      limit 1
    ),
    -- La evaluación o la encuesta existe pero el motor aún no responde
    'calculando', exists (
      select 1 from public.evaluaciones_iniciales e
      where e.usuario_id = v_usuario
        and not exists (select 1 from public.niveles_riesgo n where n.evaluacion_id = e.id)
    ) or exists (
      select 1 from public.encuestas_diarias d
      where d.usuario_id = v_usuario and d.fecha = v_hoy
        and not exists (select 1 from public.niveles_riesgo n
                        where n.encuesta_id = d.id and n.calculado_en >= d.actualizado_en)
    ),
    'historial', coalesce((
      select jsonb_agg(jsonb_build_object(
               'nivel', h.nivel, 'etiqueta', h.etiqueta,
               'origen', h.origen, 'calculado_en', h.calculado_en)
             order by h.calculado_en desc)
      from (
        select n.nivel, n.etiqueta, n.origen, n.calculado_en
        from public.niveles_riesgo n
        where n.usuario_id = v_usuario
        order by n.calculado_en desc, n.id desc
        limit 30
      ) h
    ), '[]'::jsonb)
  );
end;
$$;

comment on function public.estado_cuestionarios(date) is
  'RF-20 / avatar fase 6: evaluación inicial, encuesta de hoy, nivel actual con sus recursos e historial.';

revoke execute on function public.estado_cuestionarios(date) from public, anon;
grant  execute on function public.estado_cuestionarios(date) to authenticated;
