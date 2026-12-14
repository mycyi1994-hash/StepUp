-- 긴급 퀘스트(0146) — 켜기 · 그날의 퀘스트 · 참여 · 퀘스트 러닝(에너지 · 내구도 · SUP 되돌림) · 완주 · 경험치 2배 · 상자 · 운영자
--
--   supabase/tests/run.sh 가 challenge_test.sql 다음에 돌린다(같은 데이터베이스, 새 세션).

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

-- 0.000025 도/초 ≈ 시속 10km. 경도는 사람마다 조금씩 다르게(같은 경로 검사)
create or replace function pg_temp.track(p_start timestamptz, p_secs int, p_dps numeric)
returns text language sql as $$
  select string_agg(
    format('%s,%s,%s',
      (36.5 + i * p_dps)::numeric(12, 6),
      (128 + (abs(hashtext(coalesce(current_setting('request.jwt.claim.sub', true), ''))) % 49 + 1) * 0.0000001)::numeric(12, 7),
      (extract(epoch from p_start) * 1000)::bigint + i * 1000),
    ';' order by i)
  from generate_series(0, p_secs, 5) i
$$;

\echo '── 긴급 퀘스트(0146) ────────────────────────────────────────'

insert into auth.users (id, email, raw_app_meta_data) values
  ('c5000000-0000-0000-0000-000000000001', 'uq-a@test', '{"provider":"google"}'),
  ('c5000000-0000-0000-0000-000000000002', 'uq-b@test', '{"provider":"google"}'),
  ('c5000000-0000-0000-0000-000000000003', 'uq-c@test', '{"provider":"google"}');

do $$
declare
  a uuid := 'c5000000-0000-0000-0000-000000000001';
  b uuid := 'c5000000-0000-0000-0000-000000000002';
  c uuid := 'c5000000-0000-0000-0000-000000000003';
  u uuid;
begin
  foreach u in array array[a, b, c] loop
    perform pg_temp.as_user(u);
    perform public.economy_bootstrap();
  end loop;
  perform pg_temp.as_user(null);
  update public.profiles set created_at = now() - interval '40 days' where id in (a, b, c);
  -- a 는 시험 계정, b 는 테스트 APK(판 이름 -test), c 는 스토어 앱 33
  insert into economy.test_accounts (user_id) values (a) on conflict do nothing;
  insert into public.app_clients (user_id, version_code, version_name) values (b, 33, '1.23.1-test'), (c, 33, '1.23.1')
  on conflict (user_id) do update set version_code = excluded.version_code, version_name = excluded.version_name;
end $$;

do $$
declare
  a uuid := 'c5000000-0000-0000-0000-000000000001';
  b uuid := 'c5000000-0000-0000-0000-000000000002';
  c uuid := 'c5000000-0000-0000-0000-000000000003';
  j jsonb;
  q economy.urgent_quests;
begin
  -- 꺼져 있으면 아무에게도 없다
  perform pg_temp.as_user(a);
  j := public.urgent_quest_now();
  perform pg_temp.ok(j ->> 'enabled' = 'false', '꺼져 있으면(OFF) 퀘스트가 없다');

  -- TEST: 시험 계정 · 테스트 APK 만
  update public.economy_settings set value = '"TEST"' where key = 'urgent_quest_rule';
  perform pg_temp.ok(economy.urgent_quest_for(a) and economy.urgent_quest_for(b) and not economy.urgent_quest_for(c),
    'TEST 는 시험 계정 · 테스트 APK 만');
  update public.economy_settings set value = '"ON"' where key = 'urgent_quest_rule';
  perform pg_temp.ok(not economy.urgent_quest_for(c), 'ON 이어도 예전 판(33)에는 없다');
  update public.app_clients set version_code = 34 where user_id = c;
  perform pg_temp.ok(economy.urgent_quest_for(c), 'ON 이고 새 판(34)이면 열린다');
  update public.economy_settings set value = '"TEST"' where key = 'urgent_quest_rule';

  -- 그날의 퀘스트 — 19 ~ 22시 사이에 열고 15 ~ 30분 모집, 늘 00초. 한 번만 만든다
  q := economy.urgent_quest_today();
  perform pg_temp.ok(extract(hour from q.open_at at time zone 'Asia/Seoul') between 19 and 21
      and extract(second from q.open_at) = 0 and extract(second from q.start_at) = 0
      and q.start_at - q.open_at between interval '15 minutes' and interval '30 minutes'
      and q.day = economy.game_day(now()),
    format('그날의 퀘스트 — 19 ~ 22시 · 모집 15 ~ 30분 · 00초 (%s → %s)', q.open_at at time zone 'Asia/Seoul', q.start_at at time zone 'Asia/Seoul'));
  perform pg_temp.ok((economy.urgent_quest_today()).id = q.id
      and (select count(*) from economy.urgent_quests where day = q.day and auto) = 1, '그날의 퀘스트는 하나');

  -- 열리기 전에는 보내지 않는다(시각도)
  update economy.urgent_quests set open_at = now() + interval '1 hour', start_at = now() + interval '80 minutes' where id = q.id;
  perform pg_temp.as_user(a);
  j := public.urgent_quest_now();
  perform pg_temp.ok(j ->> 'enabled' = 'true' and j -> 'quest' = 'null'::jsonb, '열리기 전에는 퀘스트도 시각도 보내지 않는다');
end $$;

-- 열림 · 참여 · 여는 푸시
do $$
declare
  a uuid := 'c5000000-0000-0000-0000-000000000001';
  b uuid := 'c5000000-0000-0000-0000-000000000002';
  c uuid := 'c5000000-0000-0000-0000-000000000003';
  j jsonb;
  q economy.urgent_quests;
begin
  perform pg_temp.as_user(null);
  insert into public.push_tokens (token, user_id, platform, locale) values
    ('uq-token-aaaaaaaaaaaaaaaa', a, 'android', 'ko'), ('uq-token-bbbbbbbbbbbbbbbb', b, 'android', 'ko'), ('uq-token-cccccccccccccccc', c, 'android', 'ko')
  on conflict (token) do nothing;
  select * into q from economy.urgent_quests where day = economy.game_day(now()) and auto;
  update economy.urgent_quests set open_at = now() - interval '1 minute', start_at = date_trunc('minute', now()) + interval '20 minutes'
   where id = q.id;

  perform pg_temp.as_user(a);
  j := public.urgent_quest_now();
  perform pg_temp.ok(j -> 'quest' ->> 'state' = 'OPEN' and (j -> 'quest' ->> 'km')::numeric = 3 and (j -> 'quest' -> 'me') = 'null'::jsonb,
    format('열리면 모집 중 · 3km (%s)', j -> 'quest'));
  perform pg_temp.ok((select count(*) from public.push_outbox o where o.kind = 'QUEST_OPEN' and o.user_id in (a, b)) = 2
      and not exists (select 1 from public.push_outbox o where o.kind = 'QUEST_OPEN' and o.user_id = c),
    '여는 푸시는 열린 사람에게만 한 번');
  perform economy.urgent_quest_tick();
  perform pg_temp.ok((select count(*) from public.push_outbox o where o.kind = 'QUEST_OPEN' and o.user_id in (a, b)) = 2, '여는 푸시는 두 번 가지 않는다');

  -- 알림을 끈 사람에게는 안 간다
  perform pg_temp.as_user(b);
  perform public.urgent_quest_notify_set(false);
  perform pg_temp.ok(not public.push_allowed(b, 'QUEST_OPEN') and public.push_allowed(b, 'COMMENT'), '긴급 퀘스트 알림만 끌 수 있다');
  perform public.urgent_quest_notify_set(true);

  -- 참여 · 취소 · 다시 참여
  perform pg_temp.as_user(a);
  j := public.urgent_quest_join(q.id, true);
  perform pg_temp.ok(j -> 'me' ->> 'joined_at' is not null and (j ->> 'joined')::int = 1, '참여하기');
  j := public.urgent_quest_join(q.id, false);
  perform pg_temp.ok((j ->> 'joined')::int = 0, '참여 취소');
  perform public.urgent_quest_join(q.id, true);
  perform pg_temp.as_user(b);
  perform public.urgent_quest_join(q.id, true);
  perform pg_temp.as_user(c);
  call pg_temp.must_fail(format('select public.urgent_quest_join(%s, true)', q.id), '열리지 않은 사람은 참여할 수 없다');
end $$;

-- 다른 함께 뛰기와 겹치지 않게(0147)
do $$
declare
  a uuid := 'c5000000-0000-0000-0000-000000000001';
  b uuid := 'c5000000-0000-0000-0000-000000000002';
  c uuid := 'c5000000-0000-0000-0000-000000000003';
  q economy.urgent_quests;
  v_post bigint;
  v_later bigint;
begin
  select * into q from economy.urgent_quests where day = economy.game_day(now()) and auto;
  insert into public.posts (author_id, category, title, meet_at, capacity)
  values (c, 'FLASH', 'uq-guard', now() + interval '30 minutes', 10) returning id into v_post;
  call pg_temp.must_fail(format('insert into public.flash_participants (post_id, user_id) values (%s, %L)', v_post, a),
    '퀘스트에 참여한 사람은 번개에 들어갈 수 없다');
  insert into public.flash_participants (post_id, user_id) values (v_post, c);
  perform pg_temp.ok(exists (select 1 from public.flash_participants where post_id = v_post and user_id = c), '참여하지 않은 사람은 번개에 그대로 들어간다');
  -- 퀘스트가 끝난 뒤에 모이는 번개는 참가해 둘 수 있다
  insert into public.posts (author_id, category, title, meet_at, capacity)
  values (c, 'FLASH', 'uq-guard-later', q.start_at + make_interval(mins => q.limit_min + 10), 10) returning id into v_later;
  insert into public.flash_participants (post_id, user_id) values (v_later, a);
  perform pg_temp.ok(exists (select 1 from public.flash_participants where post_id = v_later and user_id = a), '퀘스트가 끝난 뒤의 번개는 참가해 둘 수 있다');
  -- 이미 든 줄을 다시 쓰는 것(on conflict)은 막지 않는다
  insert into public.flash_participants (post_id, user_id) values (v_later, a) on conflict (post_id, user_id) do nothing;
  perform pg_temp.ok(true, '같은 번개 다시 참가(on conflict)는 막지 않는다');
  delete from public.posts where id = v_later;

  -- 퀘스트 시간과 겹치는 번개에 들어가 있으면 퀘스트에 참여할 수 없다
  perform pg_temp.as_user(b);
  perform public.urgent_quest_join(q.id, false);
  insert into public.flash_participants (post_id, user_id) values (v_post, b);
  call pg_temp.must_fail(format('select public.urgent_quest_join(%s, true)', q.id), '겹치는 번개에 참가했으면 퀘스트에 참여할 수 없다');
  delete from public.flash_participants where post_id = v_post and user_id = b;
  perform public.urgent_quest_join(q.id, true);
  perform pg_temp.ok(economy.urgent_quest_busy(b) = q.id, '번개를 나오면 다시 참여한다');

  -- 늦은 출발 창이 지나면 달리는 중 소식이 있었던 사람만 묶인다(출발을 놓친 사람은 풀린다)
  update economy.urgent_quests set open_at = now() - interval '3 hours', start_at = now() - make_interval(mins => q.late_min + 1) where id = q.id;
  perform pg_temp.ok(economy.urgent_quest_busy(a) is null, '출발을 놓친 사람은 늦은 출발 창 뒤 풀린다');
  update economy.urgent_quest_members set seen_at = now() where quest_id = q.id and user_id = a;
  perform pg_temp.ok(economy.urgent_quest_busy(a) = q.id, '달리는 중인 사람은 퀘스트가 끝날 때까지 묶인다');
  update economy.urgent_quest_members set seen_at = null where quest_id = q.id and user_id = a;
  update economy.urgent_quests set open_at = q.open_at, start_at = q.start_at where id = q.id;

  -- 끄면 예전처럼
  update public.economy_settings set value = 'false' where key = 'urgent_quest_guard';
  perform pg_temp.ok(economy.urgent_quest_busy(a) is null, '끄면 막지 않는다');
  update public.economy_settings set value = 'true' where key = 'urgent_quest_guard';
  delete from public.posts where id = v_post;
end $$;

-- 출발 · 퀘스트 러닝 · 완주

do $$
declare
  a uuid := 'c5000000-0000-0000-0000-000000000001';
  b uuid := 'c5000000-0000-0000-0000-000000000002';
  c uuid := 'c5000000-0000-0000-0000-000000000003';
  q economy.urgent_quests;
  r record;
  j jsonb;
  v_bal numeric;
  v_shoe bigint;
  v_dur int;
  v_used numeric;
  v_steps_before bigint;
  v_at timestamptz;
  w public.walk_sessions;
begin
  perform pg_temp.as_user(null);
  select * into q from economy.urgent_quests where day = economy.game_day(now()) and auto;
  v_at := date_trunc('minute', now()) - interval '40 minutes';
  update economy.urgent_quests set open_at = v_at - interval '20 minutes', start_at = v_at, pushed_start_at = null where id = q.id;
  select * into q from economy.urgent_quests where id = q.id;

  perform pg_temp.as_user(b);
  call pg_temp.must_fail(format('select public.urgent_quest_join(%s, false)', q.id), '모집이 끝나면 참여 · 취소할 수 없다');

  -- 출발 푸시 — 참여했는데 달리는 소식이 없는 사람에게. 늦게 와도 되는 창(10분)이 지났으면 보내지 않는다
  perform pg_temp.as_user(null);
  perform economy.urgent_quest_tick();
  perform pg_temp.ok(not exists (select 1 from public.push_outbox o where o.kind = 'QUEST_START'),
    '출발 뒤 10분이 지나면 출발 푸시를 보내지 않는다');

  -- a: 3km 넘게(약 4km · 25분) — 에너지 · 내구도 · SUP 를 쓰지 않는다
  perform pg_temp.as_user(a);
  select e.id into v_shoe from economy.equipped_sneaker(a) e;
  update public.market_sneakers set dur_now = dur_max - 100 where id = v_shoe;
  select dur_now into v_dur from public.market_sneakers where id = v_shoe;
  insert into public.energy_days (user_id, day, used) values (a, economy.game_day(v_at), 1)
  on conflict (user_id, day) do update set used = 1;
  v_bal := economy.balance_of(a);
  v_steps_before := economy.runner_steps_of(a);
  select * into r from public.record_session(v_at + interval '20 seconds', v_at + interval '1520 seconds', 4600, 1500,
                                             pg_temp.track(v_at + interval '20 seconds', 1500, 0.000025), 0, 1, '', false);
  select * into w from public.walk_sessions where id = r.session_id;
  perform pg_temp.ok(r.points_awarded = 0 and w.points_awarded = 0 and economy.balance_of(a) = v_bal
      and not exists (select 1 from public.sup_ledger l where l.session_id = w.id),
    format('퀘스트 러닝은 SUP 가 없다 (%s, 거리 %sm, %s)', r.verdict, w.distance_meters, r.verdict_reason));
  perform pg_temp.ok(w.energy_used = 0 and w.energy_pool = 'QUEST'
      and (select d.used from public.energy_days d where d.user_id = a and d.day = economy.game_day(v_at)) = 1,
    '퀘스트 러닝은 에너지를 쓰지 않는다');
  perform pg_temp.ok((select dur_now from public.market_sneakers where id = v_shoe) = v_dur
      and (select km_run > 0 from public.market_sneakers where id = v_shoe),
    '퀘스트 러닝은 신발이 닳지 않는다(달린 거리는 쌓인다)');
  j := public.urgent_quest_result(w.started_at);
  perform pg_temp.ok(j ->> 'done' = 'true' and (j ->> 'rank')::int = 1 and j ->> 'box' = 'true'
      and (j ->> 'xp_steps')::int = w.reward_steps and w.reward_steps > 0,
    format('완주 · 1위 · 상자 · 경험치 2배 몫 (%s)', j));
  perform pg_temp.ok(economy.runner_steps_of(a) = v_steps_before + 2 * w.reward_steps,
    format('러너 걸음은 보상 걸음의 2배 (%s → %s)', v_steps_before, economy.runner_steps_of(a)));
  perform pg_temp.ok((select qty from public.user_items where user_id = a and kind = 'QUEST_BOX') = 1, '프리미엄 상자 하나가 가방에');

  -- 같은 러닝을 다시 올려도 두 번 주지 않는다
  select * into r from public.record_session(v_at + interval '20 seconds', v_at + interval '1520 seconds', 4600, 1500,
                                             pg_temp.track(v_at + interval '20 seconds', 1500, 0.000025), 0, 1, '', false);
  perform pg_temp.ok((select qty from public.user_items where user_id = a and kind = 'QUEST_BOX') = 1
      and economy.runner_steps_of(a) = v_steps_before + 2 * w.reward_steps and economy.balance_of(a) = v_bal,
    '같은 러닝을 다시 올려도 상자 · 경험치는 한 번');
  -- 같은 러닝을 동시에 두 번 정산해도(올리기가 겹침) 상자는 하나
  perform economy.urgent_quest_settle(q.id, w.id, '{}'::jsonb);
  perform pg_temp.ok((select qty from public.user_items where user_id = a and kind = 'QUEST_BOX') = 1
      and economy.runner_steps_of(a) = v_steps_before + 2 * w.reward_steps,
    '정산을 두 번 불러도 상자 · 경험치는 한 번(0147)');

  -- b: 2km 만(못 채움) — 그래도 SUP · 에너지 없음, 경험치 2배는 준다, 상자 없음
  perform pg_temp.as_user(b);
  v_bal := economy.balance_of(b);
  select * into r from public.record_session(v_at + interval '60 seconds', v_at + interval '860 seconds', 2600, 800,
                                             pg_temp.track(v_at + interval '60 seconds', 800, 0.000025), 0, 1, '', false);
  j := public.urgent_quest_result(v_at + interval '60 seconds');
  perform pg_temp.ok(j ->> 'done' = 'false' and j ->> 'box' = 'false' and (j ->> 'xp_steps')::int > 0
      and r.points_awarded = 0 and economy.balance_of(b) = v_bal,
    format('3km 를 못 채우면 상자 없음 · 경험치 2배는 그대로 (%s)', j));

  -- 완주 시간은 출발 ~ 끝 실제 시간(앱이 보낸 달린 시간이 짧아도) — 3.6km 를 75분에 걸쳐 끝내면 완주가 아니다(0147)
  -- (c 를 참여시키고 퀘스트를 90분 전 출발로 잠깐 옮긴다)
  perform pg_temp.as_user(c);
  insert into economy.urgent_quest_members (quest_id, user_id) values (q.id, c) on conflict do nothing;
  update economy.urgent_quests set start_at = date_trunc('minute', now()) - interval '90 minutes', open_at = date_trunc('minute', now()) - interval '110 minutes'
   where id = q.id;
  select * into r from public.record_session(date_trunc('minute', now()) - interval '88 minutes', date_trunc('minute', now()) - interval '13 minutes', 4800, 1300,
                                             pg_temp.track(date_trunc('minute', now()) - interval '88 minutes', 1300, 0.000025), 0, 1, '', false);
  j := public.urgent_quest_result(date_trunc('minute', now()) - interval '88 minutes');
  perform pg_temp.ok(j ->> 'quest' = 'true' and j ->> 'done' = 'false' and j ->> 'box' = 'false',
    format('완주는 실제 걸린 시간으로 본다 (%s, 거리 %sm)', j, (select distance_meters from public.walk_sessions where id = r.session_id)));
  delete from economy.urgent_quest_members where quest_id = q.id and user_id = c;
  update economy.urgent_quests set start_at = q.start_at, open_at = q.open_at where id = q.id;
  perform pg_temp.as_user(b);

  -- 퀘스트 창 밖에서 시작한 러닝은 평소처럼
  select * into r from public.record_session(v_at + interval '20 minutes', v_at + interval '1800 seconds', 2600, 600,
                                             pg_temp.track(v_at + interval '20 minutes', 600, 0.000025), 0, 1, '', false);
  perform pg_temp.ok((select energy_pool from public.walk_sessions where id = r.session_id) = 'PERSONAL',
    '출발 뒤 10분 넘어 시작한 러닝은 퀘스트 러닝이 아니다');

  -- 퀘스트 카드: 달리는 중 · 완주 · 순위
  perform pg_temp.as_user(a);
  j := public.urgent_quest_now();
  perform pg_temp.ok(j -> 'quest' ->> 'state' = 'RUNNING' and (j -> 'quest' ->> 'finished')::int = 1
      and (j -> 'quest' -> 'me' ->> 'rank')::int = 1 and (j -> 'quest' ->> 'joined')::int = 2,
    format('출발 뒤 카드 — 완주 1명 · 참여 2명 (%s)', j -> 'quest'));
end $$;

-- 프리미엄 상자 열기 — 아이템 + 러너 걸음, 같은 요청은 처음 결과
do $$
declare
  a uuid := 'c5000000-0000-0000-0000-000000000001';
  j jsonb;
  j2 jsonb;
  v_req uuid := gen_random_uuid();
  v_steps bigint;
  v_items int;
begin
  perform pg_temp.as_user(a);
  v_steps := economy.runner_steps_of(a);
  select coalesce(sum(qty), 0) into v_items from public.user_items where user_id = a and kind <> 'QUEST_BOX';
  j := public.quest_box_open(v_req);
  perform pg_temp.ok(jsonb_array_length(j -> 'items') = 2 and (j ->> 'xp_steps')::int between 3000 and 8000
      and (j ->> 'left')::int = 0 and economy.runner_steps_of(a) = v_steps + (j ->> 'xp_steps')::int
      and (select coalesce(sum(qty), 0) from public.user_items where user_id = a and kind <> 'QUEST_BOX') = v_items + 2,
    format('상자 열기 — 아이템 둘 · 러너 걸음 (%s)', j));
  j2 := public.quest_box_open(v_req);
  perform pg_temp.ok(j2 -> 'items' = j -> 'items' and j2 ->> 'replay' = 'true' and economy.runner_steps_of(a) = v_steps + (j ->> 'xp_steps')::int,
    '같은 요청 번호는 다시 열지 않는다');
  call pg_temp.must_fail(format('select public.quest_box_open(%L)', gen_random_uuid()), '상자가 없으면 열 수 없다');
  call pg_temp.must_fail('select public.item_use(''QUEST_BOX'', gen_random_uuid())', '프리미엄 상자는 item_use 로 쓸 수 없다');
  perform pg_temp.ok(not exists (select 1 from jsonb_array_elements(j -> 'items') x where x ->> 'kind' = 'QUEST_BOX'),
    '상자에서 상자는 나오지 않는다');
end $$;

-- 운영자 — 지금 열기 · 거두기 · 설정 · 상자 표
do $$
declare
  v_key text;
  v_tok text;
  j jsonb;
begin
  perform pg_temp.as_user(null);
  v_key := economy.ops_key_new('uq-test');
  j := public.ops_login(v_key);
  v_tok := j ->> 'session';
  j := public.ops_urgent_quest(v_tok);
  perform pg_temp.ok(j ->> 'ok' = 'true' and j ->> 'rule' = 'TEST' and jsonb_array_length(j -> 'box') = 5, format('운영자 — 지금 상태 (%s)', j -> 'today'));
  j := public.ops_urgent_quest_fire(v_tok, 5, null);
  perform pg_temp.ok(j ->> 'code' = 'confirm_required', '지금 열기는 키를 한 번 더');
  j := public.ops_urgent_quest_fire(v_tok, 5, v_key);
  perform pg_temp.ok(j ->> 'code' = 'busy', format('진행 중인 퀘스트가 있으면 열지 않는다 (%s)', j));
  update economy.urgent_quests set open_at = date_trunc('minute', now()) + interval '20 minutes',
         start_at = date_trunc('minute', now()) + interval '40 minutes'
   where day = economy.game_day(now()) and auto;
  j := public.ops_urgent_quest_fire(v_tok, 5, v_key);
  perform pg_temp.ok(j ->> 'code' = 'overlap', format('오늘 저절로 열 퀘스트와 겹치면 열지 않는다 (%s)', j));
  update economy.urgent_quests set start_at = now() - interval '2 hours', open_at = now() - interval '3 hours'
   where day = economy.game_day(now()) and auto;
  j := public.ops_urgent_quest_fire(v_tok, 5, v_key);
  perform pg_temp.ok(j ->> 'ok' = 'true' and (j ->> 'start_at')::timestamptz - (j ->> 'open_at')::timestamptz = interval '5 minutes'
      and (select count(*) from public.push_outbox o where o.kind = 'QUEST_OPEN') >= 4,
    format('지금 열기 — 5분 모집 · 여는 푸시 (%s)', j));
  perform pg_temp.as_user('c5000000-0000-0000-0000-000000000001');
  perform pg_temp.ok(public.urgent_quest_now() -> 'quest' ->> 'id' = j ->> 'id', '지금 연 퀘스트가 보인다');
  perform pg_temp.as_user(null);
  j := public.ops_urgent_quest_cancel(v_tok, (j ->> 'id')::bigint, v_key);
  perform pg_temp.ok(j ->> 'ok' = 'true', '거두기');
  j := public.ops_urgent_quest_set(v_tok, 'urgent_quest_km', '5', v_key);
  perform pg_temp.ok(j ->> 'ok' = 'true' and economy.fx('urgent_quest_km', 0) = 5, '설정 바꾸기');
  j := public.ops_urgent_quest_set(v_tok, 'urgent_quest_km', '99', v_key);
  perform pg_temp.ok(j ->> 'code' = 'bad_value', '범위 밖 값은 거절');
  j := public.ops_urgent_quest_set(v_tok, 'points_per_step', '1', v_key);
  perform pg_temp.ok(j ->> 'code' = 'bad_key', '다른 설정은 바꾸지 않는다');
  j := public.ops_quest_box_set(v_tok, '[{"kind":"RUN_BOOSTER","weight":1,"qty":2}]', v_key);
  perform pg_temp.ok(j ->> 'ok' = 'true' and (select count(*) from economy.quest_box_table) = 1, '상자 표 바꾸기');
  j := public.ops_quest_box_set(v_tok, '[{"kind":"QUEST_BOX","weight":1,"qty":1}]', v_key);
  perform pg_temp.ok(j ->> 'code' = 'bad_value', '상자 표에 상자를 넣지 않는다');
  -- 운영자 아이템 지급으로 프리미엄 상자를 줄 수 있다
  j := public.ops_item_grant(v_tok, gen_random_uuid(), 'QUEST_BOX', 1, '시험', array['uq-b@test'], 'EMAILS', false, null);
  perform pg_temp.ok(j ->> 'ok' = 'true'
      and (select qty from public.user_items where user_id = 'c5000000-0000-0000-0000-000000000002' and kind = 'QUEST_BOX') = 1,
    format('아이템 지급으로 프리미엄 상자 (%s)', j));
  update public.economy_settings set value = '3' where key = 'urgent_quest_km';
end $$;

-- 권한
do $$
begin
  perform pg_temp.ok(not has_function_privilege('authenticated', 'economy.urgent_quest_tick()', 'execute')
      and not has_function_privilege('authenticated', 'economy.urgent_quest_settle(bigint, bigint, jsonb)', 'execute')
      and not has_function_privilege('authenticated', 'economy.runner_bonus_add(uuid, text, int)', 'execute')
      and has_function_privilege('authenticated', 'public.urgent_quest_now()', 'execute')
      and not has_function_privilege('anon', 'public.urgent_quest_now()', 'execute')
      and not has_table_privilege('authenticated', 'economy.urgent_quests', 'select'),
    '앱은 내부 함수 · 표를 부를 수 없다');
  perform set_config('request.headers', '{"x-stats-key":"nope"}', false);
  call pg_temp.must_fail('select public.urgent_quest_tick()', '키 없이 깨우는 문은 막힌다');
  perform set_config('request.headers', '', false);
  update public.economy_settings set value = '"OFF"' where key = 'urgent_quest_rule';
end $$;

\echo 'OK'
