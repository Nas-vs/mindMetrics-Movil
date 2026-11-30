-- =====================================================================
-- Pruebas de RF-14 a RF-19: juegos, sesiones y jardín (pgTAP)
-- Ejecutar con: supabase test db
-- =====================================================================
begin;
create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(38);

insert into auth.users (id, email, raw_user_meta_data) values
  ('11111111-1111-1111-1111-111111111111', 'ana@prueba.co',
   '{"nombre_completo":"Ana Prueba","nickname":"ana","fecha_nacimiento":"1995-05-05",
     "acepta_datos_sensibles":true,"version_politica":"1.0"}'),
  ('22222222-2222-2222-2222-222222222222', 'beto@prueba.co',
   '{"nombre_completo":"Beto Prueba","nickname":"beto","fecha_nacimiento":"1995-05-05",
     "acepta_datos_sensibles":true,"version_politica":"1.0"}');

-- ---------------------------------------------------------------------
-- Estructura
-- ---------------------------------------------------------------------
select has_table('public', 'juegos', 'existe el catálogo de juegos');
select has_table('public', 'sesiones_juegos', 'existe sesiones_juegos (la usa la app)');
select is((select count(*)::int from public.juegos), 5, 'el catálogo trae los 5 juegos de la app');
select col_default_is('public', 'sesiones_juegos', 'usuario_id', 'auth.uid()',
  'usuario_id toma por defecto el usuario de la sesión');
select ok((select relrowsecurity from pg_class where oid = 'public.sesiones_juegos'::regclass),
  'sesiones_juegos tiene RLS');

-- ---------------------------------------------------------------------
-- RF-15 CA-8: registrar sesión (mismo insert que hace la app)
-- ---------------------------------------------------------------------
set local role authenticated;
set local request.jwt.claims to '{"sub":"11111111-1111-1111-1111-111111111111","role":"authenticated"}';

select lives_ok(
  $$ insert into public.sesiones_juegos
       (usuario_id, juego_id, animo_inicial, animo_final, duracion_segundos, completado, creado_en)
     values ('11111111-1111-1111-1111-111111111111', 'pensar_distinto', 2, 4, 180, true, now()) $$,
  'acepta el insert que ya envía JuegosRepositorio');

select lives_ok(
  $$ insert into public.sesiones_juegos (juego_id, duracion_segundos, completado)
     values ('pensar_distinto', 30, false) $$,
  'acepta una sesión sin ánimo (CA-1 y CA-7 son opcionales)');

select throws_ok(
  $$ insert into public.sesiones_juegos (usuario_id, juego_id, duracion_segundos)
     values ('22222222-2222-2222-2222-222222222222', 'pensar_distinto', 10) $$,
  '42501', null, 'no puede registrar sesiones a nombre de otro usuario');

select throws_ok(
  $$ insert into public.sesiones_juegos (juego_id, duracion_segundos) values ('no_existe', 10) $$,
  '23503', null, 'el juego debe existir en el catálogo');

select throws_ok(
  $$ insert into public.sesiones_juegos (juego_id, animo_inicial, duracion_segundos)
     values ('pensar_distinto', 6, 10) $$,
  '23514', null, 'el ánimo va de 1 a 5');

select throws_ok(
  $$ insert into public.sesiones_juegos (juego_id, duracion_segundos) values ('pensar_distinto', -1) $$,
  '23514', null, 'la duración no puede ser negativa');

select throws_ok(
  $$ insert into public.sesiones_juegos (juego_id, duracion_segundos, recibido_en)
     values ('pensar_distinto', 10, '2000-01-01') $$,
  '42501', null, 'recibido_en lo pone el servidor');

select throws_ok(
  $$ update public.sesiones_juegos set completado = true $$,
  '42501', null, 'una partida no se edita');

-- ---------------------------------------------------------------------
-- RF-17: memoria de emociones
-- ---------------------------------------------------------------------
select lives_ok(
  $$ insert into public.sesiones_juegos (juego_id, duracion_segundos, completado, detalle)
     values ('memoria_emociones', 95, true, '{"parejas":6,"intentos":9,"nivel":"facil"}'),
            ('memoria_emociones', 80, true, '{"parejas":6,"intentos":7,"nivel":"facil"}'),
            ('memoria_emociones', 20, false, '{"parejas":2,"intentos":3,"nivel":"facil"}') $$,
  'RF-17: guarda parejas, intentos y nivel');

select throws_ok(
  $$ insert into public.sesiones_juegos (juego_id, duracion_segundos, detalle)
     values ('memoria_emociones', 10, '{"parejas":6,"intentos":3}') $$,
  '23514', null, 'RF-17: no puede haber menos intentos que parejas');

select throws_ok(
  $$ insert into public.sesiones_juegos (juego_id, duracion_segundos, detalle)
     values ('memoria_emociones', 10, '{"parejas":"seis","intentos":8}') $$,
  '23514', null, 'RF-17: las métricas deben ser números');

-- ---------------------------------------------------------------------
-- RF-18: respiración sostenida
-- ---------------------------------------------------------------------
select lives_ok(
  $$ insert into public.sesiones_juegos (juego_id, animo_inicial, animo_final, duracion_segundos, completado, detalle)
     values ('respiracion_sostenida', 2, 3, 240, true, '{"tecnica":"4-7-8","ciclos":4}') $$,
  'RF-18: guarda técnica y ciclos');

select throws_ok(
  $$ insert into public.sesiones_juegos (juego_id, duracion_segundos, detalle)
     values ('respiracion_sostenida', 10, '{"tecnica":"rapida","ciclos":4}') $$,
  '23514', null, 'RF-18: solo técnicas conocidas');

-- ---------------------------------------------------------------------
-- RF-19: tensión y relajación
-- ---------------------------------------------------------------------
select lives_ok(
  $$ insert into public.sesiones_juegos (juego_id, duracion_segundos, completado, detalle)
     values ('tension_respiracion', 400, true, '{"grupos_completados":7,"total_grupos":7}') $$,
  'RF-19: guarda grupos musculares completados');

select throws_ok(
  $$ insert into public.sesiones_juegos (juego_id, duracion_segundos, detalle)
     values ('tension_respiracion', 10, '{"grupos_completados":8,"total_grupos":7}') $$,
  '23514', null, 'RF-19: no puede completar más grupos de los que tiene la rutina');

-- ---------------------------------------------------------------------
-- Pensar distinto
-- ---------------------------------------------------------------------
select lives_ok(
  $$ insert into public.sesiones_juegos (juego_id, duracion_segundos, completado, detalle)
     values ('pensar_distinto', 200, true, '{"rondas":5,"aciertos":8}') $$,
  'pensar distinto: guarda situaciones y puntos');

select throws_ok(
  $$ insert into public.sesiones_juegos (juego_id, duracion_segundos, detalle)
     values ('pensar_distinto', 10, '{"rondas":2,"aciertos":5}') $$,
  '23514', null, 'pensar distinto: máximo 2 puntos por situación');

-- ---------------------------------------------------------------------
-- Resumen por juego
-- ---------------------------------------------------------------------
select is(
  (select mejor_marca from public.resumen_juegos() where juego_id = 'memoria_emociones'),
  7, 'memoria: la mejor marca es la partida completa con menos intentos');

select is(
  (select partidas::int from public.resumen_juegos() where juego_id = 'memoria_emociones'),
  3, 'memoria: cuenta todas las partidas');

select is(
  (select cambio_animo_promedio from public.resumen_juegos() where juego_id = 'pensar_distinto'),
  2.00, 'calcula el cambio de ánimo promedio (de 2 a 4)');

-- Aislamiento: Beto no ve las partidas de Ana
set local request.jwt.claims to '{"sub":"22222222-2222-2222-2222-222222222222","role":"authenticated"}';
select is((select count(*)::int from public.sesiones_juegos), 0, 'cada usuario ve solo sus partidas');
select is((select count(*)::int from public.resumen_juegos()), 0, 'el resumen también es solo del usuario');

-- ---------------------------------------------------------------------
-- RF-16: jardín emocional
-- ---------------------------------------------------------------------
set local request.jwt.claims to '{"sub":"11111111-1111-1111-1111-111111111111","role":"authenticated"}';

select ok(public.jardin_estado('2026-11-28') -> 'planta' = 'null'::jsonb,
  'CA-1: sin planta, el estado lo indica para mostrar la adopción');

select throws_ok($$ select public.regar_planta() $$, 'sin_planta', 'no se riega sin planta');

select throws_ok($$ select public.adoptar_planta('', 'girasol') $$, 'nombre_invalido',
  'CA-1: la planta necesita nombre');

select is(public.adoptar_planta('Sol', 'girasol') -> 'planta' ->> 'nombre', 'Sol',
  'CA-1: adopta y nombra la planta');

select throws_ok($$ select public.adoptar_planta('Otra', 'cactus') $$, 'ya_tiene_planta',
  'una sola planta por cuenta');

select is((public.jardin_estado() ->> 'gotas_disponibles')::int, 1,
  'CA-2: empieza con 1 gota de bienvenida');

select is((public.regar_planta() -> 'planta' ->> 'total_riegos')::int, 1, 'CA-2: regar suma un riego');

select throws_ok($$ select public.regar_planta() $$, 'sin_gotas', 'CA-2: sin gotas no se puede regar');

-- Registrar el ánimo de hoy da una gota y cuenta para la racha (CA-5)
reset role;
insert into public.registros_animo (id, usuario_id, fecha, nivel, actualizado_en_cliente) values
  (gen_random_uuid(), '11111111-1111-1111-1111-111111111111', (now() at time zone 'America/Bogota')::date, 4, now()),
  (gen_random_uuid(), '11111111-1111-1111-1111-111111111111', (now() at time zone 'America/Bogota')::date - 1, 3, now()),
  (gen_random_uuid(), '11111111-1111-1111-1111-111111111111', (now() at time zone 'America/Bogota')::date - 3, 3, now());
set local role authenticated;
set local request.jwt.claims to '{"sub":"11111111-1111-1111-1111-111111111111","role":"authenticated"}';

select is((public.jardin_estado() ->> 'gotas_disponibles')::int, 1,
  'CA-2: el registro de ánimo de hoy da una gota nueva (los de antes de adoptar no cuentan)');

select is((public.jardin_estado() ->> 'racha')::int, 2,
  'CA-5: la racha cuenta días seguidos hasta hoy (el hueco corta la racha)');

-- Beto no ve la planta de Ana
set local request.jwt.claims to '{"sub":"22222222-2222-2222-2222-222222222222","role":"authenticated"}';
select is((select count(*)::int from public.jardin_plantas), 0, 'cada usuario ve solo su planta');

reset role;
select * from finish();
rollback;
