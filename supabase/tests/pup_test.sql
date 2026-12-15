-- 스댕이 키우기(0140 ~ 0143) — 경제 · 미션 · 상한 · 졸업 · 옮기기 · 꾸미기 · 테마 방 · 성격 · 친구 방 · 꼼수
--
--   supabase/tests/run.sh 가 coaching_test.sql 다음에 돌린다(같은 데이터베이스, 새 세션).
--   스위치(pup_economy_rule)는 OFF 로 올라간다 — 이 검사가 TEST · ON 으로 바꿔 보고 끝에 OFF 로 되돌린다.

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

create or replace function pg_temp.app(p_version text) returns void
language sql as $$
  select set_config('request.headers', case when p_version is null then '' else json_build_object('x-stepup-version', p_version)::text end, false);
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

-- 러닝 한 줄(걸음은 경로로 확인된 걸음과 같게)
create or replace function pg_temp.run(p_user uuid, p_start timestamptz, p_sec int, p_steps int, p_m float8,
                                       p_verdict text default 'CLEAN', p_gps boolean default true, p_tn int default null)
returns bigint language sql as $$
  insert into public.walk_sessions (user_id, started_at, ended_at, duration_sec, steps, backed_steps, reward_steps,
                                    gps_credit_m, verdict, gps_backed, together_n)
  values (p_user, p_start, p_start + make_interval(secs => p_sec), p_sec, p_steps, p_steps, p_steps, p_m, p_verdict, p_gps, p_tn)
  returning id
$$;

-- 어느 날의 시각(한국 날짜 + 시간)
create or replace function pg_temp.at(p_day date, p_hours numeric) returns timestamptz
language sql as $$ select economy.game_day_start(p_day) + make_interval(secs => p_hours * 3600) $$;

create or replace function pg_temp.today() returns date language sql as $$ select economy.game_day(now()) $$;

\echo ''
\echo '── 스댕이 키우기(0140 ~ 0143) ────────────────────────────────'

insert into auth.users (id, email, raw_app_meta_data) values
  ('5a000000-0000-0000-0000-000000000001', 'pup-a@test', '{"provider":"google"}'),
  ('5a000000-0000-0000-0000-000000000002', 'pup-b@test', '{"provider":"google"}'),
  ('5a000000-0000-0000-0000-000000000003', 'pup-c@test', '{"provider":"google"}'),
  ('5a000000-0000-0000-0000-000000000004', 'pup-d@test', '{"provider":"google"}'),
  ('5a000000-0000-0000-0000-000000000005', 'pup-e@test', '{"provider":"google"}'),
  ('5a000000-0000-0000-0000-000000000006', 'pup-f@test', '{"provider":"google"}'),
  ('5a000000-0000-0000-0000-000000000007', 'pup-g@test', '{"provider":"google"}'),
  ('5a000000-0000-0000-0000-000000000008', 'pup-h@test', '{"provider":"google"}'),
  ('5a000000-0000-0000-0000-000000000009', 'pup-i@test', '{"provider":"google"}'),
  ('5a000000-0000-0000-0000-00000000000a', 'pup-l@test', '{"provider":"google"}'),
  ('5a000000-0000-0000-0000-00000000000b', 'pup-m@test', '{"provider":"google"}'),
  ('5a000000-0000-0000-0000-00000000000c', 'pup-n@test', '{"provider":"google"}'),
  ('5a000000-0000-0000-0000-00000000000d', 'pup-q@test', '{"provider":"google"}'),
  ('5a000000-0000-0000-0000-00000000000e', 'pup-r@test', '{"provider":"google"}'),
  ('5a000000-0000-0000-0000-00000000000f', 'pup-s@test', '{"provider":"google"}'),
  ('5a000000-0000-0000-0000-000000000010', 'pup-t@test', '{"provider":"google"}'),
  ('5a000000-0000-0000-0000-000000000011', 'pup-v@test', '{"provider":"google"}')
on conflict (id) do nothing;
-- 가입 24시간이 지난 계정(N 만 새 계정) · D 만 시험 계정이 아니다
update public.profiles set created_at = now() - interval '5 days'
 where id::text like '5a000000-%' and id <> '5a000000-0000-0000-0000-00000000000c';
insert into economy.test_accounts (user_id)
select id from auth.users where id::text like '5a000000-%' and id <> '5a000000-0000-0000-0000-000000000004'
on conflict do nothing;

-- ════════════════════════════════════════════════════════════════════
-- 1 · 2 · 20  OFF 는 0129 그대로 · TEST 는 시험 계정만 · 예전 판은 0129 규칙
-- ════════════════════════════════════════════════════════════════════
do $$
declare
  a uuid := '5a000000-0000-0000-0000-000000000001';
  d uuid := '5a000000-0000-0000-0000-000000000004';
  r jsonb;
begin
  perform pg_temp.ok((select value #>> '{}' from public.economy_settings where key = 'pup_economy_rule') = 'OFF',
                     '0140 · 스위치는 OFF 로 올라간다');
  perform pg_temp.ok((select value #>> '{}' from public.economy_settings where key = 'pup_friend_view_rule') = 'OFF'
                     and (select value #>> '{}' from public.economy_settings where key = 'pup_heart_rule') = 'OFF'
                     and (select value #>> '{}' from public.economy_settings where key = 'pup_friend_rule') = 'OFF',
                     '0142 · 친구 · 하트 스위치도 OFF');
  perform pg_temp.as_user(a);
  perform pg_temp.app('40');
  r := public.pup_me();
  perform pg_temp.ok(r ->> 'economy' = 'false' and r ? 'points' and not r ? 'food', 'OFF · pup_me 는 0129 모양 + economy:false');
  r := public.pup_claim('ATTEND');
  perform pg_temp.ok(r = '{"on":true,"economy":false}'::jsonb or (r ->> 'economy') = 'false', 'OFF · 새 함수는 economy:false 만');
  perform pg_temp.ok(not exists (select 1 from economy.pup_ledger where user_id = a), 'OFF · 새 함수는 아무것도 쓰지 않는다');
  r := public.pup_feed();
  perform pg_temp.ok(r ->> 'fed' = 'MEAL' and (r ->> 'points')::int = 1, 'OFF · 밥 주기는 0129 규칙(새 판 머리글이어도)');
  delete from economy.pup_feeds where user_id = a;
  delete from economy.pup_rewards where user_id = a;
  delete from economy.pup_state where user_id = a;

  update public.economy_settings set value = '"TEST"' where key = 'pup_economy_rule';
  perform pg_temp.ok((public.pup_me() ->> 'economy')::boolean, 'TEST · 시험 계정은 economy:true');
  perform pg_temp.as_user(d);
  perform pg_temp.ok(public.pup_me() ->> 'economy' = 'false', 'TEST · 시험 계정이 아니면 economy:false');
  perform pg_temp.ok(public.pup_visit() ->> 'economy' = 'false'
                     and not exists (select 1 from economy.pup_state where user_id = d), 'TEST · 시험 계정 아니면 쓰기도 없다');
  update public.economy_settings set value = '"OFF"' where key = 'pup_rule';
  perform pg_temp.ok(public.pup_me() = '{"on":false}'::jsonb and public.pup_claim_all() = '{"on":false}'::jsonb,
                     'pup_rule OFF · {on:false}');
  update public.economy_settings set value = '"ON"' where key = 'pup_rule';
end $$;

-- ════════════════════════════════════════════════════════════════════
-- 21  pup_season_start — 다 크지 않았으면 거절 · 선물 코드 · 이름 · 상자 제한 날짜 · 첫 만남 선물
-- ════════════════════════════════════════════════════════════════════
do $$
declare
  b uuid := '5a000000-0000-0000-0000-000000000002';
  r jsonb;
begin
  perform pg_temp.as_user(b);
  perform pg_temp.app('33');
  r := public.pup_me();
  perform pg_temp.ok((r ->> 'need_season')::boolean and not exists (select 1 from economy.pup_state where user_id = b),
                     'pup_me 는 읽기만 — 행을 만들지 않고 need_season');
  perform pg_temp.ok(public.pup_season_start('', 'BOX') ->> 'reason' = 'name_empty', '이름 · 빈 이름 거절');
  perform pg_temp.ok(public.pup_season_start('가나다라마바사아자', 'BOX') ->> 'reason' = 'name_long', '이름 · 9글자 거절');
  perform pg_temp.ok(public.pup_season_start('콩<b>', 'BOX') ->> 'reason' = 'name_char', '이름 · 기호 거절');
  perform pg_temp.ok(public.pup_season_start('콩이', 'SUP') ->> 'reason' = 'bad_gift', '선물 코드 검사');
  update public.economy_settings set value = '28' where key = 'pup_gift_box_min_days';
  perform pg_temp.ok(public.pup_season_start('콩이', 'BOX') ->> 'reason' = 'box_days', '상자 제한 날짜 — 가입 28일 전엔 상자 선물 거절');
  update public.economy_settings set value = '0' where key = 'pup_gift_box_min_days';
  r := public.pup_season_start(' 콩이 ', 'BOX');
  perform pg_temp.ok((r ->> 'ok')::boolean and (r ->> 'season')::int = 1 and r ->> 'name' = '콩이', '첫 시즌 시작 · 이름 앞뒤 공백 지움');
  perform pg_temp.ok((r ->> 'food')::int = 6 and (r ->> 'ball')::int = 12 and r ->> 'cap_tier' = 'FIRST', '첫 만남 선물 사료 6 · 공 12 · 첫날 상한');
  perform pg_temp.ok(public.pup_season_start('두부', 'BOX') ->> 'reason' = 'not_ready', '다 크지 않았으면 새 시즌 거절');
  perform pg_temp.ok((public.pup_rename('Mochi') ->> 'name') = 'Mochi', '이름 바꾸기');
  perform pg_temp.ok(public.pup_rename('ねこ') ->> 'ok' = 'true' and public.pup_rename('小狗') ->> 'ok' = 'true', '이름 · 가나 · 한자 됨');
  perform pg_temp.ok((select count(*) from economy.pup_ledger where user_id = b and key = 'FIRST_MEET') = 1, '첫 만남 선물은 한 번');
end $$;

-- ════════════════════════════════════════════════════════════════════
-- 3 · 4 · 20  출석 하루 한 번 · 어제는 받고 그저께는 late · 예전 판 밥 주기는 0129
-- ════════════════════════════════════════════════════════════════════
do $$
declare
  a uuid := '5a000000-0000-0000-0000-000000000001';
  t date := pg_temp.today();
  r jsonb;
begin
  perform pg_temp.as_user(a);
  perform pg_temp.app('33');
  perform public.pup_season_start('하루', 'BOX');
  r := public.pup_feed();
  perform pg_temp.ok(r ->> 'fed' = 'MEAL' and r -> 'claimed' ->> 'code' = 'ATTEND' and (r -> 'claimed' ->> 'ball')::int = 2,
                     '새 판 pup_feed = 출석 받기(MEAL 행)');
  perform pg_temp.ok(exists (select 1 from economy.pup_feeds where user_id = a and day = t and kind = 'MEAL'), '출석은 MEAL 행을 남긴다');
  perform pg_temp.ok(public.pup_claim('ATTEND') ->> 'reason' = 'done', '출석 두 번째는 done');
  perform pg_temp.ok(public.pup_claim('ATTEND', t - 1) ->> 'reason' = 'late', '출석은 오늘만');
  perform pg_temp.run(a, pg_temp.at(t - 1, 10), 900, 2000, 2500);
  perform pg_temp.ok(public.pup_claim('RUN', t - 1) -> 'claimed' ->> 'code' = 'RUN', '어제 러닝은 오늘 받는다');
  perform pg_temp.run(a, pg_temp.at(t - 2, 10), 900, 2000, 2500);
  perform pg_temp.ok(public.pup_claim('RUN', t - 2) ->> 'reason' = 'late', '그저께 러닝은 late');
  perform pg_temp.ok(public.pup_claim('RUN', t + 1) ->> 'reason' = 'late', '내일 날짜는 거절');
  -- 예전 판(머리글 없음) — 새 경제인 사람은 출석 열쇠를 함께 쓴다: 새 판으로 이미 출석했으면 밥은 done
  update economy.pup_state set last_meal = t - 1 where user_id = a;
  perform pg_temp.app(null);
  r := public.pup_feed();
  perform pg_temp.ok(r ->> 'fed' is null and r ->> 'reason' in ('done', 'goal') and (r ->> 'points')::int = 0
                     and (select xp from economy.pup_state where user_id = a) = 0, '예전 판 pup_feed · 오늘 출석을 이미 받았으면 자라지 않는다');
  perform pg_temp.app('33');
end $$;

-- ════════════════════════════════════════════════════════════════════
-- 20  새 경제인 사람의 예전 판 pup_feed — 출석 · 목표 열쇠 공유 · 하루 상한 · 시즌 넘기기 · 졸업 선물 없음 · 시즌 바꿔도 하루 경험치 그대로
-- ════════════════════════════════════════════════════════════════════
insert into auth.users (id, email, raw_app_meta_data) values
  ('5a000000-0000-0000-0000-000000000013', 'pup-x@test', '{"provider":"google"}')
on conflict (id) do nothing;
update public.profiles set created_at = now() - interval '5 days' where id = '5a000000-0000-0000-0000-000000000013';
insert into economy.test_accounts (user_id) values ('5a000000-0000-0000-0000-000000000013') on conflict do nothing;
do $$
declare
  x uuid := '5a000000-0000-0000-0000-000000000013';
  t date := pg_temp.today();
  v_last int := economy.pup_last_points();
  v_per int := economy.pup_per_point();
  v_cap int;
  v_food int;
  v_ball int;
  v_xp int;
  v_xpday int;
  r jsonb;
begin
  perform pg_temp.ok((select value #>> '{}' from public.economy_settings where key = 'pup_economy_rule') = 'TEST', '(이 절은 TEST 로 돈다)');
  perform pg_temp.as_user(x);
  perform pg_temp.app('33');
  perform public.pup_season_start('옛판', 'BOX');
  perform pg_temp.app('32');
  -- 밥: 출석 열쇠를 쓰고 경험치 100
  r := public.pup_feed();
  perform pg_temp.ok(r ->> 'fed' = 'MEAL' and (select xp from economy.pup_state where user_id = x) = v_per
                     and exists (select 1 from economy.pup_ledger where user_id = x and key = 'M:' || t || ':ATTEND'),
                     '예전 판 밥 · 새 경제면 출석 열쇠(M:<날>:ATTEND)를 쓴다');
  perform pg_temp.ok((select xp_day from economy.pup_state where user_id = x) = v_per, '예전 판 밥 · 하루 경험치에 센다');
  perform pg_temp.app('33');
  select food, ball into v_food, v_ball from economy.pup_state where user_id = x;
  perform pg_temp.ok(public.pup_claim('ATTEND') ->> 'reason' = 'done'
                     and (select food = v_food and ball = v_ball from economy.pup_state where user_id = x),
                     '예전 판으로 밥을 줬으면 새 판 출석은 done(두 번 받지 않는다)');
  -- 간식: 목표 열쇠
  insert into economy.goal_days (user_id, day, goal, met_at) values (x, t, 6000, now())
  on conflict (user_id, day) do update set met_at = now();
  perform pg_temp.app('32');
  r := public.pup_feed();
  perform pg_temp.ok(r ->> 'fed' = 'SNACK' and exists (select 1 from economy.pup_ledger where user_id = x and key = 'M:' || t || ':GOAL'),
                     '예전 판 간식 · 목표 열쇠(M:<날>:GOAL)를 쓴다');
  perform pg_temp.app('33');
  perform pg_temp.ok(public.pup_claim('GOAL') ->> 'reason' = 'done', '예전 판으로 간식을 줬으면 새 판 목표는 done');
  -- 하루 상한: 상한까지 찼으면 밥을 줘도 자라지 않는다
  v_cap := economy.pup_day_cap(x, t);
  update economy.pup_state set xp_day = v_cap, xp_on = t, last_meal = t - 1, last_snack = t - 1 where user_id = x;
  delete from economy.pup_ledger where user_id = x and key in ('M:' || t || ':ATTEND', 'M:' || t || ':GOAL');
  select xp into v_xp from economy.pup_state where user_id = x;
  perform pg_temp.app('32');
  r := public.pup_feed();
  perform pg_temp.ok((select xp = v_xp and xp_day = v_cap from economy.pup_state where user_id = x),
                     '예전 판 밥 · 하루 상한을 넘겨 자라지 않는다');
  -- 다 컸으면: 시즌을 넘기지 않고 마지막 단계(졸업 선물)도 주지 않는다
  update economy.pup_state set points = v_last, xp = v_last * v_per, last_meal = t - 1 where user_id = x;
  delete from economy.pup_ledger where user_id = x and key = 'M:' || t || ':ATTEND';
  r := public.pup_feed();
  perform pg_temp.ok(r ->> 'fed' is null and r ->> 'reason' = 'grown'
                     and (select season = 1 from economy.pup_state where user_id = x)
                     and not exists (select 1 from economy.pup_rewards where user_id = x and stage = array_length(economy.pup_stage_points(), 1))
                     and (select graduated_at is null and gift = 'BOX' from economy.pup_seasons where user_id = x and season = 1),
                     '예전 판 밥 · 다 큰 새 경제 스댕이는 시즌을 넘기지 않고 졸업 선물을 주지 않는다');
  r := public.pup_feed();
  perform pg_temp.ok(r ->> 'fed' is null and (select season = 1 from economy.pup_state where user_id = x), '예전 판 밥 · 다시 불러도 그대로');
  -- 졸업은 새 판으로 · 새 시즌을 열어도 오늘 하루 경험치는 그대로
  perform pg_temp.app('33');
  perform pg_temp.ok((public.pup_graduate() ->> 'ok')::boolean, '졸업은 새 판 pup_graduate 로');
  select xp_day into v_xpday from economy.pup_state where user_id = x;
  r := public.pup_season_start('둘째', 'PACK');
  perform pg_temp.ok((r ->> 'ok')::boolean
                     and (select season = 2 and xp_day = v_xpday and xp_on = t from economy.pup_state where user_id = x),
                     '새 시즌 · 하루 경험치(xp_day)는 그대로 — 같은 날 상한을 다시 받지 않는다');
  perform pg_temp.ok(not (public.pup_me() ->> 'can_play')::boolean, '새 시즌 · 오늘 상한을 다 썼으면 놀기 불가');
end $$;

-- ════════════════════════════════════════════════════════════════════
-- 5 · 6 · 7 · 8  RUN · RUN2 · RUN_STEPS · WALK · GOAL 판정
-- ════════════════════════════════════════════════════════════════════
do $$
declare
  c uuid := '5a000000-0000-0000-0000-000000000003';
  t date := pg_temp.today();
  r jsonb;
begin
  perform pg_temp.as_user(c);
  perform pg_temp.run(c, pg_temp.at(t - 30, 9), 900, 2000, 2500, 'VOID');
  perform pg_temp.ok(not (economy.pup_mission_ready(c, 'RUN', t - 30) ->> 'ready')::boolean, 'RUN · VOID 불인정');
  perform pg_temp.run(c, pg_temp.at(t - 29, 9), 900, 2000, 2500, 'CLEAN', false);
  perform pg_temp.ok(not (economy.pup_mission_ready(c, 'RUN', t - 29) ->> 'ready')::boolean, 'RUN · 경로 없는 러닝 불인정');
  perform pg_temp.run(c, pg_temp.at(t - 28, 9), 900, 0, 0);
  perform pg_temp.ok(not (economy.pup_mission_ready(c, 'RUN', t - 28) ->> 'ready')::boolean, 'RUN · 걸음 0(폰을 두고 기록) 불인정');
  perform pg_temp.run(c, pg_temp.at(t - 27, 9), 540, 1500, 900);
  perform pg_temp.ok(not (economy.pup_mission_ready(c, 'RUN', t - 27) ->> 'ready')::boolean, 'RUN · 9분 900m 불인정');
  perform pg_temp.run(c, pg_temp.at(t - 26, 9), 600, 1500, 500);
  perform pg_temp.ok((economy.pup_mission_ready(c, 'RUN', t - 26) ->> 'ready')::boolean, 'RUN · 10분 인정');
  perform pg_temp.run(c, pg_temp.at(t - 25, 9), 300, 1500, 1000);
  perform pg_temp.ok((economy.pup_mission_ready(c, 'RUN', t - 25) ->> 'ready')::boolean, 'RUN · 1km 인정');
  perform pg_temp.run(c, pg_temp.at(t - 24, 9), 600, 1199, 2000);
  perform pg_temp.ok(not (economy.pup_mission_ready(c, 'RUN', t - 24) ->> 'ready')::boolean, 'RUN · 경로 걸음 1,200 미만 불인정');
  -- 23:50 시작 · 00:20 끝 — 전날로 센다, 다음 날 받기
  perform pg_temp.run(c, pg_temp.at(t, -10.0 / 60), 1800, 3000, 4000);
  perform pg_temp.ok((economy.pup_mission_ready(c, 'RUN', t - 1) ->> 'ready')::boolean
                     and not (economy.pup_mission_ready(c, 'RUN', t) ->> 'ready')::boolean, 'RUN · 자정 넘은 러닝은 시작한 날');
  perform pg_temp.ok(public.pup_claim('RUN', t - 1) ->> 'ok' = 'true', 'RUN · 자정 넘은 러닝을 다음 날 받는다');
  -- RUN2: 첫 러닝 끝 + 59분 / 61분
  perform pg_temp.run(c, pg_temp.at(t - 20, 8), 600, 1500, 1500);
  perform pg_temp.run(c, pg_temp.at(t - 20, 8) + interval '69 min', 600, 1500, 1500);
  perform pg_temp.ok(not (economy.pup_mission_ready(c, 'RUN2', t - 20) ->> 'ready')::boolean, 'RUN2 · 간격 59분 불인정');
  perform pg_temp.run(c, pg_temp.at(t - 19, 8), 600, 1500, 1500);
  perform pg_temp.run(c, pg_temp.at(t - 19, 8) + interval '71 min', 600, 1500, 1500);
  perform pg_temp.ok((economy.pup_mission_ready(c, 'RUN2', t - 19) ->> 'ready')::boolean, 'RUN2 · 간격 61분 인정');
  -- RUN_STEPS · WALK 경계
  perform pg_temp.run(c, pg_temp.at(t - 18, 8), 300, 2999, 100, 'FLAGGED');
  perform pg_temp.ok(not (economy.pup_mission_ready(c, 'RUN_STEPS', t - 18) ->> 'ready')::boolean, 'RUN_STEPS · 2,999 불인정');
  perform pg_temp.run(c, pg_temp.at(t - 17, 8), 300, 3000, 100, 'FLAGGED');
  perform pg_temp.ok((economy.pup_mission_ready(c, 'RUN_STEPS', t - 17) ->> 'ready')::boolean, 'RUN_STEPS · 3,000 인정');
  delete from public.daily_steps where user_id = c;
  insert into public.daily_steps (user_id, epoch_day, steps, goal) values
    (c, (t - 16) - date '1970-01-01', 1999, 6000), (c, (t - 15) - date '1970-01-01', 2000, 6000),
    (c, (t - 14) - date '1970-01-01', 5999, 6000), (c, (t - 13) - date '1970-01-01', 6000, 6000),
    (c, (t - 12) - date '1970-01-01', 9999, 6000), (c, (t - 11) - date '1970-01-01', 10000, 6000);
  perform pg_temp.ok(not (economy.pup_mission_ready(c, 'WALK2K', t - 16) ->> 'ready')::boolean
                     and (economy.pup_mission_ready(c, 'WALK2K', t - 15) ->> 'ready')::boolean
                     and not (economy.pup_mission_ready(c, 'WALK6K', t - 14) ->> 'ready')::boolean
                     and (economy.pup_mission_ready(c, 'WALK6K', t - 13) ->> 'ready')::boolean
                     and not (economy.pup_mission_ready(c, 'WALK10K', t - 12) ->> 'ready')::boolean
                     and (economy.pup_mission_ready(c, 'WALK10K', t - 11) ->> 'ready')::boolean, 'WALK · 2천 · 6천 · 1만 경계');
  -- GOAL: met_at · SNACK 행
  insert into economy.goal_days (user_id, day, goal, met_at) values (c, t, 6000, null)
  on conflict (user_id, day) do update set met_at = null;
  perform pg_temp.ok(public.pup_claim('GOAL') ->> 'reason' = 'not_ready', 'GOAL · 채우기 전 거절');
  update economy.goal_days set met_at = now() where user_id = c and day = t;
  r := public.pup_claim('GOAL');
  perform pg_temp.ok(r ->> 'ok' = 'true' and exists (select 1 from economy.pup_feeds where user_id = c and day = t and kind = 'SNACK')
                     and (r ->> 'snack_today')::boolean, 'GOAL · 받으면 SNACK 행');
  -- 걷기는 활동 신호가 아니다
  perform pg_temp.ok(not economy.pup_activity_on(c, t - 11), 'WALK 는 활동 신호가 아니다(폰 걸음)');
  -- 30일 VOID 세 번 — RUN 은 CLEAN 만
  perform pg_temp.run(c, pg_temp.at(t - 5, 9), 900, 2000, 2500, 'FLAGGED');
  perform pg_temp.ok((economy.pup_mission_ready(c, 'RUN', t - 5) ->> 'ready')::boolean, 'VOID 가 적으면 FLAGGED 도 인정');
  perform pg_temp.run(c, pg_temp.at(t - 6, 9), 100, 10, 10, 'VOID');
  perform pg_temp.run(c, pg_temp.at(t - 7, 9), 100, 10, 10, 'VOID');
  perform pg_temp.ok(not (economy.pup_mission_ready(c, 'RUN', t - 5) ->> 'ready')::boolean, '30일 VOID 세 번이면 FLAGGED 불인정');
end $$;

-- ════════════════════════════════════════════════════════════════════
-- 9  TOGETHER — 늦게 정산된 together_n 도 · 같은 세션 두 번 안 됨 · 혼자 30분
-- ════════════════════════════════════════════════════════════════════
do $$
declare
  q uuid := '5a000000-0000-0000-0000-00000000000d';
  t date := pg_temp.today();
  v_id bigint;
begin
  perform pg_temp.as_user(q);
  perform public.pup_season_start('함께', 'BOX');
  v_id := pg_temp.run(q, pg_temp.at(t - 1, 9), 900, 2000, 2500);
  perform pg_temp.ok(public.pup_claim('TOGETHER', t - 1) ->> 'reason' = 'not_ready', 'TOGETHER · 정산 전엔 아님');
  update public.walk_sessions set together_n = 3 where id = v_id;   -- 다음 날 정산
  perform pg_temp.ok(public.pup_claim('TOGETHER') ->> 'ok' = 'true', 'TOGETHER · 다음 날 정산된 함께 달리기 인정');
  perform pg_temp.ok(exists (select 1 from economy.pup_ledger where user_id = q and key = 'T:' || v_id), 'TOGETHER · 세션 열쇠');
  perform pg_temp.ok(public.pup_claim('TOGETHER', t - 1) ->> 'reason' = 'not_ready', 'TOGETHER · 같은 세션 두 번 안 됨');
  perform pg_temp.run(q, pg_temp.at(t - 1, 15), 1800, 4000, 5000);
  perform pg_temp.ok(public.pup_claim('TOGETHER', t - 1) ->> 'ok' = 'true', 'TOGETHER · 혼자 30분 인정');
end $$;

-- ════════════════════════════════════════════════════════════════════
-- 10 · 11 · 12 · 13  먹이기 · 놀기 · 상한 · 같은 요청 번호 · 단계 보상 한 번
-- ════════════════════════════════════════════════════════════════════
do $$
declare
  e uuid := '5a000000-0000-0000-0000-000000000005';
  t date := pg_temp.today();
  r jsonb;
  q1 uuid := gen_random_uuid();
  q2 uuid := gen_random_uuid();
begin
  perform pg_temp.as_user(e);
  perform public.pup_season_start('상한', 'BOX');
  -- 먹이기: 배부름 100 을 넘지 않고 남은 사료는 그대로
  r := public.pup_eat(10, q1);
  perform pg_temp.ok((r -> 'ate' ->> 'n')::int = 5 and (r ->> 'fullness')::int = 100 and (r ->> 'food')::int = 1,
                     'pup_eat · 배부름 100 까지(5개) · 남은 사료 1');
  r := public.pup_eat(10, q1);
  perform pg_temp.ok((r ->> 'replay')::boolean and (r ->> 'food')::int = 1, 'pup_eat · 같은 요청 번호는 한 번만');
  perform pg_temp.ok(public.pup_eat(1, gen_random_uuid()) ->> 'reason' = 'full', 'pup_eat · 가득이면 거절');
  -- 첫날(첫 만남 날) 300
  update economy.pup_state set ball = 100 where user_id = e;
  r := public.pup_play(1, q2);
  perform pg_temp.ok((r -> 'played' ->> 'xp')::int = 20 and (r -> 'played' ->> 'doubled')::int = 1, 'pup_play · 배부를 때 20');
  r := public.pup_play(1, q2);
  perform pg_temp.ok((r ->> 'replay')::boolean and (r ->> 'ball')::int = 99, 'pup_play · 같은 요청 번호는 한 번만 차감');
  update economy.pup_state set fullness = 0 where user_id = e;
  r := public.pup_play(1, gen_random_uuid());
  perform pg_temp.ok((r -> 'played' ->> 'xp')::int = 10, 'pup_play · 배고플 때 10');
  update economy.pup_state set fullness = 10 where user_id = e;
  r := public.pup_me();
  perform pg_temp.ok((r ->> 'bowl')::int = 1 and r ->> 'mood' = 'FULL', '배부름 10 = 그릇 1 · FULL');
  update economy.pup_state set fullness = 0 where user_id = e;
  r := public.pup_play(50, gen_random_uuid());
  perform pg_temp.ok((r ->> 'xp_day')::int = 300 and r ->> 'cap_tier' = 'FIRST', '첫 시즌 첫날 300 에서 멈춤');
  perform pg_temp.ok(public.pup_play(1, gen_random_uuid()) ->> 'reason' = 'cap', '첫날 상한 뒤 cap');
  perform pg_temp.ok((r ->> 'ball')::int = 98 - (r -> 'played' ->> 'n')::int, '남은 공 보존');
  perform pg_temp.ok((r ->> 'points')::int = (r ->> 'xp')::int / 100, 'points = floor(xp / 100)');
  -- 활동 없는 날(첫날이 지남) — 100 에서 정확히
  update economy.pup_ledger set day = t - 3 where user_id = e and key = 'FIRST_MEET';
  update economy.pup_state set xp_day = 0 where user_id = e;
  r := public.pup_play(50, gen_random_uuid());
  perform pg_temp.ok((r ->> 'xp_day')::int = 100 and r ->> 'cap_tier' = 'BASE', '활동 없는 날 100 에서 정확히 멈춤');
  perform pg_temp.ok(public.pup_play(1, gen_random_uuid()) ->> 'reason' = 'base_cap', '활동 없는 날 상한 뒤 base_cap');
  -- 활동한 날 200
  perform pg_temp.run(e, pg_temp.at(t, 0.5), 900, 2000, 2500);
  r := public.pup_play(50, gen_random_uuid());
  perform pg_temp.ok((r ->> 'xp_day')::int = 200 and r ->> 'cap_tier' = 'FULL', '활동한 날 200');
  perform pg_temp.ok(exists (select 1 from economy.pup_ledger where user_id = e and key = 'BOOST:' || t), '활동한 날 덤 열쇠');
  perform pg_temp.ok((economy.pup_cap_info(e, t + 1) ->> 'tier') = 'BASE', '오늘 쓴 덤은 내일 다시 쓰지 않는다');
  -- 단계 보상은 한 번(같은 열쇠)
  perform pg_temp.ok((select count(*) from economy.pup_rewards where user_id = e group by stage order by 1 desc limit 1) = 1
                     and (select count(*) from economy.box_awards where user_id = e and source = 'PUP:1:3') <= 1, '단계 보상 열쇠 중복 없음');
  -- 마지막 기준을 넘지 않는다
  update economy.pup_state set xp = 2990, points = 29, xp_day = 0 where user_id = e;
  delete from economy.pup_ledger where user_id = e and key like 'BOOST:%';
  r := public.pup_play(5, gen_random_uuid());
  perform pg_temp.ok((r ->> 'xp')::int = 3000 and (r ->> 'points')::int = 30 and (r ->> 'reached_last')::boolean, '마지막 기준에서 멈춤');
  perform pg_temp.ok(public.pup_play(1, gen_random_uuid()) ->> 'reason' = 'grown', '다 크면 grown');
  -- 16: 쓰기 · 읽기 어디서도 7단계 보상이 먼저 나가지 않는다
  perform public.pup_visit();
  perform public.pup_me();
  perform public.pup_feed();
  perform pg_temp.ok(not exists (select 1 from economy.pup_rewards where user_id = e and stage = 7), 'ON · 7단계 보상은 졸업 때만');
  perform pg_temp.ok((public.pup_me() ->> 'ready_to_graduate')::boolean, '다 크면 ready_to_graduate');
end $$;

-- 어제 활동의 덤 — 오늘 200 한 번
do $$
declare
  f uuid := '5a000000-0000-0000-0000-000000000006';
  t date := pg_temp.today();
  r jsonb;
begin
  perform pg_temp.as_user(f);
  perform public.pup_season_start('어제', 'BOX');
  update economy.pup_ledger set day = t - 3 where user_id = f and key = 'FIRST_MEET';
  perform pg_temp.run(f, pg_temp.at(t - 1, 10), 900, 2000, 2500);
  update economy.pup_state set ball = 100 where user_id = f;
  r := public.pup_play(50, gen_random_uuid());
  perform pg_temp.ok((r ->> 'xp_day')::int = 200, '어제 활동의 덤으로 오늘 200');
  perform pg_temp.ok(exists (select 1 from economy.pup_ledger where user_id = f and key = 'BOOST:' || (t - 1) and day = t), '어제 덤 열쇠는 오늘 쓴 날');
  perform pg_temp.ok((economy.pup_cap_info(f, t + 1) ->> 'tier') = 'BASE', '덤은 한 번');
end $$;

-- ════════════════════════════════════════════════════════════════════
-- 14  24시간 안 계정 — 사료 · 공은 받고 상자 · 아이템은 기다렸다가 다음 쓰기에서
-- ════════════════════════════════════════════════════════════════════
do $$
declare
  n uuid := '5a000000-0000-0000-0000-00000000000c';
  r jsonb;
  v_created timestamptz;
begin
  perform pg_temp.as_user(n);
  r := public.pup_season_start('새싹', 'BOX');
  perform pg_temp.ok((r ->> 'food')::int = 6 and (r ->> 'account_new')::boolean, '새 계정 · 사료 · 공은 받는다');
  update economy.pup_state set xp = 700, points = 7 where user_id = n;
  r := public.pup_visit();
  perform pg_temp.ok(not exists (select 1 from economy.pup_rewards where user_id = n) and jsonb_array_length(r -> 'new_rewards') = 0,
                     '새 계정 · 단계 보상은 기다린다');
  select created_at into v_created from public.profiles where id = n;
  perform pg_temp.ok((r ->> 'account_ready_at')::timestamptz = v_created + interval '24 hours', 'account_ready_at = 가입 + 24시간');
  update public.profiles set created_at = now() - interval '2 days' where id = n;
  r := public.pup_visit();
  perform pg_temp.ok(jsonb_array_length(r -> 'new_rewards') = 2
                     and (select count(*) from public.user_items i where i.user_id = n) >= 1, '24시간 뒤 다음 쓰기에서 밀린 보상(2 · 3단계)');
end $$;

-- ════════════════════════════════════════════════════════════════════
-- 15 · 17  졸업 선물 BOX · PACK · DECO(가진 것은 건너뜀) · 두 번 불러도 한 번 · 모르는 보상 · 꺼진 아이템 대체
-- ════════════════════════════════════════════════════════════════════
do $$
declare
  g uuid := '5a000000-0000-0000-0000-000000000007';
  h uuid := '5a000000-0000-0000-0000-000000000008';
  i uuid := '5a000000-0000-0000-0000-000000000009';
  r jsonb;
  v_items int;
begin
  perform pg_temp.as_user(g);
  perform public.pup_season_start('상자', 'BOX');
  perform pg_temp.ok(public.pup_graduate() ->> 'reason' = 'not_ready', '졸업 · 다 크기 전 거절');
  update economy.pup_state set xp = 3000, points = 30 where user_id = g;
  r := public.pup_graduate();
  perform pg_temp.ok(r -> 'gift' ->> 'reward' = 'BOX:GIFT' and (r ->> 'seasons_done')::int = 1
                     and exists (select 1 from economy.box_awards where user_id = g and source = 'PUP:1:7' and kind = 'GIFT'), '졸업 · BOX → 상급 상자 1');
  r := public.pup_graduate();
  perform pg_temp.ok((r ->> 'replay')::boolean and (r ->> 'seasons_done')::int = 1
                     and (select count(*) from economy.box_awards where user_id = g and source like 'PUP:1:7%') = 1, '졸업 · 두 번 불러도 한 번');
  perform pg_temp.ok((r ->> 'need_season')::boolean and not (r ->> 'ready_to_graduate')::boolean, '졸업 뒤 need_season');

  perform pg_temp.as_user(h);
  perform public.pup_season_start('꾸러미', 'PACK');
  select coalesce(sum(qty), 0) into v_items from public.user_items where user_id = h;
  update economy.pup_state set xp = 3000, points = 30 where user_id = h;
  perform public.pup_graduate();
  perform pg_temp.ok((select coalesce(sum(qty), 0) from public.user_items where user_id = h) - v_items
                     = 5 + 3 /* 2 · 4 · 6 단계 */, '졸업 · PACK → 아이템 5');

  perform pg_temp.as_user(i);
  insert into economy.pup_deco_owned (user_id, code, source) values (i, 'CROWN', 'TEST');
  r := public.pup_season_start('왕관', 'DECO');
  perform pg_temp.ok(r ->> 'gift_reward_planned' = 'SET:WINTER', '졸업 · DECO 는 가진 것(왕관)을 건너뛴다');
  update economy.pup_state set xp = 3000, points = 30 where user_id = i;
  r := public.pup_graduate();
  perform pg_temp.ok(exists (select 1 from economy.pup_deco_owned where user_id = i and code = 'SANTA_HAT')
                     and exists (select 1 from economy.pup_deco_owned where user_id = i and code = 'SCARF'), '졸업 · 겨울 세트');

  -- 17: 모르는 보상 글 · 꺼진 아이템
  perform pg_temp.ok(not economy.pup_reward_valid('FOO:1') and not economy.pup_reward_valid('ITEM:NOPE')
                     and not economy.pup_reward_valid('DECO:NOPE') and not economy.pup_reward_valid('PACK:NOPE=1')
                     and economy.pup_reward_valid('PACK:RUN_BOOSTER=2,ENERGY_DRINK=2,DURABILITY_RESET=1')
                     and economy.pup_reward_valid('FOOD:3,BALL:5'), '보상 글 검사');
  perform pg_temp.ok(economy.pup_give(i, 'TEST:X', 'FOO:1', current_date) ->> 'given' = 'false', '모르는 보상은 주지 않는다');
end $$;

do $$
declare
  a uuid := '5a000000-0000-0000-0000-000000000001';
  r jsonb;
  v_food int;
begin
  perform pg_temp.as_user(a);
  update public.economy_settings set value = value || '{"2":"ITEM:NOPE"}' where key = 'pup_stage_rewards';
  update economy.pup_state set xp = 300, points = 3 where user_id = a;
  delete from economy.pup_rewards where user_id = a;
  r := public.pup_visit();
  perform pg_temp.ok(not exists (select 1 from economy.pup_rewards where user_id = a and stage = 2), '모르는 보상 글은 기록도 지급도 없다');
  update public.economy_settings set value = value || '{"2":"ITEM:ENERGY_DRINK"}' where key = 'pup_stage_rewards';
  update economy.item_kinds set enabled = false where kind = 'ENERGY_DRINK';
  select food into v_food from economy.pup_state where user_id = a;
  update economy.pup_state set ball = 5, xp = 290, points = 2, xp_day = 0 where user_id = a;
  delete from economy.pup_rewards where user_id = a and stage = 3;
  r := public.pup_play(1, gen_random_uuid());
  perform pg_temp.ok((r ->> 'food')::int = v_food + 5 and (r -> 'new_rewards' -> 0 ->> 'substituted')::boolean,
                     '꺼진 아이템은 대체 · 놀기 뒤 덮어쓰기로 사라지지 않는다');
  update economy.item_kinds set enabled = true where kind = 'ENERGY_DRINK';
end $$;

-- ════════════════════════════════════════════════════════════════════
-- 18 · 19  옮기기 — 0129 에서 다 큰 계정 · 끄는 동안 시즌을 넘긴 계정
-- ════════════════════════════════════════════════════════════════════
do $$
declare
  l uuid := '5a000000-0000-0000-0000-00000000000a';
  m uuid := '5a000000-0000-0000-0000-00000000000b';
  t date := pg_temp.today();
  r jsonb;
begin
  -- 0129 에서 30점 다 큰 계정(배지는 0129 가 셌다)
  insert into economy.pup_state (user_id, season, points, last_meal, seasons_done) values (l, 1, 30, t - 1, 1);
  insert into economy.pup_feeds (user_id, day, kind, season) values (l, t - 30, 'MEAL', 1);
  insert into economy.pup_rewards (user_id, season, stage, reward) select l, 1, s, 'BOX:FREE' from generate_series(1, 7) s;
  perform pg_temp.as_user(l);
  r := public.pup_me();
  perform pg_temp.ok((r ->> 'xp')::int = 3000 and not exists (select 1 from economy.pup_seasons where user_id = l), '옮기기 전 pup_me 는 계산만');
  r := public.pup_visit();
  perform pg_temp.ok((r ->> 'need_season')::boolean and (r ->> 'seasons_done')::int = 1
                     and exists (select 1 from economy.pup_ledger where user_id = l and key = 'GRAD:1'), '옮기기 · 다 큰 0129 계정은 need_season · 배지 그대로');
  r := public.pup_season_start('둘째', 'PACK');
  perform pg_temp.ok((r ->> 'season')::int = 2 and (r ->> 'xp')::int = 0 and (r ->> 'seasons_done')::int = 1, '옮긴 뒤 새 시즌');

  -- 켠 채 키우다 끄고, 0129 규칙으로 시즌을 넘긴 뒤 다시 켬
  perform pg_temp.as_user(m);
  perform public.pup_season_start('끄기', 'BOX');
  update economy.pup_state set xp = 2900, points = 29, last_meal = t - 1 where user_id = m;
  update public.economy_settings set value = '"OFF"' where key = 'pup_economy_rule';
  perform pg_temp.app(null);
  r := public.pup_feed();
  perform pg_temp.ok((r ->> 'completed')::boolean and (r ->> 'seasons_done')::int = 1, 'OFF · 0129 규칙으로 다 키움');
  update economy.pup_state set last_meal = t - 1 where user_id = m;
  r := public.pup_feed();
  perform pg_temp.ok((r ->> 'season')::int = 2 and (r ->> 'points')::int = 1, 'OFF · 다음 밥에 새 시즌');
  update public.economy_settings set value = '"TEST"' where key = 'pup_economy_rule';
  perform pg_temp.app('33');
  r := public.pup_visit();
  perform pg_temp.ok((r ->> 'seasons_done')::int = 1 and (r ->> 'xp')::int = 100 and not (r ->> 'need_season')::boolean
                     and (select count(*) from economy.pup_ledger where user_id = m and key like 'GRAD:%') = 1, 'OFF → ON · 졸업 한 번 · 줄지 않음');
end $$;

-- ════════════════════════════════════════════════════════════════════
-- 22  RLS · 앱 역할은 새 표를 직접 못 읽고 못 쓴다 · 내부 함수도 못 부른다
-- ════════════════════════════════════════════════════════════════════
\o /dev/null
select pg_temp.as_user('5a000000-0000-0000-0000-000000000001');
set role authenticated;
call pg_temp.must_fail('select * from economy.pup_ledger', 'RLS · pup_ledger 직접 읽기 거절');
call pg_temp.must_fail('select * from economy.pup_seasons', 'RLS · pup_seasons 직접 읽기 거절');
call pg_temp.must_fail('insert into economy.pup_deco_owned (user_id, code, source) values (auth.uid(), ''CROWN'', ''X'')', 'RLS · pup_deco_owned 직접 쓰기 거절');
call pg_temp.must_fail('select * from economy.pup_photos', 'RLS · pup_photos 직접 읽기 거절');
call pg_temp.must_fail('select * from economy.pup_prop_uses', 'RLS · pup_prop_uses 직접 읽기 거절');
call pg_temp.must_fail('insert into economy.pup_hearts (user_id, friend_id, day) values (auth.uid(), auth.uid(), current_date)', 'RLS · pup_hearts 직접 쓰기 거절');
call pg_temp.must_fail('select economy.pup_give(auth.uid(), ''X'', ''BALL:999'', current_date)', '내부 함수 pup_give 는 앱이 못 부른다');
call pg_temp.must_fail('select economy.pup_quests_of(auth.uid())', '내부 함수 pup_quests_of 는 앱이 못 부른다');
select pg_temp.ok((public.pup_me() ->> 'economy')::boolean, '앱 역할 · pup_me 는 부른다');
reset role;
\o
do $$
begin
  perform pg_temp.ok((select provolatile from pg_proc where oid = 'public.pup_me()'::regprocedure) = 's'
                     and (select provolatile from pg_proc where oid = 'economy.pup_view_econ(uuid)'::regprocedure) = 's',
                     'pup_me · pup_view_econ 은 stable(쓰기 없음)');
end $$;

-- ════════════════════════════════════════════════════════════════════
-- 24  쌓이는 공 — 3시간 전 0 · 3시간 1 · 9시간 2(최대) · 하루 4 뒤 거절 · 자정 뒤 다시
-- ════════════════════════════════════════════════════════════════════
do $$
declare
  r uuid := '5a000000-0000-0000-0000-00000000000e';
  t date := pg_temp.today();
  x jsonb;
begin
  perform pg_temp.as_user(r);
  perform public.pup_season_start('공', 'BOX');
  update economy.pup_state set pile_from = now() - interval '2 hours 59 minutes' where user_id = r;
  perform pg_temp.ok((economy.pup_pile_state(r) ->> 'ready_n')::int = 0, '쌓이는 공 · 3시간 전 0');
  update economy.pup_state set pile_from = now() - interval '3 hours' where user_id = r;
  perform pg_temp.ok((economy.pup_pile_state(r) ->> 'ready_n')::int = 1, '쌓이는 공 · 3시간 1');
  update economy.pup_state set pile_from = now() - interval '9 hours' where user_id = r;
  perform pg_temp.ok((economy.pup_pile_state(r) ->> 'ready_n')::int = 2, '쌓이는 공 · 9시간 2(최대)');
  x := public.pup_claim('PILE');
  perform pg_temp.ok((x -> 'claimed' ->> 'ball')::int = 2, '쌓이는 공 받기');
  update economy.pup_state set pile_from = now() - interval '6 hours' where user_id = r;
  perform pg_temp.ok((public.pup_claim('PILE') -> 'claimed' ->> 'ball')::int = 2, '쌓이는 공 · 하루 4 까지');
  update economy.pup_state set pile_from = now() - interval '6 hours' where user_id = r;
  perform pg_temp.ok(public.pup_claim('PILE') ->> 'reason' = 'not_ready', '쌓이는 공 · 하루 4 뒤 거절');
  update economy.pup_ledger set key = replace(key, 'P:' || t, 'P:' || (t - 1)), day = t - 1 where user_id = r and key like 'P:%';
  perform pg_temp.ok((economy.pup_pile_state(r) ->> 'ready_n')::int = 2, '쌓이는 공 · 자정 뒤 다시');
  -- 한꺼번에 받기
  x := public.pup_claim_all();
  perform pg_temp.ok(jsonb_array_length(x -> 'claimed') >= 2
                     and exists (select 1 from jsonb_array_elements(x -> 'claimed') e where e ->> 'code' = 'ATTEND')
                     and exists (select 1 from jsonb_array_elements(x -> 'claimed') e where e ->> 'code' = 'PILE'), 'pup_claim_all · 출석 · 쌓인 공');
  perform pg_temp.ok(jsonb_array_length(public.pup_claim_all() -> 'claimed') = 0, 'pup_claim_all · 두 번째는 없음');
end $$;

-- ════════════════════════════════════════════════════════════════════
-- 25 · 27  도장 · 주 보상 3/5/7 · 지난주는 이번 주까지 · REPAIR_W(태운 신발 수리비 제외)
-- ════════════════════════════════════════════════════════════════════
do $$
declare
  b uuid := '5a000000-0000-0000-0000-000000000002';
  v_prev date := economy.game_week(pg_temp.today()) - 7;
  d int;
  r jsonb;
begin
  perform pg_temp.as_user(b);
  perform pg_temp.app('33');
  update public.economy_settings set value = '"TEST"' where key = 'pup_economy_rule';
  if not exists (select 1 from economy.pup_state where user_id = b and season >= 1) then
    perform public.pup_season_start('도장', 'BOX');
  end if;
  -- 지난주: 엿새는 출석, 하루는 들르지 않고 러닝만(활동 신호로 도장)
  for d in 0 .. 5 loop
    insert into economy.pup_ledger (user_id, key, day, food, ball) values (b, 'M:' || (v_prev + d) || ':ATTEND', v_prev + d, 1, 2)
    on conflict do nothing;
  end loop;
  perform pg_temp.run(b, pg_temp.at(v_prev + 6, 9), 900, 2000, 2500);
  perform pg_temp.ok(economy.pup_stamp(b, v_prev + 6) and economy.pup_stamps(b, v_prev) = 7, '도장 · 들르지 않은 날도 활동 신호로');
  perform pg_temp.ok(public.pup_week_claim(v_prev, 4) ->> 'reason' = 'bad_n', '주 보상 · 3 · 5 · 7 만');
  if pg_temp.today() = v_prev + 7 then
    perform pg_temp.ok(public.pup_me() -> 'week' -> 'prev' -> 'claimable' = '[3,5,7]'::jsonb, '주 보상 · 월요일엔 지난주가 claimable');
    r := public.pup_week_claim(v_prev, 3);
    perform pg_temp.ok((r ->> 'ok')::boolean, '주 보상 3 · 지난주는 다음 주 월요일에 받는다');
    perform pg_temp.ok((public.pup_week_claim(v_prev, 5) ->> 'ok')::boolean and (public.pup_week_claim(v_prev, 7) ->> 'ok')::boolean, '주 보상 5 · 7');
    perform pg_temp.ok(public.pup_week_claim(v_prev, 3) ->> 'reason' = 'done', '주 보상은 한 번씩');
  else
    perform pg_temp.ok(public.pup_week_claim(v_prev, 3) ->> 'reason' = 'late', '주 보상 · 지난주는 월요일이 지나면 late');
    perform pg_temp.ok(public.pup_me() -> 'week' -> 'prev' -> 'claimable' = '[]'::jsonb, '주 보상 · 월요일이 지나면 지난주 claimable 비움');
  end if;
  -- 이번 주(요일 상관없이 — 도장 1개 보상을 잠깐 더해 본다)
  update public.economy_settings set value = value || '{"1":"FOOD:1"}' where key = 'pup_week_rewards';
  insert into economy.pup_ledger (user_id, key, day) values (b, 'M:' || pg_temp.today() || ':ATTEND', pg_temp.today()) on conflict do nothing;
  perform pg_temp.ok((public.pup_week_claim(v_prev + 7, 1) ->> 'ok')::boolean, '주 보상 · 이번 주 받기');
  perform pg_temp.ok(public.pup_week_claim(v_prev + 7, 1) ->> 'reason' = 'done', '주 보상 · 이번 주도 한 번');
  update public.economy_settings set value = value - '1' where key = 'pup_week_rewards';
  perform pg_temp.ok(public.pup_week_claim(v_prev - 7, 3) ->> 'reason' = 'late', '두 주 전 보상은 late');
  -- REPAIR_W(이번 주)
  insert into public.sup_ledger (user_id, kind, amount, ref) values (b, 'SPEND_REPAIR', -1, 'burnwear:999');
  perform pg_temp.ok(public.pup_claim('REPAIR_W') ->> 'reason' = 'not_ready', 'REPAIR_W · 태운 신발 수리비는 불인정');
  insert into public.sup_ledger (user_id, kind, amount) values (b, 'SPEND_REPAIR', -1);
  perform pg_temp.ok((public.pup_claim('REPAIR_W') ->> 'ok')::boolean, 'REPAIR_W · SUP 수리 인정');
  perform pg_temp.ok(public.pup_claim('REPAIR_W') ->> 'reason' = 'done', 'REPAIR_W · 한 주 한 번');
end $$;

-- ════════════════════════════════════════════════════════════════════
-- 26  도전 과제(시작 뒤) · 기념품(평생 · 처음 넘은 거리) · 교환대(값 · 요청 번호 · 가짐 · 모자람) · 이벤트 기간
-- ════════════════════════════════════════════════════════════════════
do $$
declare
  q uuid := '5a000000-0000-0000-0000-00000000000d';
  t date := pg_temp.today();
  r jsonb;
  x1 uuid := gen_random_uuid();
  v_m int;
begin
  perform pg_temp.as_user(q);
  -- 시작 전 러닝(기념품만 센다)
  perform pg_temp.run(q, now() - interval '3 days', 900, 2000, 2500);
  perform public.pup_season_start('도전', 'BOX');
  perform pg_temp.ok((select (e ->> 'progress')::int from jsonb_array_elements(public.pup_quests() -> 'quests') e where e ->> 'code' = 'Q_RUN3') = 0,
                     '도전 과제 · 시작 전 러닝은 세지 않는다');
  perform pg_temp.run(q, now() - interval '50 minutes', 600, 2000, 1500);
  perform pg_temp.run(q, now() - interval '30 minutes', 600, 2000, 1500);
  perform pg_temp.ok(public.pup_quest_claim('Q_RUN3') ->> 'reason' = 'not_ready', '도전 과제 · 모자라면 거절');
  perform pg_temp.run(q, now() - interval '12 minutes', 600, 2000, 1500);
  r := public.pup_quest_claim('Q_RUN3');
  perform pg_temp.ok((r ->> 'ok')::boolean and exists (select 1 from economy.pup_deco_owned where user_id = q and code = 'SCARF'), '도전 과제 · 받으면 꾸미기');
  perform pg_temp.ok(public.pup_quest_claim('Q_RUN3') ->> 'reason' = 'done', '도전 과제 · 평생 한 번');
  perform pg_temp.ok(public.pup_quest_claim('Q_NOPE') ->> 'reason' = 'unknown', '도전 과제 · 모르는 코드');
  -- 기념품: 평생 기준(시작 전 러닝도)
  r := public.pup_quest_claim('MEM_1K');
  select n into v_m from economy.pup_ledger where user_id = q and key = 'MEM:MEM_1K';
  perform pg_temp.ok((r ->> 'ok')::boolean and v_m = 2500, '기념품 · 처음 넘은 러닝의 거리');
  perform pg_temp.run(q, now() - interval '1 minute', 30, 100, 5100);
  perform pg_temp.ok((select n from economy.pup_ledger where user_id = q and key = 'MEM:MEM_1K') = 2500, '기념품 · 받은 거리는 바뀌지 않는다');
  perform pg_temp.ok(public.pup_quest_claim('MEM_1K') ->> 'reason' = 'done', '기념품 · 한 번');
  -- 교환대
  update economy.pup_state set ball = 100 where user_id = q;
  r := public.pup_exchange('ROPE', x1);
  perform pg_temp.ok((r ->> 'ok')::boolean and (select ball from economy.pup_state where user_id = q) = 60, '교환대 · 값 차감');
  r := public.pup_exchange('ROPE', x1);
  perform pg_temp.ok(coalesce((r ->> 'replay')::boolean, false) and (select ball from economy.pup_state where user_id = q) = 60, '교환대 · 같은 요청 번호는 한 번');
  perform pg_temp.ok(public.pup_exchange('ROPE', gen_random_uuid()) ->> 'reason' = 'owned', '교환대 · 가진 것 거절');
  update economy.pup_state set ball = 5 where user_id = q;
  perform pg_temp.ok(public.pup_exchange('SQUEAK', gen_random_uuid()) ->> 'reason' = 'short', '교환대 · 공 모자람');
  perform pg_temp.ok(public.pup_exchange('CROWN', gen_random_uuid()) ->> 'reason' = 'unknown', '교환대 · 파는 것만');
  -- 이벤트 기간(해마다 · 해를 넘김)
  perform pg_temp.ok(economy.pup_event_window('12-01', '02-28', date '2027-01-10') is not null
                     and economy.pup_event_window('12-01', '02-28', date '2026-11-30') is null
                     and economy.pup_event_window('03-15', '04-30', date '2027-04-30') is not null
                     and economy.pup_event_window('03-15', '04-30', date '2027-05-01') is null,
                     '이벤트 기간 · 해마다 · 해를 넘김');
  perform pg_temp.ok(not exists (select 1 from jsonb_array_elements(public.pup_quests() -> 'quests') e where e ->> 'code' in ('Q_DAYS100', 'Q_KM150')),
                     '2차 줄은 보이지 않는다');
end $$;

-- ════════════════════════════════════════════════════════════════════
-- 28  꾸미기(0141) — 색 · 1단계와 2차 입히기 · 자리 · 옮김 · 교환 값 · 방 색 · 자동 진열 · 사진
-- ════════════════════════════════════════════════════════════════════
do $$
declare
  s uuid := '5a000000-0000-0000-0000-00000000000f';
  r jsonb;
begin
  perform pg_temp.as_user(s);
  perform public.pup_season_start('꾸미', 'BOX');
  perform pg_temp.ok(public.pup_color_set('RED') ->> 'reason' = 'bad_color' and (public.pup_color_set('PINK') ->> 'ok')::boolean, '내 색 · 정해진 것만');
  insert into economy.pup_deco_owned (user_id, code, source) values (s, 'SCARF', 'TEST'), (s, 'EARMUFF', 'TEST'), (s, 'RUG', 'TEST')
  on conflict do nothing;
  perform pg_temp.ok(public.pup_deco_wear('NECK', 'SCARF') ->> 'reason' = 'lv1', '입히기 · 1단계 거절');
  update economy.pup_state set xp = 300, points = 3 where user_id = s;
  perform pg_temp.ok(public.pup_deco_wear('HEAD', 'EARMUFF') ->> 'reason' = 'phase2', '입히기 · 2차 소품 거절');
  perform pg_temp.ok(public.pup_deco_wear('HEAD', 'CROWN') ->> 'reason' = 'not_owned', '입히기 · 안 가진 것 거절');
  perform pg_temp.ok(public.pup_deco_wear('FACE', 'SCARF') ->> 'reason' = 'bad_slot', '입히기 · 칸이 다르면 거절');
  perform pg_temp.ok(public.pup_deco_wear('NECK', 'SCARF', 4) ->> 'reason' = 'bad_color', '입히기 · 색 번호 1 ~ 3');
  r := public.pup_deco_wear('NECK', 'SCARF', 2);
  perform pg_temp.ok((r ->> 'ok')::boolean and (select wear -> 'NECK' ->> 'code' from economy.pup_state where user_id = s) = 'SCARF', '입히기 · 색과 함께');
  perform public.pup_deco_wear('NECK', null);
  perform pg_temp.ok((select coalesce(wear -> 'NECK', 'null'::jsonb) from economy.pup_state where user_id = s) = 'null'::jsonb, '벗기기');
  -- 자리
  perform pg_temp.ok(public.pup_room_place('sofa', '{"code":"RUG"}') ->> 'reason' = 'bad_spot', '자리 · 모르는 자리');
  perform pg_temp.ok(public.pup_room_place('floor_l', '{"code":"DOGHOUSE"}') ->> 'reason' = 'not_owned', '자리 · 안 가진 소품');
  perform pg_temp.ok(public.pup_room_place('bowl_mat', '{"code":"RUG"}') ->> 'reason' = 'bad_kind', '자리 · 밥그릇 받침은 매트만');
  perform public.pup_room_place('floor_l', '{"code":"RUG","c":2}');
  r := public.pup_room_place('floor_r', '{"code":"RUG","c":1}');
  perform pg_temp.ok((select coalesce(room_slots -> 'floor_l', 'null'::jsonb) = 'null'::jsonb and room_slots -> 'floor_r' ->> 'code' = 'RUG'
                        from economy.pup_state where user_id = s), '자리 · 같은 소품은 옮긴다');
  insert into economy.pup_deco_owned (user_id, code, source) values (s, 'PAW_MAT', 'TEST') on conflict do nothing;
  perform pg_temp.ok((public.pup_room_place('bowl_mat', '{"code":"PAW_MAT"}') ->> 'ok')::boolean, '자리 · 발도장 매트는 받침에');
  -- 교환 값(0141 · 0142 뒤)
  perform pg_temp.ok((select (value ->> 'ROUND_GLASSES')::int = 80 and (value ->> 'RT_RIVER')::int = 150 and (value ->> 'RT_FOREST')::int = 150
                        from public.economy_settings where key = 'pup_exchange'), '교환대 값 · 0141 · 0142');
  -- 방 색
  perform pg_temp.ok(public.pup_room_color_set('TH_SKY') ->> 'reason' = 'not_owned' and (public.pup_room_color_set('TH_BASE') ->> 'ok')::boolean,
                     '방 색 · 가진 것만(기본은 늘)');
  -- 자동 진열 — 놓인 것이 3개 미만일 때만
  update economy.pup_state set room_slots = '{}' where user_id = s;
  perform economy.pup_give(s, 'TEST:A', 'ROOM:TTPLUSH', current_date);
  perform pg_temp.ok((select count(*) from jsonb_each((select room_slots from economy.pup_state where user_id = s)) e where e.value <> 'null'::jsonb) = 1,
                     '자동 진열 · 빈칸에');
  update economy.pup_state set room_slots = '{"floor_l":{"code":"RUG"},"floor_r":{"code":"TTPLUSH"},"back":{"code":"PAW_MAT"}}' where user_id = s;
  perform economy.pup_give(s, 'TEST:B', 'ROOM:DISC', current_date);
  perform pg_temp.ok(not exists (select 1 from jsonb_each((select room_slots from economy.pup_state where user_id = s)) e where e.value ->> 'code' = 'DISC'),
                     '자동 진열 · 3개면 보관함');
  -- 사진: 단계마다 한 줄
  perform public.pup_photo_save();
  perform public.pup_photo_save();
  update economy.pup_state set xp = 700, points = 7 where user_id = s;
  perform public.pup_photo_save();
  perform pg_temp.ok((select count(*) from economy.pup_photos where user_id = s) = 2, '사진 · 단계마다 한 줄(덮어씀)');
  -- 목록에 2차 소품은 없다
  r := public.pup_deco_list();
  perform pg_temp.ok(not exists (select 1 from jsonb_array_elements(r -> 'items') e where e ->> 'code' = 'EARMUFF')
                     and exists (select 1 from jsonb_array_elements(r -> 'items') e where e ->> 'code' = 'SCARF'), '꾸미기 목록 · 2차 숨김');
end $$;

-- ════════════════════════════════════════════════════════════════════
-- 30.10.4  성격 · 테마 방 · 첫 고르기 · 대표 소품 · 소품 점수 · 좋아하는 소품 · 졸업 스냅샷 · 친구 방
-- ════════════════════════════════════════════════════════════════════
do $$
declare
  t uuid := '5a000000-0000-0000-0000-000000000010';
  v uuid := '5a000000-0000-0000-0000-000000000011';
  d date := pg_temp.today();
  r jsonb;
  v_id bigint;
begin
  perform pg_temp.as_user(t);
  perform public.pup_season_start('테마', 'BOX');
  perform pg_temp.ok(public.pup_persona_set('LAZY') ->> 'reason' = 'bad_persona', '성격 코드 검사');
  perform pg_temp.ok(public.pup_persona_set('BRAVE') ->> 'reason' = 'lv1', '성격 · 1단계 거절');
  update economy.pup_state set xp = 300, points = 3 where user_id = t;
  perform pg_temp.ok((public.pup_persona_set('BRAVE') ->> 'ok')::boolean, '성격 저장');
  perform pg_temp.ok(public.pup_room_theme_set('RT_RIVER') ->> 'reason' = 'not_owned' and public.pup_room_theme_set('RT_NOPE') ->> 'reason' = 'bad_theme'
                     and (public.pup_room_theme_set('RT_BASE') ->> 'ok')::boolean, '테마 · 안 가진 것 거절 · 기본은 늘');
  perform pg_temp.ok(public.pup_room_theme_pick('RT_RIVER') ->> 'reason' = 'stage', '첫 고르기 · 3단계 전 거절');
  update economy.pup_state set xp = 700, points = 7 where user_id = t;
  perform pg_temp.ok(public.pup_room_theme_pick('RT_SNOW') ->> 'reason' = 'bad_theme', '첫 고르기 · 강변 · 숲 밖 거절');
  update economy.pup_state set room_slots = '{}' where user_id = t;
  r := public.pup_room_theme_pick('RT_RIVER');
  perform pg_temp.ok((r ->> 'ok')::boolean and exists (select 1 from economy.pup_deco_owned where user_id = t and code = 'TENT')
                     and exists (select 1 from jsonb_each((select room_slots from economy.pup_state where user_id = t)) e where e.value ->> 'code' = 'TENT'),
                     '첫 고르기 · 대표 소품을 주고 빈칸에 놓는다');
  perform pg_temp.ok(public.pup_room_theme_pick('RT_FOREST') ->> 'reason' = 'done', '첫 고르기 · 평생 한 번');
  perform pg_temp.ok((public.pup_room_theme_set('RT_RIVER') ->> 'ok')::boolean, '가진 테마로 바꾸기');
  -- 소품 점수
  perform pg_temp.ok(public.pup_prop_log(d - 2, '{"TENT":{"tap":1}}') ->> 'reason' = 'bad_day', '소품 점수 · 이틀 전 거절');
  perform public.pup_prop_log(d, '{"TENT":{"tap":1,"self":2},"NOPE":{"tap":2}}');
  perform pg_temp.ok((select tap = 1 and self = 2 from economy.pup_prop_uses where user_id = t and code = 'TENT' and day = d)
                     and not exists (select 1 from economy.pup_prop_uses where user_id = t and code = 'NOPE'), '소품 점수 · 가진 것만');
  perform public.pup_prop_log(d, '{"TENT":{"tap":0,"self":1}}');
  perform pg_temp.ok((select tap = 1 and self = 2 from economy.pup_prop_uses where user_id = t and code = 'TENT' and day = d), '소품 점수 · 같은 날 큰 값만');
  perform public.pup_prop_log(d, '{"TENT":{"tap":9,"self":99}}');
  perform pg_temp.ok((select tap = 2 and self = 6 from economy.pup_prop_uses where user_id = t and code = 'TENT' and day = d), '소품 점수 · 하루 상한');
  perform pg_temp.ok(economy.pup_fav_prop(t, 1) is null, '좋아하는 소품 · 점수가 모자라면 없음');
  perform public.pup_prop_log(d - 1, '{"TENT":{"tap":2,"self":6}}');
  perform pg_temp.ok(economy.pup_fav_prop(t, 1) = 'TENT', '좋아하는 소품 · 점수를 넘기면');
  r := public.pup_me();
  perform pg_temp.ok(r ->> 'room_theme' = 'RT_RIVER' and r ->> 'persona' = 'BRAVE', 'pup_me · 테마 · 성격');
  -- 칸이 차 있으면 대표 소품은 보관함
  perform pg_temp.as_user(v);
  perform public.pup_season_start('친구', 'BOX');
  update economy.pup_state set room_slots = '{"floor_l":{"code":"X"},"floor_r":{"code":"Y"},"back":{"code":"Z"}}' where user_id = v;
  perform economy.pup_give(v, 'TEST:RT', 'THEME:RT_FOREST', current_date);
  perform pg_temp.ok(exists (select 1 from economy.pup_deco_owned where user_id = v and code = 'LEAF_PILE')
                     and not exists (select 1 from jsonb_each((select room_slots from economy.pup_state where user_id = v)) e where e.value ->> 'code' = 'LEAF_PILE'),
                     '대표 소품 · 놓인 것이 3개면 보관함');
  update economy.pup_state set room_slots = '{}' where user_id = v;
  -- 졸업 스냅샷
  perform pg_temp.as_user(t);
  update economy.pup_state set xp = 3000, points = 30 where user_id = t;
  perform public.pup_graduate();
  perform pg_temp.ok((select persona = 'BRAVE' and room_theme = 'RT_RIVER' and fav_prop = 'TENT'
                        from economy.pup_seasons where user_id = t and season = 1), '졸업 스냅샷 · 성격 · 테마 · 좋아하는 소품');
  -- 친구 방
  perform pg_temp.ok(public.pup_friends() ->> 'reason' = 'off', '친구 방 · 스위치 OFF 면 거절');
  update public.economy_settings set value = '"ON"' where key = 'pup_friend_view_rule';
  v_id := pg_temp.run(t, now() - interval '2 days', 1800, 4000, 5000, 'CLEAN', true, 2);
  update public.walk_sessions set party_id = 5900001 where id = v_id;
  perform pg_temp.ok(jsonb_array_length(public.pup_friends() -> 'friends') = 0, '친구 방 · 같이 달리지 않았으면 없음');
  perform pg_temp.ok(public.pup_friend_room(v) ->> 'reason' = 'not_friend', '친구 방 · 친구가 아니면 거절');
  v_id := pg_temp.run(v, now() - interval '2 days', 1800, 4000, 5000, 'CLEAN', true, 2);
  update public.walk_sessions set party_id = 5900001 where id = v_id;
  r := public.pup_friends();
  perform pg_temp.ok(jsonb_array_length(r -> 'friends') = 1, '친구 방 · 같이 달린 사람');
  perform pg_temp.ok(not (r -> 'friends' -> 0 ?| array['points', 'xp', 'food', 'ball', 'hearts', 'fullness']), '친구 목록 · 숫자 칸 없음');
  insert into economy.pup_ledger (user_id, key, day, n) values (v, 'MEM:MEM_1K', d, 2537) on conflict do nothing;
  r := public.pup_friend_room(v);
  perform pg_temp.ok((r ->> 'ok')::boolean and not (r::text ~ '"(points|xp|food|ball|hearts|fullness)"'), '친구 방 · 점수 · 재화 · 하트 수 없음');
  perform pg_temp.ok(r -> 'room' -> 'mem' = '["MEM_1K"]'::jsonb and position('2537' in r::text) = 0,
                     '친구 방 · 기념품은 코드만(달린 거리 없음)');
  insert into public.user_blocks (blocker_id, blocked_id) values (v, t);
  perform pg_temp.ok(public.pup_friend_room(v) ->> 'reason' = 'not_friend', '친구 방 · 막은 사이는 안 보인다');
  delete from public.user_blocks where blocker_id = v and blocked_id = t;
  update public.economy_settings set value = '"OFF"' where key = 'pup_friend_view_rule';
end $$;

-- ════════════════════════════════════════════════════════════════════
-- 0143  졸업 선물 고르기 칸 · 주 보상 표 · 게이지 반 넘김(HALF) · 방 사진 앨범 읽기(내 것만)
-- ════════════════════════════════════════════════════════════════════
insert into auth.users (id, email, raw_app_meta_data) values
  ('5a000000-0000-0000-0000-000000000015', 'pup-x2@test', '{"provider":"google"}'),
  ('5a000000-0000-0000-0000-000000000016', 'pup-y2@test', '{"provider":"google"}')
on conflict (id) do nothing;
update public.profiles set created_at = now() - interval '5 days'
 where id in ('5a000000-0000-0000-0000-000000000015', '5a000000-0000-0000-0000-000000000016');
insert into economy.test_accounts (user_id) values ('5a000000-0000-0000-0000-000000000015'), ('5a000000-0000-0000-0000-000000000016')
on conflict do nothing;
do $$
declare
  x uuid := '5a000000-0000-0000-0000-000000000015';
  y uuid := '5a000000-0000-0000-0000-000000000016';
  d uuid := '5a000000-0000-0000-0000-000000000004';
  r jsonb;
  v_food int;
  v_ball int;
begin
  update public.economy_settings set value = '"TEST"' where key = 'pup_economy_rule';
  perform pg_temp.app('40');
  perform pg_temp.as_user(x);
  -- 선물 고르기 칸 · 주 보상 표(시즌 전에도)
  r := public.pup_me();
  perform pg_temp.ok((select jsonb_agg(e ->> 'gift') from jsonb_array_elements(r -> 'gift_options') e) = '["BOX","PACK","DECO"]'::jsonb
                     and r -> 'gift_options' -> 0 ->> 'reward' = 'BOX:GIFT' and r -> 'gift_options' -> 2 ->> 'reward' = 'DECO_ORDER'
                     and not exists (select 1 from jsonb_array_elements(r -> 'gift_options') e where e -> 'locked_until' <> 'null'::jsonb),
                     '0143 · gift_options 차례 BOX · PACK · DECO · 잠김 없음');
  perform pg_temp.ok(r -> 'week' -> 'rewards' = (select value from public.economy_settings where key = 'pup_week_rewards')
                     and r -> 'week' ? 'stamps' and r -> 'week' ? 'monday', '0143 · week.rewards 는 설정 그대로 · 예전 칸도 그대로');
  perform pg_temp.ok(r -> 'half' = 'null'::jsonb, '0143 · 시즌 전 half 는 null');
  update public.economy_settings set value = '28' where key = 'pup_gift_box_min_days';
  r := public.pup_me();
  perform pg_temp.ok((r -> 'gift_options' -> 0 ->> 'locked_until')::timestamptz
                       = (select created_at + interval '28 days' from public.profiles where id = x)
                     and r -> 'gift_options' -> 1 -> 'locked_until' = 'null'::jsonb
                     and public.pup_season_start('엑스', 'BOX') ->> 'box_ready_at' is not null,
                     '0143 · 상자 잠김 시각 = box_days 와 같은 값(가입 + 28일)');
  update public.economy_settings set value = '0' where key = 'pup_gift_box_min_days';
  -- 게이지 반 넘김
  r := public.pup_season_start('엑스', 'BOX');
  perform pg_temp.ok((r ->> 'ok')::boolean and r ? 'gift_options' and r -> 'week' ? 'rewards' and r -> 'half' = 'null'::jsonb,
                     '0143 · 쓰기 응답(pup_out)에도 세 칸 · 1단계 half null');
  perform pg_temp.ok(public.pup_half_seen(1) ->> 'reason' = 'stage', 'HALF · 1단계는 stage 거절');
  update economy.pup_state set xp = 300, points = 3 where user_id = x;
  r := public.pup_me();
  perform pg_temp.ok(r -> 'half' = '{"stage":2,"ready":false}'::jsonb, 'HALF · 2단계 0% 는 ready false');
  perform pg_temp.ok(public.pup_half_seen(2) ->> 'reason' = 'not_ready', 'HALF · 50% 전 not_ready');
  perform pg_temp.ok(public.pup_half_seen(3) ->> 'reason' = 'stage' and public.pup_half_seen(null) ->> 'reason' = 'stage', 'HALF · 지금 단계가 아니면 stage');
  update economy.pup_state set xp = 500, points = 5 where user_id = x;
  r := public.pup_me();
  perform pg_temp.ok(r -> 'half' = '{"stage":2,"ready":true}'::jsonb, 'HALF · 50% 면 ready true');
  select food, ball into v_food, v_ball from economy.pup_state where user_id = x;
  r := public.pup_half_seen(2);
  perform pg_temp.ok((r ->> 'ok')::boolean and r -> 'half' = '{"stage":2,"ready":false}'::jsonb, 'HALF · 본 뒤 ready false');
  perform pg_temp.ok((public.pup_half_seen(2) ->> 'ok')::boolean
                     and (select count(*) from economy.pup_ledger where user_id = x and key = 'HALF:1:2') = 1,
                     'HALF · 다시 불러도 같은 답 · 원장 한 줄');
  perform pg_temp.ok((select food = v_food and ball = v_ball from economy.pup_state where user_id = x)
                     and (select food = 0 and ball = 0 and xp = 0 from economy.pup_ledger where user_id = x and key = 'HALF:1:2'),
                     'HALF · 보상 없음');
  -- 방 사진 앨범 — 내 것만
  r := public.pup_photos();
  perform pg_temp.ok((r ->> 'ok')::boolean and (r ->> 'season')::int = 1 and r -> 'photos' = '[]'::jsonb, '사진 앨범 · 아직 없음');
  perform public.pup_color_set('MINT');
  perform public.pup_photo_save();
  perform pg_temp.as_user(y);
  perform public.pup_season_start('와이', 'BOX');
  perform public.pup_photo_save();
  perform pg_temp.as_user(x);
  r := public.pup_photos(null);
  perform pg_temp.ok(jsonb_array_length(r -> 'photos') = 1 and (r -> 'photos' -> 0 ->> 'stage')::int = 2 and r -> 'photos' -> 0 ? 'at'
                     and r -> 'seasons' = '[1]'::jsonb, '사진 앨범 · 내 사진 하나(남의 사진 없음)');
  perform pg_temp.ok((select array_agg(k order by k) from jsonb_object_keys(r -> 'photos' -> 0 -> 'state') k)
                       = array['color', 'name', 'persona', 'room_color', 'room_slots', 'room_theme', 'wear']
                     and r -> 'photos' -> 0 -> 'state' ->> 'color' = 'MINT' and r -> 'photos' -> 0 -> 'state' ->> 'name' = '엑스',
                     '사진 앨범 · state 는 pup_photo_state 그대로(일곱 키)');
  perform pg_temp.ok((public.pup_photos(1) ->> 'ok')::boolean and public.pup_photos(2) ->> 'reason' = 'season'
                     and public.pup_photos(0) ->> 'reason' = 'season', '사진 앨범 · 지난 · 지금 시즌만');
  update public.economy_settings set value = '"OFF"' where key = 'pup_photo_rule';
  perform pg_temp.ok(public.pup_photos() ->> 'reason' = 'off', '사진 앨범 · pup_photo_rule OFF 면 off');
  update public.economy_settings set value = '"ON"' where key = 'pup_photo_rule';
  -- 다 자람이면 half null
  update economy.pup_state set xp = 3000, points = 30 where user_id = x;
  perform pg_temp.ok(public.pup_me() -> 'half' = 'null'::jsonb and public.pup_half_seen(7) ->> 'reason' = 'stage', 'HALF · 다 자라면 null · stage');
  -- 새 경제 밖이면 아무것도 쓰지 않는다
  perform pg_temp.as_user(d);
  perform pg_temp.ok(public.pup_half_seen(2) ->> 'economy' = 'false' and public.pup_photos() ->> 'economy' = 'false'
                     and not exists (select 1 from economy.pup_ledger where user_id = d and key like 'HALF:%'), '0143 · 새 경제 밖이면 economy:false');
end $$;
\o /dev/null
select pg_temp.as_user('5a000000-0000-0000-0000-000000000015');
set role authenticated;
call pg_temp.must_fail('select economy.pup_half_of(auth.uid(), ''{}''::jsonb)', '0143 · 안쪽 pup_half_of 는 앱이 못 부른다');
call pg_temp.must_fail('select economy.pup_gift_options(auth.uid())', '0143 · 안쪽 pup_gift_options 는 앱이 못 부른다');
select pg_temp.ok((public.pup_photos() ->> 'ok')::boolean and (public.pup_me() ? 'gift_options'), '0143 · 앱 역할 · pup_photos · pup_me 는 부른다');
reset role;
\o

-- ════════════════════════════════════════════════════════════════════
-- 26장 꼼수 — 나중에 VOID 가 되어도 회수 없음 · 계정 삭제는 cascade · 운영자 손잡이
-- ════════════════════════════════════════════════════════════════════
do $$
declare
  c uuid := '5a000000-0000-0000-0000-000000000003';
  r uuid := '5a000000-0000-0000-0000-00000000000e';
  v_ball int;
begin
  select ball into v_ball from economy.pup_state where user_id = c;
  update public.walk_sessions set verdict = 'VOID' where user_id = c;
  perform pg_temp.ok((select ball from economy.pup_state where user_id = c) = v_ball, '나중에 VOID 가 되어도 받은 것은 회수하지 않는다');
  delete from auth.users where id = r;
  perform pg_temp.ok(not exists (select 1 from economy.pup_state where user_id = r) and not exists (select 1 from economy.pup_ledger where user_id = r)
                     and not exists (select 1 from economy.pup_seasons where user_id = r), '계정 삭제 · 스댕이 줄도 지운다');
  perform pg_temp.ok((economy.ops_setting_rule('pup_economy_rule')).kind = 'choice'
                     and (economy.ops_setting_rule('pup_stage_rewards')).kind = 'rewards'
                     and (economy.ops_setting_rule('pup_xp_day_cap')).kind = 'num', '운영자 손잡이');
end $$;

-- 동시 호출 검사(run.sh)를 위한 사람 — 공 하나
insert into auth.users (id, email, raw_app_meta_data) values ('5a000000-0000-0000-0000-000000000012', 'pup-w@test', '{"provider":"google"}')
on conflict (id) do nothing;
update public.profiles set created_at = now() - interval '5 days' where id = '5a000000-0000-0000-0000-000000000012';
insert into economy.test_accounts (user_id) values ('5a000000-0000-0000-0000-000000000012') on conflict do nothing;
do $$
begin
  perform pg_temp.as_user('5a000000-0000-0000-0000-000000000012');
  perform public.pup_season_start('동시', 'BOX');
  update economy.pup_state set ball = 1, fullness = 0 where user_id = '5a000000-0000-0000-0000-000000000012';
end $$;
update public.economy_settings set value = '"OFF"' where key = 'pup_economy_rule';
update public.economy_settings set value = '"OFF"' where key = 'pup_friend_view_rule';
\echo '  스댕이 키우기 검사 끝'
