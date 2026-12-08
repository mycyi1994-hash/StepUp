-- 라이트 경제 2판(0144) — 걸음 포인트 · 나머지 · 체력 · 회복 · 2배 · 플러스 · 광고 확인(SSV) · 표 기한 · 광고 없는 하루 · 하루 상한 · 권한
--
--   supabase/tests/run.sh 가 pup_test.sql 다음에 돌린다(같은 데이터베이스, 새 세션).
--   schema_test.sql 이 예전 절을 위해 lite_economy_rule 을 'V1' 로 두었다 — 이 검사가 'V1' 을 한 번 보고 'V2' 로 켠다(끝에 'V2' 그대로 둔다 — 올릴 때의 기본).
--   "오늘" 러닝은 지금에서 4시간 앞부터 놓는다 — 한국 시각 0 ~ 6시에는 run.sh 가 libfaketime 으로 시계를 앞당긴다.

\set ON_ERROR_STOP on
set client_min_messages = notice;

create or replace function pg_temp.ok(cond boolean, label text) returns void
language plpgsql as $$
begin
  if coalesce(cond, false) then raise notice '  OK   %', label; else raise exception 'FAIL  %', label; end if;
end $$;

create or replace procedure pg_temp.login(p_user uuid)
language plpgsql as $$
begin
  perform set_config('request.jwt.claim.sub', coalesce(p_user::text, ''), false);
  perform set_config('request.jwt.claims', '', false);
end $$;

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

-- 러닝 하나 — 시작 · 달린 초 · 걸음 · 거리(m)
create or replace function pg_temp.lrun(p_client text, p_start timestamptz, p_sec int, p_steps int, p_dist numeric default 500)
returns jsonb language sql as $$
  select public.lite_record_run(jsonb_build_object(
    'client_id', p_client, 'started_at', p_start, 'ended_at', p_start + make_interval(secs => p_sec),
    'active_sec', p_sec, 'steps', p_steps, 'distance_m', p_dist))::jsonb
$$;

-- 오늘(한국) 러닝을 놓을 시각 — 지금에서 4시간 앞 + n 분
create or replace function pg_temp.t(p_min int) returns timestamptz
language sql as $$ select date_trunc('minute', now()) - interval '4 hours' + make_interval(mins => p_min) $$;
-- 어제(한국) 그 시각
create or replace function pg_temp.yday(p_hm text) returns timestamptz
language sql as $$ select (((now() at time zone 'Asia/Seoul')::date - 1) + p_hm::time) at time zone 'Asia/Seoul' $$;

-- 광고 하나를 끝까지(앱): 시작 → 표 → 끝. 플러스면 시작이 바로 답
create or replace function pg_temp.ad(p_kind text, p_run uuid default null) returns jsonb
language plpgsql as $$
declare s jsonb;
begin
  s := public.lite_ad_start(p_kind, p_run)::jsonb;
  if not (s ->> 'ok')::boolean or (s ->> 'applied')::boolean then
    return s;
  end if;
  return public.lite_ad_finish((s ->> 'ticket')::uuid)::jsonb;
end $$;

create or replace function pg_temp.run_id(p_client text) returns uuid
language sql as $$ select id from public.lite_runs where client_id = p_client $$;

\echo ''
\echo '── 라이트 경제 2판(0144) ──────────────────────────────────────'

insert into auth.users (id, email, created_at, raw_app_meta_data) values
  ('e1440000-0000-0000-0000-000000000001', 'lite-v2-a@test', now() - interval '30 days', '{"provider":"google"}'),
  ('e1440000-0000-0000-0000-000000000002', 'lite-v2-b@test', now() - interval '30 days', '{"provider":"google"}'),
  ('e1440000-0000-0000-0000-000000000003', 'lite-v2-c@test', now() - interval '30 days', '{"provider":"google"}'),
  ('e1440000-0000-0000-0000-000000000004', 'lite-v2-d@test', now() - interval '30 days', '{"provider":"google"}'),
  ('e1440000-0000-0000-0000-000000000005', 'lite-v2-e@test', now() - interval '30 days', '{"provider":"google"}'),
  ('e1440000-0000-0000-0000-000000000006', 'lite-v2-f@test', now() - interval '30 days', '{"provider":"google"}')
on conflict (id) do nothing;
update public.profiles set created_at = now() - interval '30 days' where id::text like 'e1440000-%';

do $$ begin
  perform pg_temp.ok(economy.game_day(pg_temp.t(0)) = economy.game_day(now()),
    '검사 시각 — 지금에서 4시간 앞도 오늘(한국)이다(아니면 run.sh 의 libfaketime 을 본다)');
  perform pg_temp.ok(economy.lite_rate(1) = 1.0 and economy.lite_rate(20) = 2.2 and round(economy.lite_rate(10), 2) = 1.57
      and round(economy.lite_slot_points(1), 2) = 1.60 and round(economy.lite_slot_points(20), 2) = 3.52,
    format('값 — Lv1 1.0 · Lv10 %s · Lv20 2.2P / 1,000보, 10분 몫 Lv1 1.6 · Lv20 %s P (tools/economy_sim/lite_v2.py 와 같다)',
      round(economy.lite_rate(10), 2), round(economy.lite_slot_points(20), 2)));
  perform pg_temp.ok((select value #>> '{}' from public.economy_settings where key = 'lite_ad_verify') = 'CLIENT'
      and (select value::text from public.economy_settings where key = 'lite_day_cap') = '60'
      and exists (select 1 from public.economy_settings where key = 'lite_v2_relevel_0144'),
    '설정 — 광고 확인 CLIENT · 하루 상한 60 · 레벨 다시 세기 표시(한 번만)');
end $$;

-- ── 1. 'V1' — 0135 모양 그대로, 광고 · 광고 없는 하루는 v1 ────────────────────
update public.economy_settings set value = '"V1"' where key = 'lite_economy_rule';
set role authenticated;
call pg_temp.login('e1440000-0000-0000-0000-000000000005');
do $$
declare v jsonb; r jsonb; d jsonb;
begin
  v := public.lite_join()::jsonb;
  perform pg_temp.ok((select array_agg(k order by k) from jsonb_object_keys(v) k)
                     = array['joined', 'points', 'runs', 'shoe', 'today_cap', 'today_points', 'total_m']
      and (v ->> 'today_cap')::int = 60 and (v #>> '{shoe,steps_per_level}')::int = 20000 and (v #>> '{shoe,cap}')::int = 60,
    format('V1 lite_join — 0135 칸만 · 하루 최대 60 · 2만 보 (%s)', v));
  r := pg_temp.lrun('v1-a', pg_temp.yday('09:00'), 1800, 1500);
  perform pg_temp.ok((select array_agg(k order by k) from jsonb_object_keys(r) k)
                     = array['level', 'level_up', 'ok', 'points', 'reason', 'run_id', 'today_cap', 'today_points', 'verdict']
      and (r ->> 'points')::int = 50,
    format('V1 러닝 — 0135 답 칸만 · 1,500보 ÷ 30 = 50P (%s)', r));
  d := public.lite_run(pg_temp.run_id('v1-a'))::jsonb;
  perform pg_temp.ok(not (d ? 'counted_sec') and not (d ? 'can_double') and d ? 'level_after',
    format('V1 lite_run — 0135 칸만 (%s)', d));
  perform pg_temp.ok(public.lite_ad_start('RECOVER')::jsonb = '{"ok": false, "reason": "v1"}'::jsonb
      and public.lite_noads_buy()::jsonb ->> 'reason' = 'v1'
      and public.lite_ad_finish(gen_random_uuid())::jsonb ->> 'reason' = 'v1',
    'V1 — 광고 · 광고 없는 하루는 v1 로 거절');
end $$;
reset role;
do $$
begin
  perform pg_temp.ok((select count(*) from economy.lite_points p join public.lite_runs r on p.ref = 'run:' || r.id
                      where r.client_id = 'v1-a' and p.kind = 'RUN' and p.delta = 50) = 1
      and (select count(*) from economy.lite_stamina where user_id = 'e1440000-0000-0000-0000-000000000005') = 0,
    'V1 — 원장은 RUN 한 줄 · 체력 줄은 만들지 않는다');
end $$;
update public.economy_settings set value = '"V2"' where key = 'lite_economy_rule';

-- ── 2. 'V2' — 모양 · 레벨(예전 걸음 이어서) ─────────────────────────────
set role authenticated;
call pg_temp.login('e1440000-0000-0000-0000-000000000005');
do $$
declare v jsonb; r jsonb;
begin
  v := public.lite_me()::jsonb;
  perform pg_temp.ok(v ->> 'economy' = 'V2' and (v ->> 'points')::int = 50 and (v ->> 'today_cap')::int = 60
      and (v #>> '{shoe,steps_per_level}')::int = 10000 and (v #>> '{shoe,cap}')::int = 2
      and v ? 'stamina' and v ? 'rate' and v ? 'plus' and v ? 'pending' and v ? 'noads_until' and v ? 'ad_verify'
      and (v ->> 'noads_price')::int = 50 and (v ->> 'day_cap')::int = 60
      and (v #>> '{stamina,base_sec}')::int = 600 and (v #>> '{stamina,left_sec}')::int = 600
      and (v #>> '{stamina,recovers_left}')::int = 5 and (v #>> '{stamina,doubles_left}')::int = 3
      and (v #>> '{stamina,recover_sec}')::int = 600 and (v #>> '{rate,per_1000}')::numeric = 1.00
      and (v #>> '{rate,slot_points}')::numeric = 1.60 and not (v #>> '{plus,active}')::boolean and v -> 'pending' = 'null'::jsonb,
    format('V2 lite_me — 예전 칸 + 체력 · 값 · 상한 · 플러스 · 남은 몫 (%s)', v));
  -- 45분 9,000보: 체력 10분 → 2,000보 × 1.0 = 2P. 신발은 모든 걸음(1,500 + 9,000 = 10,500)으로 Lv2
  r := pg_temp.lrun('v2-lv', pg_temp.t(0), 2700, 9000, 6000);
  perform pg_temp.ok((r ->> 'points')::int = 2 and (r ->> 'counted_sec')::int = 600 and (r ->> 'uncounted_sec')::int = 2100
      and (r ->> 'uncounted_steps')::int = 7000 and (r ->> 'level')::int = 2 and (r ->> 'level_up')::boolean
      and (r ->> 'today_cap')::int = 60 and (r ->> 'stamina_left_sec')::int = 0 and (r ->> 'walk_points')::int = 2
      and (r ->> 'can_recover')::boolean and (r ->> 'can_double')::boolean and (r ->> 'double_bonus')::int = 1,
    format('V2 러닝 — 체력이 덮은 10분만 2P · 남은 35분 7,000보 · 신발은 모든 걸음으로 Lv2 (%s)', r));
  v := public.lite_me()::jsonb;
  perform pg_temp.ok((v #>> '{shoe,level}')::int = 2 and (v #>> '{shoe,steps_in_level}')::int = 500
      and v #>> '{pending,run_id}' = r ->> 'run_id' and (v #>> '{pending,uncounted_sec}')::int = 2100,
    format('V2 lite_me — Lv2 · 500보 · 남은 몫(pending) (%s)', v));
end $$;

-- ── 3. 걸음 포인트 · 나머지 · 체력 · 회복 · 2배 · 횟수 ──────────────────────
call pg_temp.login('e1440000-0000-0000-0000-000000000001');
do $$
declare a jsonb; b jsonb; c jsonb; v jsonb; x jsonb;
begin
  perform public.lite_join();
  a := pg_temp.lrun('a', pg_temp.yday('10:00'), 300, 800);
  perform pg_temp.ok((a ->> 'points')::int = 0 and (a ->> 'counted_sec')::int = 300
      and not (a ->> 'can_recover')::boolean and not (a ->> 'can_double')::boolean,
    format('어제 5분 800보 — 0.8P 는 나머지로, 어제 러닝은 광고로 더 받지 않는다 (%s)', a));
  b := pg_temp.lrun('b', pg_temp.yday('11:00'), 300, 700);
  perform pg_temp.ok((b ->> 'points')::int = 1 and (b ->> 'today_points')::int = 1 and (b ->> 'stamina_left_sec')::int = 0,
    format('어제 둘째 700보 — 0.8 + 0.7 = 1.5 → 1P, 어제 체력 다 씀 (%s)', b));
  c := pg_temp.lrun('c', pg_temp.t(0), 1200, 3000);
  perform pg_temp.ok((c ->> 'points')::int = 2 and (c ->> 'counted_sec')::int = 600 and (c ->> 'uncounted_sec')::int = 600
      and (c ->> 'uncounted_steps')::int = 1500 and (c ->> 'stamina_left_sec')::int = 0
      and (c ->> 'can_recover')::boolean and (c ->> 'can_double')::boolean and (c ->> 'double_bonus')::int = 1,
    format('오늘 20분 3,000보 — 체력 10분 1,500보 → 0.5 + 1.5 = 2P, 남은 10분 1,500보 (%s)', c));
  x := public.lite_run(pg_temp.run_id('c'))::jsonb;
  perform pg_temp.ok((x ->> 'can_recover')::boolean and (x ->> 'can_double')::boolean and (x ->> 'walk_points')::int = 2
      and (x ->> 'uncounted_sec')::int = 600 and (x ->> 'recover_points')::int = 0 and not (x ->> 'doubled')::boolean,
    format('lite_run — 2판 칸 (%s)', x));
  x := public.lite_runs()::jsonb -> 0;
  perform pg_temp.ok(x ? 'can_recover' and x ? 'double_bonus' and x ? 'counted_sec' and not (x ? 'route'),
    format('lite_runs 줄 — 2판 칸 · 경로 없음 (%s)', x));
end $$;

-- 회복 #1(광고, CLIENT): 체력 10분 → c 의 남은 10분 1,500보 → 1.5P(나머지 0 + 1.5 → 1P, 0.5 남음)
do $$
declare s jsonb; f jsonb; f2 jsonb; v jsonb;
begin
  s := public.lite_ad_start('RECOVER')::jsonb;
  perform pg_temp.ok((s ->> 'ok')::boolean and not (s ->> 'applied')::boolean and s ->> 'verify' = 'CLIENT' and s ? 'ticket',
    format('광고 시작 — 표 · 확인 방식 CLIENT (%s)', s));
  f := public.lite_ad_finish((s ->> 'ticket')::uuid)::jsonb;
  perform pg_temp.ok((f ->> 'ok')::boolean and (f ->> 'applied')::boolean and f #>> '{result,kind}' = 'RECOVER'
      and (f #>> '{result,points_added}')::int = 1 and f #>> '{result,run_id}' = pg_temp.run_id('c')::text
      and (f #>> '{result,stamina_left_sec}')::int = 0 and (f #>> '{result,recovers_left}')::int = 4
      and (f #>> '{result,doubles_left}')::int = 3 and (f #>> '{result,points}')::int = 4,
    format('회복 — 남은 10분을 채워 1P · 잔액 4 (%s)', f));
  f2 := public.lite_ad_finish((s ->> 'ticket')::uuid)::jsonb;
  perform pg_temp.ok(f2 = f, '같은 표를 다시 끝내면 같은 답 — 두 번 주지 않는다');
  v := public.lite_me()::jsonb;
  perform pg_temp.ok(v -> 'pending' = 'null'::jsonb and (v ->> 'points')::int = 4 and (v ->> 'today_points')::int = 3
      and (v #>> '{stamina,recovered_sec}')::int = 600 and (v #>> '{stamina,used_sec}')::int = 1200,
    format('회복 뒤 — 남은 몫 없음 · 오늘 3P (%s)', v));
end $$;

-- 2배 #1: c 의 걸음 포인트 3.0 → 10분 몫 1.6 까지 → 0.5 + 1.6 = 2.1 → 2P
do $$
declare d jsonb; r jsonb;
begin
  d := pg_temp.ad('DOUBLE', pg_temp.run_id('c'));
  perform pg_temp.ok((d ->> 'applied')::boolean and (d #>> '{result,points_added}')::int = 2 and (d #>> '{result,doubles_left}')::int = 2,
    format('2배 — 10분 몫(1.6P)까지 → 2P (%s)', d));
  r := public.lite_run(pg_temp.run_id('c'))::jsonb;
  perform pg_temp.ok((r ->> 'points')::int = 5 and (r ->> 'walk_points')::int = 2 and (r ->> 'recover_points')::int = 1
      and (r ->> 'double_points')::int = 2 and (r ->> 'doubled')::boolean and not (r ->> 'can_double')::boolean,
    format('러닝 c — 걸음 2 + 회복 1 + 2배 2 = 5P (%s)', r));
  perform pg_temp.ok(public.lite_ad_start('DOUBLE', pg_temp.run_id('c'))::jsonb ->> 'reason' = 'already', '같은 러닝 2배 두 번 — already');
  perform pg_temp.ok(public.lite_ad_start('DOUBLE', pg_temp.run_id('a'))::jsonb ->> 'reason' = 'not_today', '어제 러닝 2배 — not_today');
  perform pg_temp.ok(public.lite_ad_start('DOUBLE', null)::jsonb ->> 'reason' = 'no_run', '러닝 없이 2배 — no_run');
  perform pg_temp.ok(public.lite_ad_start('DOUBLE', pg_temp.run_id('v2-lv'))::jsonb ->> 'reason' = 'no_run', '남의 러닝 2배 — no_run');
end $$;
call pg_temp.must_fail($q$ select public.lite_ad_start('POINTS') $q$, '모르는 종류는 거절(22023)');

-- 체력이 바닥일 때 러닝 d: 0P · 남은 10분 → 2배할 것이 없다(nothing) → 회복 #2 가 채운다 → 2배 #2
do $$
declare d jsonb; f jsonb; x jsonb;
begin
  d := pg_temp.lrun('d', pg_temp.t(30), 600, 1000);
  perform pg_temp.ok((d ->> 'points')::int = 0 and (d ->> 'counted_sec')::int = 0 and (d ->> 'uncounted_sec')::int = 600
      and (d ->> 'can_recover')::boolean and not (d ->> 'can_double')::boolean,
    format('체력 0 — 러닝은 받지만 0P, 남은 몫만 (%s)', d));
  perform pg_temp.ok(public.lite_ad_start('DOUBLE', pg_temp.run_id('d'))::jsonb ->> 'reason' = 'nothing', '걸음 포인트 0 러닝 2배 — nothing');
  f := pg_temp.ad('RECOVER');
  perform pg_temp.ok((f #>> '{result,points_added}')::int = 1 and f #>> '{result,run_id}' = pg_temp.run_id('d')::text,
    format('회복 #2 — d 의 1,000보 → 0.1 + 1.0 → 1P (%s)', f));
  x := pg_temp.ad('DOUBLE', pg_temp.run_id('d'));
  perform pg_temp.ok((x #>> '{result,points_added}')::int = 1 and (x #>> '{result,doubles_left}')::int = 1,
    format('2배 #2 — d 의 1.0P (%s)', x));
end $$;

-- 회복 #3 ~ #5 는 남은 몫이 없어 체력만(다음 러닝에), #6 은 limit
do $$
declare f jsonb; s jsonb;
begin
  f := pg_temp.ad('RECOVER');
  perform pg_temp.ok((f #>> '{result,points_added}')::int = 0 and f #>> '{result,run_id}' is null
      and (f #>> '{result,stamina_left_sec}')::int = 600,
    format('회복 #3 — 채울 것이 없으면 체력 10분이 남는다 (%s)', f));
  perform pg_temp.ad('RECOVER');
  f := pg_temp.ad('RECOVER');
  perform pg_temp.ok((f #>> '{result,recovers_left}')::int = 0 and (f #>> '{result,stamina_left_sec}')::int = 1800,
    format('회복 #5 — 오늘 끝 · 체력 30분 (%s)', f));
  s := public.lite_ad_start('RECOVER')::jsonb;
  perform pg_temp.ok(s = '{"ok": false, "reason": "limit"}'::jsonb, format('회복 #6 — limit · 표 없음 (%s)', s));
end $$;

-- 2배 #3 은 e, f 는 limit
do $$
declare e jsonb; f jsonb; x jsonb; v jsonb;
begin
  e := pg_temp.lrun('e', pg_temp.t(50), 300, 600);
  perform pg_temp.ok((e ->> 'counted_sec')::int = 300 and (e ->> 'points')::int = 0,
    format('회복으로 남긴 체력으로 e — 0.6P 는 나머지로 (%s)', e));
  x := pg_temp.ad('DOUBLE', pg_temp.run_id('e'));
  perform pg_temp.ok((x #>> '{result,points_added}')::int = 1 and (x #>> '{result,doubles_left}')::int = 0,
    format('2배 #3 — 0.7 + 0.6 → 1P (%s)', x));
  f := pg_temp.lrun('f', pg_temp.t(60), 300, 600);
  perform pg_temp.ok(not (f ->> 'can_double')::boolean and (f ->> 'double_bonus')::int = 0, format('2배를 다 쓰면 can_double 아님 (%s)', f));
  perform pg_temp.ok(public.lite_ad_start('DOUBLE', pg_temp.run_id('f'))::jsonb ->> 'reason' = 'limit', '2배 #4 — limit');
  v := public.lite_me()::jsonb;
  perform pg_temp.ok((v ->> 'points')::int = 9 and (v ->> 'today_points')::int = 8
      and (v #>> '{stamina,doubles_left}')::int = 0 and (v #>> '{stamina,recovers_left}')::int = 0
      and (v #>> '{stamina,left_sec}')::int = 1200,
    format('하루 끝 — 잔액 9 · 오늘 8P · 체력 20분 남음 (%s)', v));
end $$;
reset role;
do $$ begin
  perform pg_temp.ok((select sum(delta) from economy.lite_points where user_id = 'e1440000-0000-0000-0000-000000000001')
                     = (select points from public.lite_accounts where user_id = 'e1440000-0000-0000-0000-000000000001')
      and (select round(point_frac, 4) from public.lite_accounts where user_id = 'e1440000-0000-0000-0000-000000000001') = 0.9,
    '원장의 합 = 잔액 9 · 나머지 0.9');
  perform pg_temp.ok((select count(*) from economy.lite_points where user_id = 'e1440000-0000-0000-0000-000000000001' and kind = 'RECOVER') = 5
      and (select count(*) from economy.lite_points where user_id = 'e1440000-0000-0000-0000-000000000001' and kind = 'DOUBLE') = 3
      and (select count(*) from economy.lite_ad_tickets where user_id = 'e1440000-0000-0000-0000-000000000001' and state = 'DONE') = 8,
    '원장 — 회복 다섯 · 2배 셋, 표 여덟 모두 DONE');
end $$;

-- ── 4. 표 기한 ─────────────────────────────────────────────────
set role authenticated;
call pg_temp.login('e1440000-0000-0000-0000-000000000006');
do $$ begin perform set_config('stepup.t6', (public.lite_ad_start('RECOVER')::jsonb ->> 'ticket'), false); end $$;
reset role;
update economy.lite_ad_tickets set created_at = now() - interval '11 minutes' where id = current_setting('stepup.t6')::uuid;
set role authenticated;
do $$ begin
  perform pg_temp.ok(public.lite_ad_finish(current_setting('stepup.t6')::uuid)::jsonb = '{"ok": false, "reason": "expired"}'::jsonb
      and public.lite_ad_finish(current_setting('stepup.t6')::uuid)::jsonb ->> 'reason' = 'expired',
    '10분 지난 표 — expired(다시 불러도)');
  perform pg_temp.ok((public.lite_me()::jsonb #>> '{stamina,recovers_left}')::int = 5, '기한 지난 표는 횟수를 쓰지 않는다');
  perform pg_temp.ok(public.lite_ad_finish(gen_random_uuid())::jsonb ->> 'reason' = 'unknown', '모르는 표 — unknown');
end $$;
call pg_temp.login('e1440000-0000-0000-0000-000000000001');
do $$ begin
  perform pg_temp.ok(public.lite_ad_finish(current_setting('stepup.t6')::uuid)::jsonb ->> 'reason' = 'unknown', '남의 표 — unknown');
end $$;
reset role;

-- ── 5. 플러스 — 광고 없이 바로 · 하루 기본 체력 2배(그날 뒤늦게 켜져도) ──────────
set role authenticated;
call pg_temp.login('e1440000-0000-0000-0000-000000000002');
do $$
declare r jsonb;
begin
  perform public.lite_join();
  r := pg_temp.lrun('p1', pg_temp.t(0), 300, 500);
  perform pg_temp.ok((r ->> 'stamina_left_sec')::int = 300, format('플러스 전 — 기본 10분에서 5분 씀 (%s)', r));
end $$;
reset role;
do $$
declare g jsonb;
begin
  g := economy.lite_plus_grant('lite-v2-b@test', 30);
  perform pg_temp.ok((g ->> 'ok')::boolean and (g ->> 'until')::timestamptz > now() + interval '29 days',
    format('시험 지급 — 30일 (%s)', g));
end $$;
set role authenticated;
do $$
declare v jsonb; r jsonb; d jsonb; c jsonb;
begin
  v := public.lite_me()::jsonb;
  perform pg_temp.ok((v #>> '{plus,active}')::boolean and v #>> '{plus,product_id}' = 'GRANT' and v #>> '{plus,until}' is not null
      and (v #>> '{stamina,base_sec}')::int = 1200 and (v #>> '{stamina,left_sec}')::int = 900,
    format('플러스 — 오늘 기본 20분으로 올라감 · 15분 남음 (%s)', v));
  perform pg_temp.ok((select count(*) from public.lite_plus) = 1, 'RLS — 제 플러스 줄은 보인다');
  r := pg_temp.lrun('p2', pg_temp.t(10), 600, 1000);
  perform pg_temp.ok((r ->> 'counted_sec')::int = 600 and (r ->> 'points')::int = 1 and (r ->> 'stamina_left_sec')::int = 300,
    format('플러스 — 10분 모두 덮음 · 0.5 + 1.0 → 1P (%s)', r));
  d := public.lite_ad_start('DOUBLE', pg_temp.run_id('p2'))::jsonb;
  perform pg_temp.ok((d ->> 'ok')::boolean and (d ->> 'applied')::boolean and not (d ? 'ticket')
      and (d #>> '{result,points_added}')::int = 1,
    format('플러스 2배 — 광고 없이 시작에서 바로 (%s)', d));
  c := public.lite_ad_start('RECOVER')::jsonb;
  perform pg_temp.ok((c ->> 'applied')::boolean and (c #>> '{result,recovers_left}')::int = 4
      and (c #>> '{result,stamina_left_sec}')::int = 900,
    format('플러스 회복 — 바로 · 체력 +10분 (%s)', c));
  perform pg_temp.ok(public.lite_noads_buy()::jsonb ->> 'reason' = 'already', '플러스면 광고 없는 하루는 already');
end $$;
call pg_temp.login('e1440000-0000-0000-0000-000000000001');
do $$ begin
  perform pg_temp.ok((select count(*) from public.lite_plus) = 0, 'RLS — 남의 플러스 줄은 보이지 않는다');
end $$;
reset role;
do $$ begin
  perform pg_temp.ok((select count(*) from economy.lite_ad_tickets
                       where user_id = 'e1440000-0000-0000-0000-000000000002' and source = 'PLUS' and state = 'DONE') = 2,
    '플러스로 받은 것도 표로 남는다(PLUS · DONE)');
  perform economy.lite_plus_grant('lite-v2-b@test', 0);
  perform pg_temp.ok(not economy.lite_plus_active('e1440000-0000-0000-0000-000000000002'), '시험 지급 0일 — 바로 끝');
end $$;

-- ── 6. 광고 확인(SSV) — 앱의 "봤음"은 기다리고, AdMob 확인이 채운다 · 같은 거래 번호는 한 번 ──────────
update public.economy_settings set value = '"SSV"' where key = 'lite_ad_verify';
set role authenticated;
call pg_temp.login('e1440000-0000-0000-0000-000000000003');
do $$
declare r jsonb; s jsonb;
begin
  perform public.lite_join();
  r := pg_temp.lrun('s1', pg_temp.t(0), 1200, 2000);
  perform pg_temp.ok((r ->> 'points')::int = 1 and (r ->> 'uncounted_steps')::int = 1000, format('SSV 사람 러닝 (%s)', r));
  s := public.lite_ad_start('RECOVER')::jsonb;
  perform pg_temp.ok(s ->> 'verify' = 'SSV', format('SSV — 표에 확인 방식 (%s)', s));
  perform set_config('stepup.s1', s ->> 'ticket', false);
  perform pg_temp.ok(public.lite_ad_finish((s ->> 'ticket')::uuid)::jsonb = '{"ok": true, "applied": false, "pending": true}'::jsonb,
    'SSV — 앱이 끝내도 AdMob 확인 전에는 pending');
  perform pg_temp.ok((public.lite_me()::jsonb #>> '{stamina,recovers_left}')::int = 5, 'SSV — 확인 전에는 아무것도 바뀌지 않는다');
end $$;
call pg_temp.must_fail($q$ select public.lite_ad_ssv(auth.uid(), current_setting('stepup.s1')::uuid, 'tx-self', 'unit') $q$,
  '앱 역할은 lite_ad_ssv 를 부르지 못한다');
reset role;
do $$
declare x jsonb;
begin
  x := public.lite_ad_ssv('e1440000-0000-0000-0000-000000000003', current_setting('stepup.s1')::uuid, 'tx-ssv-1', 'ca-app-pub-test/1');
  perform pg_temp.ok(x = '{"ok": true, "applied": true}'::jsonb, format('AdMob 확인 — 적용 (%s)', x));
  x := public.lite_ad_ssv('e1440000-0000-0000-0000-000000000003', current_setting('stepup.s1')::uuid, 'tx-ssv-1', 'ca-app-pub-test/1');
  perform pg_temp.ok((x ->> 'duplicate')::boolean and not (x ->> 'applied')::boolean, format('같은 거래 번호 다시 — duplicate (%s)', x));
  perform pg_temp.ok((select source from economy.lite_ad_tickets where id = current_setting('stepup.s1')::uuid) = 'SSV',
    '표의 출처는 SSV');
end $$;
set role authenticated;
do $$
declare f jsonb; s jsonb;
begin
  f := public.lite_ad_finish(current_setting('stepup.s1')::uuid)::jsonb;
  perform pg_temp.ok((f ->> 'applied')::boolean and (f #>> '{result,points_added}')::int = 1 and (f #>> '{result,recovers_left}')::int = 4,
    format('SSV 뒤 앱이 다시 물으면 — 적용된 답 (%s)', f));
  s := public.lite_ad_start('DOUBLE', pg_temp.run_id('s1'))::jsonb;
  perform set_config('stepup.s2', s ->> 'ticket', false);
end $$;
reset role;
do $$
declare x jsonb;
begin
  x := public.lite_ad_ssv('e1440000-0000-0000-0000-000000000003', current_setting('stepup.s2')::uuid, 'tx-ssv-1', null);
  perform pg_temp.ok((x ->> 'duplicate')::boolean and (select state from economy.lite_ad_tickets where id = current_setting('stepup.s2')::uuid) = 'OPEN',
    '이미 쓴 거래 번호로 다른 표 — 무시(표는 열린 채)');
  x := public.lite_ad_ssv('e1440000-0000-0000-0000-000000000001', current_setting('stepup.s2')::uuid, 'tx-ssv-2', null);
  perform pg_temp.ok(x ->> 'reason' = 'user_mismatch', format('다른 사람 id 로 — user_mismatch (%s)', x));
  x := public.lite_ad_ssv('e1440000-0000-0000-0000-000000000003', current_setting('stepup.s2')::uuid, 'tx-ssv-2', null);
  perform pg_temp.ok((x ->> 'applied')::boolean, format('새 거래 번호 — 2배 적용 (%s)', x));
  perform pg_temp.ok(public.lite_ad_ssv('e1440000-0000-0000-0000-000000000003', gen_random_uuid(), 'tx-ssv-3', null)::jsonb ->> 'reason' = 'unknown',
    '모르는 표 — unknown');
  perform pg_temp.ok(public.lite_ad_ssv('e1440000-0000-0000-0000-000000000003', current_setting('stepup.s2')::uuid, '', null)::jsonb ->> 'reason' = 'invalid',
    '거래 번호 없음 — invalid');
end $$;
set role authenticated;
do $$
declare s jsonb;
begin
  perform pg_temp.ok((public.lite_ad_finish(current_setting('stepup.s2')::uuid)::jsonb ->> 'applied')::boolean
      and (public.lite_run(pg_temp.run_id('s1'))::jsonb ->> 'doubled')::boolean,
    'SSV 2배 — 앱이 끝내면 적용된 답 · 러닝은 2배');
  s := public.lite_ad_start('RECOVER')::jsonb;
  perform set_config('stepup.s3', s ->> 'ticket', false);
end $$;
reset role;
update economy.lite_ad_tickets set created_at = now() - interval '16 minutes' where id = current_setting('stepup.s3')::uuid;
do $$
declare x jsonb;
begin
  x := public.lite_ad_ssv('e1440000-0000-0000-0000-000000000003', current_setting('stepup.s3')::uuid, 'tx-ssv-4', null);
  perform pg_temp.ok(x ->> 'reason' = 'expired'
      and (select state from economy.lite_ad_tickets where id = current_setting('stepup.s3')::uuid) = 'VOID',
    format('SSV — 15분 지나 온 확인은 expired (%s · %s)', x,
           (select row_to_json(t) from economy.lite_ad_tickets t where id = current_setting('stepup.s3')::uuid)));
end $$;
update public.economy_settings set value = '"CLIENT"' where key = 'lite_ad_verify';

-- ── 7. 무효 러닝 · 하루 상한 · 광고 없는 하루 ───────────────────────────
set role authenticated;
call pg_temp.login('e1440000-0000-0000-0000-000000000004');
do $$
declare r jsonb;
begin
  perform public.lite_join();
  perform pg_temp.ok(public.lite_noads_buy()::jsonb = '{"ok": false, "reason": "short"}'::jsonb, '포인트 0 — short');
  r := pg_temp.lrun('void', pg_temp.t(0), 600, 1000, 6000);
  perform pg_temp.ok(r ->> 'verdict' = 'VOID' and (r ->> 'points')::int = 0 and (r ->> 'counted_sec')::int = 0
      and (r ->> 'stamina_left_sec')::int = 600 and not (r ->> 'can_recover')::boolean,
    format('무효 러닝 — 체력을 쓰지 않는다 (%s)', r));
end $$;
reset role;
update public.economy_settings set value = '10' where key = 'lite_rate_lv1';
update public.economy_settings set value = '2' where key = 'lite_day_cap';
set role authenticated;
do $$
declare r jsonb;
begin
  r := pg_temp.lrun('cap', pg_temp.t(20), 600, 1000);
  perform pg_temp.ok((r ->> 'points')::int = 2 and (r ->> 'today_points')::int = 2 and (r ->> 'today_cap')::int = 2
      and not (r ->> 'can_double')::boolean,
    format('하루 상한 — 10P 셈이어도 2P 까지 · 2배 못 함 (%s)', r));
  perform pg_temp.ok(public.lite_ad_start('DOUBLE', pg_temp.run_id('cap'))::jsonb ->> 'reason' = 'cap', '상한을 채우면 2배 — cap');
  perform pg_temp.ok(public.lite_ad_start('RECOVER')::jsonb ->> 'reason' = 'cap', '상한을 채우면 회복 — cap');
end $$;
reset role;
do $$ begin
  perform pg_temp.ok((select point_frac from public.lite_accounts where user_id = 'e1440000-0000-0000-0000-000000000004') = 0,
    '상한에 걸리면 나머지도 버린다');
end $$;
update public.economy_settings set value = '1.0' where key = 'lite_rate_lv1';
update public.economy_settings set value = '60' where key = 'lite_day_cap';
update public.lite_accounts set points = 60 where user_id = 'e1440000-0000-0000-0000-000000000004';
set role authenticated;
do $$
declare n jsonb; v jsonb;
begin
  n := public.lite_noads_buy()::jsonb;
  perform pg_temp.ok((n ->> 'ok')::boolean and (n ->> 'points')::int = 10
      and (n ->> 'noads_until')::timestamptz > now() and (n ->> 'noads_until')::timestamptz <= now() + interval '24 hours',
    format('광고 없는 하루 — 50P · 하루 안 (%s)', n));
  perform pg_temp.ok(public.lite_noads_buy()::jsonb ->> 'reason' = 'already', '같은 날 다시 — already');
  v := public.lite_me()::jsonb;
  perform pg_temp.ok(v ->> 'noads_until' is not null and (v ->> 'points')::int = 10 and (v ->> 'today_points')::int = 2,
    format('lite_me — 광고 없음 · 쓴 포인트는 하루 상한에 세지 않는다 (%s)', v));
end $$;
reset role;
do $$ begin
  perform pg_temp.ok((select delta from economy.lite_points where user_id = 'e1440000-0000-0000-0000-000000000004' and kind = 'NOADS') = -50,
    '원장 — 광고 없는 하루 −50');
  perform pg_temp.ok((select noads_until from public.lite_accounts where user_id = 'e1440000-0000-0000-0000-000000000004')
                     = economy.game_day_start(economy.game_day(now()) + 1),
    '광고 없음은 다음 한국 자정까지');
end $$;

-- ── 8. 플러스 적기(엣지 함수 play-billing 의 몫) ─────────────────────────
do $$
declare x jsonb;
begin
  x := public.lite_plus_upsert('e1440000-0000-0000-0000-000000000006', 'lite_plus_monthly', 'tok-6', 'ACTIVE',
                               now() + interval '30 days', true, '{"orderId": "GPA.test"}')::jsonb;
  perform pg_temp.ok((x ->> 'ok')::boolean and (x ->> 'active')::boolean, format('Play 구매 — 살아 있음 (%s)', x));
  x := public.lite_plus_upsert('e1440000-0000-0000-0000-000000000006', 'lite_plus_monthly', 'tok-6-old', 'ACTIVE',
                               now() + interval '3 days', true, '{}')::jsonb;
  perform pg_temp.ok((select purchase_token from public.lite_plus where user_id = 'e1440000-0000-0000-0000-000000000006') = 'tok-6',
    '만료가 더 이른 예전 구매는 새 구독을 덮지 않는다');
  x := public.lite_plus_upsert(null, 'lite_plus_monthly', 'tok-6', 'CANCELED', now() + interval '30 days', false, '{}')::jsonb;
  perform pg_temp.ok((x ->> 'active')::boolean and x ->> 'user_id' = 'e1440000-0000-0000-0000-000000000006',
    format('실시간 알림(사람 없이 토큰으로) — 해지해도 낸 기간 끝까지 (%s)', x));
  x := public.lite_plus_upsert(null, 'lite_plus_monthly', 'tok-6', 'EXPIRED', now() - interval '1 minute', false, '{}')::jsonb;
  perform pg_temp.ok(not (x ->> 'active')::boolean, format('만료 — 끝 (%s)', x));
  x := public.lite_plus_upsert(null, 'lite_plus_monthly', 'tok-unknown', 'ACTIVE', now() + interval '1 day', true, '{}')::jsonb;
  perform pg_temp.ok(x ->> 'reason' = 'unknown_token', '모르는 토큰(사람 없이) — unknown_token');
end $$;
call pg_temp.must_fail($q$ select public.lite_plus_upsert('e1440000-0000-0000-0000-000000000005', 'lite_plus_monthly', 'tok-6', 'ACTIVE',
  now() + interval '30 days', true, '{}') $q$, '다른 사람에게 묶인 토큰 — token_taken');
call pg_temp.must_fail($q$ select economy.lite_plus_grant('nobody@test', 30) $q$, '없는 이메일 — 시험 지급 거절');
do $$
begin
  perform public.lite_plus_upsert('e1440000-0000-0000-0000-000000000006', 'lite_plus_monthly', 'tok-6', 'ACTIVE',
                                  now() + interval '30 days', true, '{}');
end $$;
call pg_temp.must_fail($q$ select economy.lite_plus_grant('lite-v2-f@test', 30) $q$, 'Play 구독이 살아 있으면 시험 지급으로 덮지 않는다');

-- ── 9. 권한 ─────────────────────────────────────────────────────
do $$ begin
  perform pg_temp.ok(not has_function_privilege('authenticated', 'public.lite_ad_ssv(uuid, uuid, text, text)', 'execute')
      and not has_function_privilege('anon', 'public.lite_ad_ssv(uuid, uuid, text, text)', 'execute')
      and not has_function_privilege('authenticated', 'public.lite_plus_upsert(uuid, text, text, text, timestamptz, boolean, jsonb)', 'execute')
      and not has_function_privilege('authenticated', 'economy.lite_plus_grant(text, integer)', 'execute')
      and not has_function_privilege('authenticated', 'economy.lite_credit(uuid, date, numeric)', 'execute')
      and not has_function_privilege('authenticated', 'economy.lite_ad_apply(uuid, uuid, text, uuid)', 'execute')
      and has_function_privilege('service_role', 'public.lite_ad_ssv(uuid, uuid, text, text)', 'execute')
      and has_function_privilege('service_role', 'public.lite_plus_upsert(uuid, text, text, text, timestamptz, boolean, jsonb)', 'execute')
      and has_function_privilege('authenticated', 'public.lite_ad_start(text, uuid)', 'execute')
      and has_function_privilege('authenticated', 'public.lite_ad_finish(uuid)', 'execute')
      and has_function_privilege('authenticated', 'public.lite_noads_buy()', 'execute')
      and not has_function_privilege('anon', 'public.lite_ad_start(text, uuid)', 'execute')
      and not has_function_privilege('anon', 'public.lite_noads_buy()', 'execute'),
    '권한 — 앱은 광고 시작 · 끝 · 광고 없는 하루만, 확인 · 플러스 적기는 서비스 역할만, 지급 · 셈은 서버 안');
  perform pg_temp.ok((select relrowsecurity from pg_class where oid = 'public.lite_plus'::regclass)
      and (select relrowsecurity from pg_class where oid = 'economy.lite_stamina'::regclass)
      and (select relrowsecurity from pg_class where oid = 'economy.lite_ad_tickets'::regclass)
      and not has_table_privilege('authenticated', 'public.lite_plus', 'INSERT')
      and not has_table_privilege('authenticated', 'public.lite_plus', 'UPDATE')
      and not has_table_privilege('authenticated', 'public.lite_plus', 'DELETE')
      and has_table_privilege('authenticated', 'public.lite_plus', 'SELECT'),
    '표 — RLS · 앱은 플러스 줄을 읽기만');
end $$;
set role authenticated;
call pg_temp.login('e1440000-0000-0000-0000-000000000006');
call pg_temp.must_fail($q$ select public.lite_plus_upsert(auth.uid(), 'lite_plus_monthly', 'tok-self', 'ACTIVE', now() + interval '1 year', true, '{}') $q$,
  '앱 역할은 플러스를 스스로 적지 못한다');
call pg_temp.must_fail($q$ select economy.lite_plus_grant('lite-v2-f@test', 365) $q$, '앱 역할은 시험 지급을 부르지 못한다');
call pg_temp.must_fail($q$ insert into public.lite_plus (user_id, product_id, purchase_token, state, expires_at)
  values (auth.uid(), 'x', 'tok-direct', 'ACTIVE', now() + interval '1 year') $q$, '앱 역할은 플러스 줄을 바로 쓰지 못한다');
call pg_temp.must_fail($q$ update public.lite_plus set expires_at = now() + interval '10 years' $q$, '앱 역할은 플러스 줄을 고치지 못한다');
call pg_temp.must_fail($q$ select * from economy.lite_ad_tickets $q$, '앱 역할은 광고 표를 읽지 못한다');
call pg_temp.must_fail($q$ update public.lite_accounts set point_frac = 0.99 $q$, '앱 역할은 나머지를 고치지 못한다');

-- ── 10. 라이트 계정만 지우기 — 체력 · 광고 표도, 플러스 줄은 남긴다 ─────────────
do $$
declare x jsonb;
begin
  perform public.lite_join();
  x := public.lite_account_delete()::jsonb;
  perform pg_temp.ok((x ->> 'ok')::boolean, format('라이트 계정 지우기 (%s)', x));
  perform pg_temp.ok((select count(*) from public.lite_plus) = 1, '플러스 줄은 남는다(Play 구독은 계속)');
end $$;
reset role;
do $$ begin
  perform pg_temp.ok(not exists (select 1 from economy.lite_ad_tickets where user_id = 'e1440000-0000-0000-0000-000000000006')
      and not exists (select 1 from economy.lite_stamina where user_id = 'e1440000-0000-0000-0000-000000000006'),
    '지우기 — 체력 · 광고 표도 지운다');
end $$;

-- ── 11. 레벨 다시 세기(한 번만) — 2만 보 기준으로 쌓인 걸음을 1만 보 기준으로, 올라가기만 ───────
do $$
declare v_id bigint;
begin
  delete from public.economy_settings where key = 'lite_v2_relevel_0144';
  update public.lite_shoes set level = 2, steps_in_level = 5000, total_steps = 25000
   where user_id = 'e1440000-0000-0000-0000-000000000004' returning id into v_id;
end $$;
do $$
declare n int;
begin
  n := economy.lite_v2_relevel_0144();
  perform pg_temp.ok(n >= 1, format('다시 세기 — %s켤레 올림', n));
  n := economy.lite_v2_relevel_0144();
  perform pg_temp.ok(n is null, '두 번째는 표시가 있어 건너뜀');
end $$;
do $$ begin
  perform pg_temp.ok((select level from public.lite_shoes where user_id = 'e1440000-0000-0000-0000-000000000004') = 3
      and (select steps_in_level from public.lite_shoes where user_id = 'e1440000-0000-0000-0000-000000000004') = 5000,
    '다시 세기 — 25,000보는 Lv3 · 5,000보');
  perform pg_temp.ok((select level from public.lite_shoes where user_id = 'e1440000-0000-0000-0000-000000000005') = 2,
    '이미 1만 보 기준으로 자란 신발은 그대로');
end $$;

\echo '  라이트 경제 2판 검사 끝'
