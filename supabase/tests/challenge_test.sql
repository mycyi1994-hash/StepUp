-- 이번 주 챌린지(0144) — 혼자 러닝만 · 종류 넷 · 참여 · 받기 한 번 · 지난 챌린지 · 끄기
--
--   supabase/tests/run.sh 가 pup_test.sql 다음에 돌린다(같은 데이터베이스, 새 세션).

\set ON_ERROR_STOP on
set client_min_messages = notice;

create or replace function pg_temp.ok(cond boolean, label text) returns void
language plpgsql as $$
begin
  if coalesce(cond, false) then raise notice '  OK   %', label; else raise exception 'FAIL  %', label; end if;
end $$;

create or replace function pg_temp.as_user(p_user uuid) returns void
language sql as $$
  select set_config('request.jwt.claim.sub', coalesce(p_user::text, ''), false);
  select set_config('request.jwt.claims', '', false);
$$;

create or replace procedure pg_temp.must_fail(p_sql text, label text)
language plpgsql as $$
begin
  begin
    execute p_sql;
  exception when others then
    raise notice '  OK   % (%)', label, replace(sqlerrm, E'\n', ' ');
    return;
  end;
  raise exception 'FAIL  % — 막혔어야 하는데 통과했다', label;
end $$;

create or replace function pg_temp.run(p_user uuid, p_start timestamptz, p_m float8, p_verdict text default 'CLEAN')
returns bigint language sql as $$
  insert into public.walk_sessions (user_id, started_at, ended_at, duration_sec, steps, backed_steps, reward_steps,
                                    gps_credit_m, distance_meters, verdict, gps_backed)
  values (p_user, p_start, p_start + interval '20 minutes', 1200, 1000, 1000, 1000, p_m, p_m, p_verdict, true)
  returning id
$$;

create or replace function pg_temp.at(p_day date, p_hours numeric) returns timestamptz
language sql as $$ select economy.game_day_start(p_day) + make_interval(secs => p_hours * 3600) $$;

\echo '── 이번 주 챌린지(0144) ──────────────────────────────────────'

insert into auth.users (id, email, raw_app_meta_data) values
  ('c4000000-0000-0000-0000-000000000001', 'ch-a@test', '{"provider":"google"}'),
  ('c4000000-0000-0000-0000-000000000002', 'ch-b@test', '{"provider":"google"}');

-- 지난 주: 월 ~ 금 날마다 1.2km(저녁 9시) · 토요일 5.1km 한 번 · 무효 9km · 크루 러닝 9km
do $$
declare
  a uuid := 'c4000000-0000-0000-0000-000000000001';
  w date := economy.game_week(economy.game_day(now())) - 7;
  v bigint;
  p jsonb;
begin
  for i in 0..4 loop
    perform pg_temp.run(a, pg_temp.at(w + i, 21), 1200);
  end loop;
  perform pg_temp.run(a, pg_temp.at(w + 5, 7), 5100);
  perform pg_temp.run(a, pg_temp.at(w + 6, 7), 9000, 'VOID');
  v := pg_temp.run(a, pg_temp.at(w + 6, 8), 9000);
  update public.walk_sessions set energy_pool = 'CREW' where id = v;

  p := economy.challenge_progress(a, w, 'WEEK_10KM');
  perform pg_temp.ok((p ->> 'progress')::numeric = 11.1, '한 주 거리 — 무효 · 크루 러닝 빼고 11.1km');
  perform pg_temp.ok((p ->> 'achieved')::boolean, '한 주 10km 달성');
  p := economy.challenge_progress(a, w, 'STREAK_5');
  perform pg_temp.ok((p ->> 'progress')::int = 6, '1km 이상 이어진 날 6일(월 ~ 토)');
  p := economy.challenge_progress(a, w, 'NIGHT_3');
  perform pg_temp.ok((p ->> 'progress')::int = 0, '저녁 러닝 — 2km 아래는 세지 않는다');
  p := economy.challenge_progress(a, w, 'ONE_5KM');
  perform pg_temp.ok((p ->> 'progress')::numeric = 5.1 and (p ->> 'achieved')::boolean, '한 번에 5km — 5.1km');

  insert into economy.challenge_entries (user_id, week, code) values (a, w, 'WEEK_10KM'), (a, w, 'NIGHT_3');
end $$;

-- 앱 함수
do $$ begin perform pg_temp.as_user('c4000000-0000-0000-0000-000000000001'); end $$;
set role authenticated;

do $$
declare
  r jsonb := public.challenge_week();
begin
  perform pg_temp.ok((r ->> 'on')::boolean and jsonb_array_length(r -> 'challenges') = 4, '이번 주 챌린지 넷');
  perform pg_temp.ok(not exists (select 1 from jsonb_array_elements(r -> 'challenges') c where (c ->> 'joined')::boolean),
                     '이번 주는 아직 참여 안 함');
end $$;

call pg_temp.must_fail($$select public.challenge_claim('ONE_5KM')$$, '참여 전에는 받지 못한다');
call pg_temp.must_fail($$select public.challenge_join('NOPE')$$, '없는 챌린지');

reset role;
-- 이번 주 혼자 러닝 5.3km(방금 전)
do $$ begin perform pg_temp.run('c4000000-0000-0000-0000-000000000001', now() - interval '2 minutes', 5300); end $$;
set role authenticated;

do $$
declare
  r jsonb;
  c jsonb;
begin
  r := public.challenge_join('ONE_5KM');
  r := public.challenge_join('ONE_5KM');
  select x into c from jsonb_array_elements(r -> 'challenges') x where x ->> 'code' = 'ONE_5KM';
  perform pg_temp.ok((c ->> 'joined')::boolean and (c ->> 'people')::int = 1, '두 번 눌러도 참여 한 줄');
  perform pg_temp.ok((c ->> 'achieved')::boolean and not (c ->> 'claimed')::boolean, '참여 전 기록도 센다 — 달성 · 아직 안 받음');
  perform pg_temp.ok(jsonb_array_length(r -> 'runs') = 1, '이번 주 혼자 러닝 한 줄');
  r := public.challenge_claim('ONE_5KM');
  r := public.challenge_claim('ONE_5KM');
  select x into c from jsonb_array_elements(r -> 'challenges') x where x ->> 'code' = 'ONE_5KM';
  perform pg_temp.ok((c ->> 'claimed')::boolean, '받았다');
end $$;

call pg_temp.must_fail($$select public.challenge_claim('WEEK_10KM')$$, '참여 안 한 챌린지');
do $$ begin perform public.challenge_join('WEEK_10KM'); end $$;
call pg_temp.must_fail($$select public.challenge_claim('WEEK_10KM')$$, '달성 전에는 받지 못한다');

do $$
declare
  h jsonb := public.challenge_history();
begin
  perform pg_temp.ok(jsonb_array_length(h) = 2, '지난 챌린지 두 줄');
  perform pg_temp.ok(exists (select 1 from jsonb_array_elements(h) x
                             where x ->> 'code' = 'WEEK_10KM' and (x ->> 'achieved')::boolean and not (x ->> 'claimed')::boolean),
                     '지난 주 10km — 달성했지만 받지 않음');
end $$;

call pg_temp.must_fail($$select economy.challenge_progress(auth.uid(), current_date, 'WEEK_10KM')$$, '앱 역할은 내부 셈을 못 부른다');
call pg_temp.must_fail($$insert into economy.challenge_entries (user_id, week, code) values (auth.uid(), current_date, 'NIGHT_3')$$,
                       '앱 역할은 참여 표에 바로 쓰지 못한다');
reset role;

do $$ begin
  perform pg_temp.ok((select count(*) from economy.box_awards
                       where user_id = 'c4000000-0000-0000-0000-000000000001' and source like 'CHALLENGE:%') = 1,
                     '상자는 한 번만');
end $$;

-- 남의 진행은 보이지 않는다
do $$ begin perform pg_temp.as_user('c4000000-0000-0000-0000-000000000002'); end $$;
set role authenticated;
do $$
declare
  c jsonb;
begin
  select x into c from jsonb_array_elements(public.challenge_week() -> 'challenges') x where x ->> 'code' = 'ONE_5KM';
  perform pg_temp.ok(not (c ->> 'joined')::boolean and (c ->> 'progress')::numeric = 0 and (c ->> 'people')::int = 1,
                     '다른 사람 — 내 진행 0 · 참여 인원만 1');
end $$;
reset role;

-- 끄기
update public.economy_settings set value = '"OFF"' where key = 'challenge_rule';
set role authenticated;
do $$ begin perform pg_temp.ok(not (public.challenge_week() ->> 'on')::boolean, '끄면 목록이 빈다'); end $$;
call pg_temp.must_fail($$select public.challenge_join('ONE_5KM')$$, '끄면 참여를 거절한다');
reset role;
update public.economy_settings set value = '"ON"' where key = 'challenge_rule';
