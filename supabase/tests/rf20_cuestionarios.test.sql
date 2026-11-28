-- =====================================================================
-- Pruebas de RF-20 (cuestionarios) y avatar fases 6 y 7 (pgTAP)
--   Fase 6: estado_cuestionarios() y recursos por nivel.
--   Fase 7: concordancia voz ↔ formulario: las mismas respuestas dan el
--           mismo estado para el motor, sin importar el canal.
-- Ejecutar con: supabase test db
-- =====================================================================
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(16);

insert into auth.users (id, email, raw_user_meta_data) values
  ('11111111-1111-1111-1111-111111111111', 'voz@prueba.co',
   '{"nombre_completo":"Ana Voz","nickname":"anavoz","fecha_nacimiento":"1999-03-10",
     "acepta_datos_sensibles":true,"version_politica":"1.0"}'),
  ('22222222-2222-2222-2222-222222222222', 'form@prueba.co',
   '{"nombre_completo":"Beto Form","nickname":"betoform","fecha_nacimiento":"1999-03-10",
     "acepta_datos_sensibles":true,"version_politica":"1.0"}');

select has_function('public', 'estado_cuestionarios', array['date'], 'existe estado_cuestionarios(date)');
select is((select count(*)::int from public.recursos_por_nivel), 5, 'hay recursos para los 5 niveles');

-- ---------------------------------------------------------------------
-- Antes de responder
-- ---------------------------------------------------------------------
set local role authenticated;
set local request.jwt.claims to '{"sub":"22222222-2222-2222-2222-222222222222","role":"authenticated"}';

select is(public.estado_cuestionarios() -> 'evaluacion_inicial', 'null'::jsonb,
  'sin evaluación inicial todavía');
select is((public.estado_cuestionarios() ->> 'calculando')::boolean, false, 'nada por calcular');
select is(jsonb_array_length(public.estado_cuestionarios() -> 'historial'), 0, 'historial vacío');

-- ---------------------------------------------------------------------
-- Formulario clásico (canal = formulario) y avatar (canal = voz)
-- con exactamente las mismas respuestas
-- ---------------------------------------------------------------------
select lives_ok($$
  insert into public.evaluaciones_iniciales (canal, genero, estado_relacion, situacion_trabajo,
    hr_sueno, hr_trabajo, hr_pantalla, hr_act_fis, estres_laboral, estres_academico, estres_financ,
    satisfaccion_laboral, cambio_emocional, uso_sustancias, diagnostico_previo, historial_panico,
    historial_familiar, dificultad_concentra, tratamiento_previo, apoyo_percibido)
  values ('formulario', 'masculino', 'soltero', 'estudiante', 6.5, 40, 5, 2.5, 6, 8, 5, 6, 4,
          false, false, true, false, 'ocasional', 'ninguno', 'moderado') $$,
  'RF-20: el formulario clásico guarda la evaluación inicial');

set local request.jwt.claims to '{"sub":"11111111-1111-1111-1111-111111111111","role":"authenticated"}';
select lives_ok($$
  insert into public.evaluaciones_iniciales (canal, genero, estado_relacion, situacion_trabajo,
    hr_sueno, hr_trabajo, hr_pantalla, hr_act_fis, estres_laboral, estres_academico, estres_financ,
    satisfaccion_laboral, cambio_emocional, uso_sustancias, diagnostico_previo, historial_panico,
    historial_familiar, dificultad_concentra, tratamiento_previo, apoyo_percibido)
  values ('voz', 'masculino', 'soltero', 'estudiante', 6.5, 40, 5, 2.5, 6, 8, 5, 6, 4,
          false, false, true, false, 'ocasional', 'ninguno', 'moderado') $$,
  'el avatar guarda la misma evaluación por voz');

select throws_ok($$
  insert into public.evaluaciones_iniciales (canal, genero, estado_relacion, situacion_trabajo,
    hr_sueno, hr_trabajo, hr_pantalla, hr_act_fis, estres_laboral, estres_academico, estres_financ,
    satisfaccion_laboral, cambio_emocional, uso_sustancias, diagnostico_previo, historial_panico,
    historial_familiar, dificultad_concentra, tratamiento_previo, apoyo_percibido)
  values ('formulario', 'masculino', 'soltero', 'estudiante', 6.5, 40, 5, 2.5, 6, 8, 5, 6, 4,
          false, false, true, false, 'ocasional', 'ninguno', 'moderado') $$,
  '23505', null, 'una sola evaluación inicial: si ya habló con el avatar, no repite el formulario');

select is(public.estado_cuestionarios() -> 'evaluacion_inicial' ->> 'canal', 'voz',
  'informa por qué canal respondió');
select is((public.estado_cuestionarios() ->> 'calculando')::boolean, true,
  'mientras el motor no responde, queda "calculando"');

-- Fase 7: concordancia
reset role;
select is(
  motor.estado_consolidado('11111111-1111-1111-1111-111111111111') - '_fecha',
  motor.estado_consolidado('22222222-2222-2222-2222-222222222222') - '_fecha',
  'fase 7: voz y formulario producen el mismo estado consolidado para el motor');

-- El motor responde (lo que hace motor_supabase)
select motor.registrar_resultado('evaluacion_inicial',
  (select id from public.evaluaciones_iniciales where usuario_id = '11111111-1111-1111-1111-111111111111'),
  4, 0.71, '{}'::jsonb, 'agente-prueba', '{}'::jsonb) is not null as registrado;

set local role authenticated;
set local request.jwt.claims to '{"sub":"11111111-1111-1111-1111-111111111111","role":"authenticated"}';

select is((public.estado_cuestionarios() -> 'nivel_actual' ->> 'nivel')::int, 4,
  'fase 6: muestra el nivel calculado');
select is((public.estado_cuestionarios() -> 'nivel_actual' ->> 'sugerir_cita')::boolean, true,
  'fase 6: con nivel alto sugiere agendar cita (RF-21)');
select is((public.estado_cuestionarios() -> 'nivel_actual' ->> 'mostrar_lineas_ayuda')::boolean, true,
  'fase 6: con nivel alto muestra las líneas de ayuda');
select is((public.estado_cuestionarios() ->> 'calculando')::boolean, false,
  'ya no está calculando');

-- Encuesta diaria del día (RF-20)
select is(
  (public.guardar_encuesta_diaria(gen_random_uuid(), (now() at time zone 'America/Bogota')::date,
     7, 8, 4, 1, 5, 6, 3, true, true) ->> 'canal'),
  'formulario', 'RF-20: guarda la encuesta diaria');

reset role;
select * from finish();
rollback;
