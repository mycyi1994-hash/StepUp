-- 스키마가 약속한 것을 실제로 지키는지 확인한다.
--
-- 이 파일은 Supabase 에 올리는 것이 아니다. 로컬 Postgres 에서 돌린다:
--
--     supabase/tests/run.sh
--
-- 맞지 않는 것이 하나라도 있으면 그 자리에서 멈춘다. "아마 될 것이다"로
-- 넘어간 규칙은 실제로는 안 되는 경우가 많고, 돈이 걸린 표에서는 그 차이가
-- 나중에 원장으로 나타난다.

\set ON_ERROR_STOP on
set client_min_messages = notice;

create or replace function pg_temp.ok(cond boolean, label text) returns void
language plpgsql as $$
begin
  if cond then
    raise notice '  OK   %', label;
  else
    raise exception 'FAIL  %', label;
  end if;
end $$;

-- 로그인 흉내. auth.uid() 가 이 값을 읽는다.
-- 함수가 아니라 프로시저인 것은 call 이 결과 행을 찍지 않아서다 —
-- 검사 결과 사이에 빈 표가 끼면 읽기가 나빠진다.
create or replace procedure pg_temp.login(p_user uuid)
language plpgsql as $$
begin
  perform set_config('request.jwt.claim.sub', coalesce(p_user::text, ''), false);
  -- 사용자로 로그인하면 어테스터 역할 표시만 지운다 (2단계 인증 aal 은 그대로 둔다)
  perform set_config('request.jwt.claims',
    coalesce((nullif(current_setting('request.jwt.claims', true), '')::jsonb - 'role')::text, ''), false);
end $$;

-- 실패해야 하는 일. 성공해 버리면 그게 사고다.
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

-- 준비물 하나 꺼내기.
-- CALL 의 인자에는 서브쿼리를 넣을 수 없어서 함수로 감싼다.
create or replace function pg_temp.fx(p_key text) returns text
language plpgsql as $$
declare v_out text;
begin
  select v into v_out from fix where k = p_key;
  return v_out;
end $$;

-- 일정한 속도로 달린 경로를 만든다.
-- @param p_dps  1초에 움직이는 위도(도). 0.00003 이면 대략 시속 12km.
-- 경도는 사람마다 0.5m 안쪽으로 다르게(로그인한 사람의 해시, 동쪽으로만 — 소수 다섯째 자리 그림은 그대로) — 같은 경로 검사는 모든 계정끼리 맞대어 보므로(0118)
-- 같은 시각 · 같은 길을 둘이 올리는 검사에서 둘째가 무효가 되지 않게. 시각 · 거리는 그대로다
create or replace function pg_temp.track(p_start timestamptz, p_secs int, p_dps numeric)
returns text language sql as $$
  select string_agg(
    format('%s,%s,%s',
      (37.5 + i * p_dps)::numeric(12, 6),
      (127 + (abs(hashtext(coalesce(current_setting('request.jwt.claim.sub', true), ''))) % 49 + 1) * 0.0000001)::numeric(12, 7),
      (extract(epoch from p_start) * 1000)::bigint + i * 1000),
    ';' order by i)
  from generate_series(0, p_secs) i
$$;

create temp table fix (k text primary key, v text);
-- 앱 권한(authenticated)으로 바꿔 검사하는 동안에도 준비물은 읽어야 한다.
-- 앱 권한(authenticated)으로 바꿔 검사하는 동안에도 준비물은 읽어야 한다.
grant all on fix to authenticated, anon;

-- 경제 4판(0116)의 운 · 상자 · 무료 수리 · 상한은 아래 예전 검사들의 숫자를 흔든다 — 예전 값으로 맞춰 두고,
-- 4판 검사(맨 끝 "경제 4판")가 4판 값으로 다시 켠다. 능력치 범위 · 포인트 · 수리 단가는 함수라 그대로 4판이다
update public.economy_settings set value = v.value
  from (values ('points_per_step', '0.01'::jsonb), ('reward_luck', '[1, 1, 1]'::jsonb), ('wear_luck', '[1, 1, 1]'::jsonb),
               ('free_repair_hours', '0'::jsonb), ('boost_shop_enabled', 'true'::jsonb), ('daily_free_draws', '3'::jsonb),
               ('run_box_steps', '[]'::jsonb), ('weekly_box_steps', '0'::jsonb), ('streak_box_days', '0'::jsonb),
               ('forge_material_min_durability', '0'::jsonb), ('daily_earn_cap', '600'::jsonb),
               ('no_gps_daily_cap', '60'::jsonb), ('upload_daily_cap', '1200'::jsonb), ('premium_run_daily_cap', '10'::jsonb),
               ('earn_cap_by_shoe', 'false'::jsonb)) v(key, value)
 where public.economy_settings.key = v.key;
-- 0119(내구도 요율 · 능력치 조율 · 통의 굽이 · 에너지)도 예전 값으로 — 여섯을 돌리면 0118 과 똑같이 셈한다.
-- 맨 끝 "경제의 뿌리(0119)"가 0119 값으로 다시 켠다
update public.economy_settings set value = v.value
  from (values ('worn_rate', '0'::jsonb), ('eff_wear_exp', '0'::jsonb), ('eff_energy_exp', '0'::jsonb), ('dur_repair_exp', '0'::jsonb),
               ('energy_per_level', '2'::jsonb), ('forge_xp_curve', '"CLASSIC"'::jsonb)) v(key, value)
 where public.economy_settings.key = v.key;
-- 0120(함께 달린 사람만 · 하루 최대 SUP)도 예전 값으로 — 위의 예전 검사들은 출발한 사람 모두 · 하루 금액 상한으로 셈한다.
-- 맨 끝 "함께 달리기 보너스(0120)"가 0120 값으로 다시 켠다
update public.economy_settings set value = v.value
  from (values ('crew_bonus_rule', '"ALL"'::jsonb), ('party_bonus_rule', '"ALL"'::jsonb), ('daily_max_rule', '"CAP"'::jsonb)) v(key, value)
 where public.economy_settings.key = v.key;
-- 0136(함께 달리기 보너스 2판 · 번개 3분 출발)도 예전 값으로 — 위의 예전 검사들은 0003 · 0070 의 인원 · 레벨 표로 셈하고
-- 번개 방은 출발 시각에만 저절로 출발한다. 맨 끝 "함께 달리기 보너스 2판(0136)"이 다시 켠다
update public.economy_settings set value = '"OLD"' where key = 'together_bonus_rule';
update public.economy_settings set value = '0' where key = 'flash_early_start_sec';
-- 0121(러너 레벨)도 예전 값으로 — 위의 예전 검사들은 하루 에너지를 가진 신발 레벨로 셈한다(새 계정이 20분이면 숫자가 흔들린다).
-- 맨 끝 "러너 레벨(0121)"이 다시 켠다
update public.economy_settings set value = '"OFF"' where key = 'runner_level_rule';
-- 0123(함께 달린 사람은 가입 24시간 뒤부터)도 끈다 — 위의 검사들은 계정을 방금 만들어 함께 달린다. 맨 끝 "꼼수 · 보안(0123)"이 다시 켠다
update public.economy_settings set value = '0' where key = 'together_min_account_hours';
-- 0123(가입하기 전에 시작한 러닝은 무효)도 끈다 — 위의 검사들은 계정을 방금 만들고 지난 시각의 러닝을 올린다
update public.economy_settings set value = 'false' where key = 'signup_run_guard';

-- 홈페이지 대기 명단은 제한된 공개 함수만 허용한다.
do $$
begin
  perform pg_temp.ok(
    (select relrowsecurity from pg_class where oid = 'public.waitlist_entries'::regclass)
    and (select relrowsecurity from pg_class where oid = 'public.waitlist_share_claims'::regclass),
    '대기 명단과 공유 신청 표에 RLS가 켜져 있다');
  perform pg_temp.ok(
    not has_table_privilege('anon', 'public.waitlist_entries', 'SELECT')
    and not has_table_privilege('anon', 'public.waitlist_entries', 'INSERT')
    and not has_table_privilege('anon', 'public.waitlist_share_claims', 'SELECT')
    and not has_table_privilege('anon', 'public.waitlist_share_claims', 'INSERT')
    and not has_table_privilege('authenticated', 'public.waitlist_entries', 'SELECT')
    and not has_table_privilege('authenticated', 'public.waitlist_entries', 'INSERT'),
    '방문자와 로그인 사용자는 대기 명단을 직접 읽거나 쓰지 못한다');
  perform pg_temp.ok(
    has_table_privilege('service_role', 'public.waitlist_entries', 'SELECT')
    and has_table_privilege('service_role', 'public.waitlist_share_claims', 'INSERT'),
    '서버 역할은 대기 명단에 접근할 수 있다');
end $$;
-- 사전 등록 마감(0115): 지난 시각이면 등록을 받지 않는다 — 확인한 뒤 아래 등록 검사를 위해 마감을 비운다
update public.economy_settings set value = to_jsonb('2020-01-01T00:00:00+09:00'::text) where key = 'waitlist_closes_at';
set role anon;
do $$
begin
  perform pg_temp.ok(public.waitlist_register('Closed@RunnerMail.com', true, '')->>'message' = 'waitlist closed', '마감 뒤에는 사전 등록을 받지 않는다(0115)');
end $$;
reset role;
update public.economy_settings set value = 'null'::jsonb where key = 'waitlist_closes_at';
set role anon;
insert into fix (k, v)
select 'waitlist-receipt', public.waitlist_register('Waitlist@RunnerMail.com', true, '')->>'receipt';
do $$
begin
  call pg_temp.must_fail('select * from public.waitlist_entries', '공개 역할은 이메일 목록을 읽지 못한다');
  call pg_temp.must_fail(
    'select public.waitlist_submit_share(''' || pg_temp.fx('waitlist-receipt') || ''', ''x'', ''https://evil.example/post'')',
    '다른 도메인의 공유 주소는 거부한다');
  perform pg_temp.ok(
    (public.waitlist_submit_share(pg_temp.fx('waitlist-receipt'), 'x', 'https://x.com/stepup/status/123456')->>'status') = 'submitted',
    '등록 영수증으로 X 공유 게시물 링크를 접수한다');
  perform public.waitlist_submit_share(pg_temp.fx('waitlist-receipt'), 'instagram', 'https://instagram.com/reel/First_post/?igsh=test');
  perform public.waitlist_submit_share(pg_temp.fx('waitlist-receipt'), 'threads', 'https://www.threads.com/@stepup/post/Thread_1');
  perform public.waitlist_submit_share(pg_temp.fx('waitlist-receipt'), 'youtube', 'https://youtube.com/watch?feature=shared&v=Abcdef123_-');
  perform public.waitlist_submit_share(pg_temp.fx('waitlist-receipt'), 'tiktok', 'https://vm.tiktok.com/Z123abc/');
  perform public.waitlist_submit_share(pg_temp.fx('waitlist-receipt'), 'reels', 'https://www.instagram.com/reel/Creator_post/');
  perform pg_temp.ok(jsonb_array_length(public.waitlist_status(pg_temp.fx('waitlist-receipt'))->'claims') = 6,
    '여섯 채널을 저장하고 영수증으로 진행 상황을 복원한다');
  perform pg_temp.ok(not (public.waitlist_status(pg_temp.fx('waitlist-receipt'))::text ~ 'post_url|email|waitlist_id'),
    '진행 상황 응답에 이메일과 게시물 주소를 노출하지 않는다');
  call pg_temp.must_fail('select * from public.waitlist_bonus_candidates', '공개 역할은 보너스 대상 목록을 읽지 못한다');
  call pg_temp.must_fail('select public.waitlist_status(repeat(''0'', 64))', '다른 영수증은 상태를 읽지 못한다');
  call pg_temp.must_fail('select public.waitlist_status(null)', '빈 영수증은 거부한다');
  call pg_temp.must_fail(
    'select public.waitlist_submit_share(''' || pg_temp.fx('waitlist-receipt') || ''', ''reels'', ''https://www.instagram.com/reel/First_post?igsh=changed'')',
    '추적 쿼리를 바꿔도 일반 공유와 크리에이터에 같은 게시물을 중복 제출할 수 없다');
  call pg_temp.must_fail(
    'select public.waitlist_submit_share(''' || pg_temp.fx('waitlist-receipt') || ''', ''youtube'', ''https://youtube.com.evil.test/watch?v=Abcdef123_-'')',
    '위장 도메인은 서버에서도 거부한다');
end $$;
reset role;
do $$
begin
  perform pg_temp.ok((select email from public.waitlist_entries where email = 'waitlist@runnermail.com') = 'waitlist@runnermail.com',
    '이메일은 소문자로 정규화해 저장한다');
  perform pg_temp.ok((select count(*) from public.waitlist_share_claims where platform = 'x') = 1,
    '공유 신청을 플랫폼별로 따로 저장한다');
  perform pg_temp.ok((select all_three_submitted and creator_submitted and not all_three_verified
    from public.waitlist_bonus_candidates where email = 'waitlist@runnermail.com'),
    '일반 공유 3개와 크리에이터 참여는 기록되지만 검증 완료가 되지는 않는다');
  perform pg_temp.ok((select post_url = 'https://www.youtube.com/watch?v=Abcdef123_-'
    from public.waitlist_share_claims where platform = 'youtube'), '유튜브 영상 ID를 보존해 주소를 정규화한다');
  update public.waitlist_share_claims set status = 'verified' where platform = 'youtube';
  perform public.waitlist_submit_share(pg_temp.fx('waitlist-receipt'), 'youtube', 'https://youtu.be/Zbcdef123_-');
  perform pg_temp.ok((select post_url = 'https://www.youtube.com/watch?v=Abcdef123_-' and status = 'verified'
    from public.waitlist_share_claims where platform = 'youtube'), '검증된 영상은 공개 제출로 바뀌지 않는다');
end $$;
set role anon;
insert into fix (k, v)
select 'waitlist-ref', public.waitlist_register('Referrer@RunnerMail.com', true, '')->>'referral_code';
do $$
declare v_other text;
begin
  perform pg_temp.ok(pg_temp.fx('waitlist-ref') ~ '^[A-HJ-NP-Z2-9]{8}$', '등록하면 공개 추천 코드를 받는다');
  perform pg_temp.ok((public.waitlist_register('Friend@RunnerMail.com', true, '', lower(pg_temp.fx('waitlist-ref')))->>'ok')::boolean,
    '추천 코드로 등록한다(대소문자 무관)');
  v_other := public.waitlist_register('Other@RunnerMail.com', true, '')->>'referral_code';
  perform public.waitlist_register('Friend@RunnerMail.com', true, '', v_other);
  perform public.waitlist_register('Referrer@RunnerMail.com', true, '', pg_temp.fx('waitlist-ref'));
  perform pg_temp.ok((public.waitlist_register('Stranger@RunnerMail.com', true, '', 'NOTACODE!')->>'ok')::boolean,
    '틀린 추천 코드는 등록을 막지 않는다');
  call pg_temp.must_fail('select * from public.waitlist_referral_counts', '공개 역할은 추천 기록을 읽지 못한다');
end $$;
reset role;
do $$
begin
  perform pg_temp.ok((select r.referral_code = pg_temp.fx('waitlist-ref') from public.waitlist_entries f
    join public.waitlist_entries r on r.id = f.referred_by where f.email = 'friend@runnermail.com'),
    '추천 링크로 등록한 사람의 추천인을 기록하고, 다시 등록해도 바뀌지 않는다');
  perform pg_temp.ok((select referred_by is null from public.waitlist_entries where email = 'referrer@runnermail.com'),
    '자기 추천 코드는 기록하지 않는다');
  perform pg_temp.ok((select referral_code = pg_temp.fx('waitlist-ref') from public.waitlist_entries where email = 'referrer@runnermail.com'),
    '다시 등록해도 추천 코드는 그대로다');
  perform pg_temp.ok((select referred_count = 1 from public.waitlist_referral_counts where email = 'referrer@runnermail.com'),
    '운영자 보기에서 추천 수를 센다');
  perform pg_temp.ok((public.waitlist_status(pg_temp.fx('waitlist-receipt')) ? 'referral_code'),
    '영수증으로 내 추천 코드를 다시 받는다');
end $$;

-- ════════════════════════════════════════════════════════════════════
-- 신발 체인 기록(금고 발행 · 꺼내기 · 지갑 보너스 발행)은 운영에서 멈춰 있다(0066 shoe_chain_enabled = false).
-- 그 길의 규칙은 그대로 남아 있으므로 켜고 검사한다 — 멈춘 동안의 막힘은 0066 절이 끄고 본다
update public.economy_settings set value = 'true'::jsonb where key = 'shoe_chain_enabled';

\echo ''
\echo '── 준비 ─────────────────────────────────────────────────────────'
-- ════════════════════════════════════════════════════════════════════

insert into auth.users (id, email, raw_user_meta_data, raw_app_meta_data) values
  ('11111111-1111-1111-1111-111111111111', 'a@test', '{"full_name":"Ara Kim"}', '{"provider":"google"}'),
  ('22222222-2222-2222-2222-222222222222', 'b@test', '{"full_name":"Bo Lee"}', '{"provider":"google"}'),
  ('33333333-3333-3333-3333-333333333333', 'c@test', '{"full_name":"Cha Park"}', '{"provider":"google"}');

do $$
begin
  perform pg_temp.ok(
    (select count(*) from public.profiles) = 3,
    '가입하면 프로필이 자동으로 생긴다');
  perform pg_temp.ok(
    (select display_name from public.profiles
      where id = '11111111-1111-1111-1111-111111111111') = 'Ara Kim',
    '구글이 준 이름이 프로필에 들어간다');
end $$;

-- 모든 세션 시각을 "어제 10시"에서 잰다.
--
-- now() 에 매달면 자정 무렵에 돌릴 때 세션이 이틀에 걸쳐, 하루 상한 검사가
-- 이유 없이 무너진다. 테스트가 시계에 따라 결과가 달라지면 그 테스트는
-- 못 믿는다.
-- 게임의 하루는 한국 시간이다(0022). 어제 한국 09시에서 시작하면 +8시간까지 같은 하루에 든다.
insert into fix (k, v) values
  ('base', (((now() at time zone 'Asia/Seoul')::date - 1)::timestamp at time zone 'Asia/Seoul'
            + interval '9 hours')::text);

insert into fix (k, v)
  select 'run_start', (pg_temp.fx('base')::timestamptz)::text;
insert into fix (k, v)
  select 'void_start', (pg_temp.fx('base')::timestamptz + interval '2 hours')::text;
insert into fix (k, v)
  select 'car_start', (pg_temp.fx('base')::timestamptz + interval '3 hours')::text;
insert into fix (k, v)
  select 'cap_start', (pg_temp.fx('base')::timestamptz + interval '4 hours')::text;
insert into fix (k, v)
  select 'last_start', (pg_temp.fx('base')::timestamptz + interval '6 hours')::text;

insert into fix (k, v)
  select 'track_ok', pg_temp.track(pg_temp.fx('run_start')::timestamptz, 600, 0.00003);
-- 다른 계정이 1초 뒤에 같은 길을 따로 달린 경로(같은 경로 검사는 모든 계정으로 — 0118)
insert into fix (k, v)
  select 'track_ok_b', pg_temp.track(pg_temp.fx('run_start')::timestamptz + interval '1 second', 600, 0.00003);

-- 새 경제 규칙(0022~0024)의 에너지·신규 계정 상한이 아래 옛 검사(걸음 상한 등)를
-- 가리지 않게 에너지를 넉넉히 주고 신규 계정 절반 상한을 끈다.
-- 새 규칙 자체는 뒤의 '서버 경제' 에서 따로 검사한다.
update public.economy_settings set value = '0' where key = 'new_account_days';
update public.economy_settings set value = '100000' where key in ('no_gps_daily_cap', 'upload_daily_cap');
insert into public.energy_days (user_id, day, bonus)
select u.id, d::date, 1000
  from auth.users u, generate_series(current_date - 8, current_date + 1, interval '1 day') d
on conflict do nothing;
insert into fix (k, v)
  select 'track_car', pg_temp.track(pg_temp.fx('car_start')::timestamptz, 600, 0.002);

-- ════════════════════════════════════════════════════════════════════
\echo ''
\echo '── 경로에서 속도 읽기 ───────────────────────────────────────────'
-- ════════════════════════════════════════════════════════════════════

do $$
declare v_kmh double precision; v_glitch double precision;
begin
  select top_speed_kmh, glitch_ratio into v_kmh, v_glitch
    from economy.track_speed_stats(pg_temp.fx('track_ok'));
  perform pg_temp.ok(v_kmh between 11.5 and 12.5,
    format('시속 12km 로 만든 경로에서 %s km/h 를 읽는다', round(v_kmh::numeric, 2)));
  perform pg_temp.ok(v_glitch = 0, '정상 경로에는 튄 구간이 없다');

  select top_speed_kmh, glitch_ratio into v_kmh, v_glitch
    from economy.track_speed_stats(pg_temp.fx('track_car'));
  perform pg_temp.ok(v_glitch > 0.5, '차로 이동한 경로는 구간 대부분이 사람 속도를 넘는다');

  select top_speed_kmh into v_kmh from economy.track_speed_stats('');
  perform pg_temp.ok(v_kmh = 0, '경로가 없으면 속도는 0 이다');

  select top_speed_kmh into v_kmh from economy.track_speed_stats('깨진,값;37.5,127.0;,,');
  perform pg_temp.ok(v_kmh = 0, '깨진 경로에도 죽지 않는다');
end $$;

-- ════════════════════════════════════════════════════════════════════
\echo ''
\echo '── 적립 ─────────────────────────────────────────────────────────'
-- ════════════════════════════════════════════════════════════════════

set role authenticated;
call pg_temp.login('11111111-1111-1111-1111-111111111111');

do $$
declare r record; v_start timestamptz := pg_temp.fx('run_start')::timestamptz;
begin
  select * into r from public.record_session(
    v_start, v_start + interval '601 seconds', 2000, 601,
    pg_temp.fx('track_ok'), 1200, 2, 'FIRE');

  -- 폰이 보낸 부스트(1200bps)와 파티 인원(2)은 믿지 않는다. 신은 신발도 파티
  -- 명단도 없으므로 2000보 × 0.01 = 20.
  perform pg_temp.ok(r.verdict = 'CLEAN', '정상 세션은 CLEAN');
  perform pg_temp.ok(r.points_awarded = 20,
    format('적립액을 서버가 계산한다 — 폰이 보낸 부스트·파티는 무시 (%s SUP)', r.points_awarded));
  perform pg_temp.ok(r.balance = 20, '잔고가 적립만큼 늘었다');

  perform pg_temp.ok(
    (select party_size from public.walk_sessions where id = r.session_id) = 1,
    '파티 인원은 서버 명단으로 센다 (명단이 없으면 1)');
  perform pg_temp.ok(
    (select top_speed_kmh from public.walk_sessions where id = r.session_id) between 11.5 and 12.5,
    '세션의 최고 속도는 경로에서 나온 값이다');
  perform pg_temp.ok(
    (select top_speed_kmh from public.profiles
      where id = '11111111-1111-1111-1111-111111111111') between 11.5 and 12.5,
    '프로필의 최고 기록이 갱신된다');
end $$;

do $$
declare r record; v_start timestamptz := pg_temp.fx('run_start')::timestamptz;
begin
  -- 지하철에서 응답을 못 받고 앱이 다시 보낸 경우
  select * into r from public.record_session(
    v_start, v_start + interval '601 seconds', 2000, 601,
    pg_temp.fx('track_ok'), 1200, 2, 'FIRE');
  perform pg_temp.ok(r.points_awarded = 20, '같은 세션을 다시 보내도 결과가 같다');
  perform pg_temp.ok(
    (select coalesce(sum(amount), 0) from public.sup_ledger) = 20,
    '다시 보내도 원장에 두 번 쌓이지 않는다');
end $$;

do $$
declare r record; v_start timestamptz := pg_temp.fx('void_start')::timestamptz;
begin
  -- 1분에 500보 — 사람의 다리가 아니다
  select * into r from public.record_session(
    v_start, v_start + interval '120 seconds', 1000, 120, '', 0, 1, 'FIRE');
  perform pg_temp.ok(r.verdict = 'VOID', '케이던스가 사람 범위를 벗어나면 VOID');
  perform pg_temp.ok(r.points_awarded = 0, 'VOID 세션은 적립이 없다');
end $$;

do $$
declare r record; v_start timestamptz := pg_temp.fx('car_start')::timestamptz;
begin
  -- 차를 타고 이동한 경로. 케이던스는 정상 범위로 맞춰 둔다 —
  -- 속도 판정만으로 걸리는지 보려는 것이다.
  select * into r from public.record_session(
    v_start, v_start + interval '601 seconds', 1200, 601,
    pg_temp.fx('track_car'), 0, 1, 'WIND');
  perform pg_temp.ok(r.verdict = 'VOID', '차로 이동한 경로는 VOID');
  perform pg_temp.ok(r.points_awarded = 0, '타고 간 거리는 적립되지 않는다');
  perform pg_temp.ok(
    (select top_speed_kmh from public.profiles
      where id = '11111111-1111-1111-1111-111111111111') between 11.5 and 12.5,
    'VOID 세션은 최고 속도 기록도 남기지 않는다');
end $$;

do $$
declare r record; v_start timestamptz := pg_temp.fx('cap_start')::timestamptz;
begin
  -- 하루 상한 48,000보. 이미 2,000보를 적립했으므로 46,000보만 인정되어야 한다.
  select * into r from public.record_session(
    v_start, v_start + interval '20000 seconds', 50000, 20000, '', 0, 1, '');
  perform pg_temp.ok(r.verdict = 'FLAGGED', '하루 상한을 넘으면 FLAGGED');
  perform pg_temp.ok(
    (select rewarded_steps from public.walk_sessions where id = r.session_id) = 46000,
    '상한까지만 인정된다 (46,000보)');
end $$;

do $$
declare r record; v_start timestamptz := pg_temp.fx('last_start')::timestamptz;
begin
  select * into r from public.record_session(
    v_start, v_start + interval '1000 seconds', 3000, 1000, '', 0, 1, '');
  perform pg_temp.ok(
    (select rewarded_steps from public.walk_sessions where id = r.session_id) = 0,
    '상한을 채운 뒤에는 0보만 인정된다');
end $$;

-- ════════════════════════════════════════════════════════════════════
\echo ''
\echo '── 소비 ─────────────────────────────────────────────────────────'
-- ════════════════════════════════════════════════════════════════════

do $$
declare v_left numeric;
begin
  select public.spend_sup('SPEND_BOOST', 10, '부스트') into v_left;
  perform pg_temp.ok(v_left = (20 + 460.00) - 10, format('차감 뒤 잔고 %s', v_left));
end $$;

call pg_temp.must_fail(
  $q$ select public.spend_sup('SPEND_MINT', 999999, '민팅') $q$,
  '잔고보다 많이 쓸 수 없다');
call pg_temp.must_fail(
  $q$ select public.spend_sup('EARN_WALK', 10, '적립인 척') $q$,
  '소비 함수로 적립할 수 없다');

-- ════════════════════════════════════════════════════════════════════
\echo ''
\echo '── 원장·세션에 직접 쓰기 ────────────────────────────────────────'
-- ════════════════════════════════════════════════════════════════════

call pg_temp.must_fail(
  $q$ insert into public.sup_ledger (user_id, kind, amount)
      values ('11111111-1111-1111-1111-111111111111', 'EARN_WALK', 100000) $q$,
  '원장에 직접 적립할 수 없다');
call pg_temp.must_fail(
  $q$ update public.sup_ledger set amount = 100000 $q$,
  '원장 금액을 고칠 수 없다');
call pg_temp.must_fail(
  $q$ delete from public.sup_ledger $q$,
  '원장을 지울 수 없다');
call pg_temp.must_fail(
  $q$ insert into public.walk_sessions (user_id, started_at, ended_at, duration_sec, steps)
      values ('11111111-1111-1111-1111-111111111111', now(), now(), 0, 99999) $q$,
  '세션을 직접 넣을 수 없다');

-- ════════════════════════════════════════════════════════════════════
\echo ''
\echo '── 남의 것 ──────────────────────────────────────────────────────'
-- ════════════════════════════════════════════════════════════════════

call pg_temp.login('22222222-2222-2222-2222-222222222222');

do $$
begin
  perform pg_temp.ok((select count(*) from public.sup_ledger) = 0, '남의 원장은 보이지 않는다');
  perform pg_temp.ok((select count(*) from public.walk_sessions) = 0, '남의 세션은 보이지 않는다');
  perform pg_temp.ok((select count(*) from public.profiles) = 3, '프로필은 서로 보인다');

  begin
    update public.profiles set display_name = '가로채기'
     where id = '11111111-1111-1111-1111-111111111111';
  exception when insufficient_privilege then
    null;  -- 0123: 프로필은 앱 역할이 직접 고칠 수 없다
  end;
  perform pg_temp.ok(
    (select display_name from public.profiles
      where id = '11111111-1111-1111-1111-111111111111') = 'Ara Kim',
    '남의 프로필은 고쳐지지 않는다');
end $$;

-- ════════════════════════════════════════════════════════════════════
\echo ''
\echo '── 커뮤니티 ─────────────────────────────────────────────────────'
-- ════════════════════════════════════════════════════════════════════

call pg_temp.login('11111111-1111-1111-1111-111111111111');

do $$
declare v_crew uuid;
begin
  -- 표에 직접 쓰기는 막혀 있다(0022). 앱과 같은 함수로 만든다.
  v_crew := public.crew_create('한강 러너스', 'HR', '매주 토요일', '서울 마포', 'OPEN');
  insert into fix (k, v) values ('crew', v_crew::text);

  perform pg_temp.ok(
    (select count(*) from public.crew_members
      where crew_id = v_crew and user_id = '11111111-1111-1111-1111-111111111111'
        and role = 'OWNER') = 1,
    '크루를 만들면 만든 사람이 바로 주인 멤버가 된다');
  perform pg_temp.ok(
    (select member_count from public.crew_feed where id = v_crew) = 1,
    '크루 목록에 인원이 세어진다');
end $$;

-- 정책은 예외를 던지지 않고 0행으로 막는다. 그래서 must_fail 이 아니라
-- 지운 뒤에 남아 있는지로 확인한다.
do $$
begin
  begin
    delete from public.crew_members
     where crew_id = pg_temp.fx('crew')::uuid
       and user_id = '11111111-1111-1111-1111-111111111111';
  exception when insufficient_privilege then
    null;  -- 0123: 크루 · 글 · 코스 · 댓글은 앱 역할이 직접 지울 수 없다(crew_leave 등 RPC 로만)
  end;
  perform pg_temp.ok(
    (select count(*) from public.crew_members
      where crew_id = pg_temp.fx('crew')::uuid) = 1,
    '주인은 크루에서 나갈 수 없다 (0행 삭제)');
end $$;

-- 크루 전용 글과 전체 글
do $$
declare v_post bigint; v_crew uuid := pg_temp.fx('crew')::uuid;
begin
  v_post := public.post_create('FREE', null, '오늘 날씨 좋네요', '한강 추천', null, null, null, null, null, null);
  insert into fix (k, v) values ('post_open', v_post::text);

  v_post := public.post_create('TIP', v_crew, '크루만 보는 글', '내일 6시', null, null, null, null, null, null);
  insert into fix (k, v) values ('post_crew', v_post::text);

  v_post := public.post_create('FLASH', null, '오늘 저녁 7시 번개', '', '여의도 한강공원', 5,
                               now() + interval '3 hours', 2, null, null);
  insert into fix (k, v) values ('post_flash', v_post::text);
end $$;

call pg_temp.login('22222222-2222-2222-2222-222222222222');

do $$
begin
  perform pg_temp.ok(
    (select count(*) from public.post_feed
      where id = pg_temp.fx('post_open')::bigint) = 1,
    '전체 게시판 글은 누구나 본다');
  perform pg_temp.ok(
    (select count(*) from public.post_feed
      where id = pg_temp.fx('post_crew')::bigint) = 0,
    '크루 글은 멤버가 아니면 안 보인다');
end $$;

call pg_temp.must_fail(
  format($q$ insert into public.comments (post_id, parent_id, author_id, body)
             values (%s, null, '22222222-2222-2222-2222-222222222222', '안 보이는데 댓글') $q$,
         pg_temp.fx('post_crew')),
  '안 보이는 글에는 댓글을 못 단다');

call pg_temp.must_fail(
  format($q$ insert into public.posts (author_id, category, crew_id, title)
             values ('22222222-2222-2222-2222-222222222222', 'FREE', '%s', '남의 크루에 글쓰기') $q$,
         pg_temp.fx('crew')),
  '안 들어간 크루 게시판에는 글을 못 쓴다');

call pg_temp.must_fail(
  $q$ insert into public.posts (author_id, category, title)
      values ('11111111-1111-1111-1111-111111111111', 'FREE', '남의 이름으로') $q$,
  '남의 이름으로 글을 쓸 수 없다');

-- 가입하면 보인다(앱처럼 가입 함수로 — 표에 직접 쓰는 길은 0047 이 막았다)
do $$
begin
  perform pg_temp.ok(public.crew_join(pg_temp.fx('crew')::uuid) = 'JOINED', '자유 가입 크루에는 바로 들어간다');
  perform pg_temp.ok(
    (select count(*) from public.post_feed
      where id = pg_temp.fx('post_crew')::bigint) = 1,
    '크루에 들어가면 크루 글이 보인다');
end $$;

call pg_temp.must_fail(
  format($q$ insert into public.crew_members (crew_id, user_id, role)
             values ('%s', '33333333-3333-3333-3333-333333333333', 'OWNER') $q$,
         pg_temp.fx('crew')),
  '남을 대신 가입시킬 수 없다');

-- 좋아요와 댓글
do $$
declare v_post bigint := pg_temp.fx('post_open')::bigint;
begin
  insert into public.post_likes (post_id, user_id)
  values (v_post, '22222222-2222-2222-2222-222222222222');
  perform public.comment_create(v_post, null, '저도 갈래요');

  perform pg_temp.ok(
    (select likes from public.post_feed where id = v_post) = 1, '좋아요가 세어진다');
  perform pg_temp.ok(
    (select liked from public.post_feed where id = v_post), '내가 누른 좋아요가 표시된다');
  perform pg_temp.ok(
    (select comment_count from public.post_feed where id = v_post) = 1, '댓글 수가 세어진다');
  perform pg_temp.ok(
    not (select mine from public.post_feed where id = v_post), '남의 글은 mine 이 아니다');
  perform pg_temp.ok(
    (select author from public.post_feed where id = v_post) = 'Ara Kim',
    '작성자 이름이 프로필에서 온다');
end $$;

-- 번개러닝 정원
do $$
declare v_post bigint := pg_temp.fx('post_flash')::bigint; v_n int;
begin
  -- 번개를 연 사람(1111)은 post_create 가 첫 참가자로 넣는다. 2222 가 둘째다.
  select public.join_flash(v_post) into v_n;
  perform pg_temp.ok(v_n = 2, '번개에 참가하면 인원이 센다');
  select public.join_flash(v_post) into v_n;
  perform pg_temp.ok(v_n = 2, '두 번 눌러도 한 명이다');
end $$;

call pg_temp.must_fail(
  format($q$ insert into public.flash_participants (post_id, user_id)
             values (%s, '22222222-2222-2222-2222-222222222222') $q$,
         pg_temp.fx('post_flash')),
  '참가자 표에 직접 넣을 수 없다');

call pg_temp.login('33333333-3333-3333-3333-333333333333');
call pg_temp.must_fail(
  format($q$ select public.join_flash(%s) $q$, pg_temp.fx('post_flash')),
  '정원이 차면 더 들어갈 수 없다');

-- 차단
call pg_temp.login('33333333-3333-3333-3333-333333333333');
do $$
begin
  perform pg_temp.ok(
    (select count(*) from public.post_feed
      where id = pg_temp.fx('post_open')::bigint) = 1,
    '차단 전에는 글이 보인다');

  insert into public.user_blocks (blocker_id, blocked_id)
  values ('33333333-3333-3333-3333-333333333333', '11111111-1111-1111-1111-111111111111');

  perform pg_temp.ok(
    (select count(*) from public.post_feed
      where id = pg_temp.fx('post_open')::bigint) = 0,
    '차단하면 그 사람 글이 내 화면에서 사라진다');
end $$;

call pg_temp.login('22222222-2222-2222-2222-222222222222');
do $$
begin
  perform pg_temp.ok(
    (select count(*) from public.post_feed
      where id = pg_temp.fx('post_open')::bigint) = 1,
    '남이 차단해도 내 화면은 그대로다');
  perform pg_temp.ok(
    (select count(*) from public.user_blocks) = 0, '남의 차단 목록은 보이지 않는다');
end $$;

-- 신고
do $$
begin
  insert into public.content_reports (reporter_id, target_type, target_id, reason, note)
  values ('22222222-2222-2222-2222-222222222222', 'POST',
          pg_temp.fx('post_open'), 'SPAM', '광고입니다');
  perform pg_temp.ok((select count(*) from public.content_reports) = 1, '신고를 넣을 수 있다');
end $$;

call pg_temp.must_fail(
  $q$ update public.content_reports set status = 'DISMISSED' $q$,
  '신고 처리 상태를 앱이 바꿀 수 없다');

-- 코스 — 앱은 표에 직접 쓰지 못한다(course_share 로만). 검사용 줄은 관리자로 넣는다.
call pg_temp.login('11111111-1111-1111-1111-111111111111');
call pg_temp.must_fail(
  $q$ insert into public.courses (owner_id, name, distance_km, track, shared)
      values ('11111111-1111-1111-1111-111111111111', 'x', 'NaN', '1,1', true) $q$,
  '코스 표에 직접 넣을 수 없다 (거리 · 개수 검사를 건너뛰지 못하게)');
reset role;
insert into public.courses (owner_id, name, area, distance_km, track, shared)
values ('11111111-1111-1111-1111-111111111111', '한강 5km', '서울 마포', 5.0,
        '37.5,127.0;37.51,127.0', true);
insert into public.courses (owner_id, name, area, distance_km, shared)
values ('11111111-1111-1111-1111-111111111111', '혼자 보는 코스', '서울', 3.0, false);
set role authenticated;
call pg_temp.login('11111111-1111-1111-1111-111111111111');
do $$
begin
  perform pg_temp.ok((select count(*) from public.course_feed) = 2, '내 코스는 다 보인다');
end $$;

call pg_temp.login('22222222-2222-2222-2222-222222222222');
do $$
begin
  perform pg_temp.ok((select count(*) from public.course_feed) = 1,
    '공유하지 않은 코스는 남에게 안 보인다');
end $$;

-- ════════════════════════════════════════════════════════════════════
\echo ''
\echo '── 랭킹 ─────────────────────────────────────────────────────────'
-- ════════════════════════════════════════════════════════════════════

call pg_temp.must_fail(
  $q$ select count(*) from public.runner_stats $q$,
  '러너 합계 뷰를 앱이 직접 읽을 수 없다');

call pg_temp.login('11111111-1111-1111-1111-111111111111');
do $$
declare r record;
begin
  select * into r from public.leaderboard('TOP_SPEED', 20) where is_me;
  perform pg_temp.ok(r.rank = 1, '뛴 사람이 나뿐이면 1등이다');
  perform pg_temp.ok(r.monogram = 'AK', '이름 약자가 나온다 (Ara Kim → AK)');
  perform pg_temp.ok(r.top_speed_kmh between 11.5 and 12.5, '순위표의 속도는 경로에서 나온 값이다');

  select * into r from public.leaderboard('TOTAL_SUP', 20) where is_me;
  -- 적립은 20 + 460.00, 쓴 10 은 순위에서 빼지 않는다
  perform pg_temp.ok(r.sup = 480,
    format('누적 적립으로 줄을 세운다 (쓴 돈은 빼지 않는다, %s)', r.sup));

  perform pg_temp.ok(
    (select count(*) from public.leaderboard('LONGEST_TIME', 20)) >= 1,
    '누적 시간 순위도 나온다');

  select * into r from public.leaderboard('TOP_SPEED', 20) where is_me;
  perform pg_temp.ok(r.total = 1, '전체 인원이 함께 온다 ("N명 중 몇 등"의 N)');
end $$;

-- ── 기간 ──
--
-- 준비물의 러닝은 어제 10시에 있었다. 주간·월간 창에는 확실히 들어가고,
-- 일간은 지금 몇 시냐에 따라 들쭉날쭉하므로 여기서 단정하지 않는다.
do $$
declare r record;
begin
  perform pg_temp.ok(
    public.rank_period_start('ALL') = '-infinity'::timestamptz,
    '전체기간의 시작은 -infinity 다 (어떤 시각과 비교해도 참)');
  perform pg_temp.ok(
    public.rank_period_start('WEEK') between now() - interval '7 days 1 minute'
                                        and now() - interval '6 days 23 hours',
    '주간은 최근 7일이다');
  perform pg_temp.ok(
    public.rank_period_start('없는기간') = '-infinity'::timestamptz,
    '모르는 기간은 전체기간으로 친다');

  select * into r from public.leaderboard('TOP_SPEED', 20, 'MONTH') where is_me;
  perform pg_temp.ok(r.rank = 1, '월간 순위에도 어제 뛴 기록이 들어간다');
  perform pg_temp.ok(r.top_speed_kmh between 11.5 and 12.5,
    '기간을 좁혀도 속도는 경로에서 나온 값이다');

  select * into r from public.leaderboard('TOTAL_SUP', 20, 'MONTH') where is_me;
  perform pg_temp.ok(r.sup > 0, '월간 적립 순위에도 내 줄이 있다');
end $$;

-- 300등도 자기 줄이 보여야 한다
call pg_temp.login('33333333-3333-3333-3333-333333333333');
do $$
declare v_start timestamptz := pg_temp.fx('base')::timestamptz + interval '8 hours';
begin
  perform public.record_session(v_start, v_start + interval '300 seconds', 300, 300, '', 0, 1, 'WATER');
  perform pg_temp.ok(
    (select count(*) from public.leaderboard('TOP_SPEED', 1) where is_me) = 1,
    '상위 1명만 받아도 내 줄은 함께 온다');
  perform pg_temp.ok(
    (select max(total) from public.leaderboard('TOP_SPEED', 1)) = 2,
    '한 줄만 받아도 전체 인원은 2명으로 나온다');
end $$;

-- 속성(종족)별 순위표는 없앴다 (0028)
do $$ begin
  perform pg_temp.ok(
    not exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                 where n.nspname = 'public' and p.proname = 'faction_leaderboard'),
    '속성별 순위 함수가 남아 있지 않다');
end $$;


-- ════════════════════════════════════════════════════════════════
--  NFT 마켓
-- ════════════════════════════════════════════════════════════════
--
-- 돈과 소유권이 함께 움직이는 곳이라 한 줄씩 두드려 본다. "아마 맞을
-- 것이다"로 넘어가면, 틀렸을 때 나타나는 곳은 남의 잔고다.

reset role;

-- 남의 잔고도 봐야 한다 (원장은 제 것만 보이게 막혀 있다).
-- 검사 안에서만 쓰는 뒷문이고, Supabase 에는 올라가지 않는다.
-- 신발의 주인 — 앱 권한으로는 주인 칸을 못 읽으므로(0031) 검사용으로 관리자 권한에서 읽는다
create or replace function pg_temp.owner_of(p_id bigint) returns uuid
language sql stable security definer as $$ select owner_id from public.market_sneakers where id = p_id $$;

create or replace function pg_temp.bal(p_user uuid) returns numeric
language sql security definer as $$
  select coalesce(sum(amount), 0)::numeric(20,4) from public.sup_ledger where user_id = p_user
$$;

-- economy 스키마는 앱 역할에 열려 있지 않다 (열 이유가 없다). 검사에서만 읽는다.
create or replace function pg_temp.cap() returns int
language sql security definer as $$ select economy.market_import_cap() $$;

-- 거래는 서버가 만든 신발만 된다(0023 — 폰이 정한 등급·레벨로 SUP 를 받아 가지 못하게).
-- 여기서는 폰에서 올린 신발을 서버 신발로 바꿔 거래 규칙을 검사한다.
create or replace function pg_temp.server_shoe(p_id bigint) returns bigint
language sql security definer as $$
  update public.market_sneakers set origin = 'PAID_DRAW' where id = p_id returning id
$$;

-- 살 돈을 쥐여 준다. 실제로는 뛰어야 생기지만 여기서는 원장에 바로 적는다.
insert into public.sup_ledger (user_id, kind, amount, description) values
  ('22222222-2222-2222-2222-222222222222', 'EARN_WALK', 10000, '검사용'),
  ('33333333-3333-3333-3333-333333333333', 'EARN_WALK', 10000, '검사용');
-- 거래소는 운영에서 멈춰 둔다(0108 market_trading_enabled 기본 false). 거래 규칙 검사는 연 채로 하고, 멈춤은 0108 절에서 본다
update public.economy_settings set value = 'true'::jsonb where key = 'market_trading_enabled';

set role authenticated;

-- ── 등록 ──
call pg_temp.login(null);
call pg_temp.must_fail(
  $q$ select public.market_import(1, 'FIRE', 'COMMON', 0, 1, 1, 1, 100) $q$,
  '로그인 없이는 등록할 수 없다');

call pg_temp.login('11111111-1111-1111-1111-111111111111');
do $$
declare v_a bigint; v_b bigint;
begin
  v_a := public.market_import(1, 'FIRE', 'RARE', 0, 9, 1.2, 1.1, 100);
  perform pg_temp.ok(v_a is not null, '폰의 신발을 거래소에 올린다');

  v_b := public.market_import(1, 'FIRE', 'RARE', 0, 30, 1.2, 1.1, 90);
  perform pg_temp.ok(v_a = v_b, '같은 신발을 다시 올려도 늘어나지 않는다');
  perform pg_temp.ok(
    (select level from public.market_sneakers where id = v_a) = 9,
    '다시 올려도 레벨은 그대로다 — 폰이 적은 레벨로 레벨 상자가 나가던 것 (0122, 예전엔 최신으로 갱신)');
  perform pg_temp.ok(
    (select count(*) from public.market_sneakers) = 1,
    '장부에는 한 켤레만 있다');
  perform pg_temp.ok(
    (select mint_number from public.market_sneakers where id = v_a) > 0,
    '거래소 전체에서 유일한 민팅 번호가 붙는다');

  insert into fix values ('sn1', v_a::text);
end $$;

call pg_temp.must_fail(
  format($q$ select public.market_list(%s, 100) $q$, pg_temp.fx('sn1')),
  '폰에서 올린 예전 신발은 팔 수 없다 (등급·레벨을 폰이 정했다)');
do $$ begin perform pg_temp.server_shoe(pg_temp.fx('sn1')::bigint); end $$;

call pg_temp.must_fail(
  $q$ insert into public.market_sneakers (owner_id, faction, rarity, variant, level, durability)
      values ('11111111-1111-1111-1111-111111111111', 'FIRE', 'LEGENDARY', 0, 30, 100) $q$,
  '장부에 직접 신발을 적을 수는 없다');

call pg_temp.must_fail(
  $q$ insert into public.market_trades (faction, rarity, variant, level, price, kind)
      values ('FIRE', 'LEGENDARY', 0, 30, 999999, 'BY_ASK') $q$,
  '체결 내역을 직접 지어낼 수 없다');

-- ── 매물 ──
do $$
declare v_listing bigint; v_sn bigint := pg_temp.fx('sn1')::bigint;
begin
  call pg_temp.must_fail(
    format($q$ select public.market_list(%s, 0.5) $q$, v_sn),
    '너무 싼 값은 걸리지 않는다');

  v_listing := public.market_list(v_sn, 500);
  perform pg_temp.ok(v_listing is not null, '내 스니커즈를 판다고 내놓는다');
  perform pg_temp.ok(
    (select status from public.market_sneakers where id = v_sn) = 'LISTED',
    '내놓은 신발은 판매 중으로 바뀐다');
  perform pg_temp.ok(
    (select count(*) from public.market_asks where sneaker_id = v_sn) = 1,
    '매물 장부에 한 줄이 선다');
  perform pg_temp.ok(
    (select level from public.market_asks where sneaker_id = v_sn) = 9,
    '매물 줄에 레벨이 함께 온다 — 같은 모델도 켤레마다 값이 다르므로');
  perform pg_temp.ok(
    (select ask from public.market_quotes where rarity = 'RARE') = 500,
    '시세판의 즉시 구매가가 최저 매물 값이다');

  call pg_temp.must_fail(
    format($q$ select public.market_list(%s, 600) $q$, v_sn),
    '한 켤레를 두 곳에 걸 수는 없다');

  insert into fix values ('listing1', v_listing::text);
end $$;

call pg_temp.must_fail(
  $q$ select public.market_buy_now(pg_temp.fx('listing1')::bigint) $q$,
  '내 매물은 내가 살 수 없다 (자전거래)');

-- ── 즉시 구매 ──
call pg_temp.login('22222222-2222-2222-2222-222222222222');
do $$
declare
  v_seller uuid := '11111111-1111-1111-1111-111111111111';
  v_buyer  uuid := '22222222-2222-2222-2222-222222222222';
  v_sn bigint := pg_temp.fx('sn1')::bigint;
  v_before numeric := pg_temp.bal(v_buyer);
  v_before_seller numeric := pg_temp.bal(v_seller);
  v_trade bigint;
begin
  v_trade := public.market_buy_now(pg_temp.fx('listing1')::bigint);
  perform pg_temp.ok(v_trade is not null, '매물을 산다');
  perform pg_temp.ok(
    exists (select 1 from public.my_sneakers() where id = v_sn),
    '신발의 주인이 바뀐다 (산 사람의 내 신발에 들어온다)');
  perform pg_temp.ok(
    (select status from public.market_sneakers where id = v_sn) = 'OWNED',
    '팔린 신발은 판매 중에서 풀린다');
  perform pg_temp.ok(pg_temp.bal(v_buyer) = v_before - 500, '산 사람 잔고에서 값이 빠진다');
  -- 수수료 2.5% = 12.5
  -- 500 에서 수수료 2.5%(12.5)를 뗀 487.5
  perform pg_temp.ok(pg_temp.bal(v_seller) = v_before_seller + 487.5,
    '판 사람은 수수료를 뗀 만큼 받는다');
  perform pg_temp.ok(
    (select count(*) from public.market_asks where sneaker_id = v_sn) = 0,
    '팔린 매물은 장부에서 사라진다');
  perform pg_temp.ok(
    (select price from public.market_trades where id = v_trade) = 500,
    '체결 내역에 값이 남는다');
  perform pg_temp.ok(
    (select last_price from public.market_quotes where rarity = 'RARE') = 500,
    '시세판에 최근 체결가가 뜬다');
end $$;

call pg_temp.must_fail(
  $q$ select public.market_buy_now(pg_temp.fx('listing1')::bigint) $q$,
  '이미 팔린 매물은 두 번 팔리지 않는다');

-- ── 구매 입찰과 즉시 판매 ──
call pg_temp.login('33333333-3333-3333-3333-333333333333');
do $$
declare
  v_me uuid := '33333333-3333-3333-3333-333333333333';
  v_before numeric := pg_temp.bal(v_me);
  v_bid bigint;
begin
  call pg_temp.must_fail(
    $q$ select public.market_bid('FIRE', 'RARE', 0, 1, 999999) $q$,
    '잔고보다 큰 값은 걸 수 없다');

  v_bid := public.market_bid('FIRE', 'RARE', 0, 5, 300);
  perform pg_temp.ok(v_bid is not null, '모델에 구매 입찰을 건다');
  perform pg_temp.ok(pg_temp.bal(v_me) = v_before - 300,
    '건 값은 잠긴다 — 같은 돈으로 여러 곳에 걸 수 없게');
  perform pg_temp.ok(
    (select bid from public.market_quotes where rarity = 'RARE') = 300,
    '시세판의 즉시 판매가가 최고 입찰가다');
  insert into fix values ('bid1', v_bid::text);
end $$;

-- 레벨이 모자란 신발은 그 입찰에 팔 수 없다
call pg_temp.login('11111111-1111-1111-1111-111111111111');
do $$
declare v_low bigint;
begin
  v_low := pg_temp.server_shoe(public.market_import(2, 'FIRE', 'RARE', 0, 3, 1, 1, 100));
  insert into fix values ('sn_low', v_low::text);
end $$;

call pg_temp.must_fail(
  $q$ select public.market_sell_now(pg_temp.fx('sn_low')::bigint, pg_temp.fx('bid1')::bigint) $q$,
  '최소 레벨에 못 미치면 그 입찰에 팔 수 없다');

call pg_temp.login('22222222-2222-2222-2222-222222222222');
do $$
declare
  v_seller uuid := '22222222-2222-2222-2222-222222222222';
  v_buyer  uuid := '33333333-3333-3333-3333-333333333333';
  v_sn bigint := pg_temp.fx('sn1')::bigint;
  v_before_seller numeric := pg_temp.bal(v_seller);
  v_before_buyer  numeric := pg_temp.bal(v_buyer);
begin
  perform public.market_sell_now(v_sn, pg_temp.fx('bid1')::bigint);
  perform pg_temp.ok(
    pg_temp.owner_of(v_sn) = v_buyer,
    '즉시 판매로 주인이 바뀐다');
  -- 300 - 2.5% = 292.5
  perform pg_temp.ok(pg_temp.bal(v_seller) = v_before_seller + 292.5,
    '판 사람은 입찰가에서 수수료를 뗀 만큼 받는다');
  perform pg_temp.ok(pg_temp.bal(v_buyer) = v_before_buyer,
    '산 사람 잔고는 그대로다 — 입찰할 때 이미 잠갔으므로 두 번 내지 않는다');
  perform pg_temp.ok(
    (select count(*) from public.market_bid_book) = 0,
    '체결된 입찰은 장부에서 사라진다');
end $$;

-- ── 입찰 취소 ──
call pg_temp.login('33333333-3333-3333-3333-333333333333');
do $$
declare
  v_me uuid := '33333333-3333-3333-3333-333333333333';
  v_before numeric := pg_temp.bal(v_me);
  v_bid bigint;
begin
  v_bid := public.market_bid('WATER', 'EPIC', 1, 1, 200);
  perform pg_temp.ok(pg_temp.bal(v_me) = v_before - 200, '입찰하면 잠긴다');
  perform public.market_cancel_bid(v_bid);
  perform pg_temp.ok(pg_temp.bal(v_me) = v_before, '입찰을 거두면 잠긴 SUP 가 풀린다');
  perform public.market_cancel_bid(v_bid);
  perform pg_temp.ok(pg_temp.bal(v_me) = v_before, '두 번 거둬도 두 번 풀리지 않는다');
end $$;

-- ── 교차 체결 ──
--
-- 값은 먼저 걸려 있던 쪽(메이커)의 값으로 정해진다. 나중에 들어온 쪽이
-- 값을 밀어 올리거나 내리지 못하게 하는 거래소의 기본 규칙이다.
call pg_temp.login('33333333-3333-3333-3333-333333333333');
do $$
declare v_bid bigint;
begin
  v_bid := public.market_bid('FIRE', 'RARE', 0, 1, 400);
  insert into fix values ('bid_cross', v_bid::text);
end $$;

call pg_temp.login('11111111-1111-1111-1111-111111111111');
do $$
declare
  v_me uuid := '11111111-1111-1111-1111-111111111111';
  v_before numeric := pg_temp.bal(v_me);
  v_sn bigint := pg_temp.fx('sn_low')::bigint;
  v_listing bigint;
begin
  -- 250 에 내놨는데 400 을 부른 사람이 이미 있다 → 400 에 팔린다
  v_listing := public.market_list(v_sn, 250);
  perform pg_temp.ok(v_listing is null, '값이 맞으면 매물로 서지 않고 바로 팔린다');
  perform pg_temp.ok(pg_temp.bal(v_me) = v_before + 390,
    '체결가는 먼저 걸려 있던 입찰의 값이다 (400 - 수수료 10)');
  perform pg_temp.ok(
    pg_temp.owner_of(v_sn)
      = '33333333-3333-3333-3333-333333333333',
    '교차 체결로도 주인이 바뀐다');
  perform pg_temp.ok(
    (select status from public.market_bids where id = pg_temp.fx('bid_cross')::bigint) = 'FILLED',
    '체결된 입찰은 닫힌다');
end $$;

-- 반대 방향 — 매물이 먼저 있고 그보다 높은 값으로 입찰하면 매물 값에 산다
call pg_temp.login('33333333-3333-3333-3333-333333333333');
do $$
declare v_sn bigint; v_listing bigint;
begin
  v_sn := pg_temp.server_shoe(public.market_import(9, 'WIND', 'EPIC', 2, 12, 1, 1, 100));
  v_listing := public.market_list(v_sn, 700);
  perform pg_temp.ok(v_listing is not null, '매물이 먼저 선다');
  insert into fix values ('sn_wind', v_sn::text);
end $$;

call pg_temp.login('22222222-2222-2222-2222-222222222222');
do $$
declare
  v_me uuid := '22222222-2222-2222-2222-222222222222';
  v_before numeric := pg_temp.bal(v_me);
  v_bid bigint;
begin
  v_bid := public.market_bid('WIND', 'EPIC', 2, 1, 900);
  perform pg_temp.ok(v_bid is null, '살 수 있는 매물이 있으면 기다리지 않는다');
  perform pg_temp.ok(pg_temp.bal(v_me) = v_before - 700,
    '부른 값(900)이 아니라 매물 값(700)을 낸다');
  perform pg_temp.ok(
    pg_temp.owner_of(pg_temp.fx('sn_wind')::bigint) = v_me,
    '교차 체결로 신발을 받는다');
end $$;

-- ── 매물 거두기 ──
call pg_temp.login('22222222-2222-2222-2222-222222222222');
do $$
declare v_sn bigint := pg_temp.fx('sn_wind')::bigint; v_listing bigint;
begin
  v_listing := public.market_list(v_sn, 1200);
  perform public.market_cancel_listing(v_listing);
  perform pg_temp.ok(
    (select status from public.market_sneakers where id = v_sn) = 'OWNED',
    '매물을 거두면 신발이 판매 중에서 풀린다');
  perform pg_temp.ok(
    (select count(*) from public.market_asks where sneaker_id = v_sn) = 0,
    '거둔 매물은 장부에서 사라진다');
  insert into fix values ('listing_gone', v_listing::text);
end $$;

call pg_temp.login('33333333-3333-3333-3333-333333333333');
call pg_temp.must_fail(
  $q$ select public.market_cancel_listing(pg_temp.fx('listing_gone')::bigint) $q$,
  '남의 매물은 거둘 수 없다');

-- ── 내 것 보기 ──
call pg_temp.login('22222222-2222-2222-2222-222222222222');
do $$
begin
  perform pg_temp.ok(
    (select count(*) from public.market_my_sneakers()) = 1,
    '거래소가 아는 내 신발만 온다');
  perform pg_temp.ok(
    (select count(*) from public.market_my_trades(30)) >= 2,
    '내가 사고판 기록이 온다');
  perform pg_temp.ok(
    (select count(*) from public.market_my_trades(30) where not sold) >= 1,
    '산 것과 판 것이 구분된다');
end $$;

-- ── 올릴 수 있는 수 ──
--
-- 폰의 신발은 서버가 확인할 길이 없어 앱의 말을 믿는 수밖에 없다.
-- 그 믿음의 크기를 이 선으로 묶는다.
call pg_temp.login('11111111-1111-1111-1111-111111111111');
do $$
declare i int;
begin
  -- 이미 둘을 올렸다. 상한까지 채운다.
  for i in 3..pg_temp.cap() loop
    perform public.market_import(i, 'WATER', 'COMMON', 0, 1, 1, 1, 100);
  end loop;
  perform pg_temp.ok(
    (select count(*) from public.market_imports
      where user_id = '11111111-1111-1111-1111-111111111111') = pg_temp.cap(),
    '상한까지는 올라간다');
end $$;

call pg_temp.must_fail(
  $q$ select public.market_import(9999, 'WATER', 'COMMON', 0, 1, 1, 1, 100) $q$,
  '상한을 넘으면 더 올릴 수 없다');

call pg_temp.must_fail(
  $q$ select public.market_settle(1, '11111111-1111-1111-1111-111111111111',
        '22222222-2222-2222-2222-222222222222', 1, 'BY_ASK', true) $q$,
  '체결 함수는 바깥에서 부를 수 없다');


-- ════════════════════════════════════════════════════════════════
--  러닝 이벤트 · 러닝 건강 뉴스
-- ════════════════════════════════════════════════════════════════
--
-- 바깥 정보를 다루는 자리라, 틀렸을 때 나타나는 곳이 "헛걸음한 사용자"다.
-- 접수 상태와 날짜, 그리고 어떤 링크가 열리는지를 특히 두드려 본다.

reset role;

insert into public.app_admins (user_id, note)
values ('11111111-1111-1111-1111-111111111111', '검사용 운영자');

set role authenticated;

-- ── 주소 검사 ──
do $$
begin
  perform pg_temp.ok(public.is_web_url('https://seoul-marathon.com/main'), 'https 주소는 통과한다');
  perform pg_temp.ok(public.is_web_url(null), '주소가 없는 것은 막지 않는다 (모를 수 있다)');
  perform pg_temp.ok(not public.is_web_url('javascript:alert(1)'), 'javascript 스킴은 막힌다');
  perform pg_temp.ok(not public.is_web_url('data:text/html,hi'), 'data 스킴은 막힌다');
  perform pg_temp.ok(not public.is_web_url('file:///etc/passwd'), 'file 스킴은 막힌다');
  perform pg_temp.ok(not public.is_web_url('intent://x#Intent;end'), '앱 실행 스킴은 막힌다');
end $$;

-- ── 운영자만 고칠 수 있다 ──
call pg_temp.login('22222222-2222-2222-2222-222222222222');
call pg_temp.must_fail(
  $q$ select public.admin_upsert_event(null, '남이 만든 대회') $q$,
  '운영자가 아니면 대회를 등록할 수 없다');
call pg_temp.must_fail(
  $q$ insert into public.running_events (title) values ('직접 넣은 대회') $q$,
  '표에 직접 대회를 적을 수는 없다');
call pg_temp.must_fail(
  $q$ insert into public.news_articles (title, original_url)
      values ('직접 넣은 기사', 'https://example.com/x') $q$,
  '표에 직접 기사를 적을 수는 없다');
call pg_temp.must_fail(
  $q$ insert into public.app_admins (user_id) values (auth.uid()) $q$,
  '스스로를 운영자로 올릴 수 없다');

-- ── 대회 등록 ──
call pg_temp.login('11111111-1111-1111-1111-111111111111');
do $$
declare v_id uuid; v_past uuid; v_unknown uuid;
begin
  call pg_temp.must_fail(
    $q$ select public.admin_upsert_event(null, '나쁜 링크 대회',
        p_official_url => 'javascript:alert(1)') $q$,
    '이상한 주소가 든 대회는 등록되지 않는다');

  v_id := public.admin_upsert_event(
    null, '서울하프마라톤',
    p_organizer => '서울시', p_region => '서울', p_venue => '여의도',
    p_event_date => (current_date + 40),
    p_event_type => 'ROAD',
    p_registration_status => 'OPEN',
    p_registration_close_at => now() + interval '20 days',
    p_official_url => 'https://seoul-marathon.com/main',
    p_registration_url => 'https://seoul-marathon.com/apply',
    p_source_id => 'manual', p_edition_year => 2026,
    p_visibility => 'PUBLIC');
  perform pg_temp.ok(v_id is not null, '운영자는 대회를 등록한다');
  insert into fix values ('ev1', v_id::text);

  -- 한 대회에 여러 종목
  perform public.admin_add_discipline(v_id, '10K', '10K', 10000,
    now() + interval '20 days', 'OPEN', 30000);
  perform public.admin_add_discipline(v_id, '하프', 'HALF', 21097,
    now() + interval '10 days', 'OPEN', 50000);
  perform public.admin_add_discipline(v_id, '5km 건강달리기', 'LTE_5K', 5000,
    null, 'UNKNOWN', null);

  -- 지난 대회
  v_past := public.admin_upsert_event(
    null, '작년 가을 마라톤', p_region => '부산',
    p_event_date => (current_date - 30), p_visibility => 'PUBLIC',
    p_source_url => 'https://example.org/past');
  insert into fix values ('ev_past', v_past::text);

  -- 접수 정보를 모르는 대회
  v_unknown := public.admin_upsert_event(
    null, '접수 미상 대회', p_region => '경기',
    p_event_date => (current_date + 60), p_visibility => 'PUBLIC',
    p_source_url => 'https://example.org/unknown');
  insert into fix values ('ev_unknown', v_unknown::text);
end $$;

-- ── 목록 ──
call pg_temp.login('22222222-2222-2222-2222-222222222222');
do $$
declare r record; n int;
begin
  select count(*) into n from public.list_running_events();
  perform pg_temp.ok(n = 2, '지난 대회는 기본 목록에 없다 (' || n || '건)');

  perform pg_temp.ok(
    (select count(*) from public.list_running_events(p_include_past => true)) = 3,
    '지난 대회는 따로 물으면 나온다');

  -- 복수 종목 대회가 거리마다 나온다
  for r in select unnest(array['10K', 'HALF', 'LTE_5K']) as d loop
    perform pg_temp.ok(
      (select count(*) from public.list_running_events(p_distance => r.d)) = 1,
      r.d || ' 필터에 그 대회가 나온다');
  end loop;
  perform pg_temp.ok(
    (select count(*) from public.list_running_events(p_distance => 'FULL')) = 0,
    '없는 거리로 거르면 나오지 않는다');

  select * into r from public.list_running_events(p_query => '하프마라톤');
  perform pg_temp.ok(r.title = '서울하프마라톤', '이름으로 찾는다');
  perform pg_temp.ok(r.event_date = current_date + 40, '개최일이 그대로다');
  perform pg_temp.ok(r.registration_close_at::date = (now() + interval '20 days')::date,
    '접수 마감일이 개최일과 섞이지 않는다');
  perform pg_temp.ok(not r.has_start_time,
    '출발 시각을 모르면 시각이 없다고 알려 준다 (00:00 으로 지어내지 않는다)');
  perform pg_temp.ok(r.destination_type = 'REGISTRATION' and r.target_url like '%/apply',
    '접수 링크가 있으면 접수 사이트로 보낸다');
  perform pg_temp.ok(r.total_count = 1,
    '전체 건수는 거른 뒤의 수다 — 쪽나눔이 이 수를 보고 다음 쪽을 부른다');
  perform pg_temp.ok(
    (select max(total_count) from public.list_running_events()) = 2,
    '거르지 않으면 전체 건수가 다 센다');

  select * into r from public.list_running_events(p_region => '경기');
  perform pg_temp.ok(r.registration_status = 'UNKNOWN', '접수 정보 미상은 미상으로 남는다');
  perform pg_temp.ok(r.destination_type = 'SOURCE_ONLY',
    '공식 링크를 모르면 출처에서 확인으로 보낸다');

  perform pg_temp.ok(
    (select count(*) from public.list_running_events(p_status => 'OPEN')) = 1,
    '접수 중으로 거르면 미상인 대회는 끼지 않는다');

  perform pg_temp.ok(
    (select count(*) from public.event_disciplines_of(pg_temp.fx('ev1')::uuid)) = 3,
    '종목 세 개가 함께 온다');
end $$;

-- ── 취소·연기 ──
call pg_temp.login('11111111-1111-1111-1111-111111111111');
do $$
begin
  perform public.admin_set_event_state(pg_temp.fx('ev1')::uuid, p_cancelled => 'POSTPONED');
end $$;

call pg_temp.login('22222222-2222-2222-2222-222222222222');
do $$
declare first_row record;
begin
  select * into first_row from public.list_running_events() limit 1;
  perform pg_temp.ok(first_row.cancelled_or_postponed = 'NONE',
    '연기된 대회는 뒤로 밀린다 — 달릴 수 있는 대회가 먼저다');
  perform pg_temp.ok(
    (select cancelled_or_postponed from public.list_running_events()
      where id = pg_temp.fx('ev1')::uuid) = 'POSTPONED',
    '연기 표시는 목록에 그대로 실린다');
end $$;

-- ── 숨김 ──
call pg_temp.login('11111111-1111-1111-1111-111111111111');
do $$
begin
  perform public.admin_set_event_state(pg_temp.fx('ev_unknown')::uuid, p_visibility => 'HIDDEN');
end $$;

call pg_temp.login('22222222-2222-2222-2222-222222222222');
do $$
begin
  perform pg_temp.ok(
    (select count(*) from public.list_running_events()) = 1,
    '숨긴 대회는 목록에서 빠진다');
  perform pg_temp.ok(
    (select count(*) from public.get_running_event(pg_temp.fx('ev_unknown')::uuid)) = 0,
    '숨긴 대회는 상세로도 볼 수 없다');
end $$;

-- ── 관심 저장 ──
do $$
declare v_me uuid := '22222222-2222-2222-2222-222222222222';
begin
  perform public.save_event(pg_temp.fx('ev1')::uuid, true);
  perform public.save_event(pg_temp.fx('ev1')::uuid, true);
  perform pg_temp.ok(
    (select count(*) from public.saved_events where user_id = v_me) = 1,
    '두 번 저장해도 한 줄이다');
  perform pg_temp.ok(
    (select saved from public.list_running_events() where id = pg_temp.fx('ev1')::uuid),
    '목록에 저장 여부가 함께 온다');
  perform public.save_event(pg_temp.fx('ev1')::uuid, false);
  perform public.save_event(pg_temp.fx('ev1')::uuid, false);
  perform pg_temp.ok(
    (select count(*) from public.saved_events where user_id = v_me) = 0,
    '두 번 해제해도 탈이 없다');
end $$;

-- ── 뉴스 ──
reset role;

-- 수집기(service_role)가 하는 일을 흉내 낸다. 앱 역할로는 못 넣는다.
insert into public.news_articles
  (title, publisher_name, publisher_domain, original_url, published_at, fetched_at,
   description, category, source_id, rights_status, relevance_score)
values
  ('러닝 초보를 위한 무릎 부상 예방법', 'SBS', 'news.sbs.co.kr',
   'https://news.sbs.co.kr/news/endPage.do?news_id=1', now() - interval '2 days', now(),
   '전문가들은 준비운동을 강조했다', 'INJURY', 'sbs', 'DESCRIPTION_OK', 8.5),
  ('걷기만 해도 혈압이 내려간다', 'KBS', 'news.kbs.co.kr',
   'https://news.kbs.co.kr/news/view.do?ncd=2', now() - interval '1 day', now(),
   '하루 30분 걷기의 효과', 'WALK_JOG', 'kbs', 'LINK_ONLY', 6.0);

-- 이용 범위가 확인되지 않은 기사에 요약과 이미지를 붙여 둔다.
-- 표에 값이 있어도 내보내면 안 된다는 것을 확인하기 위해서다.
update public.news_articles
   set summary = '이 요약은 나가면 안 된다', summary_type = 'AI_SUMMARY',
       thumbnail_url = 'https://news.kbs.co.kr/img/2.jpg', image_usage_status = 'UNKNOWN'
 where publisher_domain = 'news.kbs.co.kr';

set role authenticated;
call pg_temp.login('22222222-2222-2222-2222-222222222222');

do $$
declare r record;
begin
  perform pg_temp.ok((select count(*) from public.list_running_news()) = 2, '기사 두 건이 나온다');

  select * into r from public.list_running_news() where publisher_domain = 'news.kbs.co.kr';
  perform pg_temp.ok(r.summary is null,
    '본문 이용이 확인되지 않은 출처의 요약은 내보내지 않는다');
  perform pg_temp.ok(r.summary_type = 'NONE',
    '설명 이용도 확인되지 않았으면 표시 방식이 없음이 된다');
  perform pg_temp.ok(r.thumbnail_url is null,
    '이미지 사용 권한이 없으면 사진을 내보내지 않는다');
  perform pg_temp.ok(r.original_url like 'https://news.kbs.co.kr/%',
    '원문 주소와 출처명이 같은 곳을 가리킨다');

  select * into r from public.list_running_news() where publisher_domain = 'news.sbs.co.kr';
  perform pg_temp.ok(r.summary_type = 'SEARCH_DESCRIPTION',
    '검색 설명은 설명으로 표시된다 — AI 요약이라고 하지 않는다');
  perform pg_temp.ok(r.published_at < r.fetched_at,
    '기사 발행일과 우리가 주워 온 날이 구분된다');

  perform pg_temp.ok(
    (select count(*) from public.list_running_news(p_category => 'INJURY')) = 1,
    '주제로 거른다');
  perform pg_temp.ok(
    (select count(*) from public.list_running_news(p_publisher => 'news.sbs.co.kr')) = 1,
    '언론사로 거른다');
  perform pg_temp.ok(
    (select count(*) from public.list_running_news(p_query => '무릎')) = 1,
    '제목으로 찾는다');
end $$;

-- 중복은 수집기가 부딪히는 것이라 수집기 권한으로 확인한다.
-- 앱 권한으로 하면 RLS 에 먼저 막혀서 정작 유일 색인은 확인되지 않는다.
reset role;
call pg_temp.must_fail(
  $q$ insert into public.news_articles (title, original_url)
      values ('같은 주소 기사', 'https://news.sbs.co.kr/news/endPage.do?news_id=1') $q$,
  '같은 원문 주소는 두 번 들어가지 않는다');
set role authenticated;
call pg_temp.login('22222222-2222-2222-2222-222222222222');

-- ── 쪽나눔 한도 ──
do $$
begin
  perform pg_temp.ok(
    (select count(*) from public.list_running_news(p_limit => 100000)) <= 50,
    '앱이 큰 수를 보내도 서버가 잘라 준다');
  perform pg_temp.ok(
    (select count(*) from public.list_running_events(p_limit => -5)) >= 1,
    '앱이 음수를 보내도 빈 목록이 되지 않는다');
end $$;

-- ── 출처 ──
do $$
declare r record;
begin
  perform pg_temp.ok((select count(*) from public.running_sources_public) >= 8,
    '초기 출처 목록이 들어 있다');
  select * into r from public.running_sources_public where id = 'naver-news';
  perform pg_temp.ok(not r.enabled,
    '키가 없는 어댑터는 꺼진 채로 들어간다 — 켜져 있으면 연동이 끝난 것처럼 읽힌다');
  perform pg_temp.ok(not r.can_summarize, '요약 권한은 기본이 꺼짐이다');
  select * into r from public.running_sources_public where id = 'manual';
  perform pg_temp.ok(r.enabled, '운영자 등록 경로는 처음부터 열려 있다');
end $$;

call pg_temp.must_fail(
  $q$ select public.admin_set_source('naver-news', p_enabled => true) $q$,
  '운영자가 아니면 출처를 켤 수 없다');

reset role;

-- ════════════════════════════════════════════════════════════════════
\echo ''
\echo '── 크루 가입 방식 · 가입 신청 ───────────────────────────────────'
-- ════════════════════════════════════════════════════════════════════

set role authenticated;
call pg_temp.login('11111111-1111-1111-1111-111111111111');

do $$
declare v_crew uuid;
begin
  v_crew := public.crew_create('새벽 6시 크루', 'D6', '출근 전 5km', '서울 성수', 'APPROVAL');
  insert into fix (k, v) values ('crew_appr', v_crew::text);

  perform pg_temp.ok(
    (select owned and joined and join_policy = 'APPROVAL' from public.crew_feed where id = v_crew),
    '승인제 크루를 만들면 만든 사람이 주인으로 들어가 있다');
  perform pg_temp.ok(
    (select roster[1] from public.crew_feed where id = v_crew) = 'Ara Kim',
    '크루 명단은 크루장이 맨 앞이다');
end $$;

call pg_temp.must_fail(
  $q$ select public.crew_create('이상한 크루', 'X', '', '', 'SOMETIMES') $q$,
  '없는 가입 방식으로는 크루를 못 만든다');

call pg_temp.login('22222222-2222-2222-2222-222222222222');

do $$
declare v_crew uuid := pg_temp.fx('crew_appr')::uuid;
begin
  perform pg_temp.ok(public.crew_join(v_crew) = 'REQUESTED', '승인제 크루에 가입하면 신청이 된다');
  perform pg_temp.ok(
    (select requested and not joined and pending_count = 0 from public.crew_feed where id = v_crew),
    '신청한 사람에게는 "신청함"으로 보이고, 기다리는 수는 보이지 않는다');
  perform pg_temp.ok(public.crew_join(v_crew) = 'REQUESTED', '신청을 두 번 눌러도 한 건이다');
end $$;

call pg_temp.must_fail(
  format($q$ insert into public.crew_members (crew_id, user_id)
             values ('%s', '22222222-2222-2222-2222-222222222222') $q$,
         pg_temp.fx('crew_appr')),
  '승인제 크루에는 표를 직접 두드려 들어갈 수 없다');

call pg_temp.must_fail(
  format($q$ select * from public.crew_requests('%s') $q$, pg_temp.fx('crew_appr')),
  '크루장이 아니면 신청 목록을 못 본다');

call pg_temp.must_fail(
  format($q$ select public.crew_decide('%s', '22222222-2222-2222-2222-222222222222', true) $q$,
         pg_temp.fx('crew_appr')),
  '크루장이 아니면 스스로를 승인할 수 없다');

call pg_temp.must_fail(
  format($q$ select public.crew_set_join_policy('%s', 'OPEN') $q$, pg_temp.fx('crew_appr')),
  '크루장이 아니면 가입 방식을 못 바꾼다');

call pg_temp.login('11111111-1111-1111-1111-111111111111');

do $$
declare v_crew uuid := pg_temp.fx('crew_appr')::uuid;
begin
  perform pg_temp.ok(
    (select pending_count from public.crew_feed where id = v_crew) = 1,
    '크루장에게는 기다리는 신청 수가 보인다');
  perform pg_temp.ok(
    (select name from public.crew_requests(v_crew)) = 'Bo Lee',
    '크루장은 누가 신청했는지 본다');
  perform public.crew_decide(v_crew, '22222222-2222-2222-2222-222222222222', true);
  perform pg_temp.ok(
    (select member_count from public.crew_feed where id = v_crew) = 2
      and (select pending_count from public.crew_feed where id = v_crew) = 0,
    '승인하면 멤버가 되고 신청은 사라진다');
end $$;

call pg_temp.login('33333333-3333-3333-3333-333333333333');
do $$
begin
  perform pg_temp.ok(
    public.crew_join(pg_temp.fx('crew_appr')::uuid) = 'REQUESTED', '다른 사람도 신청한다');
end $$;

call pg_temp.login('11111111-1111-1111-1111-111111111111');
do $$
declare v_crew uuid := pg_temp.fx('crew_appr')::uuid;
begin
  perform public.crew_decide(v_crew, '33333333-3333-3333-3333-333333333333', false);
  perform pg_temp.ok(
    (select member_count from public.crew_feed where id = v_crew) = 2
      and (select pending_count from public.crew_feed where id = v_crew) = 0,
    '거절하면 멤버가 되지 않고 신청만 사라진다');
end $$;

call pg_temp.must_fail(
  format($q$ select public.crew_decide('%s', '33333333-3333-3333-3333-333333333333', true) $q$,
         pg_temp.fx('crew_appr')),
  '없는 신청은 승인할 수 없다');

call pg_temp.login('33333333-3333-3333-3333-333333333333');
do $$
begin
  perform public.crew_join(pg_temp.fx('crew_appr')::uuid);
end $$;

call pg_temp.login('11111111-1111-1111-1111-111111111111');
do $$
declare v_crew uuid := pg_temp.fx('crew_appr')::uuid;
begin
  perform pg_temp.ok(
    public.crew_set_join_policy(v_crew, 'OPEN') = 1,
    '자유 가입으로 열면 기다리던 신청을 모두 받아 준다');
  perform pg_temp.ok(
    (select member_count from public.crew_feed where id = v_crew) = 3
      and (select join_policy from public.crew_feed where id = v_crew) = 'OPEN',
    '받아 준 사람이 멤버로 세어진다');
end $$;

call pg_temp.must_fail(
  format($q$ select public.crew_leave('%s') $q$, pg_temp.fx('crew_appr')),
  '크루장은 크루를 나갈 수 없다');

call pg_temp.login('22222222-2222-2222-2222-222222222222');
do $$
declare v_crew uuid := pg_temp.fx('crew_appr')::uuid;
begin
  perform public.crew_leave(v_crew);
  perform pg_temp.ok(
    not (select joined from public.crew_feed where id = v_crew),
    '멤버는 크루를 나갈 수 있다');
  perform pg_temp.ok(public.crew_join(v_crew) = 'JOINED', '자유 가입 크루는 누르면 바로 들어간다');
end $$;

-- ════════════════════════════════════════════════════════════════════
\echo ''
\echo '── 신고 5건이면 숨김 ────────────────────────────────────────────'
-- ════════════════════════════════════════════════════════════════════

reset role;
insert into auth.users (id, email) values
  ('44444444-4444-4444-4444-444444444444', 'd@test'),
  ('55555555-5555-5555-5555-555555555555', 'e@test');
set role authenticated;

call pg_temp.login('11111111-1111-1111-1111-111111111111');
do $$
declare v_post bigint;
begin
  v_post := public.post_create('FREE', null, '신고받을 글', '...', null, null, null, null, null, null);
  insert into fix (k, v) values ('post_reported', v_post::text);
end $$;

-- 네 사람이 신고한다. 아직 보인다.
do $$
declare
  v_post text := pg_temp.fx('post_reported');
  v_user text;
begin
  foreach v_user in array array[
    '22222222-2222-2222-2222-222222222222',
    '33333333-3333-3333-3333-333333333333',
    '44444444-4444-4444-4444-444444444444',
    '55555555-5555-5555-5555-555555555555']
  loop
    perform set_config('request.jwt.claim.sub', v_user, false);
    insert into public.content_reports (reporter_id, target_type, target_id, reason)
    values (v_user::uuid, 'POST', v_post, 'SPAM');
  end loop;
  perform pg_temp.ok(
    (select count(*) from public.post_feed where id = v_post::bigint) = 1,
    '신고 4건까지는 그대로 보인다');
end $$;

call pg_temp.login('11111111-1111-1111-1111-111111111111');
call pg_temp.must_fail(
  format($q$ insert into public.content_reports (reporter_id, target_type, target_id, reason)
             values ('22222222-2222-2222-2222-222222222222', 'POST', '%s', 'SPAM') $q$,
         pg_temp.fx('post_reported')),
  '남의 이름으로 신고할 수 없다');

do $$
begin
  insert into public.content_reports (reporter_id, target_type, target_id, reason)
  values ('11111111-1111-1111-1111-111111111111', 'POST', pg_temp.fx('post_reported'), 'OTHER');
  perform pg_temp.ok(
    (select count(*) from public.post_feed where id = pg_temp.fx('post_reported')::bigint) = 0,
    '신고가 5건이 되면 글이 사라진다');
end $$;

reset role;
update public.content_reports set status = 'DISMISSED'
 where target_type = 'POST' and target_id = pg_temp.fx('post_reported')
   and reporter_id = '55555555-5555-5555-5555-555555555555';
set role authenticated;
call pg_temp.login('22222222-2222-2222-2222-222222222222');

do $$
begin
  perform pg_temp.ok(
    (select count(*) from public.post_feed where id = pg_temp.fx('post_reported')::bigint) = 1,
    '운영자가 신고를 기각해 5건 아래로 내려가면 다시 보인다');
end $$;

-- ════════════════════════════════════════════════════════════════════
\echo ''
\echo '── 게시판 함수 ──────────────────────────────────────────────────'
-- ════════════════════════════════════════════════════════════════════

set role authenticated;
call pg_temp.login('33333333-3333-3333-3333-333333333333');

do $$
declare v_post bigint;
begin
  v_post := public.post_create('FLASH', null, '내일 아침 번개', '석촌호수 한 바퀴',
                               '석촌호수 동문', 5, now() + interval '1 day', 1, 37.5096, 127.1057);
  insert into fix (k, v) values ('fn_flash', v_post::text);
  perform pg_temp.ok(
    (select joined and joined_count = 1 and capacity = 2 from public.post_feed where id = v_post),
    '번개를 쓰면 쓴 사람이 첫 참가자이고, 정원은 최소 2명이다');
  perform pg_temp.ok(
    (select lat = 37.5096 and lng = 127.1057 from public.post_feed where id = v_post),
    '번개 모임 장소 좌표가 목록에 실린다');
  perform pg_temp.ok(
    (select count(*) = 1 and bool_and(is_host and is_me) from public.flash_roster where post_id = v_post),
    '참가자 명단에 주최자가 첫 줄로 있다');

  v_post := public.post_create('FREE', null, '러닝화 추천', '발볼 넓은 분들', '무시', 99, now(), 99, 37.5, 127.0);
  insert into fix (k, v) values ('fn_free', v_post::text);
  perform pg_temp.ok(
    (select place = '' and capacity = 0 and meet_at is null and lat is null from public.post_feed where id = v_post),
    '번개가 아닌 글에는 장소·정원·모임 시각이 붙지 않는다');
end $$;

call pg_temp.must_fail(
  $q$ select public.post_create('FLASH', null, '지난 번개', '', '', 0, now() - interval '1 hour', 4, null, null) $q$,
  '지난 시각으로는 번개를 열 수 없다');

call pg_temp.must_fail(
  format($q$ select public.post_create('FREE', '%s', '남의 크루', '', '', 0, null, 0, null, null) $q$,
         pg_temp.fx('crew')),
  '안 들어간 크루 게시판에는 함수로도 글을 못 쓴다');

call pg_temp.must_fail(
  $q$ select public.post_create('FLASH', null, '바다 위 번개', '', '', 5, now() + interval '1 day', 4, 123.0, 127.0) $q$,
  '있을 수 없는 좌표로는 번개를 열 수 없다');

call pg_temp.login('22222222-2222-2222-2222-222222222222');

do $$
declare v_post bigint := pg_temp.fx('fn_free')::bigint; v_c bigint; v_r bigint;
begin
  perform pg_temp.ok(public.post_toggle_like(v_post), '좋아요를 누르면 눌린 상태가 돌아온다');
  perform pg_temp.ok((select likes from public.post_feed where id = v_post) = 1, '좋아요가 세어진다');
  perform pg_temp.ok(not public.post_toggle_like(v_post), '한 번 더 누르면 거둔다');
  perform pg_temp.ok((select likes from public.post_feed where id = v_post) = 0, '거두면 빠진다');

  v_c := public.comment_create(v_post, 0, '  저는 뉴발 추천요  ');
  v_r := public.comment_create(v_post, v_c, '저도요');
  insert into fix (k, v) values ('fn_comment', v_c::text);
  perform pg_temp.ok(
    (select body from public.comment_feed where id = v_c) = '저는 뉴발 추천요',
    '댓글 앞뒤 공백은 지운다');
  perform pg_temp.ok(
    (select parent_id from public.comment_feed where id = v_r) = v_c,
    '답글은 부모 댓글에 붙는다');
  perform pg_temp.ok(
    (select comment_count from public.post_feed where id = v_post) = 2,
    '댓글 수가 세어진다');
end $$;

call pg_temp.must_fail(
  format($q$ select public.comment_create(%s, %s, '엉뚱한 글의 답글') $q$,
         pg_temp.fx('fn_flash'), pg_temp.fx('fn_comment')),
  '다른 글의 댓글에는 답글을 달 수 없다');

call pg_temp.must_fail(
  format($q$ select public.post_delete(%s) $q$, pg_temp.fx('fn_free')),
  '남의 글은 지울 수 없다');

call pg_temp.login('33333333-3333-3333-3333-333333333333');
call pg_temp.must_fail(
  format($q$ select public.comment_delete(%s) $q$, pg_temp.fx('fn_comment')),
  '남의 댓글은 지울 수 없다');

-- 신고와 차단
call pg_temp.login('22222222-2222-2222-2222-222222222222');
do $$
begin
  perform public.content_report('POST', pg_temp.fx('fn_flash'), 'SPAM', '');
  perform public.content_report('POST', pg_temp.fx('fn_flash'), 'ABUSE', '');
  perform pg_temp.ok(
    (select count(*) from public.content_reports
      where target_type = 'POST' and target_id = pg_temp.fx('fn_flash')) = 1,
    '같은 글을 두 번 신고해도 한 건이다');

  perform public.user_block('33333333-3333-3333-3333-333333333333');
  perform pg_temp.ok(
    (select count(*) from public.post_feed where author_id = '33333333-3333-3333-3333-333333333333') = 0,
    '차단한 사람의 글은 내 화면에서 사라진다');
end $$;

call pg_temp.must_fail(
  $q$ select public.user_block('22222222-2222-2222-2222-222222222222') $q$,
  '나 자신은 차단할 수 없다');

call pg_temp.login('11111111-1111-1111-1111-111111111111');
do $$
begin
  perform pg_temp.ok(
    (select count(*) from public.post_feed where author_id = '33333333-3333-3333-3333-333333333333') = 2,
    '차단은 차단한 사람에게만 적용된다');
end $$;

call pg_temp.login('33333333-3333-3333-3333-333333333333');
do $$
begin
  perform public.post_delete(pg_temp.fx('fn_free')::bigint);
  perform pg_temp.ok(
    (select count(*) from public.comments where post_id = pg_temp.fx('fn_free')::bigint) = 0,
    '글을 지우면 달린 댓글도 함께 지워진다');
end $$;

-- ════════════════════════════════════════════════════════════════════
\echo ''
\echo '── 코스 공유 ────────────────────────────────────────────────────'
-- ════════════════════════════════════════════════════════════════════

call pg_temp.login('11111111-1111-1111-1111-111111111111');
do $$
declare v_id bigint; v_again bigint;
begin
  v_id := public.course_share('망원 한강 루프', '서울 마포', 3.2, 20, '37.55,126.89;37.56,126.90');
  v_again := public.course_share('망원 한 바퀴', '서울 마포', 3.2, 20, '37.55,126.89;37.56,126.90');
  insert into fix (k, v) values ('course', v_id::text);
  perform pg_temp.ok(v_id = v_again, '같은 길을 다시 올리면 새 코스가 아니라 이름만 바뀐다');
  perform pg_temp.ok(
    (select name from public.course_feed where id = v_id) = '망원 한 바퀴',
    '올린 코스가 게시판에 보인다');
end $$;

call pg_temp.must_fail(
  $q$ select public.course_share('너무 짧은 코스', '', 0.05, 0, '37.55,126.89;37.55,126.89') $q$,
  '200m 도 안 되는 코스는 올릴 수 없다');

call pg_temp.login('22222222-2222-2222-2222-222222222222');
do $$
begin
  perform pg_temp.ok(public.course_toggle_like(pg_temp.fx('course')::bigint), '남의 코스에 좋아요를 누른다');
  perform pg_temp.ok(
    (select likes from public.course_feed where id = pg_temp.fx('course')::bigint) = 1,
    '코스 좋아요가 세어진다');
  perform public.course_unshare('37.55,126.89;37.56,126.90');
  perform pg_temp.ok(
    (select count(*) from public.course_feed where id = pg_temp.fx('course')::bigint) = 1,
    '남의 코스는 내릴 수 없다');
end $$;

call pg_temp.login('11111111-1111-1111-1111-111111111111');
do $$
begin
  perform public.course_unshare('37.55,126.89;37.56,126.90');
  -- 게시판(앱은 shared=eq.true 로 읽는다)에서 사라진다
  perform pg_temp.ok(
    (select count(*) from public.course_feed
      where id = pg_temp.fx('course')::bigint and shared) = 0,
    '내 코스를 내리면 게시판에서 사라진다');
  -- 지우지 않고 내리기만 한다 — 다른 러너의 좋아요·기록이 남는다
  perform pg_temp.ok(
    (select likes from public.course_feed where id = pg_temp.fx('course')::bigint) = 1,
    '코스를 내려도 받은 좋아요는 남는다');
end $$;

-- ════════════════════════════════════════════════════════════════════
\echo ''
\echo '── 파티런 로비 ──────────────────────────────────────────────────'
-- ════════════════════════════════════════════════════════════════════

call pg_temp.login('11111111-1111-1111-1111-111111111111');
do $$
declare v_party bigint;
begin
  v_party := public.party_open(pg_temp.fx('crew')::uuid, null);
  insert into fix (k, v) values ('party', v_party::text);
  perform pg_temp.ok(
    (public.party_state(v_party)->>'status') = 'LOBBY',
    '크루원이 로비를 열면 방이 생긴다');
end $$;

call pg_temp.login('22222222-2222-2222-2222-222222222222');
do $$
declare v_party bigint; v_state json;
begin
  v_party := public.party_open(pg_temp.fx('crew')::uuid, null);
  perform pg_temp.ok(v_party = pg_temp.fx('party')::bigint, '같은 크루의 로비를 열면 같은 방에 들어간다');
  v_state := public.party_state(v_party);
  perform pg_temp.ok(json_array_length(v_state->'members') = 2, '방에 두 사람이 보인다');
  perform pg_temp.ok(
    (v_state->'members'->0->>'is_host')::boolean and (v_state->'members'->0->>'name') = 'Ara Kim',
    '방장이 명단 맨 앞이다');
  perform public.party_ready(v_party, true);
end $$;

call pg_temp.must_fail(
  format($q$ select public.party_start(%s) $q$, pg_temp.fx('party')),
  '방장이 아니면 출발시킬 수 없다');

call pg_temp.login('33333333-3333-3333-3333-333333333333');
call pg_temp.must_fail(
  format($q$ select public.party_open('%s', null) $q$, pg_temp.fx('crew')),
  '크루원이 아니면 로비에 들어갈 수 없다');
call pg_temp.must_fail(
  format($q$ select public.party_state(%s) $q$, pg_temp.fx('party')),
  '방에 없는 사람은 방 상태를 볼 수 없다');

call pg_temp.login('11111111-1111-1111-1111-111111111111');
call pg_temp.must_fail(
  format($q$ select public.party_start(%s) $q$, pg_temp.fx('party')),
  '방장이 준비하지 않으면 출발할 수 없다');

do $$
declare v_party bigint := pg_temp.fx('party')::bigint;
begin
  perform public.party_ready(v_party, true);
  perform public.party_start(v_party);
  perform pg_temp.ok(
    (public.party_state(v_party)->>'status') = 'COUNTDOWN',
    '출발하면 카운트다운에 들어간다');
end $$;

-- 카운트다운이 지난 것으로 만든다.
reset role;
update public.parties set starts_at = now() - interval '1 second' where id = pg_temp.fx('party')::bigint;
update public.party_runs set starts_at = now() - interval '1 second' where party_id = pg_temp.fx('party')::bigint;
set role authenticated;
call pg_temp.login('22222222-2222-2222-2222-222222222222');

do $$
declare v_party bigint := pg_temp.fx('party')::bigint;
begin
  perform pg_temp.ok(
    (public.party_state(v_party)->>'status') = 'RUNNING',
    '카운트다운이 끝나면 다 같이 달리는 중이 된다');
  perform public.party_ping(v_party, 37.5301, 126.9340);
  perform pg_temp.ok(
    (public.party_state(v_party)->'members'->1->>'lat')::double precision = 37.5301,
    '달리는 동안의 위치가 방에 실린다');
  perform pg_temp.ok(
    public.party_open(pg_temp.fx('crew')::uuid, null) = v_party,
    '달리는 중인 방의 멤버는 로비를 다시 열어도 같은 방이다');
end $$;

-- 같이 뛰는 중 실시간 위치(0037) — 켠 사람만 다른 사람에게 보인다
call pg_temp.login('11111111-1111-1111-1111-111111111111');
do $$
declare v_party bigint := pg_temp.fx('party')::bigint; v_other json;
begin
  select m into v_other from json_array_elements(public.party_state(v_party)->'members') m
   where m->>'user_id' = '22222222-2222-2222-2222-222222222222';
  perform pg_temp.ok(v_other->>'lat' is null and v_other->>'km' is null,
    '위치 보이기를 켜지 않은 사람의 위치 · 거리는 다른 사람에게 보이지 않는다');
end $$;
call pg_temp.login('22222222-2222-2222-2222-222222222222');
do $$
declare v_party bigint := pg_temp.fx('party')::bigint;
begin
  perform public.party_share(v_party, true);
  perform public.party_live(v_party, 1.234);
end $$;
call pg_temp.must_fail(format($q$ select public.party_live(%s, 999) $q$, pg_temp.fx('party')), '말이 안 되는 거리는 받지 않는다');
call pg_temp.login('11111111-1111-1111-1111-111111111111');
do $$
declare v_party bigint := pg_temp.fx('party')::bigint; v_other json;
begin
  select m into v_other from json_array_elements(public.party_state(v_party)->'members') m
   where m->>'user_id' = '22222222-2222-2222-2222-222222222222';
  perform pg_temp.ok((v_other->>'lat')::double precision = 37.5301 and (v_other->>'km')::numeric = 1.234,
    '켠 사람의 위치 · 거리는 달리는 동안 같은 방 사람에게 보인다');
  -- 0056: 1번이 2번 곁(약 14m)에서 위치를 보낸다
  perform public.party_ping(v_party, 37.5302, 126.9341);
end $$;
reset role;
do $$
declare v_party bigint := pg_temp.fx('party')::bigint;
begin
  perform pg_temp.ok((select count(*) from public.party_near where party_id = v_party) = 1,
    '30초 안에 위치를 보낸 같이 출발한 사람이 200m 안이면 곁으로 적힌다 (0056)');
  update public.party_near set last_at = now() - interval '1 hour' where party_id = v_party;
end $$;
set role authenticated;
call pg_temp.login('22222222-2222-2222-2222-222222222222');
do $$ begin perform public.party_ping(pg_temp.fx('party')::bigint, 35.1796, 129.0756); end $$;
reset role;
do $$
declare v_party bigint := pg_temp.fx('party')::bigint;
begin
  perform pg_temp.ok((select last_at < now() - interval '30 minutes' from public.party_near where party_id = v_party),
    '멀리(부산)서 보낸 위치는 곁으로 적히지 않는다 (0056)');
  -- 2번이 일시정지해 위치를 안 보내면서 방 상태만 계속 묻는다
  update public.party_members set pinged_at = now() - interval '3 minutes', last_seen = now()
   where party_id = v_party and user_id = '22222222-2222-2222-2222-222222222222';
end $$;
set role authenticated;
call pg_temp.login('11111111-1111-1111-1111-111111111111');
do $$
declare v_party bigint := pg_temp.fx('party')::bigint; v_other json;
begin
  select m into v_other from json_array_elements(public.party_state(v_party)->'members') m
   where m->>'user_id' = '22222222-2222-2222-2222-222222222222';
  perform pg_temp.ok(v_other->>'lat' is null and (v_other->>'seen_sec')::int < 5,
    '2분 넘게 위치를 안 보낸 사람의 옛 점은 방 상태를 계속 물어도 보이지 않는다 (0056)');
end $$;
call pg_temp.login('22222222-2222-2222-2222-222222222222');
do $$
declare v_party bigint := pg_temp.fx('party')::bigint;
begin
  perform public.party_ping(v_party, 37.5301, 126.9340);
  perform public.party_ping(v_party, null, null);
end $$;
call pg_temp.login('11111111-1111-1111-1111-111111111111');
do $$
declare v_party bigint := pg_temp.fx('party')::bigint; v_other json;
begin
  select m into v_other from json_array_elements(public.party_state(v_party)->'members') m
   where m->>'user_id' = '22222222-2222-2222-2222-222222222222';
  perform pg_temp.ok(v_other->>'lat' is null and v_other->>'lng' is null,
    'GPS 를 잃어 위치 없이 보내면 옛 점이 바로 지워진다 (0056)');
end $$;
call pg_temp.login('22222222-2222-2222-2222-222222222222');
do $$ begin perform public.party_share(pg_temp.fx('party')::bigint, false); end $$;
call pg_temp.login('11111111-1111-1111-1111-111111111111');
do $$
declare v_party bigint := pg_temp.fx('party')::bigint; v_other json;
begin
  select m into v_other from json_array_elements(public.party_state(v_party)->'members') m
   where m->>'user_id' = '22222222-2222-2222-2222-222222222222';
  perform pg_temp.ok(v_other->>'lat' is null and v_other->>'km' is null, '끄면 바로 다시 보이지 않는다');
end $$;
call pg_temp.login('22222222-2222-2222-2222-222222222222');

call pg_temp.login('33333333-3333-3333-3333-333333333333');
do $$
begin
  -- 3번은 크루원이 아니지만 번개 참가자다(앞의 게시판 검사에서 연 번개)
  perform pg_temp.ok(
    public.party_open(null, pg_temp.fx('fn_flash')::bigint) > 0,
    '번개를 연 사람은 그 번개의 로비를 연다');
end $$;

call pg_temp.login('11111111-1111-1111-1111-111111111111');
do $$
declare v_party bigint := pg_temp.fx('party')::bigint;
begin
  perform public.party_leave(v_party);
end $$;

call pg_temp.login('22222222-2222-2222-2222-222222222222');
do $$
declare v_party bigint := pg_temp.fx('party')::bigint;
begin
  perform pg_temp.ok(
    (public.party_state(v_party)->>'host_id') = '22222222-2222-2222-2222-222222222222',
    '방장이 나가면 남은 사람이 방장이 된다');
  perform public.party_leave(v_party);
end $$;

reset role;
do $$
begin
  perform pg_temp.ok(
    (select status from public.parties where id = pg_temp.fx('party')::bigint) = 'FINISHED',
    '아무도 안 남으면 방이 닫힌다');
end $$;
set role authenticated;

-- 0056: 진행자가 내보낸 사람은 그 방에 다시 들어오지 못한다
call pg_temp.login('11111111-1111-1111-1111-111111111111');
do $$
declare v_party bigint;
begin
  v_party := public.party_open(pg_temp.fx('crew')::uuid, null);
  insert into fix (k, v) values ('party_kick', v_party::text);
end $$;
call pg_temp.login('22222222-2222-2222-2222-222222222222');
do $$ begin perform public.party_open(pg_temp.fx('crew')::uuid, null); end $$;
call pg_temp.login('11111111-1111-1111-1111-111111111111');
do $$ begin perform public.party_kick(pg_temp.fx('party_kick')::bigint, '22222222-2222-2222-2222-222222222222'); end $$;
call pg_temp.login('22222222-2222-2222-2222-222222222222');
call pg_temp.must_fail(
  format($q$ select public.party_open('%s', null) $q$, pg_temp.fx('crew')),
  '진행자가 내보낸 사람은 대기실을 다시 열어도 그 방에 들어가지 못한다 (0056)');
call pg_temp.login('11111111-1111-1111-1111-111111111111');
do $$ begin perform public.party_leave(pg_temp.fx('party_kick')::bigint); end $$;
call pg_temp.login('22222222-2222-2222-2222-222222222222');
do $$
declare v_party bigint;
begin
  v_party := public.party_open(pg_temp.fx('crew')::uuid, null);
  perform pg_temp.ok(v_party <> pg_temp.fx('party_kick')::bigint, '그 방이 닫히면 새 대기실은 열 수 있다');
  perform public.party_leave(v_party);
end $$;

-- 0063: 대기실 진행자가 연결이 끊긴 채 사라지면(나가기가 서버에 닿지 않음) 남은 사람에게 넘긴다
call pg_temp.login('11111111-1111-1111-1111-111111111111');
do $$
declare v_party bigint;
begin
  v_party := public.party_open(pg_temp.fx('crew')::uuid, null);
  insert into fix (k, v) values ('party_ghost', v_party::text);
end $$;
call pg_temp.login('22222222-2222-2222-2222-222222222222');
do $$
begin
  perform pg_temp.ok(public.party_open(pg_temp.fx('crew')::uuid, null) = pg_temp.fx('party_ghost')::bigint,
    '같은 크루의 대기실에 들어간다');
  perform pg_temp.ok((public.party_state(pg_temp.fx('party_ghost')::bigint)->>'host_id') = '11111111-1111-1111-1111-111111111111',
    '진행자가 화면에 있으면(방금 보였으면) 진행자는 그대로다 (0063)');
end $$;
reset role;
update public.party_members set last_seen = now() - interval '1 minute'
 where party_id = pg_temp.fx('party_ghost')::bigint and user_id = '11111111-1111-1111-1111-111111111111';
set role authenticated;
call pg_temp.login('22222222-2222-2222-2222-222222222222');
do $$
begin
  perform pg_temp.ok((public.party_state(pg_temp.fx('party_ghost')::bigint)->>'host_id') = '22222222-2222-2222-2222-222222222222',
    '대기실 진행자가 30초 넘게 보이지 않으면 지금 보이는 사람이 진행자를 맡는다 (0063)');
  perform public.party_leave(pg_temp.fx('party_ghost')::bigint);
end $$;
call pg_temp.login('11111111-1111-1111-1111-111111111111');
do $$ begin perform public.party_leave(pg_temp.fx('party_ghost')::bigint); end $$;

-- 0056: 진행자가 마치면 방에 남은 위치 · 거리를 지운다
reset role;
do $$
declare v_party bigint;
begin
  insert into public.parties (crew_id, host_id, status, starts_at)
  values (pg_temp.fx('crew')::uuid, '11111111-1111-1111-1111-111111111111', 'RUNNING', now() - interval '5 minutes')
  returning id into v_party;
  insert into public.party_members (party_id, user_id, ready, lat, lng, km, share_location, pinged_at) values
    (v_party, '11111111-1111-1111-1111-111111111111', true, 37.5301, 126.9340, 1.2, true, now()),
    (v_party, '22222222-2222-2222-2222-222222222222', true, 37.5302, 126.9341, 1.1, true, now());
  insert into fix (k, v) values ('party_fin', v_party::text);
end $$;
set role authenticated;
call pg_temp.login('22222222-2222-2222-2222-222222222222');
do $$ begin perform public.party_finish(pg_temp.fx('party_fin')::bigint); end $$;
reset role;
do $$
begin
  perform pg_temp.ok(
    (select status from public.parties where id = pg_temp.fx('party_fin')::bigint) = 'RUNNING'
    and (select count(*) from public.party_members
          where party_id = pg_temp.fx('party_fin')::bigint and lat is not null) = 2,
    '진행자가 아니면 마치기로 방을 닫지 못한다');
end $$;
set role authenticated;
call pg_temp.login('11111111-1111-1111-1111-111111111111');
do $$ begin perform public.party_finish(pg_temp.fx('party_fin')::bigint); end $$;
reset role;
do $$
begin
  perform pg_temp.ok(
    (select status from public.parties where id = pg_temp.fx('party_fin')::bigint) = 'FINISHED'
    and (select count(*) from public.party_members
          where party_id = pg_temp.fx('party_fin')::bigint and (lat is not null or lng is not null or km is not null)) = 0,
    '진행자가 마치면 방이 닫히고 남은 위치 · 거리가 지워진다 (0056)');
end $$;
set role authenticated;
-- 0056: 진행자가 2분 전에 마쳐도 남은 사람들은 자기 러닝이 끝날 때까지 위치를 보내 곁으로 적힌다(보너스 인원).
--       닫힌 방의 좌표는 본인 말고 아무에게도 보이지 않고, 나가면 지워진다
reset role;
do $$
declare v_party bigint := pg_temp.fx('party_fin')::bigint;
begin
  insert into public.party_members (party_id, user_id, ready, share_location) values
    (v_party, '33333333-3333-3333-3333-333333333333', true, true);
  insert into public.party_runs (party_id, user_id, starts_at) values
    (v_party, '22222222-2222-2222-2222-222222222222', now() - interval '5 minutes'),
    (v_party, '33333333-3333-3333-3333-333333333333', now() - interval '5 minutes');
end $$;
set role authenticated;
call pg_temp.login('22222222-2222-2222-2222-222222222222');
do $$ begin perform public.party_ping(pg_temp.fx('party_fin')::bigint, 37.5302, 126.9341); end $$;
call pg_temp.login('33333333-3333-3333-3333-333333333333');
do $$
declare v_party bigint := pg_temp.fx('party_fin')::bigint; v_other json;
begin
  perform public.party_ping(v_party, 37.5303, 126.9342);
  select m into v_other from json_array_elements(public.party_state(v_party)->'members') m
   where m->>'user_id' = '22222222-2222-2222-2222-222222222222';
  perform pg_temp.ok(v_other->>'lat' is null and v_other->>'km' is null,
    '닫힌 방에서 보낸 위치는 다른 사람에게 보이지 않는다 (0056)');
end $$;
reset role;
do $$
begin
  perform pg_temp.ok(exists (select 1 from public.party_near
                              where party_id = pg_temp.fx('party_fin')::bigint
                                and user_a = '22222222-2222-2222-2222-222222222222'
                                and user_b = '33333333-3333-3333-3333-333333333333'),
    '진행자가 마친 뒤에도 남아 같이 뛰는 사람들은 곁으로 적힌다 — 진행자가 일찍 마쳐도 보너스 인원을 잃지 않는다 (0056)');
end $$;
set role authenticated;
call pg_temp.login('22222222-2222-2222-2222-222222222222');
do $$ begin perform public.party_leave(pg_temp.fx('party_fin')::bigint); end $$;
call pg_temp.login('33333333-3333-3333-3333-333333333333');
do $$ begin perform public.party_leave(pg_temp.fx('party_fin')::bigint); end $$;
reset role;
do $$
begin
  perform pg_temp.ok(
    (select count(*) from public.party_members
      where party_id = pg_temp.fx('party_fin')::bigint and (lat is not null or lng is not null)) = 0,
    '닫힌 방에서 나가면 그 사람의 위치도 지워진다');
end $$;
set role authenticated;

-- 로비에서 내보내기
call pg_temp.login('11111111-1111-1111-1111-111111111111');
do $$
begin
  insert into fix (k, v) values ('party2', public.party_open(pg_temp.fx('crew')::uuid, null)::text);
  perform pg_temp.ok(pg_temp.fx('party2')::bigint <> pg_temp.fx('party')::bigint, '닫힌 방 대신 새 방이 열린다');
end $$;
call pg_temp.login('22222222-2222-2222-2222-222222222222');
do $$ begin perform public.party_open(pg_temp.fx('crew')::uuid, null); end $$;
call pg_temp.login('11111111-1111-1111-1111-111111111111');
do $$
begin
  perform public.party_kick(pg_temp.fx('party2')::bigint, '22222222-2222-2222-2222-222222222222');
  perform pg_temp.ok(
    json_array_length(public.party_state(pg_temp.fx('party2')::bigint)->'members') = 1,
    '방장은 로비에서 한 사람을 내보낼 수 있다');
end $$;

call pg_temp.must_fail(
  $q$ select * from public.parties $q$,
  '방 표는 앱이 직접 읽을 수 없다');

reset role;

-- ════════════════════════════════════════════════════════════════════
\echo ''
\echo '── 푸시 토큰 ────────────────────────────────────────────────────'
-- ════════════════════════════════════════════════════════════════════

set role authenticated;
call pg_temp.login('11111111-1111-1111-1111-111111111111');
do $$ begin perform public.push_register('fcm-token-aaaaaaaaaaaaaaaaaaaa', 'ko'); end $$;
-- 같은 폰에서 다른 계정으로 로그인하면 토큰이 새 계정으로 옮겨 간다
call pg_temp.login('22222222-2222-2222-2222-222222222222');
do $$ begin perform public.push_register('fcm-token-aaaaaaaaaaaaaaaaaaaa', 'en'); end $$;

call pg_temp.must_fail(
  $q$ select * from public.push_tokens $q$,
  '앱은 토큰 표를 읽을 수 없다');
call pg_temp.must_fail(
  $q$ select public.push_register('short', 'ko') $q$,
  '짧은 토큰은 받지 않는다');
reset role;

do $$
begin
  perform pg_temp.ok(
    (select user_id = '22222222-2222-2222-2222-222222222222' and locale = 'en'
       from public.push_tokens where token = 'fcm-token-aaaaaaaaaaaaaaaaaaaa'),
    '한 폰의 토큰은 마지막으로 로그인한 사람의 것이다');
  perform pg_temp.ok(
    (select count(*) from public.push_tokens where token = 'fcm-token-aaaaaaaaaaaaaaaaaaaa') = 1,
    '토큰은 한 줄뿐이다');
end $$;

set role authenticated;
call pg_temp.login('11111111-1111-1111-1111-111111111111');
do $$ begin perform public.push_unregister('fcm-token-aaaaaaaaaaaaaaaaaaaa'); end $$;
reset role;
do $$
begin
  perform pg_temp.ok(
    exists (select 1 from public.push_tokens where token = 'fcm-token-aaaaaaaaaaaaaaaaaaaa'),
    '남의 폰 토큰은 지울 수 없다');
end $$;

-- ════════════════════════════════════════════════════════════════════
\echo ''
\echo '── 도전 보상 ────────────────────────────────────────────────────'
-- ════════════════════════════════════════════════════════════════════

-- 도전을 받을 사람: 4444 — 앞선 검사의 기록과 섞이지 않게 새 사람으로 한다.
insert into auth.users (id) values ('44444444-4444-4444-4444-444444444444') on conflict do nothing;

set role authenticated;
call pg_temp.login('44444444-4444-4444-4444-444444444444');

call pg_temp.must_fail(
  $q$ select public.event_claim('step_surge', 'Asia/Seoul') $q$,
  '걸음이 모자라면 주간 도전을 받을 수 없다');

do $$
declare v_today bigint := (now() at time zone 'Asia/Seoul')::date - date '1970-01-01';
begin
  -- 폰이 올린 하루 걸음은 누구나 적을 수 있다. 주간 도전에 세지 않는다.
  perform public.steps_sync(json_build_array(
    json_build_object('epoch_day', v_today, 'steps', 48000, 'goal', 8000),
    json_build_object('epoch_day', v_today - 1, 'steps', 48000, 'goal', 8000)
  ));
  perform pg_temp.ok(
    public.event_progress('step_surge', 'Asia/Seoul') = 0,
    '폰이 올린 하루 걸음은 주간 도전에 세지 않는다');
end $$;

reset role;
-- 경로가 받쳐 준 러닝 걸음 80,000보 — 하루 상한(48,000) 안으로 이틀에 나눠 (한국 시간 오늘 · 어제)
insert into public.walk_sessions (user_id, started_at, ended_at, duration_sec, steps, verified_steps,
                                  backed_steps, gps_backed, rewarded_steps, verdict)
select '44444444-4444-4444-4444-444444444444',
       economy.game_day_start(economy.game_day(now()) - d) + interval '1 minute',
       economy.game_day_start(economy.game_day(now()) - d) + interval '2 minutes', 60, 40000, 40000,
       40000, true, 0, 'CLEAN'
  from generate_series(0, 1) d;
set role authenticated;

do $$
begin
  -- 주간 도전은 이번 ISO 주(한국 시각)만 센다. 한국 시각 월요일이면 어제(일요일)는 지난주다.
  if extract(isodow from (now() at time zone 'Asia/Seoul')::date) = 1 then
    perform pg_temp.ok(
      public.event_progress('step_surge', 'Asia/Seoul') = 40000,
      '주간 도전은 이번 주 걸음만 센다 (월요일 — 어제는 지난주)');
  else
    perform pg_temp.ok(
      public.event_progress('step_surge', 'Asia/Seoul') = 80000,
      '주간 도전은 서버가 확인한 러닝 걸음으로 센다');
    perform pg_temp.ok(
      public.event_claim('step_surge', 'Asia/Seoul') = 250,
      '목표를 채우면 주간 도전 보상이 나온다');
  end if;
end $$;

call pg_temp.must_fail(
  $q$ select public.event_claim('step_surge', 'Asia/Seoul') $q$,
  '같은 주에 두 번 받을 수 없다');

call pg_temp.must_fail(
  $q$ select public.event_claim('night_quest', 'Asia/Seoul') $q$,
  '밤에 뛴 거리가 모자라면 나이트 러너를 받을 수 없다');

call pg_temp.must_fail(
  $q$ insert into public.event_claims (user_id, event_id, period, amount)
      values ('44444444-4444-4444-4444-444444444444', 'night_quest', 'once', 300) $q$,
  '앱은 받은 기록을 직접 적을 수 없다');

call pg_temp.must_fail(
  $q$ select public.event_claim('free_money', 'Asia/Seoul') $q$,
  '없는 도전은 받을 수 없다');

reset role;

-- 밤 9시(서울)에 21km 뛴 기록 하나와, 판정에서 걸린 30km 기록 하나
insert into public.walk_sessions (user_id, started_at, ended_at, duration_sec, steps, distance_meters, verdict, gps_backed)
values
  ('44444444-4444-4444-4444-444444444444',
   (date '2026-09-01' + time '21:00') at time zone 'Asia/Seoul',
   (date '2026-09-01' + time '23:00') at time zone 'Asia/Seoul', 7200, 25000, 21000, 'CLEAN', true),
  ('44444444-4444-4444-4444-444444444444',
   (date '2026-09-02' + time '21:00') at time zone 'Asia/Seoul',
   (date '2026-09-02' + time '23:00') at time zone 'Asia/Seoul', 7200, 30000, 30000, 'FLAGGED', true),
  -- 경로 없이 걸음만 있는 밤 러닝 — 거리를 폰이 지어낼 수 있어 세지 않는다
  ('44444444-4444-4444-4444-444444444444',
   (date '2026-09-03' + time '21:00') at time zone 'Asia/Seoul',
   (date '2026-09-03' + time '23:00') at time zone 'Asia/Seoul', 7200, 30000, 22860, 'CLEAN', false);

set role authenticated;
call pg_temp.login('44444444-4444-4444-4444-444444444444');
do $$
begin
  perform pg_temp.ok(
    round(public.event_progress('night_quest', 'Asia/Seoul')::numeric, 1) = 21.0,
    '나이트 러너는 판정에서 걸린 세션 · 경로 없는 세션을 빼고 센다');
  perform pg_temp.ok(
    public.event_claim('night_quest', 'Asia/Seoul') = 300,
    '밤 20km 를 채우면 나이트 러너 보상이 나온다');
  -- 한국 시각 월요일에는 주간 도전을 받지 못했다(위) — 나이트 러너 하나만 있다
  perform pg_temp.ok(
    (select count(*) from public.event_claims)
      = case when extract(isodow from (now() at time zone 'Asia/Seoul')::date) = 1 then 1 else 2 end,
    '받은 기록은 본인이 읽을 수 있다');
end $$;
reset role;

do $$
begin
  perform pg_temp.ok(
    (select sum(amount) from public.sup_ledger
      where user_id = '44444444-4444-4444-4444-444444444444' and kind = 'EARN_EVENT')
      = case when extract(isodow from (now() at time zone 'Asia/Seoul')::date) = 1 then 300 else 550 end,
    '받은 보상이 서버 원장에 EARN_EVENT 로 적힌다');
end $$;

-- ════════════════════════════════════════════════════════════════════
\echo ''
\echo '── 크루 순위 ────────────────────────────────────────────────────'
-- ════════════════════════════════════════════════════════════════════

insert into public.walk_sessions (user_id, started_at, ended_at, duration_sec, steps, distance_meters, verdict)
values
  ('11111111-1111-1111-1111-111111111111', timestamptz '2026-09-20 07:00+09', timestamptz '2026-09-20 07:40+09', 2400, 6000, 5000, 'CLEAN'),
  ('11111111-1111-1111-1111-111111111111', timestamptz '2026-09-21 07:00+09', timestamptz '2026-09-21 07:40+09', 2400, 6000, 9000, 'VOID');

set role authenticated;
call pg_temp.login('11111111-1111-1111-1111-111111111111');
do $$
begin
  perform pg_temp.ok(
    not public.session_tag_crew(timestamptz '2026-09-20 07:00+09', pg_temp.fx('crew')::uuid),
    '크루의 함께 달리기 방에 묶이지 않은 러닝(혼자 달린 러닝)은 크루 기록에 적히지 않는다 (0056)');
end $$;
-- 정산이 두 러닝을 그 크루의 함께 달리기 방에 묶었다
reset role;
do $$
declare v_p1 bigint; v_p2 bigint;
begin
  insert into public.parties (crew_id, host_id, status, starts_at)
  values (pg_temp.fx('crew')::uuid, '11111111-1111-1111-1111-111111111111', 'FINISHED', timestamptz '2026-09-20 07:00+09')
  returning id into v_p1;
  insert into public.parties (crew_id, host_id, status, starts_at)
  values (pg_temp.fx('crew')::uuid, '11111111-1111-1111-1111-111111111111', 'FINISHED', timestamptz '2026-09-21 07:00+09')
  returning id into v_p2;
  update public.walk_sessions set party_id = v_p1
   where user_id = '11111111-1111-1111-1111-111111111111' and started_at = timestamptz '2026-09-20 07:00+09';
  update public.walk_sessions set party_id = v_p2
   where user_id = '11111111-1111-1111-1111-111111111111' and started_at = timestamptz '2026-09-21 07:00+09';
end $$;
set role authenticated;
call pg_temp.login('11111111-1111-1111-1111-111111111111');
do $$
begin
  perform pg_temp.ok(
    public.session_tag_crew(timestamptz '2026-09-20 07:00+09', pg_temp.fx('crew')::uuid),
    '크루원은 자기 러닝에 크루를 적을 수 있다');
  perform public.session_tag_crew(timestamptz '2026-09-21 07:00+09', pg_temp.fx('crew')::uuid);
  perform pg_temp.ok(
    (select km = 5 and runs = 1 and runners = 1 from public.crew_leaderboard('ALL')
      where crew_id = pg_temp.fx('crew')::uuid),
    '크루 순위는 무효 판정 러닝을 빼고 센다');
  perform pg_temp.ok(
    (select count(*) from public.crew_leaderboard('ALL')) >= 1,
    '아직 안 달린 크루도 순위표에 나온다');
end $$;

call pg_temp.login('44444444-4444-4444-4444-444444444444');
call pg_temp.must_fail(
  format($q$ select public.session_tag_crew(timestamptz '2026-09-01 21:00+09', '%s') $q$, pg_temp.fx('crew')),
  '크루원이 아니면 러닝에 그 크루를 적을 수 없다');
reset role;

-- ════════════════════════════════════════════════════════════════════
\echo ''
\echo '── 알림 설정 ────────────────────────────────────────────────────'
-- ════════════════════════════════════════════════════════════════════

set role authenticated;
call pg_temp.login('44444444-4444-4444-4444-444444444444');
do $$
begin
  perform public.notify_prefs_set(true, false, false, true);
  perform public.notify_prefs_set(true, true, false, true);
  perform pg_temp.ok(
    (select not party_invite and goal_reminder from public.notify_prefs),
    '알림 설정은 한 사람에 한 줄로, 마지막 값이 남는다');
end $$;
call pg_temp.must_fail(
  $q$ update public.notify_prefs set push = false $q$,
  '앱은 알림 설정 표를 직접 고칠 수 없다');
reset role;

-- ════════════════════════════════════════════════════════════════════
\echo ''
\echo '── 푸시 보낼 목록 ───────────────────────────────────────────────'
-- ════════════════════════════════════════════════════════════════════

set role authenticated;
call pg_temp.login('33333333-3333-3333-3333-333333333333');
do $$ begin perform public.push_register('fcm-token-3333333333333333333333', 'ko'); end $$;
reset role;

do $$
declare v_post bigint; v_c bigint; v_before int;
begin
  delete from public.push_outbox;
  insert into public.posts (author_id, category, title, body)
  values ('33333333-3333-3333-3333-333333333333', 'FREE', '푸시 검사 글', '')
  returning id into v_post;

  -- 2222 가 3333 의 글에 댓글 → 3333 에게
  insert into public.comments (post_id, author_id, body)
  values (v_post, '22222222-2222-2222-2222-222222222222', '좋은 글이에요') returning id into v_c;
  perform pg_temp.ok(
    (select count(*) = 1 and bool_and(kind = 'COMMENT' and args->>'title' <> '')
       from public.push_outbox where user_id = '33333333-3333-3333-3333-333333333333'),
    '댓글이 달리면 글쓴이에게 보낼 푸시가 생긴다');

  -- 3333 이 자기 글에 댓글 → 아무에게도 안 감. 2222 댓글에 답글 → 2222 에게
  insert into public.comments (post_id, author_id, body)
  values (v_post, '33333333-3333-3333-3333-333333333333', '감사합니다');
  insert into public.comments (post_id, parent_id, author_id, body)
  values (v_post, v_c, '33333333-3333-3333-3333-333333333333', '저도요');
  perform pg_temp.ok(
    (select count(*) from public.push_outbox where user_id = '33333333-3333-3333-3333-333333333333') = 1,
    '자기 글에 단 댓글은 자기에게 알리지 않는다');
  perform pg_temp.ok(
    (select count(*) from public.push_outbox
      where user_id = '22222222-2222-2222-2222-222222222222' and kind = 'REPLY') = 1,
    '답글이 달리면 댓글 단 사람에게 보낼 푸시가 생긴다');

  -- 알림을 끈 사람에게는 쌓지 않는다
  insert into public.notify_prefs (user_id, push) values ('33333333-3333-3333-3333-333333333333', false)
    on conflict (user_id) do update set push = false;
  select count(*) into v_before from public.push_outbox;
  insert into public.comments (post_id, author_id, body)
  values (v_post, '22222222-2222-2222-2222-222222222222', '한 번 더');
  perform pg_temp.ok(
    (select count(*) from public.push_outbox) = v_before,
    '푸시를 끈 사람에게는 보낼 푸시가 쌓이지 않는다');

  -- 폰이 없는 사람(4444 는 토큰이 없다)에게도 쌓지 않는다
  perform pg_temp.ok(
    not exists (select 1 from public.push_outbox where user_id = '44444444-4444-4444-4444-444444444444'),
    '받을 폰이 없는 사람에게는 쌓지 않는다');
end $$;

do $$
declare r record; v_n int := 0;
begin
  for r in select * from public.push_claim_batch(10) loop
    v_n := v_n + 1;
    perform pg_temp.ok(jsonb_array_length(r.tokens) >= 1, '가져간 줄에는 받을 폰이 함께 온다');
    perform public.push_mark(r.id, true, '');
  end loop;
  perform pg_temp.ok(v_n = 2, '쌓인 푸시를 한 번에 가져간다');
  perform pg_temp.ok(
    (select count(*) from public.push_claim_batch(10)) = 0,
    '보냈다고 적은 줄은 다시 가져가지 않는다');
end $$;

set role authenticated;
call pg_temp.login('22222222-2222-2222-2222-222222222222');
call pg_temp.must_fail($q$ select * from public.push_outbox $q$, '앱은 보낼 푸시 목록을 볼 수 없다');
call pg_temp.must_fail($q$ select * from public.push_claim_batch(10) $q$, '앱은 보낼 푸시를 가져갈 수 없다');
reset role;

-- ════════════════════════════════════════════════════════════════════
\echo ''
\echo '── 서버 GPS 검증 ────────────────────────────────────────────────'
-- ════════════════════════════════════════════════════════════════════

-- 원하는 경도에서 시작하는 경로. 위의 pg_temp.track 은 늘 127.0 이다.
create or replace function pg_temp.track_at(p_start timestamptz, p_secs int, p_dps numeric, p_lng numeric)
returns text language sql as $$
  select string_agg(
    format('%s,%s,%s',
      (37.5 + i * p_dps)::numeric(12, 6),
      (p_lng + (abs(hashtext(coalesce(current_setting('request.jwt.claim.sub', true), ''))) % 49 + 1) * 0.0000001)::numeric(12, 7),
      (extract(epoch from p_start) * 1000)::bigint + i * 1000),
    ';' order by i)
  from generate_series(0, p_secs) i
$$;

insert into auth.users (id, email, raw_user_meta_data) values
  ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'g@test', '{"full_name":"Eun Seo"}'),
  ('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb', 'f@test', '{"full_name":"Fin Yoo"}');

do $$
declare v record;
begin
  select * into v from economy.track_summary(pg_temp.fx('track_ok'));
  perform pg_temp.ok(v.gps_m between 1950 and 2050,
    format('경로에서 거리를 잰다 (%s m)', round(v.gps_m::numeric)));
  perform pg_temp.ok(v.points = 601, '경로의 점을 센다');
  select * into v from economy.track_summary('');
  perform pg_temp.ok(v.gps_m = 0 and v.points = 0, '경로가 없으면 거리도 0');
  select * into v from economy.track_summary(pg_temp.fx('track_car'));
  perform pg_temp.ok(v.gps_m < 1000, '튄 구간(시속 60km 초과)은 거리에 넣지 않는다');
end $$;

-- 일시정지 (0033) — 5분 달리고, 멈춘 채 버스로 약 3km 가서, 다시 5분 달렸다
do $$
declare v record; s record; v_t0 timestamptz := now() - interval '3 hours'; v_track text;
begin
  v_track := pg_temp.track(v_t0, 300, 0.00003) || ';'
          || pg_temp.track_at(v_t0 + interval '900 seconds', 300, 0.00003, 127.03);
  select * into v from economy.track_summary(v_track);
  perform pg_temp.ok(v.gps_m between 1900 and 2100,
    format('멈춘 동안 이동한 거리는 경로 거리에 넣지 않는다 (%s m)', round(v.gps_m::numeric)));
  select * into s from economy.track_speed_stats(v_track);
  perform pg_temp.ok(s.top_speed_kmh < 13,
    format('멈춘 동안의 속도는 최고 속도가 되지 않는다 (%s km/h)', round(s.top_speed_kmh::numeric, 1)));
end $$;

set role authenticated;
call pg_temp.login('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa');

do $$
declare r record; v_start timestamptz := pg_temp.fx('run_start')::timestamptz;
begin
  -- 다른 계정(1111)이 먼저 올린 경로를 그대로 올리면 무효 — 같은 경로 검사는 모든 계정으로 (0118)
  select * into r from public.record_session(
    v_start, v_start + interval '601 seconds', 2000, 601, pg_temp.fx('track_ok'), 0, 1, '');
  perform pg_temp.ok(r.verdict = 'VOID' and r.verdict_reason = '이미 올린 경로입니다',
    format('다른 계정의 경로를 그대로 올리면 VOID — 이미 올린 경로 (%s · %s)', r.verdict, r.verdict_reason));
  perform pg_temp.ok((select reward_steps from public.walk_sessions where id = r.session_id) = 0,
    '무효 러닝은 보상 걸음이 0');

  v_start := v_start + interval '1 second';
  select * into r from public.record_session(
    v_start, v_start + interval '601 seconds', 2000, 601, pg_temp.fx('track_ok_b'), 0, 1, '');
  perform pg_temp.ok(r.verdict = 'CLEAN', '걸음과 경로가 맞는 러닝은 CLEAN');
  perform pg_temp.ok(
    (select distance_meters from public.walk_sessions where id = r.session_id) between 1950 and 2050,
    '거리는 걸음이 아니라 경로로 잰다');
  perform pg_temp.ok(
    (select gps_distance_m from public.walk_sessions where id = r.session_id) between 1950 and 2050,
    '경로 거리가 따로 남는다');

  -- 같은 경로를 1분 뒤 시작한 다른 세션으로 다시 올린다
  select * into r from public.record_session(
    v_start + interval '60 seconds', v_start + interval '600 seconds', 1800, 540,
    pg_temp.fx('track_ok_b'), 0, 1, '');
  perform pg_temp.ok(r.verdict = 'VOID', '이미 올린 경로를 다시 쓰면 VOID');
  perform pg_temp.ok(
    (select verdict_reason from public.walk_sessions where id = r.session_id) = '이미 올린 경로입니다',
    '이유가 남는다 — 이미 올린 경로');

  -- 어제 경로를 오늘 저녁 세션에 붙인다
  select * into r from public.record_session(
    v_start + interval '8 hours', v_start + interval '8 hours 601 seconds', 2000, 601,
    pg_temp.fx('track_ok') || ';37.6,127.0,1', 0, 1, '');
  perform pg_temp.ok(r.verdict = 'VOID', '경로 시각이 러닝 시간 밖이면 VOID');
  perform pg_temp.ok(r.points_awarded = 0, '시각이 안 맞는 경로는 적립이 없다');
end $$;

do $$
declare r record; v_start timestamptz := pg_temp.fx('base')::timestamptz + interval '9 hours';
begin
  -- 시속 24km 로 10분, 걸음은 100보 — 자전거
  select * into r from public.record_session(
    v_start, v_start + interval '601 seconds', 100, 601,
    pg_temp.track_at(v_start, 600, 0.00006, 127.1), 0, 1, '');
  perform pg_temp.ok(r.verdict = 'VOID', '걸음 없이 1km 넘게 움직이면 VOID');
  perform pg_temp.ok(
    (select verdict_reason from public.walk_sessions where id = r.session_id) = '걸음 없이 이동한 거리입니다',
    '이유가 남는다 — 바퀴');

  -- 30분에 2km 걸으면서 6,000보 — 폰을 흔들었다
  select * into r from public.record_session(
    v_start + interval '1 hour', v_start + interval '1 hour 1801 seconds', 6000, 1801,
    pg_temp.track_at(v_start + interval '1 hour', 1800, 0.00001, 127.2), 0, 1, '');
  perform pg_temp.ok(r.verdict = 'FLAGGED', '걸음이 경로의 2배를 넘으면 FLAGGED');
  perform pg_temp.ok(
    (select verified_steps from public.walk_sessions where id = r.session_id) between 5100 and 5400,
    format('경로가 받쳐 주는 만큼만 인정된다 (%s보)',
      (select verified_steps from public.walk_sessions where id = r.session_id)));
  perform pg_temp.ok(
    (select distance_meters from public.walk_sessions where id = r.session_id) between 1950 and 2050,
    '거리도 경로만큼이다');
end $$;

do $$
declare r record; v_start timestamptz := pg_temp.fx('base')::timestamptz + interval '12 hours';
begin
  -- 러닝머신 — 경로가 없다. 케이던스만 본다.
  select * into r from public.record_session(
    v_start, v_start + interval '1200 seconds', 3000, 1200, '', 0, 1, '');
  perform pg_temp.ok(r.verdict = 'CLEAN', '경로가 없는 실내 러닝은 걸음으로 받는다');
  perform pg_temp.ok(
    (select distance_meters from public.walk_sessions where id = r.session_id) = 3000 * 0.762,
    '실내 러닝의 거리는 걸음으로 잰다');
end $$;
reset role;

-- ════════════════════════════════════════════════════════════════════
\echo ''
\echo '── 코스 기록 순위 ───────────────────────────────────────────────'
-- ════════════════════════════════════════════════════════════════════

-- 코스는 track_ok 와 같은 길(시각 없이, 10점마다 하나)
insert into fix (k, v)
  select 'course_ok', string_agg(
    format('%s,%s', (37.5 + i * 0.00003)::numeric(12, 6), 127.000000), ';' order by i)
  from generate_series(0, 600, 10) i;

set role authenticated;
call pg_temp.login('11111111-1111-1111-1111-111111111111');

do $$
declare v_id bigint; r record;
begin
  v_id := public.course_share('성수 한 바퀴', '서울 성수', 2.0, 0, pg_temp.fx('course_ok'));
  perform pg_temp.ok(v_id is not null, '코스를 공유한다');

  select * into r from public.course_run_submit(pg_temp.fx('course_ok'), pg_temp.fx('run_start')::timestamptz);
  perform pg_temp.ok(r.course_id = v_id, '길로 코스를 찾아 기록을 낸다');
  perform pg_temp.ok(r.duration_sec = 601, '기록은 서버에 남은 러닝 시간이다');
  perform pg_temp.ok(r.rank = 1 and r.runners = 1, '첫 기록은 1위');

  select * into r from public.course_run_submit(pg_temp.fx('course_ok'), pg_temp.fx('run_start')::timestamptz);
  perform pg_temp.ok(
    (select run_count from public.courses where id = v_id) = 1,
    '같은 러닝을 다시 내도 달린 횟수는 한 번');

  perform pg_temp.ok(
    (select count(*) from public.course_run_submit('37.0,126.0;37.1,126.1', pg_temp.fx('run_start')::timestamptz)) = 0,
    '서버에 없는 코스는 조용히 넘어간다');
end $$;

call pg_temp.must_fail(
  $q$ select * from public.course_run_submit(pg_temp.fx('course_ok'), pg_temp.fx('car_start')::timestamptz) $q$,
  '무효 판정 러닝은 코스 기록이 될 수 없다');
call pg_temp.must_fail(
  $q$ select * from public.course_run_submit(pg_temp.fx('course_ok'), now() - interval '3 days') $q$,
  '서버에 없는 러닝은 코스 기록이 될 수 없다');
call pg_temp.must_fail($q$ select * from public.course_runs $q$, '코스 기록 표를 직접 읽을 수 없다');
call pg_temp.must_fail(
  $q$ insert into public.course_runs (course_id, user_id, session_id, duration_sec) values (1, auth.uid(), 1, 1) $q$,
  '코스 기록을 직접 쓸 수 없다');

call pg_temp.login('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa');
do $$
declare r record;
begin
  -- 이 사람은 1초 뒤에 같은 길을 따로 달렸다(같은 경로 검사는 모든 계정으로 — 0118)
  select * into r from public.course_run_submit(pg_temp.fx('course_ok'), pg_temp.fx('run_start')::timestamptz + interval '1 second');
  perform pg_temp.ok(r.runners = 2, '다른 사람의 기록이 더해진다');
end $$;

-- 다른 동네를 달린 러닝은 이 코스 기록이 아니다
call pg_temp.must_fail(
  $q$ select * from public.course_run_submit(pg_temp.fx('course_ok'),
        pg_temp.fx('base')::timestamptz + interval '10 hours') $q$,
  '코스를 따라 달리지 않은 러닝은 받지 않는다');

do $$
declare n int; me record;
begin
  select count(*) into n from public.course_leaderboard(pg_temp.fx('course_ok'), 20);
  perform pg_temp.ok(n = 2, '코스 순위에 두 사람이 나온다');
  select * into me from public.course_leaderboard(pg_temp.fx('course_ok'), 20) where is_me;
  perform pg_temp.ok(me.display_name = 'Eun Seo' and me.duration_sec = 601, '내 기록이 표시된다');
  perform pg_temp.ok(
    (select run_count from public.courses where md5(track) = md5(pg_temp.fx('course_ok'))) = 2,
    '코스의 달린 횟수는 서버가 센다');
end $$;
reset role;

-- ════════════════════════════════════════════════════════════════════
\echo ''
\echo '── 땅따먹기 ─────────────────────────────────────────────────────'
-- ════════════════════════════════════════════════════════════════════

do $$
declare c text; v record;
begin
  c := economy.hex_cell(37.5443, 127.0557);
  select * into v from economy.hex_center(c);
  perform pg_temp.ok(economy.hex_cell(v.lat, v.lng) = c, format('칸 가운데는 그 칸 안이다 (%s)', c));
  perform pg_temp.ok(economy.haversine_m(37.5443, 127.0557, v.lat, v.lng) < 200,
    '칸 가운데는 좌표에서 200m 안이다');
  perform pg_temp.ok(economy.hex_cell(37.5443, 127.0557) <> economy.hex_cell(37.5543, 127.0557),
    '1km 떨어지면 다른 칸이다');
  -- 앱(domain/Territory.kt, TerritoryTest)과 같은 값이어야 한다. 어긋나면 한 칸씩 밀려 보인다.
  perform pg_temp.ok(
    economy.hex_cell(37.5443, 127.0557) = '44405:20068'
    and economy.hex_cell(37.440309273233716, 127.13897349477489) = '44474:20003'
    and economy.hex_cell(37.629132385692984, 126.90202761029576) = '44313:20121'
    and economy.hex_cell(37.428157876032266, 126.8113389906088) = '44337:19995',
    '칸 이름이 앱과 같은 식으로 나온다');
end $$;

insert into fix (k, v)
  select 'terr_start', (pg_temp.fx('base')::timestamptz + interval '1 hour')::text;
-- 영역 검사의 크루는 혼자다 — 크루원 수 바닥(0127, 기본 3)을 1 로 두고 센다. 바닥은 0127 절이 따로 본다
update public.economy_settings set value = '1' where key = 'territory_min_members';

set role authenticated;
call pg_temp.login('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb');

do $$
declare v_a uuid; v_b uuid; r record; v_start timestamptz := pg_temp.fx('terr_start')::timestamptz;
  v_marks int;
begin
  v_a := public.crew_create('뚝섬 크루', 'TS', '', '서울 성수', 'OPEN');
  insert into fix (k, v) values ('terr_crew_a', v_a::text);

  select * into r from public.record_session(
    v_start, v_start + interval '601 seconds', 2000, 601,
    pg_temp.track_at(v_start, 600, 0.00003, 129.0), 0, 1, '');
  insert into fix (k, v) values ('terr_session', r.session_id::text);

  select count(*) into v_marks from public.territory_view(37.49, 128.99, 37.53, 129.01);
  perform pg_temp.ok(v_marks between 5 and 20, format('달린 길의 칸이 칠해진다 (%s칸)', v_marks));
  perform pg_temp.ok(
    (select bool_and(mine and crew_name = '뚝섬 크루') from public.territory_view(37.49, 128.99, 37.53, 129.01)),
    '칸은 내 크루 색이다');
  perform pg_temp.ok(
    (select cells from public.territory_board(20) where crew_id = v_a) = v_marks,
    '크루 순위에 차지한 칸 수가 나온다');

  v_b := public.crew_create('새벽 크루', 'SB', '', '서울 성수', 'OPEN');
  insert into fix (k, v) values ('terr_crew_b', v_b::text);
end $$;
-- 그 러닝은 새벽 크루의 함께 달리기 방에서 달린 것이었다(정산이 방에 묶었다 — 0056 부터 크루 기록의 조건)
reset role;
do $$
declare v_party bigint;
begin
  insert into public.parties (crew_id, host_id, status, starts_at)
  values (pg_temp.fx('terr_crew_b')::uuid, 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb', 'FINISHED',
          pg_temp.fx('terr_start')::timestamptz)
  returning id into v_party;
  update public.walk_sessions set party_id = v_party where id = pg_temp.fx('terr_session')::bigint;
end $$;
set role authenticated;
call pg_temp.login('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb');
do $$
declare v_b uuid := pg_temp.fx('terr_crew_b')::uuid; r record; v_start timestamptz := pg_temp.fx('terr_start')::timestamptz;
begin
  -- 크루 러닝이었다고 나중에 적으면 칸이 그 크루로 옮겨 간다
  perform public.session_tag_crew(v_start, v_b);
  perform pg_temp.ok(
    (select bool_and(crew_id = v_b) from public.territory_view(37.49, 128.99, 37.53, 129.01)),
    '크루 러닝으로 적으면 칸이 그 크루 몫이 된다');

  -- 같은 날 같은 길을 또 달려도 칸 점수는 그대로다
  select * into r from public.record_session(
    v_start + interval '2 hours', v_start + interval '2 hours 601 seconds', 2000, 601,
    pg_temp.track_at(v_start + interval '2 hours', 600, 0.00003, 129.0), 0, 1, '');
  perform pg_temp.ok(
    (select max(score) from public.territory_view(37.49, 128.99, 37.53, 129.01)) = 1,
    '한 사람이 한 칸에 하루 한 번만 칠한다');
end $$;

call pg_temp.must_fail(
  $q$ select * from public.territory_view(37.0, 126.0, 38.0, 128.0) $q$,
  '너무 넓은 지역은 한 번에 받지 않는다');
call pg_temp.must_fail($q$ select * from public.territory_marks $q$, '땅 표시를 직접 읽을 수 없다');
call pg_temp.must_fail(
  $q$ select public.territory_credit(pg_temp.fx('terr_session')::bigint) $q$,
  '앱이 칸 칠하기를 직접 부를 수 없다');

-- 크루가 없는 사람은 칠하지 않는다(aaaa 는 크루가 없다)
call pg_temp.login('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa');
do $$
begin
  perform pg_temp.ok(
    (select count(*) from public.territory_view(37.49, 126.99, 37.53, 127.01)
      where crew_name is null) = 0,
    '크루가 없는 러닝은 칸을 칠하지 않는다');
end $$;
reset role;

do $$
begin
  perform pg_temp.ok(
    not exists (select 1 from public.territory_marks
                 where user_id = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa'),
    '크루가 없는 사람의 러닝은 표시를 남기지 않는다');
  perform pg_temp.ok(
    not exists (select 1 from public.territory_marks t
                  join public.walk_sessions s on s.id = t.session_id
                 where s.verdict = 'VOID'),
    '무효 판정 러닝은 칸을 칠하지 않는다');
end $$;

-- ════════════════════════════════════════════════════════════════════
\echo ''
\echo '── 계정 삭제 ────────────────────────────────────────────────────'
-- ════════════════════════════════════════════════════════════════════

insert into auth.users (id, email, raw_user_meta_data) values
  ('dddddddd-dddd-dddd-dddd-dddddddddddd', 'h@test', '{"full_name":"Del Me"}');

set role authenticated;
call pg_temp.login('dddddddd-dddd-dddd-dddd-dddddddddddd');
do $$
declare v_crew uuid; v_start timestamptz := pg_temp.fx('base')::timestamptz + interval '13 hours';
begin
  v_crew := public.crew_create('떠나는 크루', 'DM', '', '서울', 'OPEN');
  insert into fix (k, v) values ('del_crew', v_crew::text);
  perform public.record_session(v_start, v_start + interval '601 seconds', 2000, 601,
    pg_temp.track_at(v_start, 600, 0.00003, 130.0), 0, 1, '');
end $$;

call pg_temp.login('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb');
do $$ begin perform public.crew_join(pg_temp.fx('del_crew')::uuid); end $$;

call pg_temp.login('dddddddd-dddd-dddd-dddd-dddddddddddd');
do $$ begin perform public.account_delete(); end $$;
reset role;

do $$
begin
  perform pg_temp.ok(
    not exists (select 1 from auth.users where id = 'dddddddd-dddd-dddd-dddd-dddddddddddd'),
    '계정이 지워진다');
  perform pg_temp.ok(
    not exists (select 1 from public.profiles where id = 'dddddddd-dddd-dddd-dddd-dddddddddddd')
    and not exists (select 1 from public.walk_sessions where user_id = 'dddddddd-dddd-dddd-dddd-dddddddddddd')
    and not exists (select 1 from public.sup_ledger where user_id = 'dddddddd-dddd-dddd-dddd-dddddddddddd'),
    '프로필·러닝·원장이 함께 지워진다');
  perform pg_temp.ok(
    (select owner_id from public.crews where id = pg_temp.fx('del_crew')::uuid)
      = 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb',
    '크루장이 떠나면 가장 오래된 크루원이 크루장이 된다');
end $$;

set role authenticated;
call pg_temp.login(null);
call pg_temp.must_fail($q$ select public.account_delete() $q$, '로그인하지 않으면 지울 수 없다');
reset role;

-- ════════════════════════════════════════════════════════════════════
\echo '── 보수 점검 회귀 검사 ──────────────────────────────────────────'
-- ════════════════════════════════════════════════════════════════════
-- 한 번 뚫렸던 자리들. 다시 열리면 여기서 걸린다.

insert into auth.users (id, email, raw_user_meta_data) values
  ('eeeeeeee-eeee-eeee-eeee-eeeeeeeeeeee', 'r@test', '{"full_name":"Regress"}');

set role authenticated;
call pg_temp.login('eeeeeeee-eeee-eeee-eeee-eeeeeeeeeeee');

-- 내부 함수는 로그인한 사람도 부를 수 없다(Supabase 기본 권한까지 거둔다)
call pg_temp.must_fail(
  $q$ select public.market_settle(1, 'eeeeeeee-eeee-eeee-eeee-eeeeeeeeeeee',
        'eeeeeeee-eeee-eeee-eeee-eeeeeeeeeeee', 1000000, 'BY_ASK', true) $q$,
  '로그인한 사람도 체결 함수로 SUP 를 만들 수 없다');
call pg_temp.must_fail(
  $q$ select public.admin_log('X', 'Y', '{}'::jsonb) $q$,
  '감사 기록을 바깥에서 적을 수 없다');

-- 순위 재료는 표에 바로 쓰지 못한다
call pg_temp.must_fail(
  $q$ update public.profiles set top_speed_kmh = 999
       where id = 'eeeeeeee-eeee-eeee-eeee-eeeeeeeeeeee' $q$,
  '최고 속도를 직접 고칠 수 없다');
call pg_temp.must_fail(
  $q$ update public.profiles set lifetime_km = 99999
       where id = 'eeeeeeee-eeee-eeee-eeee-eeeeeeeeeeee' $q$,
  '누적 거리를 직접 고칠 수 없다');
call pg_temp.must_fail(
  $q$ update public.profiles set display_name = '고친 이름'
       where id = 'eeeeeeee-eeee-eeee-eeee-eeeeeeeeeeee' $q$,
  '이름도 직접 고칠 수 없다 — profile_name_set 으로만(16자 · 제어 문자 · 목표는 profile_set_daily_goal) (0123)');
call pg_temp.must_fail(
  $q$ insert into public.daily_steps (user_id, epoch_day, steps, goal)
      values ('eeeeeeee-eeee-eeee-eeee-eeeeeeeeeeee', 20000, 9999999, 8000) $q$,
  '일별 걸음을 표에 직접 적을 수 없다(steps_sync 만)');
call pg_temp.must_fail(
  $q$ update public.courses set run_count = 1000000
       where owner_id = 'eeeeeeee-eeee-eeee-eeee-eeeeeeeeeeee' $q$,
  '코스 달린 횟수를 직접 고칠 수 없다');

call pg_temp.must_fail(
  $q$ insert into public.courses (owner_id, name, track, shared, run_count)
      values ('eeeeeeee-eeee-eeee-eeee-eeeeeeeeeeee', 'x', '1,2;3,4', true, 999999) $q$,
  '코스를 새로 넣으며 달린 횟수를 적을 수 없다');

-- 세션 시각·시간은 앱이 적은 대로 믿지 않는다
call pg_temp.must_fail(
  $q$ select public.record_session(now() - interval '30 days', now() - interval '30 days' + interval '10 minutes',
        40000, 0, '', 2000, 6, '') $q$,
  '7일보다 오래된 러닝은 받지 않는다');
do $$
declare r record; v_start timestamptz := now() - interval '2 hours';
begin
  select * into r from public.record_session(v_start, v_start + interval '10 minutes',
    40000, 0, '', 0, 1, '');
  perform pg_temp.ok(r.verdict = 'VOID' and r.points_awarded = 0,
    '운동 시간을 0으로 적어도 케이던스 검사를 피하지 못한다');

  v_start := now() - interval '3 hours';
  perform public.record_session(v_start, v_start + interval '10 minutes',
    0, 2147483647, '', 0, 1, '');
  perform pg_temp.ok(
    (select duration_sec from public.walk_sessions
      where user_id = 'eeeeeeee-eeee-eeee-eeee-eeeeeeeeeeee' and started_at = v_start) <= 600,
    '운동 시간은 시작~종료보다 길게 적히지 않는다');

  v_start := now() - interval '4 hours';
  select * into r from public.record_session(v_start, v_start + interval '10 minutes',
    1200, 600, '', 3000, 1, '');
  perform pg_temp.ok(r.session_id is not null
    and (select boost_bps from public.walk_sessions where id = r.session_id) = 0,
    '폰이 보낸 부스트는 무시하고 서버 신발 값(신발 없음 = 0)을 적는다');
end $$;
reset role;

-- 입찰을 걸었다 거둔 돈(ESCROW_UNLOCK)은 적립 순위에 들어가지 않는다
insert into public.sup_ledger (user_id, kind, amount, description) values
  ('eeeeeeee-eeee-eeee-eeee-eeeeeeeeeeee', 'ESCROW_UNLOCK', 50000, '회귀 검사');
set role authenticated;
call pg_temp.login('eeeeeeee-eeee-eeee-eeee-eeeeeeeeeeee');
do $$
declare r record;
begin
  select * into r from public.leaderboard('TOTAL_SUP', 20) where is_me;
  perform pg_temp.ok(r.sup is null or r.sup < 50000, '적립 순위는 번 것만 센다');
end $$;
reset role;

-- 출처 원본 표(endpoint · 오류 원문)는 앱이 읽지 못하고, 공개 뷰는 읽힌다
set role anon;
call pg_temp.login(null);
call pg_temp.must_fail($q$ select endpoint from public.content_sources $q$,
  '출처 원본 표를 바로 읽을 수 없다');
do $$ begin
  perform pg_temp.ok((select count(*) from public.running_sources_public) >= 1,
    '출처 공개 뷰는 그대로 읽힌다');
end $$;
call pg_temp.must_fail($q$ update public.running_sources_public set enabled = true where id = 'manual' $q$,
  '출처 공개 뷰로 출처를 고칠 수 없다');
call pg_temp.must_fail($q$ delete from public.running_sources_public where id = 'naver-news' $q$,
  '출처 공개 뷰로 출처를 지울 수 없다');
reset role;

-- 푸시: 가져간 줄은 표시하기 전에 다른 호출이 다시 가져가지 않는다
insert into public.push_outbox (user_id, kind, args)
  values ('eeeeeeee-eeee-eeee-eeee-eeeeeeeeeeee', 'COMMENT', '{}'::jsonb);
do $$
declare v_first int; v_again int;
begin
  select count(*) into v_first from public.push_claim_batch(500)
   where user_id = 'eeeeeeee-eeee-eeee-eeee-eeeeeeeeeeee';
  select count(*) into v_again from public.push_claim_batch(500)
   where user_id = 'eeeeeeee-eeee-eeee-eeee-eeeeeeeeeeee';
  perform pg_temp.ok(v_first = 1 and v_again = 0, '같은 푸시를 두 번 가져가지 않는다');
end $$;

-- ════════════════════════════════════════════════════════════════════
\echo ''
\echo '── 서버 경제 (0022~0025) ────────────────────────────────────────'
-- ════════════════════════════════════════════════════════════════════
--
-- 체인으로 나갈 수 있는 가치는 모두 서버가 정한다. 폰이 정하던 것이 하나라도
-- 남아 있으면 그 틈으로 진짜 토큰이 나간다. 한 줄씩 두드린다.

reset role;
-- 어테스터 역할로 바꿔 검사하는 동안에도 준비물은 읽어야 한다(그 밖의 표는 못 읽는다).
grant all on fix to stepup_attester;
insert into auth.users (id, email, raw_user_meta_data) values
  ('f1f1f1f1-f1f1-f1f1-f1f1-f1f1f1f1f1f1', 'fa@test', '{"full_name":"Fa One"}'),
  ('f2f2f2f2-f2f2-f2f2-f2f2-f2f2f2f2f2f2', 'fb@test', '{"full_name":"Fb Two"}');
update public.economy_settings set value = '7' where key = 'new_account_days';

set role authenticated;
call pg_temp.login('f1f1f1f1-f1f1-f1f1-f1f1-f1f1f1f1f1f1');

do $$
begin
  perform public.economy_bootstrap();
  perform public.economy_bootstrap();
  perform pg_temp.ok((select count(*) from public.my_sneakers() where origin = 'STARTER') = 1,
    '첫 신발은 여러 번 불러도 하나다');
  perform pg_temp.ok((select equipped from public.my_sneakers() where origin = 'STARTER'),
    '첫 신발을 바로 신긴다');
  perform pg_temp.ok((select granted from public.draw_grants where kind = 'FREE') = 10,
    '신규 가입자는 무료 뽑기 10회');
  perform pg_temp.ok((select energy_max from public.my_economy()) = 10, '에너지 최대는 신발 1레벨 = 10칸');
end $$;

-- 무료 뽑기(0042): 오늘 몫 3회부터, 그다음 가입 선물 10회. 14번째는 거절
do $$
declare i int; v_id bigint; r record;
begin
  select * into r from public.draw_status();
  perform pg_temp.ok(r.daily_left = 3 and r.daily_total = 3 and r.signup_left = 10 and r.signup_granted = 10,
    '처음에는 오늘 무료 3회 + 첫 가입 선물 10회');
  for i in 1..3 loop
    v_id := public.draw_free();
  end loop;
  select * into r from public.draw_status();
  perform pg_temp.ok(r.daily_left = 0 and r.signup_left = 10, '오늘 몫부터 쓴다 — 가입 선물은 그대로');
  for i in 1..10 loop
    v_id := public.draw_free();
  end loop;
  perform pg_temp.ok((select count(*) from public.my_sneakers() where origin = 'FREE_DRAW') = 13,
    '무료 뽑기 13켤레');
  perform pg_temp.ok((select bool_and(lock_km = 50 and not can_withdraw)
                        from public.my_sneakers() where origin = 'FREE_DRAW'),
    '무료 신발은 50km 전에는 꺼낼 수 없다');
  insert into fix (k, v) select 'free_shoe', min(id)::text from public.my_sneakers() where origin = 'FREE_DRAW';
  insert into fix (k, v) select 'starter_shoe', min(id)::text from public.my_sneakers() where origin = 'STARTER';
end $$;
call pg_temp.must_fail($q$ select public.draw_free() $q$, '오늘 몫과 가입 선물을 다 쓰면 무료 뽑기를 못 한다');
reset role;
do $$ begin
  perform pg_temp.ok(not exists (
      select 1 from public.market_sneakers s,
             lateral economy.efficiency_range(s.rarity) er,
             lateral economy.comfort_range(s.rarity) cr
       where s.owner_id = 'f1f1f1f1-f1f1-f1f1-f1f1-f1f1f1f1f1f1' and s.origin = 'FREE_DRAW'
         and (s.efficiency_bps not between er.lo and er.hi or s.comfort_bps not between cr.lo and cr.hi
              or s.level <> 1 or s.durability_pts <> 100)),
    '뽑은 스탯은 모두 등급 범위 안이다');
end $$;
set role authenticated;
call pg_temp.must_fail($q$ select public.draw_paid() $q$, '유료 뽑기는 없다 — 모든 뽑기는 무료(0042)');

-- 공정성: 씨앗을 공개하면 지난 뽑기를 누구나 다시 계산할 수 있다
do $$
declare v_hash text; r record;
begin
  select seed_hash into v_hash from public.draw_fairness();
  select * into r from public.draw_rotate_seed();
  perform pg_temp.ok(r.seed_hash = v_hash and encode(sha256(decode(r.seed_hex, 'hex')), 'hex') = v_hash,
    '공개된 씨앗의 해시가 미리 알려 준 해시와 같다');
  perform pg_temp.ok((select seed_hash from public.draw_fairness()) <> v_hash, '새 씨앗으로 바뀐다');
  insert into fix (k, v) values ('seed_hex', r.seed_hex);
end $$;
reset role;
do $$
declare v_bad int;
begin
  select count(*) into v_bad from public.market_sneakers s
   where s.owner_id = 'f1f1f1f1-f1f1-f1f1-f1f1-f1f1f1f1f1f1' and s.origin = 'FREE_DRAW'
     and s.rarity <> economy.roll_rarity_v3(economy.bytes_int(
           sha256(decode(pg_temp.fx('seed_hex'), 'hex') || convert_to(':' || s.draw_nonce::text, 'UTF8')), 0, 4), 'FREE');
  perform pg_temp.ok(v_bad = 0, '공개된 씨앗으로 다시 계산한 등급이 모두 맞는다');
  -- 최대 내구도(0059)도 같은 씨앗으로 — 0116 부터 14 ~ 15번째와 20 ~ 21번째 바이트의 평균(가운데가 자주)
  select count(*) into v_bad from public.market_sneakers s
   where s.owner_id = 'f1f1f1f1-f1f1-f1f1-f1f1-f1f1f1f1f1f1' and s.origin = 'FREE_DRAW'
     and s.dur_base <> economy.stat_durability(s.rarity,
           (economy.bytes_int(sha256(decode(pg_temp.fx('seed_hex'), 'hex') || convert_to(':' || s.draw_nonce::text, 'UTF8')), 14, 2)
          + economy.bytes_int(sha256(decode(pg_temp.fx('seed_hex'), 'hex') || convert_to(':' || s.draw_nonce::text, 'UTF8')), 20, 2)) / 131070.0);
  perform pg_temp.ok(v_bad = 0, '공개된 씨앗으로 다시 계산한 최대 내구도도 모두 맞는다 (0059 · 0116)');
end $$;
set role authenticated;

-- 직접 고치기는 막혀 있다
call pg_temp.must_fail(
  $q$ update public.market_sneakers set level = 30 where owner_id = 'f1f1f1f1-f1f1-f1f1-f1f1-f1f1f1f1f1f1' $q$,
  '신발 레벨을 직접 고칠 수 없다');
call pg_temp.must_fail($q$ select * from public.economy_settings $q$, '운영 값은 앱이 읽을 수 없다');
call pg_temp.must_fail($q$ select * from public.chain_events $q$, '체인 이벤트 표는 앱이 읽을 수 없다');
call pg_temp.must_fail($q$ select public.attester_pause('앱이 멈추기') $q$, '앱은 어테스터 함수를 부를 수 없다');
call pg_temp.must_fail(
  $q$ select public.attester_wallet_link('f1f1f1f1-f1f1-f1f1-f1f1-f1f1f1f1f1f1', '0x1111111111111111111111111111111111111111', 'x') $q$,
  '앱은 지갑을 서명 검증 없이 붙일 수 없다');
call pg_temp.must_fail(
  $q$ select economy.ledger_apply('f1f1f1f1-f1f1-f1f1-f1f1-f1f1f1f1f1f1', 'EARN_WALK', 1000, 'x') $q$,
  '앱은 잔고 함수를 직접 부를 수 없다');

-- 에너지 셀: 가득이면 팔지 않는다
reset role;
insert into public.sup_ledger (user_id, kind, amount, description)
values ('f1f1f1f1-f1f1-f1f1-f1f1-f1f1f1f1f1f1', 'EARN_EVENT', 5000, '검사용 잔고');
set role authenticated;
call pg_temp.login('f1f1f1f1-f1f1-f1f1-f1f1-f1f1f1f1f1f1');
call pg_temp.must_fail($q$ select public.boost_buy('ENERGY_CELL') $q$, '에너지가 가득이면 에너지 셀을 팔지 않는다 (X9)');

-- 유료 뽑기는 없다(0042) — 잔고가 있어도 SUP 가 나가지 않는다
do $$ begin insert into fix (k, v) select 'balance_before_paid', balance::text from public.my_economy(); end $$;
call pg_temp.must_fail($q$ select public.draw_paid() $q$, '잔고가 있어도 유료 뽑기는 없다');
do $$ begin
  perform pg_temp.ok((select balance from public.my_economy()) = pg_temp.fx('balance_before_paid')::numeric,
    '유료 뽑기를 불러도 SUP 가 나가지 않는다');
end $$;
-- 예전 유료 뽑기 신발(바로 꺼낼 수 있는 신발)은 서버 권한으로 만든다 — 아래 강화 · 꺼내기 검사의 준비물
reset role;
insert into fix (k, v) select 'paid_shoe', economy.draw_create('f1f1f1f1-f1f1-f1f1-f1f1-f1f1f1f1f1f1', 'PAID_DRAW')::text;
set role authenticated;
call pg_temp.login('f1f1f1f1-f1f1-f1f1-f1f1-f1f1f1f1f1f1');

-- 강화 · 착용 — SUP 로 레벨을 올리는 예전 길(sneaker_upgrade)은 0116 에서 닫았다(레벨 보상을 SUP 로 사지 못하게)
call pg_temp.must_fail(format($q$ select public.sneaker_upgrade(%s, '0057a000-0000-0000-0000-000000000002') $q$, pg_temp.fx('paid_shoe')),
  'SUP 로 레벨을 올리는 길은 닫혔다 — 강화는 재료 신발로만 (0116)');
reset role;
update public.market_sneakers set level = 2 where id = pg_temp.fx('paid_shoe')::bigint;
set role authenticated;
call pg_temp.login('f1f1f1f1-f1f1-f1f1-f1f1-f1f1f1f1f1f1');
do $$
declare v_id bigint := pg_temp.fx('paid_shoe')::bigint;
begin
  perform pg_temp.ok((select origin from public.my_sneakers() where id = v_id) = 'PAID_DRAW', '유료 뽑기 신발');
  perform public.sneaker_equip(v_id);
  perform pg_temp.ok((select count(*) from public.my_sneakers() where equipped) = 1, '신는 신발은 하나');
  perform pg_temp.ok((select energy_max from public.my_economy()) = 12, '2레벨 신발을 가지면 에너지 12칸');
end $$;

call pg_temp.must_fail(
  format($q$ insert into public.market_listings (sneaker_id, seller_id, price)
      values (%s, 'f1f1f1f1-f1f1-f1f1-f1f1-f1f1f1f1f1f1', 100) $q$, pg_temp.fx('starter_shoe')),
  '매물 표에 직접 쓸 수 없다 (권한 없음)');
call pg_temp.must_fail(
  format($q$ select public.market_list(%s, 100) $q$, pg_temp.fx('free_shoe')),
  '무료 신발은 50km 전에는 팔 수 없다');
call pg_temp.must_fail(
  format($q$ select public.market_list(%s, 100) $q$, pg_temp.fx('paid_shoe')),
  '신고 있는 신발은 팔 수 없다');

-- 러닝 보상 — 신발 효율성 · 에너지 · 내구도
do $$
declare
  r record;
  v_start timestamptz := now() - interval '3 hours';
  v_eff int := (select efficiency_bps from public.my_sneakers() where id = pg_temp.fx('paid_shoe')::bigint);
  v_rarity text := (select rarity from public.my_sneakers() where id = pg_temp.fx('paid_shoe')::bigint);
  v_comfort int := (select comfort_bps from public.my_sneakers() where id = pg_temp.fx('paid_shoe')::bigint);
begin
  -- 500초 — 가장 짧은 신발(일반 45 = 9분)도 다 닳지 않는 시간(0066)
  select * into r from public.record_session(v_start, v_start + interval '500 seconds', 1300, 500,
    pg_temp.track(v_start, 500, 0.00002), 0, 5, '', false);
  perform pg_temp.ok(r.verdict = 'CLEAN', '정상 러닝');
  perform pg_temp.ok(r.points_awarded = round(1300 * 0.01 * (1 + v_eff / 10000.0), 4),
    format('적립 = 걸음 × 0.01 × (1 + 신발 효율성 %s bps) = %s', v_eff, r.points_awarded));
  perform pg_temp.ok(
    (select energy_used from public.walk_sessions where id = r.session_id)
      = round(1300 * (1 - v_comfort / 10000.0) / 600, 4),
    '착화감만큼 에너지를 덜 쓴다');
  perform pg_temp.ok(
    (select durability from public.my_sneakers() where id = pg_temp.fx('paid_shoe')::bigint)
      < 100,
    '달린 만큼 내구도가 준다');
  perform pg_temp.ok(
    (select km_run from public.my_sneakers() where id = pg_temp.fx('paid_shoe')::bigint) > 1,
    '신발에 달린 거리가 쌓인다');
end $$;

do $$
declare r record; v_start timestamptz := now() - interval '5 hours';
begin
  select * into r from public.record_session(v_start, v_start + interval '600 seconds', 1000, 600,
    '', 0, 1, '', true);
  perform pg_temp.ok(r.verdict = 'VOID' and r.points_awarded = 0, '가짜 위치가 감지되면 보상이 없다');
end $$;

-- 수리: 태운 SUP 만큼 잔고가 줄고 내구도가 100 으로
do $$
declare v_before numeric; v_dur numeric; v_after numeric;
begin
  v_before := (select balance from public.my_economy());
  v_dur := public.sneaker_repair(pg_temp.fx('paid_shoe')::bigint, null, '0057a000-0000-0000-0000-000000000001');
  perform pg_temp.ok(v_dur = 100, '수리하면 내구도가 가득 찬다');
  v_after := (select balance from public.my_economy());
  perform pg_temp.ok(v_after < v_before, '수리 값이 빠진다');
  -- 응답을 잃어 같은 요청 번호로 다시 보냈다 — 다시 치르지 않고 처음 결과를 돌려준다 (0057)
  perform pg_temp.ok(
    public.sneaker_repair(pg_temp.fx('paid_shoe')::bigint, null, '0057a000-0000-0000-0000-000000000001') = 100
    and (select balance from public.my_economy()) = v_after,
    '같은 요청 번호로 다시 보낸 수리는 다시 치르지 않는다 (0057)');
end $$;
call pg_temp.must_fail(format($q$ select public.sneaker_repair(%s) $q$, pg_temp.fx('paid_shoe')),
  '고칠 곳이 없으면 값을 받지 않는다');

-- 목표 보너스는 서버가 확인한 걸음(보상 걸음)으로, 하루 한 번. 0118 부터 목표는 4,000 부터 · 그 날의 목표(goal_days)로 센다 —
-- 오늘 러닝은 위에서 이미 저절로 정산됐을 수 있어 그저께(이 사람의 러닝이 없는 날)를 늦게 올린 것처럼 둔다
reset role;
insert into economy.goal_days (user_id, day, goal)
values ('f1f1f1f1-f1f1-f1f1-f1f1-f1f1f1f1f1f1', economy.game_day(now()) - 2, 4000)
on conflict (user_id, day) do update set goal = excluded.goal;
insert into public.walk_sessions (user_id, started_at, ended_at, duration_sec, steps, verified_steps,
                                  backed_steps, gps_backed, rewarded_steps, reward_steps, verdict)
values ('f1f1f1f1-f1f1-f1f1-f1f1-f1f1f1f1f1f1',
        economy.game_day_start(economy.game_day(now()) - 2) + interval '3 seconds',
        economy.game_day_start(economy.game_day(now()) - 2) + interval '4 seconds', 1, 4000, 4000, 4000, true, 0, 4000, 'CLEAN');
insert into fix (k, v) values ('day118m2', (economy.game_day(now()) - 2)::text);
set role authenticated;
call pg_temp.login('f1f1f1f1-f1f1-f1f1-f1f1-f1f1f1f1f1f1');
do $$
begin
  perform pg_temp.ok(public.goal_claim_day(pg_temp.fx('day118m2')::date) = 10, '목표 4,000보 달성 보너스 10 SUP (0118 — 예전 1,000보 2.5)');
end $$;
call pg_temp.must_fail($q$ select public.goal_claim_day(pg_temp.fx('day118m2')::date) $q$, '목표 보너스는 하루 한 번');

-- 파티 인원은 출발 명단으로 센다 — 아래는 예전 규칙(0056 곁에서 같이 뛴 무리, 설정 NEAR) 검사. 0076 기본(ALL)은 맨 끝에서 본다
reset role;
update public.economy_settings set value = '"NEAR"' where key = 'party_bonus_rule';
do $$
declare v_party bigint; v_at timestamptz := now() - interval '7 hours';
begin
  insert into public.parties (flash_post_id, host_id, status, starts_at)
  values (pg_temp.fx('post_flash')::bigint, 'f2f2f2f2-f2f2-f2f2-f2f2-f2f2f2f2f2f2', 'FINISHED', v_at)
  returning id into v_party;
  -- f2 는 달리는 동안 위치를 보냈고, 3333 은 출발 직후 한 번 보내고 사라졌다
  insert into public.party_runs (party_id, user_id, starts_at, last_ping) values
    (v_party, 'f1f1f1f1-f1f1-f1f1-f1f1-f1f1f1f1f1f1', v_at, null),
    (v_party, 'f2f2f2f2-f2f2-f2f2-f2f2-f2f2f2f2f2f2', v_at, v_at + interval '5 minutes'),
    (v_party, '33333333-3333-3333-3333-333333333333', v_at, v_at + interval '10 seconds');
  -- 0056: f1 과 f2 는 5분째에도 서로 곁(200m)이었고, 3333 은 출발 직후(30초)에만 f1 곁이었다
  insert into public.party_near (party_id, user_a, user_b, first_at, last_at) values
    (v_party, 'f1f1f1f1-f1f1-f1f1-f1f1-f1f1f1f1f1f1', 'f2f2f2f2-f2f2-f2f2-f2f2-f2f2f2f2f2f2',
     v_at + interval '20 seconds', v_at + interval '5 minutes'),
    (v_party, '33333333-3333-3333-3333-333333333333', 'f1f1f1f1-f1f1-f1f1-f1f1-f1f1f1f1f1f1',
     v_at + interval '10 seconds', v_at + interval '30 seconds');
  insert into fix (k, v) values ('party_at', v_at::text);
  insert into fix (k, v) values ('party_x2', v_party::text);
end $$;
set role authenticated;
call pg_temp.login('f1f1f1f1-f1f1-f1f1-f1f1-f1f1f1f1f1f1');
do $$
declare r record; v_at timestamptz := pg_temp.fx('party_at')::timestamptz;
begin
  select * into r from public.record_session(v_at + interval '5 seconds', v_at + interval '605 seconds', 600, 600,
    '', 0, 9, '', false);
  perform pg_temp.ok((select party_size from public.walk_sessions where id = r.session_id) = 2,
    '폰이 9명이라고 해도 출발 명단에서 곁에서 같이 뛴 2명으로 센다 (X2 · 0056)');
end $$;
-- 출발 명단에 있어도 곁에서 같이 뛰지 않은 사람은 세지 않는다 (0056 — 0032 의 "기록을 올린 사람"도 이제 세지 않는다)
reset role;
do $$
declare v_at timestamptz := pg_temp.fx('party_at')::timestamptz; v_party bigint := pg_temp.fx('party_x2')::bigint;
  v_size int;
begin
  select size into v_size from economy.party_for('33333333-3333-3333-3333-333333333333', v_at);
  perform pg_temp.ok(v_size = 1,
    '출발 직후에만 곁에 있던 사람은 기록을 올린 사람(f1)이 있어도 혼자로 센다 — 열 걸음 뒤 마치는 계정으로 부풀리지 못하게');
  -- 3333 이 6분째에 f2 곁에 있었다 — f2 는 f1 곁이었으니 셋이 한 무리다
  insert into public.party_near (party_id, user_a, user_b, first_at, last_at) values
    (v_party, '33333333-3333-3333-3333-333333333333', 'f2f2f2f2-f2f2-f2f2-f2f2-f2f2f2f2f2f2',
     v_at + interval '6 minutes', v_at + interval '6 minutes');
  select size into v_size from economy.party_for('33333333-3333-3333-3333-333333333333', v_at);
  perform pg_temp.ok(v_size = 3, '곁의 곁도 같은 무리로 센다 — 속도가 달라 흩어진 무리도 한 무리');
  delete from public.party_near
   where party_id = v_party and user_a = '33333333-3333-3333-3333-333333333333'
     and user_b = 'f2f2f2f2-f2f2-f2f2-f2f2-f2f2f2f2f2f2';
end $$;
update public.economy_settings set value = '"ALL"' where key = 'party_bonus_rule';

-- 하루 금액 상한 — 가입 7일 안은 절반
-- 신발이 닳은 정도와 상관없이 상한에 걸리게: 신발을 채우고, 상한은 오늘 앞서 받은 것 + 2 SUP 의 두 배로 둔다(신규는 절반).
-- 일반 신발(최대 45 ~ 55)도 9분은 달리니 3,000걸음 · 30분 러닝에서 적어도 900걸음(9 SUP)을 센다(0066) — 이번 러닝은 2 SUP 에서 멈춘다
reset role;
update public.market_sneakers set dur_now = dur_max where owner_id = 'f1f1f1f1-f1f1-f1f1-f1f1-f1f1f1f1f1f1';
update public.economy_settings
   set value = to_jsonb(2 * (2 + (select coalesce(sum(points_awarded), 0) from public.walk_sessions
                                    where user_id = 'f1f1f1f1-f1f1-f1f1-f1f1-f1f1f1f1f1f1'
                                      and economy.game_day(started_at) = economy.game_day(now() - interval '9 hours'))))
 where key = 'daily_earn_cap';
set role authenticated;
call pg_temp.login('f1f1f1f1-f1f1-f1f1-f1f1-f1f1f1f1f1f1');
do $$
declare r record; v_start timestamptz := now() - interval '9 hours';
begin
  select * into r from public.record_session(v_start, v_start + interval '1800 seconds', 3000, 1800,
    '', 0, 1, '', false);
  perform pg_temp.ok(r.verdict = 'FLAGGED', '하루 금액 상한에 걸리면 FLAGGED');
  insert into fix (k, v) values ('cap_start', v_start::text) on conflict (k) do update set v = excluded.v;
end $$;
reset role;
do $$
declare v_before numeric; v_this numeric; v_at timestamptz := pg_temp.fx('cap_start')::timestamptz;
begin
  select coalesce(sum(points_awarded), 0) into v_before from public.walk_sessions
   where user_id = 'f1f1f1f1-f1f1-f1f1-f1f1-f1f1f1f1f1f1' and started_at <> v_at
     and economy.game_day(started_at) = economy.game_day(v_at);
  select points_awarded into v_this from public.walk_sessions
   where user_id = 'f1f1f1f1-f1f1-f1f1-f1f1-f1f1f1f1f1f1' and started_at = v_at;
  perform pg_temp.ok(v_this = 2 and v_this = economy.setting_num('daily_earn_cap') / 2 - v_before,
    format('신규 계정은 하루 적립 상한이 절반이다 (상한 %s, 앞서 %s, 이번 %s)', economy.setting_num('daily_earn_cap'), v_before, v_this));
end $$;
update public.economy_settings set value = '600' where key = 'daily_earn_cap';

-- ── 지갑 · 꺼내기 ──
set role authenticated;
call pg_temp.login('f1f1f1f1-f1f1-f1f1-f1f1-f1f1f1f1f1f1');
call pg_temp.must_fail($q$ select public.sup_withdraw_request(10) $q$, '지갑이 없으면 꺼낼 수 없다');
-- 0067 — 처음 붙이는 지갑은 2단계 인증 없이 확인 번호를 받는다(꺼내기는 그대로 2단계 인증)
do $$
declare v_msg text;
begin
  v_msg := public.wallet_link_challenge();
  perform pg_temp.ok(v_msg ~ '확인 번호: [0-9a-f]{32}', '처음 붙이는 지갑은 2단계 인증 없이 확인 번호를 받는다 (0067)');
  insert into fix (k, v) values ('nonce_a', substring(v_msg from '확인 번호: ([0-9a-f]+)'));
end $$;
reset role;

set role stepup_attester;
select set_config('request.jwt.claims',
  (coalesce(nullif(current_setting('request.jwt.claims', true), ''), '{}')::jsonb || '{"role":"stepup_attester"}')::text, false);
call pg_temp.must_fail(
  $q$ select public.attester_wallet_link('f1f1f1f1-f1f1-f1f1-f1f1-f1f1f1f1f1f1', '0xaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa', 'wrong') $q$,
  '확인 번호가 틀리면 지갑을 붙이지 않는다');
do $$ begin
  perform pg_temp.ok(public.attester_wallet_link('f1f1f1f1-f1f1-f1f1-f1f1-f1f1f1f1f1f1',
    '0xAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA', pg_temp.fx('nonce_a')),
    '계정의 첫 지갑이면 true (어테스터가 이때만 가스비를 보낸다)');
end $$;
call pg_temp.must_fail($q$ select * from public.wallet_links $q$, '어테스터도 표를 직접 읽지 못한다');
reset role;

do $$ begin
  perform pg_temp.ok((select address from public.wallet_links
                       where user_id = 'f1f1f1f1-f1f1-f1f1-f1f1-f1f1f1f1f1f1') = '0xaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
    '지갑이 소문자로 붙는다');
  perform pg_temp.ok((select granted = 10 and genesis_granted = 0 from public.draw_grants
                       where user_id = 'f1f1f1f1-f1f1-f1f1-f1f1-f1f1f1f1f1f1' and kind = 'GIFT')
                     and not exists (select 1 from public.draw_grants
                                      where user_id = 'f1f1f1f1-f1f1-f1f1-f1f1-f1f1f1f1f1f1' and kind = 'BONUS'),
    '처음 붙인 지갑이면 선물 상급 뽑기 10회 · Genesis 없음(0137)');
end $$;

-- 붙은 지갑을 바꾸는 것은 방금 한 2단계 인증이 있어야 한다(0034 · 0067)
set role authenticated;
select set_config('request.jwt.claims', '{}', false);
call pg_temp.login('f1f1f1f1-f1f1-f1f1-f1f1-f1f1f1f1f1f1');
call pg_temp.must_fail($q$ select public.wallet_link_challenge() $q$, '2단계 인증 없이는 붙은 지갑을 바꿀 수 없다');
select set_config('request.jwt.claims', json_build_object('sub', 'f1f1f1f1-f1f1-f1f1-f1f1-f1f1f1f1f1f1', 'role', 'authenticated',
  'aal', 'aal2', 'amr', json_build_array(
  json_build_object('method', 'totp', 'timestamp', extract(epoch from now() - interval '1 hour')::bigint)))::text, false);
call pg_temp.must_fail($q$ select public.wallet_link_challenge() $q$, '1시간 전에 한 2단계 인증으로는 붙은 지갑을 바꿀 수 없다');
select set_config('request.jwt.claims', json_build_object('sub', 'f1f1f1f1-f1f1-f1f1-f1f1-f1f1f1f1f1f1', 'role', 'authenticated',
  'aal', 'aal2', 'amr', json_build_array(
  json_build_object('method', 'totp', 'timestamp', extract(epoch from now())::bigint)))::text, false);
do $$ begin
  perform pg_temp.ok(public.wallet_link_challenge() ~ '확인 번호', '방금 한 2단계 인증이면 지갑을 바꿀 확인 번호를 받는다');
end $$;
reset role;

-- 같은 지갑을 다른 계정에 붙일 수 없다
set role authenticated;
call pg_temp.login('f2f2f2f2-f2f2-f2f2-f2f2-f2f2f2f2f2f2');
select set_config('request.jwt.claims', json_build_object('aal', 'aal2', 'amr', json_build_array(
  json_build_object('method', 'totp', 'timestamp', extract(epoch from now())::bigint)))::text, false);
do $$
declare v_msg text;
begin
  perform public.economy_bootstrap();
  v_msg := public.wallet_link_challenge();
  insert into fix (k, v) values ('nonce_b', substring(v_msg from '확인 번호: ([0-9a-f]+)'));
end $$;
reset role;
set role stepup_attester;
select set_config('request.jwt.claims',
  (coalesce(nullif(current_setting('request.jwt.claims', true), ''), '{}')::jsonb || '{"role":"stepup_attester"}')::text, false);
call pg_temp.must_fail(
  format($q$ select public.attester_wallet_link('f2f2f2f2-f2f2-f2f2-f2f2-f2f2f2f2f2f2',
            '0xaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa', '%s') $q$, pg_temp.fx('nonce_b')),
  '다른 계정에 붙은 지갑은 붙일 수 없다');
reset role;

set role authenticated;
call pg_temp.login('f1f1f1f1-f1f1-f1f1-f1f1-f1f1f1f1f1f1');
select set_config('request.jwt.claims', '', false);
call pg_temp.must_fail($q$ select public.sup_withdraw_request(10) $q$, '2단계 인증 없이는 꺼낼 수 없다');
select set_config('request.jwt.claims', json_build_object('aal', 'aal2', 'amr', json_build_array(
  json_build_object('method', 'totp', 'timestamp', extract(epoch from now())::bigint)))::text, false);
call pg_temp.must_fail($q$ select public.sup_withdraw_request(10) $q$, '지갑을 붙이고 72시간은 꺼낼 수 없다');
reset role;
update public.wallet_links set changed_at = now() - interval '73 hours'
 where user_id = 'f1f1f1f1-f1f1-f1f1-f1f1-f1f1f1f1f1f1';
set role authenticated;
call pg_temp.must_fail($q$ select public.sup_withdraw_request(10) $q$, '가입 7일 전에는 꺼낼 수 없다');
reset role;
update public.profiles set created_at = now() - interval '8 days', gps_km = 25
 where id = 'f1f1f1f1-f1f1-f1f1-f1f1-f1f1f1f1f1f1';
set role authenticated;

do $$
declare v_before numeric; v_op uuid;
begin
  v_before := (select balance from public.my_economy());
  v_op := public.sup_withdraw_request(100);
  perform pg_temp.ok((select balance from public.my_economy()) = v_before - 100,
    '예약하는 순간 잔고에서 빠진다');
  perform pg_temp.ok((select status from public.chain_ops where id = v_op) = 'RESERVED', '작업이 예약된다');
  insert into fix (k, v) values ('op_sup', v_op::text);
end $$;
call pg_temp.must_fail($q$ select public.sup_withdraw_request(950) $q$, '사람별 하루 꺼내기 상한(1,000)');
reset role;

set role stepup_attester;
select set_config('request.jwt.claims',
  (coalesce(nullif(current_setting('request.jwt.claims', true), ''), '{}')::jsonb || '{"role":"stepup_attester"}')::text, false);
do $$
declare r record; v_op uuid := pg_temp.fx('op_sup')::uuid;
begin
  begin
    perform public.attester_op_payload(v_op, 'f2f2f2f2-f2f2-f2f2-f2f2-f2f2f2f2f2f2');
    raise exception 'FAIL  남의 작업 번호로 서명 재료를 받았다';
  exception when sqlstate '22023' then
    raise notice '  OK   남의 작업 번호로는 서명 재료를 받지 못한다';
  end;
  select * into r from public.attester_op_payload(v_op, 'f1f1f1f1-f1f1-f1f1-f1f1-f1f1f1f1f1f1');
  perform pg_temp.ok(r.amount = 100 and r.wallet = '0xaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'
                     and r.op_ref = '0x' || lpad(replace(v_op::text, '-', ''), 64, '0'), '서명 재료가 예약 그대로다');
  perform public.attester_op_submitted(v_op, '0x' || repeat('ab', 32));
  perform pg_temp.ok(public.attester_chain_event('0x' || repeat('ab', 32), 0, 100, 'SUP_CLAIMED',
                       jsonb_build_object('op', r.op_ref)) = 'CONFIRMED', '체인 이벤트로 확정된다');
  perform pg_temp.ok(public.attester_chain_event('0x' || repeat('ab', 32), 0, 100, 'SUP_CLAIMED',
                       jsonb_build_object('op', r.op_ref)) = 'DUPLICATE', '같은 이벤트는 한 번만 처리한다');
  perform pg_temp.ok(public.attester_op_expire(v_op, false) = 'CONFIRMED', '확정된 작업은 되돌리지 않는다');
end $$;
reset role;

-- 만료: 마진 전에는 못 되돌리고, 지나면 환불
set role authenticated;
do $$ declare v_op uuid; begin
  v_op := public.sup_withdraw_request(50);
  insert into fix (k, v) values ('op_exp', v_op::text);
end $$;
reset role;
set role stepup_attester;
select set_config('request.jwt.claims',
  (coalesce(nullif(current_setting('request.jwt.claims', true), ''), '{}')::jsonb || '{"role":"stepup_attester"}')::text, false);
do $$ declare r record; begin
  select * into r from public.attester_op_payload(pg_temp.fx('op_exp')::uuid, 'f1f1f1f1-f1f1-f1f1-f1f1-f1f1f1f1f1f1');
end $$;
-- 마진 안(기한은 지났다)의 서명 작업은 아래 0040 검사가 따로 본다
call pg_temp.must_fail(format($q$ select public.attester_op_expire('%s', false) $q$, pg_temp.fx('op_exp')),
  '서명한 작업은 기한 전에 되돌리지 않는다');
reset role;
update public.chain_ops set deadline = now() - interval '2 hours' where id = pg_temp.fx('op_exp')::uuid;
insert into fix (k, v) values ('bal_before_exp', economy.balance_of('f1f1f1f1-f1f1-f1f1-f1f1-f1f1f1f1f1f1')::text);
set role stepup_attester;
select set_config('request.jwt.claims',
  (coalesce(nullif(current_setting('request.jwt.claims', true), ''), '{}')::jsonb || '{"role":"stepup_attester"}')::text, false);
do $$
begin
  perform pg_temp.ok((select count(*) from public.attester_due_ops() where op_id = pg_temp.fx('op_exp')::uuid and not early) = 1,
    '마진이 지난 작업은 early 가 아닌 만료 대상으로 목록에 나온다');
  perform pg_temp.ok(public.attester_op_expire(pg_temp.fx('op_exp')::uuid, false) = 'EXPIRED', '체인에 없으면 만료');
  perform pg_temp.ok(public.attester_op_expire(pg_temp.fx('op_exp')::uuid, false) = 'EXPIRED', '두 번 불러도 결과가 같다');
end $$;
reset role;
do $$ begin
  perform pg_temp.ok(economy.balance_of('f1f1f1f1-f1f1-f1f1-f1f1-f1f1f1f1f1f1') = pg_temp.fx('bal_before_exp')::numeric + 50,
    '환불은 한 번만 된다');
end $$;

-- 0040: 기한이 지났지만 마진 안인 서명 작업 — safe 블록으로 확인했을 때만 바로 되돌린다
insert into public.chain_ops (id, user_id, kind, status, wallet, amount, deadline)
values ('0e0e0e0e-0e0e-0e0e-0e0e-0e0e0e0e0e0e', 'f1f1f1f1-f1f1-f1f1-f1f1-f1f1f1f1f1f1', 'SUP_WITHDRAW', 'SIGNED',
        '0x1111111111111111111111111111111111111111', 7, now() - interval '1 minute');
insert into fix (k, v) values ('bal_before_early', economy.balance_of('f1f1f1f1-f1f1-f1f1-f1f1-f1f1f1f1f1f1')::text);
set role stepup_attester;
select set_config('request.jwt.claims',
  (coalesce(nullif(current_setting('request.jwt.claims', true), ''), '{}')::jsonb || '{"role":"stepup_attester"}')::text, false);
do $$
begin
  perform pg_temp.ok((select early from public.attester_due_ops() where op_id = '0e0e0e0e-0e0e-0e0e-0e0e-0e0e0e0e0e0e'),
    '기한이 지난 서명 작업은 마진 안이라도 목록에 early 로 나온다');
end $$;
call pg_temp.must_fail($q$ select public.attester_op_expire('0e0e0e0e-0e0e-0e0e-0e0e-0e0e0e0e0e0e', false) $q$,
  '확인 없이는 마진 안의 서명 작업을 되돌리지 않는다');
call pg_temp.must_fail($q$ select public.attester_op_expire('0e0e0e0e-0e0e-0e0e-0e0e-0e0e0e0e0e0e', true, null, true) $q$,
  '체인에서 쓰였다고 하면 safe 확인으로 마진을 건너뛰지 않는다');
do $$
begin
  perform pg_temp.ok(public.attester_op_expire('0e0e0e0e-0e0e-0e0e-0e0e-0e0e0e0e0e0e', false, null, true) = 'EXPIRED',
    'safe 블록이 기한을 넘었고 쓰이지 않았으면 바로 되돌린다');
end $$;
reset role;
do $$ begin
  perform pg_temp.ok(economy.balance_of('f1f1f1f1-f1f1-f1f1-f1f1-f1f1f1f1f1f1') = pg_temp.fx('bal_before_early')::numeric + 7,
    '바로 되돌린 작업은 환불된다');
end $$;
insert into public.chain_ops (id, user_id, kind, status, wallet, amount, deadline)
values ('0e0e0e0e-0e0e-0e0e-0e0e-0e0e0e0e0e0f', 'f1f1f1f1-f1f1-f1f1-f1f1-f1f1f1f1f1f1', 'SUP_WITHDRAW', 'SIGNED',
        '0x1111111111111111111111111111111111111111', 7, now() + interval '5 minutes');
set role stepup_attester;
select set_config('request.jwt.claims',
  (coalesce(nullif(current_setting('request.jwt.claims', true), ''), '{}')::jsonb || '{"role":"stepup_attester"}')::text, false);
call pg_temp.must_fail($q$ select public.attester_op_expire('0e0e0e0e-0e0e-0e0e-0e0e-0e0e0e0e0e0f', false, null, true) $q$,
  '기한 전의 작업은 safe 확인이 있어도 되돌리지 않는다');
reset role;

-- 신발 꺼내기 · 넣기
set role authenticated;
call pg_temp.login('f1f1f1f1-f1f1-f1f1-f1f1-f1f1f1f1f1f1');
select set_config('request.jwt.claims', json_build_object('aal', 'aal2', 'amr', json_build_array(
  json_build_object('method', 'totp', 'timestamp', extract(epoch from now())::bigint)))::text, false);
call pg_temp.must_fail(
  format($q$ select public.sneaker_withdraw_request(%s) $q$, pg_temp.fx('starter_shoe')),
  '첫 신발은 꺼낼 수 없다');
call pg_temp.must_fail(
  format($q$ select public.sneaker_withdraw_request(%s) $q$, pg_temp.fx('free_shoe')),
  '무료 신발은 50km 전에는 꺼낼 수 없다');
do $$
declare v_op uuid; v_shoe bigint := pg_temp.fx('paid_shoe')::bigint;
begin
  v_op := public.sneaker_withdraw_request(v_shoe);
  perform pg_temp.ok((select chain_state from public.my_sneakers() where id = v_shoe) = 'WITHDRAWING',
    '꺼내는 중 상태가 된다');
  perform pg_temp.ok((select count(*) from public.my_sneakers() where equipped) = 1,
    '신발을 꺼내도 신은 신발이 남는다(첫 신발로 갈아 신긴다)');
  insert into fix (k, v) values ('op_shoe', v_op::text);
end $$;
call pg_temp.must_fail(format($q$ select public.sneaker_equip(%s) $q$, pg_temp.fx('paid_shoe')),
  '꺼내는 중인 신발은 신을 수 없다');
call pg_temp.must_fail(format($q$ select public.sneaker_upgrade(%s) $q$, pg_temp.fx('paid_shoe')),
  '꺼내는 중인 신발은 강화할 수 없다');
reset role;

set role stepup_attester;
select set_config('request.jwt.claims',
  (coalesce(nullif(current_setting('request.jwt.claims', true), ''), '{}')::jsonb || '{"role":"stepup_attester"}')::text, false);
do $$
declare r record; v_op uuid := pg_temp.fx('op_shoe')::uuid;
begin
  select * into r from public.attester_op_payload(v_op, 'f1f1f1f1-f1f1-f1f1-f1f1-f1f1f1f1f1f1');
  perform pg_temp.ok(r.level = 2 and not r.transfer_locked, '서명 재료에 서버 스탯이 담긴다');
  perform public.attester_chain_event('0x' || repeat('cd', 32), 1, 101, 'SNEAKER_RELEASED',
    jsonb_build_object('op', r.op_ref, 'tokenId', '7'));
  -- 체인에서 산 사람(f2)이 넣는다
  perform pg_temp.ok(public.attester_chain_event('0x' || repeat('ce', 32), 0, 102, 'SNEAKER_DEPOSITED',
    jsonb_build_object('account', '0x' || lpad('f2f2f2f2f2f2f2f2f2f2f2f2f2f2f2f2', 64, '0'), 'tokenId', '7'))
    = 'CREDITED', '넣은 신발이 넣은 사람 것이 된다');
  perform pg_temp.ok(public.attester_chain_event('0x' || repeat('cf', 32), 0, 103, 'SUP_DEPOSITED',
    jsonb_build_object('account', '0x' || lpad('f2f2f2f2f2f2f2f2f2f2f2f2f2f2f2f2', 64, '0'), 'amount', '12.5'))
    = 'CREDITED', 'SUP 넣기가 잔고에 들어간다');
  perform pg_temp.ok(public.attester_chain_event('0x' || repeat('d0', 32), 0, 104, 'SUP_DEPOSITED',
    jsonb_build_object('account', '0xdead', 'amount', '5')) = 'ORPHAN', '받을 계정이 없는 입금은 사람에게 넘긴다');
end $$;
reset role;
do $$ begin
  perform pg_temp.ok((select owner_id = 'f2f2f2f2-f2f2-f2f2-f2f2-f2f2f2f2f2f2' and chain_state = 'APP' and token_id = 7
                        from public.market_sneakers where id = pg_temp.fx('paid_shoe')::bigint),
    '넣은 신발은 앱으로 돌아와 새 주인 것이 된다');
  perform pg_temp.ok(economy.balance_of('f2f2f2f2-f2f2-f2f2-f2f2-f2f2f2f2f2f2') = 12.5, '넣은 SUP 가 잔고다');
end $$;

-- 지갑 보너스 발행 — 첫 연결 선물(GIFT)을 쓴다 · 에픽 확정(Genesis)은 없다(0137)
set role authenticated;
call pg_temp.login('f1f1f1f1-f1f1-f1f1-f1f1-f1f1f1f1f1f1');
do $$
declare v_op uuid; i int; v_first bigint;
begin
  v_op := public.bonus_draw_request();
  v_first := (select sneaker_id from public.chain_ops where id = v_op);
  perform pg_temp.ok((select genesis_no is null and rarity <> 'COMMON'
                        from public.my_sneakers() where id = v_first),
    '첫 보너스 발행도 상급 표 그대로 — Genesis 번호 없음(0137)');
  for i in 2..10 loop
    v_op := public.bonus_draw_request();
  end loop;
  perform pg_temp.ok((select count(*) from public.my_sneakers() where origin = 'BONUS_DRAW' and genesis_no is not null) = 0,
    'Genesis 는 한 켤레도 없다(0137)');
end $$;
call pg_temp.must_fail($q$ select public.bonus_draw_request() $q$, '보너스 뽑기는 10회까지');
reset role;

-- 어테스터 전용 로그인 계정 — 정해 둔 계정만 어테스터 함수를 부른다
reset role;
select set_config('request.jwt.claims', '', false);
update public.economy_settings set value = to_jsonb('f2f2f2f2-f2f2-f2f2-f2f2-f2f2f2f2f2f2'::text)
 where key = 'attester_user_id';
set role authenticated;
call pg_temp.login('f2f2f2f2-f2f2-f2f2-f2f2-f2f2f2f2f2f2');
do $$ begin
  perform pg_temp.ok(public.attester_cursor_get('nothing') is null, '어테스터로 정한 계정은 어테스터 함수를 부른다');
end $$;
call pg_temp.login('f1f1f1f1-f1f1-f1f1-f1f1-f1f1f1f1f1f1');
call pg_temp.must_fail($q$ select public.attester_cursor_get('nothing') $q$,
  '다른 사용자는 어테스터 함수를 부를 수 없다');
reset role;
update public.economy_settings set value = 'null'::jsonb where key = 'attester_user_id';

-- 정지 스위치
set role stepup_attester;
select set_config('request.jwt.claims',
  (coalesce(nullif(current_setting('request.jwt.claims', true), ''), '{}')::jsonb || '{"role":"stepup_attester"}')::text, false);
do $$ begin perform public.attester_pause('검사'); end $$;
reset role;
set role authenticated;
call pg_temp.login('f1f1f1f1-f1f1-f1f1-f1f1-f1f1f1f1f1f1');
select set_config('request.jwt.claims', json_build_object('aal', 'aal2', 'amr', json_build_array(
  json_build_object('method', 'totp', 'timestamp', extract(epoch from now())::bigint)))::text, false);
call pg_temp.must_fail($q$ select public.sup_withdraw_request(10) $q$, '정지 스위치가 켜지면 꺼내기를 멈춘다');
select set_config('request.jwt.claims', '', false);
reset role;
update public.economy_settings set value = 'false' where key = 'chain_paused';

-- ── 보안 검토에서 찾은 구멍 — 막혔는지 ──
\echo ''
\echo '── 서버 경제 보안 회귀 ──────────────────────────────────────────'

-- (1) 즉시 판매(market_sell_now)로 체인에 나간 신발 · 첫 신발을 팔 수 없다
reset role;
update public.market_sneakers set chain_state = 'ON_CHAIN' where id = pg_temp.fx('paid_shoe')::bigint;
insert into fix (k, v)
  select 'f2_starter', id::text from public.market_sneakers
   where owner_id = 'f2f2f2f2-f2f2-f2f2-f2f2-f2f2f2f2f2f2' and origin = 'STARTER';
set role authenticated;
call pg_temp.login('f1f1f1f1-f1f1-f1f1-f1f1-f1f1f1f1f1f1');
do $$
declare v_s record;
begin
  select faction, rarity, variant into v_s from public.market_sneakers where id = pg_temp.fx('paid_shoe')::bigint;
  insert into fix (k, v) values ('bid_chain', public.market_bid(v_s.faction, v_s.rarity, v_s.variant, 1, 300)::text);
  insert into fix (k, v) values ('bid_starter', public.market_bid('WIND', 'COMMON', 0, 1, 50)::text);
end $$;
call pg_temp.login('f2f2f2f2-f2f2-f2f2-f2f2-f2f2f2f2f2f2');
call pg_temp.must_fail(
  format($q$ select public.market_sell_now(%s, %s) $q$, pg_temp.fx('paid_shoe'), pg_temp.fx('bid_chain')),
  '체인에 나간 신발은 즉시 판매로도 팔 수 없다');
call pg_temp.must_fail(
  format($q$ select public.market_sell_now(%s, %s) $q$, pg_temp.fx('f2_starter'), pg_temp.fx('bid_starter')),
  '첫 신발은 즉시 판매로도 팔 수 없다');
reset role;
update public.market_sneakers set chain_state = 'APP' where id = pg_temp.fx('paid_shoe')::bigint;

-- (3) 경로 없는 러닝: 적립은 하루 조금만, 신발 잠금 거리 · 꺼내기 거리는 쌓이지 않는다.
--     시간이 겹치는 러닝은 무효.
update public.economy_settings set value = '60' where key = 'no_gps_daily_cap';
set role authenticated;
call pg_temp.login('f2f2f2f2-f2f2-f2f2-f2f2-f2f2f2f2f2f2');
do $$
declare
  r record;
  v_start timestamptz := now() - interval '6 days';
  v_km numeric := (select km_run from public.my_sneakers() where origin = 'STARTER');
begin
  select * into r from public.record_session(v_start, v_start + interval '17000 seconds', 60000, 17000,
    '', 0, 1, '', false);
  perform pg_temp.ok(r.points_awarded <= 60, format('경로 없는 러닝은 하루 60 SUP 까지 (%s)', r.points_awarded));
  perform pg_temp.ok((select km_run from public.my_sneakers() where origin = 'STARTER') = v_km,
    '경로 없는 러닝은 신발 잠금 거리에 쌓이지 않는다');
  perform pg_temp.ok((select gps_km from public.profiles where id = 'f2f2f2f2-f2f2-f2f2-f2f2-f2f2f2f2f2f2') = 0,
    '경로 없는 러닝은 꺼내기 조건 거리에 쌓이지 않는다');

  select * into r from public.record_session(v_start + interval '10 minutes', v_start + interval '20 minutes',
    1000, 600, '', 0, 1, '', false);
  perform pg_temp.ok(r.verdict = 'VOID', '시간이 겹치는 러닝은 무효');
end $$;

-- (2) 자기가 만든 코스로는 코스 보상을 받지 못한다
do $$
declare v_start timestamptz := now() - interval '5 days'; v_track text; r record; v_before numeric;
begin
  v_track := pg_temp.track(v_start, 1200, 0.00002);
  perform public.course_share('내 코스', '서울', 42, 0, v_track);
  perform public.record_session(v_start, v_start + interval '1201 seconds', 2600, 1201, v_track, 0, 1, '', false);
  v_before := (select balance from public.my_economy());
  perform public.course_run_submit(v_track, v_start);
  perform pg_temp.ok((select balance from public.my_economy()) = v_before, '내가 만든 코스는 보상이 없다');
end $$;
reset role;

-- (8) 잠금 거리를 못 채운 무료 신발은 그 계정에 붙은 지갑이 넣을 때만 받는다
reset role;
update public.economy_settings set value = 'false' where key = 'chain_paused';
insert into fix (k, v)
  select 'op_bonus', id::text from public.chain_ops
   where user_id = 'f1f1f1f1-f1f1-f1f1-f1f1-f1f1f1f1f1f1' and kind = 'BONUS_MINT' order by created_at limit 1;
set role stepup_attester;
select set_config('request.jwt.claims',
  (coalesce(nullif(current_setting('request.jwt.claims', true), ''), '{}')::jsonb || '{"role":"stepup_attester"}')::text, false);
do $$
declare r record;
begin
  select * into r from public.attester_op_payload(pg_temp.fx('op_bonus')::uuid, 'f1f1f1f1-f1f1-f1f1-f1f1-f1f1f1f1f1f1');
  perform pg_temp.ok(r.transfer_locked, '보너스 신발은 잠긴 채로 발행된다');
  -- 어테스터는 표를 읽지 못한다 — 도감과 맞는지는 아래에서
  insert into fix (k, v) values ('bonus_model', r.model_id::text || ':' || r.rarity);
  perform public.attester_chain_event('0x' || repeat('e1', 32), 0, 200, 'SNEAKER_RELEASED',
    jsonb_build_object('op', r.op_ref, 'tokenId', '900'));
  perform pg_temp.ok(public.attester_chain_event('0x' || repeat('e2', 32), 0, 201, 'SNEAKER_DEPOSITED',
    jsonb_build_object('account', '0x' || lpad('f1f1f1f1f1f1f1f1f1f1f1f1f1f1f1f1', 64, '0'), 'tokenId', '900',
                       'from', '0xbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb')) = 'ORPHAN',
    '잠긴 신발을 남의 지갑에서 넣으면 받지 않는다');
  perform pg_temp.ok(public.attester_chain_event('0x' || repeat('e3', 32), 0, 202, 'SNEAKER_DEPOSITED',
    jsonb_build_object('account', '0x' || lpad('f1f1f1f1f1f1f1f1f1f1f1f1f1f1f1f1', 64, '0'), 'tokenId', '900',
                       'from', '0xAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA')) = 'CREDITED',
    '잠긴 신발은 그 계정의 지갑에서 넣으면 받는다');
end $$;
reset role;
do $$ begin
  perform pg_temp.ok((select m.id::text || ':' || m.rarity from public.sneaker_models m
                       where m.id = split_part(pg_temp.fx('bonus_model'), ':', 1)::int) = pg_temp.fx('bonus_model'),
    '지갑 선물 신발은 새 도감 모델(0045) — 서명 재료에 모델 번호가 실린다(워커가 v3 로 발행)');
  perform pg_temp.ok(not exists (select 1 from public.market_sneakers
                                  where owner_id = 'f1f1f1f1-f1f1-f1f1-f1f1-f1f1f1f1f1f1' and origin = 'BONUS_DRAW'
                                    and rarity = 'COMMON'),
    '웹 지갑의 보너스 뽑기도 상급 표(일반 없음, 0066)');
end $$;

-- 0029 점검 반영 — 모르는 작업 · 어긋난 작업은 멈추고, 취소는 신발을 돌려놓고, 넣기는 버림
insert into fix (k, v)
  select 'op_bonus' || row_number() over (order by created_at), id::text from public.chain_ops
   where user_id = 'f1f1f1f1-f1f1-f1f1-f1f1-f1f1f1f1f1f1' and kind = 'BONUS_MINT' and status <> 'CONFIRMED';
insert into fix (k, v) values ('bal_0029', economy.balance_of('f1f1f1f1-f1f1-f1f1-f1f1-f1f1f1f1f1f1')::text);
set role stepup_attester;
select set_config('request.jwt.claims',
  (coalesce(nullif(current_setting('request.jwt.claims', true), ''), '{}')::jsonb || '{"role":"stepup_attester"}')::text, false);
do $$
declare r record; r3 record;
begin
  -- 서명 재료는 멈추기 전에 받아 둔다(멈추면 서명 재료를 주지 않는다)
  select * into r from public.attester_op_payload(pg_temp.fx('op_bonus2')::uuid, 'f1f1f1f1-f1f1-f1f1-f1f1-f1f1f1f1f1f1');
  select * into r3 from public.attester_op_payload(pg_temp.fx('op_bonus3')::uuid, 'f1f1f1f1-f1f1-f1f1-f1f1-f1f1f1f1f1f1');
  perform pg_temp.ok(public.attester_chain_event('0x' || repeat('f1', 32), 0, 300, 'SUP_CLAIMED',
      jsonb_build_object('op', '0x' || lpad('12345678123456781234567812345678', 64, '0'),
                         'runner', '0xcccccccccccccccccccccccccccccccccccccccc', 'amount', '1000'))
    = 'UNKNOWN_OP', '서버가 모르는 작업 번호로 나간 SUP 는 멈춤 신호');
  perform pg_temp.ok(public.attester_chain_event('0x' || repeat('f2', 32), 0, 301, 'SNEAKER_RELEASED',
      jsonb_build_object('op', r.op_ref, 'tokenId', '901', 'to', '0xbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb'))
    = 'MISMATCH', '작업 번호가 맞아도 받는 지갑이 다르면 멈춤 신호');
  perform pg_temp.ok(public.attester_chain_event('0x' || repeat('f3', 32), 0, 302, 'SNEAKER_RELEASED',
      jsonb_build_object('op', r.op_ref, 'tokenId', '900', 'to', '0xaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'))
    = 'MISMATCH', '다른 신발의 토큰 번호로 풀리면 멈춤 신호');
  perform pg_temp.ok(public.attester_chain_event('0x' || repeat('f4', 32), 0, 303, 'OP_CANCELLED',
      jsonb_build_object('op', r3.op_ref)) = 'CANCELLED', '체인에서 취소한 작업');
  perform pg_temp.ok(public.attester_chain_event('0x' || repeat('f5', 32), 0, 304, 'SUP_DEPOSITED',
      jsonb_build_object('account', '0x' || lpad('f1f1f1f1f1f1f1f1f1f1f1f1f1f1f1f1', 64, '0'), 'amount', '1.00009'))
    = 'CREDITED', '잘게 넣은 SUP');
  perform pg_temp.ok((select sup_deposited = 18.5 from public.attester_ledger_totals()),
    '대조용 넣기 합도 버림 (12.5 + 5 + 1.00009 → 18.5)');
end $$;
reset role;
do $$ begin
  perform pg_temp.ok((select value = 'true'::jsonb from public.economy_settings where key = 'chain_paused'),
    '모르는 작업 · 어긋난 작업이 보이면 서버가 체인 작업을 멈춘다');
  perform pg_temp.ok((select status <> 'CONFIRMED' from public.chain_ops where id = pg_temp.fx('op_bonus2')::uuid),
    '어긋난 이벤트로는 작업을 확정하지 않는다');
  perform pg_temp.ok((select o.status = 'EXPIRED' and s.chain_state = 'APP'
                        from public.chain_ops o join public.market_sneakers s on s.id = o.sneaker_id
                       where o.id = pg_temp.fx('op_bonus3')::uuid),
    '취소한 작업의 신발은 앱으로 돌아온다');
  perform pg_temp.ok(economy.balance_of('f1f1f1f1-f1f1-f1f1-f1f1-f1f1f1f1f1f1') = pg_temp.fx('bal_0029')::numeric + 1,
    '4자리 아래는 버린다 — 넣은 것보다 더 주지 않는다');
end $$;
update public.economy_settings set value = 'false' where key = 'chain_paused';

-- 2차 점검 — 같은 작업을 곧바로 다시 서명하지 않는다 · 멈춤 상태를 어테스터가 읽는다
set role stepup_attester;
select set_config('request.jwt.claims',
  (coalesce(nullif(current_setting('request.jwt.claims', true), ''), '{}')::jsonb || '{"role":"stepup_attester"}')::text, false);
do $$ begin
  perform public.attester_op_payload(pg_temp.fx('op_bonus4')::uuid, 'f1f1f1f1-f1f1-f1f1-f1f1-f1f1f1f1f1f1');
  perform pg_temp.ok(public.attester_chain_paused() = false, '멈추지 않았을 때 false');
end $$;
call pg_temp.must_fail(
  format($q$ select * from public.attester_op_payload('%s', 'f1f1f1f1-f1f1-f1f1-f1f1-f1f1f1f1f1f1') $q$, pg_temp.fx('op_bonus4')),
  '방금 서명한 작업은 다른 요청이 곧바로 다시 서명하지 못한다');
reset role;
update public.chain_ops set updated_at = now() - interval '1 minute' where id = pg_temp.fx('op_bonus4')::uuid;
set role stepup_attester;
select set_config('request.jwt.claims',
  (coalesce(nullif(current_setting('request.jwt.claims', true), ''), '{}')::jsonb || '{"role":"stepup_attester"}')::text, false);
do $$ begin
  perform public.attester_op_payload(pg_temp.fx('op_bonus4')::uuid, 'f1f1f1f1-f1f1-f1f1-f1f1-f1f1f1f1f1f1');
  perform pg_temp.ok(true, '잠시 뒤에는 다시 서명할 수 있다(보내기가 실패했을 때)');
  perform public.attester_pause('검사');
  perform pg_temp.ok(public.attester_chain_paused(), '멈추면 true');
end $$;
reset role;
update public.economy_settings set value = 'false' where key = 'chain_paused';

-- 계정을 지운 사람의 꺼내기가 만료돼도 오류 없이 만료된다(어테스터 만료가 멈추지 않게)
insert into public.chain_ops (id, user_id, kind, status, wallet, amount, deadline)
values ('0d0d0d0d-0d0d-0d0d-0d0d-0d0d0d0d0d0d', null, 'SUP_WITHDRAW', 'SIGNED',
        '0xaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa', 5, now() - interval '2 hours');
set role stepup_attester;
select set_config('request.jwt.claims',
  (coalesce(nullif(current_setting('request.jwt.claims', true), ''), '{}')::jsonb || '{"role":"stepup_attester"}')::text, false);
do $$ begin
  perform pg_temp.ok(public.attester_op_expire('0d0d0d0d-0d0d-0d0d-0d0d-0d0d0d0d0d0d', false) = 'EXPIRED',
    '주인이 없는 꺼내기도 만료된다');
end $$;
reset role;

-- 체인 커서는 앞으로만 간다
set role stepup_attester;
select set_config('request.jwt.claims',
  (coalesce(nullif(current_setting('request.jwt.claims', true), ''), '{}')::jsonb || '{"role":"stepup_attester"}')::text, false);
do $$ begin
  perform public.attester_cursor_set('sneakers', 100);
  perform public.attester_cursor_set('sneakers', 50);
  perform pg_temp.ok(public.attester_cursor_get('sneakers') = 100, '체인 커서는 뒤로 가지 않는다');
end $$;
reset role;

-- (5)(6) 계정을 지워도 지갑은 다시 못 쓰고, 체인 작업 기록은 남는다
do $$ begin
  perform pg_temp.ok((select count(*) from public.chain_ops
                       where user_id = 'f1f1f1f1-f1f1-f1f1-f1f1-f1f1f1f1f1f1') > 0, '지우기 전 작업 기록');
end $$;
set role authenticated;
call pg_temp.login('f2f2f2f2-f2f2-f2f2-f2f2-f2f2f2f2f2f2');
do $$ begin perform public.account_delete(); end $$;
call pg_temp.login('f1f1f1f1-f1f1-f1f1-f1f1-f1f1f1f1f1f1');
do $$ begin perform public.account_delete(); end $$;
reset role;
do $$ begin
  perform pg_temp.ok((select count(*) from public.chain_ops where user_id is null) > 0,
    '계정을 지워도 체인 작업 기록은 남는다 (신발을 다른 사람이 가져간 경우 포함)');
  perform pg_temp.ok(exists (select 1 from public.market_sneakers where token_id = 7),
    '체인에 나간 적 있는 신발 기록은 남는다');
  perform pg_temp.ok(exists (select 1 from public.wallet_history
                              where address = '0xaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa' and user_id is null),
    '지운 계정의 지갑 기록이 남는다');
end $$;
insert into auth.users (id, email) values ('f3f3f3f3-f3f3-f3f3-f3f3-f3f3f3f3f3f3', 'fc@test');
set role authenticated;
call pg_temp.login('f3f3f3f3-f3f3-f3f3-f3f3-f3f3f3f3f3f3');
select set_config('request.jwt.claims', json_build_object('aal', 'aal2', 'amr', json_build_array(
  json_build_object('method', 'totp', 'timestamp', extract(epoch from now())::bigint)))::text, false);
do $$
declare v_msg text;
begin
  v_msg := public.wallet_link_challenge();
  insert into fix (k, v) values ('nonce_c', substring(v_msg from '확인 번호: ([0-9a-f]+)'));
end $$;
select set_config('request.jwt.claims', '', false);
reset role;
set role stepup_attester;
select set_config('request.jwt.claims',
  (coalesce(nullif(current_setting('request.jwt.claims', true), ''), '{}')::jsonb || '{"role":"stepup_attester"}')::text, false);
call pg_temp.must_fail(
  format($q$ select public.attester_wallet_link('f3f3f3f3-f3f3-f3f3-f3f3-f3f3f3f3f3f3',
            '0xaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa', '%s') $q$, pg_temp.fx('nonce_c')),
  '지운 계정이 쓰던 지갑을 새 계정에 붙여 보너스를 다시 받을 수 없다');
reset role;

-- 2차 점검 — 주인이 계정을 지운 신발은 아무도 가져가지 못한다
insert into fix (k, v)
  select 'orphan_shoe', id::text from public.market_sneakers
   where owner_id is null and chain_state = 'APP' order by id limit 1;
do $$ begin
  perform pg_temp.ok(pg_temp.fx('orphan_shoe') is not null, '(준비) 주인 없는 앱 신발이 있다');
end $$;
set role authenticated;
call pg_temp.login('f3f3f3f3-f3f3-f3f3-f3f3-f3f3f3f3f3f3');
do $$ begin perform public.economy_bootstrap(); end $$;
call pg_temp.must_fail(format($q$ select public.market_list(%s, 900) $q$, pg_temp.fx('orphan_shoe')),
  '주인 없는 신발을 매물로 걸 수 없다');
call pg_temp.must_fail(format($q$ select public.sneaker_equip(%s) $q$, pg_temp.fx('orphan_shoe')),
  '주인 없는 신발을 신을 수 없다');
call pg_temp.must_fail(format($q$ select public.sneaker_upgrade(%s) $q$, pg_temp.fx('orphan_shoe')),
  '주인 없는 신발을 강화할 수 없다');
select set_config('request.jwt.claims', json_build_object('aal', 'aal2', 'amr', json_build_array(
  json_build_object('method', 'totp', 'timestamp', extract(epoch from now())::bigint)))::text, false);
call pg_temp.must_fail(format($q$ select public.sneaker_withdraw_request(%s) $q$, pg_temp.fx('orphan_shoe')),
  '주인 없는 신발을 지갑으로 꺼낼 수 없다');
select set_config('request.jwt.claims', '', false);
call pg_temp.must_fail($q$ select public.market_list(
    (select id from public.my_sneakers() limit 1), 'NaN') $q$,
  'NaN 값으로 매물을 걸 수 없다');
reset role;
call pg_temp.must_fail(
  format($q$ update public.market_sneakers set owner_id = 'f3f3f3f3-f3f3-f3f3-f3f3-f3f3f3f3f3f3' where id = %s $q$,
         pg_temp.fx('orphan_shoe')),
  '주인 없는 신발의 주인을 바꿀 수 없다(체인에서 넣은 경우 빼고)');

-- 0029 — 상대가 계정을 지운 거래도 "판 것인가"가 거짓/참으로 나온다
insert into public.market_trades (faction, rarity, variant, level, seller_id, buyer_id, price, fee, kind)
values ('WIND', 'COMMON', 0, 1, null, 'f3f3f3f3-f3f3-f3f3-f3f3-f3f3f3f3f3f3', 10, 0, 'BY_ASK');
set role authenticated;
call pg_temp.login('f3f3f3f3-f3f3-f3f3-f3f3-f3f3f3f3f3f3');
do $$ begin
  perform pg_temp.ok((select bool_and(sold is not null) and bool_and(not sold) from public.market_my_trades()),
    '판 사람이 지워진 거래도 sold 가 비지 않는다');
end $$;
reset role;

-- 0030 — 앱의 하루 목표가 서버 판정에 쓰인다
set role authenticated;
call pg_temp.login('f3f3f3f3-f3f3-f3f3-f3f3-f3f3f3f3f3f3');
do $$ begin
  perform pg_temp.ok(public.profile_set_daily_goal(5000) = 5000, '목표를 서버에 적는다');
  perform pg_temp.ok(public.profile_set_daily_goal(999999) = 20000, '범위 밖 목표는 4,000 ~ 20,000 으로 맞춘다 (0118)');
end $$;
reset role;
do $$ begin
  perform pg_temp.ok((select daily_goal from public.profiles where id = 'f3f3f3f3-f3f3-f3f3-f3f3-f3f3f3f3f3f3') = 20000,
    '프로필에 남는다');
end $$;
set role anon;
call pg_temp.must_fail($q$ select public.profile_set_daily_goal(5000) $q$, '로그인 없이는 못 바꾼다');
reset role;

-- 0031 — 신발 표의 주인 칸은 아무도 직접 읽지 못한다 (계정 ↔ 지갑 연결이 드러나지 않게)
set role authenticated;
call pg_temp.login('f3f3f3f3-f3f3-f3f3-f3f3-f3f3f3f3f3f3');
call pg_temp.must_fail($q$ select owner_id from public.market_sneakers limit 1 $q$, '신발 표의 주인 칸은 읽을 수 없다');
call pg_temp.must_fail($q$ select token_id from public.market_sneakers limit 1 $q$, '체인 토큰 번호도 읽을 수 없다 (거래 기록과 이으면 지갑이 드러난다)');
do $$ begin
  perform pg_temp.ok((select count(*) from public.market_quotes) >= 0, '호가 뷰는 그대로 읽힌다');
  perform pg_temp.ok((select count(*) from public.market_asks) >= 0, '매물 뷰는 그대로 읽힌다');
  perform pg_temp.ok((select count(*) from public.my_sneakers()) >= 0, '내 신발은 그대로 읽힌다');
end $$;
reset role;

-- ── 2026-09-25 점검 (1차) ──
-- 무효가 잦아 보류된 러닝은 목표 · 주간 도전 · 코스 보상에도 세지 않는다
reset role;
insert into auth.users (id, email) values ('e5e5e5e5-e5e5-e5e5-e5e5-e5e5e5e5e5e5', 'hold@test') on conflict do nothing;
insert into public.walk_sessions (user_id, started_at, ended_at, duration_sec, steps, verdict)
select 'e5e5e5e5-e5e5-e5e5-e5e5-e5e5e5e5e5e5', now() - make_interval(hours => 30 + i), now() - make_interval(hours => 30 + i) + interval '10 minutes',
       600, 1000, 'VOID'
  from generate_series(1, 5) i;
set role authenticated;
call pg_temp.login('e5e5e5e5-e5e5-e5e5-e5e5-e5e5e5e5e5e5');
do $$
declare r record; v_start timestamptz := now() - interval '5 hours';
begin
  select * into r from public.record_session(v_start, v_start + interval '600 seconds', 1200, 600,
    pg_temp.track(v_start, 600, 0.00003), 0, 1, '', false);
  perform pg_temp.ok(
    (select backed_steps = 0 and gps_credit_m = 0 and verdict = 'FLAGGED' from public.walk_sessions where id = r.session_id),
    '무효가 잦아 보류된 러닝은 목표 · 도전 · 코스 · 잠금 거리에 세지 않는다');
  -- 걸음 0 인 경로 러닝도 보류 중에는 거리를 받지 않는다
  select * into r from public.record_session(v_start + interval '1 hour', v_start + interval '1 hour 600 seconds', 0, 600,
    pg_temp.track(v_start + interval '1 hour', 600, 0.00001), 0, 1, '', false);
  perform pg_temp.ok(
    (select gps_credit_m = 0 and distance_meters = 0 from public.walk_sessions where id = r.session_id),
    '걸음 없는 경로 러닝은 보류 중에 거리를 받지 않는다');
end $$;
reset role;

-- 크루 가입 · 댓글 · 글 — 표에 직접 쓰면 시각을 적거나 함수의 검사를 건너뛸 수 있었다 (0035)
insert into fix (k, v)
select 'other_post', (select p.id from public.posts p where p.category = 'FREE' and p.crew_id is null
                        and p.id <> c.post_id order by p.id limit 1)::text
  from public.comments c where c.post_id = pg_temp.fx('post_open')::bigint order by c.id limit 1
on conflict (k) do update set v = excluded.v;
insert into fix (k, v)
select 'open_comment', min(id)::text from public.comments where post_id = pg_temp.fx('post_open')::bigint
on conflict (k) do update set v = excluded.v;
set role authenticated;
call pg_temp.login('33333333-3333-3333-3333-333333333333');
call pg_temp.must_fail(
  format($q$ insert into public.crew_members (crew_id, user_id, joined_at)
             values ('%s', '33333333-3333-3333-3333-333333333333', '2000-01-01') $q$, pg_temp.fx('crew')),
  '가입 시각을 직접 적어 방장 순번을 앞당길 수 없다');
call pg_temp.must_fail(
  format($q$ insert into public.comments (post_id, author_id, body, created_at)
             values (%s, '33333333-3333-3333-3333-333333333333', '옛날 댓글', '2000-01-01') $q$, pg_temp.fx('post_open')),
  '댓글은 표에 직접 쓸 수 없다(작성 시각 · 시간당 개수 제한을 건너뛰지 못하게)');
call pg_temp.must_fail(
  format($q$ insert into public.comments (post_id, parent_id, author_id, body)
             values (%s, %s, '33333333-3333-3333-3333-333333333333', '다른 글의 댓글에 답글') $q$,
         pg_temp.fx('other_post'), pg_temp.fx('open_comment')),
  '다른 글의 댓글에는 답글을 달 수 없다');
call pg_temp.must_fail(
  $q$ update public.posts set created_at = now() + interval '1 year' where author_id = auth.uid() $q$,
  '글쓴이도 표를 직접 고칠 수 없다(작성 시각 · 분류 · 모임 시각)');
reset role;

-- 가장 오래 달린 순위는 걸음 하나에 1초까지만 센다
insert into public.walk_sessions (user_id, started_at, ended_at, duration_sec, steps, verdict)
values ('e5e5e5e5-e5e5-e5e5-e5e5-e5e5e5e5e5e5', now() - interval '6 days', now() - interval '1 day', 432000, 0, 'CLEAN');
set role authenticated;
call pg_temp.login('e5e5e5e5-e5e5-e5e5-e5e5-e5e5e5e5e5e5');
do $$
begin
  perform pg_temp.ok(
    coalesce((select active_sec from public.leaderboard('LONGEST_TIME', 1000, 'WEEK') where is_me limit 1), 0) < 3600,
    '걸음 없는 며칠짜리 러닝으로 가장 오래 달린 순위를 차지할 수 없다');
end $$;
reset role;

-- ── 친구 초대 (0036) ──────────────────────────────────────────────
insert into auth.users (id, created_at) values
  ('1a1a1a1a-0000-0000-0000-000000000001', now()),                      -- 초대하는 사람(새 계정)
  ('1a1a1a1a-0000-0000-0000-000000000002', now()),                      -- 초대받는 사람(새 계정)
  ('1a1a1a1a-0000-0000-0000-000000000003', now() - interval '30 days')  -- 오래된 계정
on conflict do nothing;
-- 0085 — 친구 초대는 기본 꺼짐: 이 묶음은 켜고 본다(꺼짐 검사는 아래)
update public.economy_settings set value = 'true'::jsonb where key = 'invite_enabled';
set role authenticated;
call pg_temp.login('1a1a1a1a-0000-0000-0000-000000000001');
do $$
declare r record;
begin
  select * into r from public.invite_status();
  perform pg_temp.ok(r.code ~ '^STEP-[A-Z2-9]{6}$', '초대 코드는 서버가 만든다(STEP-XXXXXX)');
  perform pg_temp.ok(r.reward_sup = 100, '적립액은 배포된 설정값(0038: 100 SUP)');
  perform pg_temp.ok((select code from public.invite_status()) = r.code, '다시 불러도 같은 코드');
  insert into fix (k, v) values ('invite_code', r.code) on conflict (k) do update set v = excluded.v;
end $$;
call pg_temp.must_fail($q$ select * from public.invite_codes $q$, '초대 코드 표는 앱이 직접 읽지 못한다');
call pg_temp.must_fail($q$ insert into public.invite_redemptions (invitee, inviter)
  values ('1a1a1a1a-0000-0000-0000-000000000001', '1a1a1a1a-0000-0000-0000-000000000002') $q$,
  '초대 기록을 직접 쓸 수 없다');
call pg_temp.must_fail(format($q$ select public.invite_redeem('%s') $q$, pg_temp.fx('invite_code')),
  '내 초대 코드는 입력할 수 없다');
call pg_temp.login('1a1a1a1a-0000-0000-0000-000000000002');
do $$
begin
  perform pg_temp.ok(public.invite_redeem(lower(replace(pg_temp.fx('invite_code'), 'STEP-', ''))) is not null,
    '새 계정은 코드를 입력한다(소문자 · STEP- 없이도)');
  perform pg_temp.ok((select redeemed and not can_redeem from public.invite_status()), '입력한 뒤에는 다시 입력할 수 없다고 알린다');
end $$;
call pg_temp.must_fail(format($q$ select public.invite_redeem('%s') $q$, pg_temp.fx('invite_code')),
  '초대 코드는 한 번만 입력한다');
do $$
declare v_code text;
begin
  select code into v_code from public.invite_status();
  insert into fix (k, v) values ('invite_code_b', v_code) on conflict (k) do update set v = excluded.v;
end $$;
call pg_temp.login('1a1a1a1a-0000-0000-0000-000000000001');
call pg_temp.must_fail(format($q$ select public.invite_redeem('%s') $q$, pg_temp.fx('invite_code_b')),
  '서로 맞초대로 두 번 받을 수 없다');
call pg_temp.login('1a1a1a1a-0000-0000-0000-000000000003');
call pg_temp.must_fail(format($q$ select public.invite_redeem('%s') $q$, pg_temp.fx('invite_code')),
  '가입 7일이 지난 계정은 코드를 입력할 수 없다');
call pg_temp.must_fail($q$ select public.invite_redeem('STEP-ZZZZZZ') $q$, '없는 코드는 막는다');
reset role;

-- 적립액 0: 러닝을 마쳐도 적립하지 않고 확정도 적지 않는다
-- (0068 부터 초대 적립은 경로가 받쳐 준 걸음만 센다 — 아래 러닝은 모두 경로가 받쳐 준 러닝으로 넣는다)
update economy.invite_config set reward_sup = 0;
insert into public.walk_sessions (user_id, started_at, ended_at, duration_sec, steps, verdict, gps_backed, backed_steps)
values ('1a1a1a1a-0000-0000-0000-000000000002', now() - interval '3 hours', now() - interval '170 minutes', 600, 2000, 'CLEAN', true, 2000);
do $$
begin
  perform pg_temp.ok(not exists (select 1 from public.sup_ledger where kind = 'EARN_INVITE'), '적립액이 0이면 초대 적립이 없다');
  perform pg_temp.ok((select rewarded_at is null from public.invite_redemptions
    where invitee = '1a1a1a1a-0000-0000-0000-000000000002'), '적립액이 0이면 확정도 적지 않는다');
end $$;
update economy.invite_config set reward_sup = 5;
insert into public.walk_sessions (user_id, started_at, ended_at, duration_sec, steps, verdict, gps_backed, backed_steps)
values ('1a1a1a1a-0000-0000-0000-000000000002', now() - interval '160 minutes', now() - interval '150 minutes', 600, 5000, 'VOID', false, 0),
       ('1a1a1a1a-0000-0000-0000-000000000002', now() - interval '140 minutes', now() - interval '130 minutes', 600, 400, 'CLEAN', true, 400);
do $$
begin
  perform pg_temp.ok(not exists (select 1 from public.sup_ledger where kind = 'EARN_INVITE'),
    '무효 러닝 · 1,000걸음 미만 러닝으로는 초대 적립이 없다');
end $$;
insert into public.walk_sessions (user_id, started_at, ended_at, duration_sec, steps, verdict, gps_backed, backed_steps)
values ('1a1a1a1a-0000-0000-0000-000000000002', now() - interval '120 minutes', now() - interval '100 minutes', 1200, 2400, 'CLEAN', true, 2400),
       ('1a1a1a1a-0000-0000-0000-000000000002', now() - interval '90 minutes', now() - interval '70 minutes', 1200, 2400, 'CLEAN', true, 2400);
do $$
begin
  perform pg_temp.ok((select sum(amount) from public.sup_ledger where kind = 'EARN_INVITE'
    and user_id = '1a1a1a1a-0000-0000-0000-000000000002') = 5, '초대받은 사람은 첫 러닝에 한 번 받는다');
  perform pg_temp.ok((select sum(amount) from public.sup_ledger where kind = 'EARN_INVITE'
    and user_id = '1a1a1a1a-0000-0000-0000-000000000001') = 5, '초대한 사람도 한 번 받는다');
  perform pg_temp.ok((select rewarded_at is not null and reward_sup = 5 from public.invite_redemptions
    where invitee = '1a1a1a1a-0000-0000-0000-000000000002'), '적립하면 확정 시각을 적는다');
end $$;
set role authenticated;
call pg_temp.login('1a1a1a1a-0000-0000-0000-000000000001');
do $$
begin
  perform pg_temp.ok((select count(*) from public.invite_list() where rewarded_at is not null) = 1,
    '초대한 사람은 확정된 친구를 본다');
  perform pg_temp.ok((select invited = 1 and rewarded = 1 and reward_sup = 5 from public.invite_status()),
    '초대 현황 숫자');
end $$;
reset role;
-- 0039: 이미 적힌 적립(같은 ref)은 건너뛰고 빠진 쪽만 적어 확정한다 — 매번 실패하며 멈추지 않는다
insert into public.invite_redemptions (invitee, inviter)
values ('1a1a1a1a-0000-0000-0000-000000000003', '1a1a1a1a-0000-0000-0000-000000000001');
insert into public.sup_ledger (user_id, kind, amount, description, ref)
values ('1a1a1a1a-0000-0000-0000-000000000003', 'EARN_INVITE', 5, '이미 있는 줄', 'invite:joined');
insert into public.walk_sessions (user_id, started_at, ended_at, duration_sec, steps, verdict, gps_backed, backed_steps)
values ('1a1a1a1a-0000-0000-0000-000000000003', now() - interval '60 minutes', now() - interval '40 minutes', 1200, 2400, 'CLEAN', true, 2400);
do $$
begin
  perform pg_temp.ok((select count(*) from public.sup_ledger
    where user_id = '1a1a1a1a-0000-0000-0000-000000000003' and kind = 'EARN_INVITE') = 1, '이미 받은 초대받은 사람은 다시 받지 않는다');
  perform pg_temp.ok((select count(*) from public.sup_ledger
    where user_id = '1a1a1a1a-0000-0000-0000-000000000001' and ref = 'invite:1a1a1a1a-0000-0000-0000-000000000003') = 1,
    '빠진 초대한 사람 적립은 적는다');
  perform pg_temp.ok((select rewarded_at is not null from public.invite_redemptions
    where invitee = '1a1a1a1a-0000-0000-0000-000000000003'), '맞춘 뒤 확정한다');
end $$;

-- 0039: 그 밖의 까닭으로 적립이 실패해도 러닝은 저장된다 — 확정은 적지 않고 다음 러닝에서 다시 시도
insert into auth.users (id, created_at) values ('1a1a1a1a-0000-0000-0000-000000000004', now()) on conflict do nothing;
insert into public.invite_redemptions (invitee, inviter)
values ('1a1a1a1a-0000-0000-0000-000000000004', '1a1a1a1a-0000-0000-0000-000000000001');
alter table public.sup_ledger add constraint tmp_block_invite check (kind <> 'EARN_INVITE') not valid;
insert into public.walk_sessions (user_id, started_at, ended_at, duration_sec, steps, verdict, gps_backed, backed_steps)
values ('1a1a1a1a-0000-0000-0000-000000000004', now() - interval '30 minutes', now() - interval '10 minutes', 1200, 2400, 'CLEAN', true, 2400);
alter table public.sup_ledger drop constraint tmp_block_invite;
do $$
begin
  perform pg_temp.ok((select count(*) from public.walk_sessions
    where user_id = '1a1a1a1a-0000-0000-0000-000000000004') = 1, '적립이 실패해도 러닝은 저장된다');
  perform pg_temp.ok((select rewarded_at is null from public.invite_redemptions
    where invitee = '1a1a1a1a-0000-0000-0000-000000000004'), '적립이 실패하면 확정을 적지 않는다');
  perform pg_temp.ok(not exists (select 1 from public.sup_ledger
    where ref = 'invite:1a1a1a1a-0000-0000-0000-000000000004'), '실패하면 두 사람 적립 모두 되돌린다');
end $$;
insert into public.walk_sessions (user_id, started_at, ended_at, duration_sec, steps, verdict, gps_backed, backed_steps)
values ('1a1a1a1a-0000-0000-0000-000000000004', now() - interval '8 minutes', now() - interval '1 minutes', 600, 1500, 'CLEAN', true, 1500);
do $$
begin
  perform pg_temp.ok((select rewarded_at is not null from public.invite_redemptions
    where invitee = '1a1a1a1a-0000-0000-0000-000000000004'), '다음 러닝에서 다시 시도해 확정한다');
end $$;

update economy.invite_config set reward_sup = 100;

-- ════════════════════════════════════════════════════════════════════
--  0041: 동네 이야기 — 장소가 있는 일반 글 · 같은 글 번호로 고치기
-- ════════════════════════════════════════════════════════════════════
set role authenticated;
call pg_temp.login('11111111-1111-1111-1111-111111111111');
do $$
declare v_post bigint; r record;
begin
  v_post := public.story_create('퇴근하고 2km 뛰었어요.', E'\n짧게 달렸는데도 기분이 좋아지네요.',
                                '여의도공원', '서울 영등포구 여의공원로', 37.5260, 126.9245);
  insert into fix (k, v) values ('story', v_post::text);
  select * into r from public.post_feed where id = v_post;
  perform pg_temp.ok(r.category = 'FREE' and r.crew_id is null and r.mine, '장소 글은 전체 게시판의 내 자유 글이다');
  perform pg_temp.ok(r.place = '여의도공원' and r.place_address = '서울 영등포구 여의공원로'
                     and r.lat = 37.5260 and r.lng = 126.9245, '장소 이름 · 주소 · 좌표가 남는다');
  perform pg_temp.ok(r.body = E'\n짧게 달렸는데도 기분이 좋아지네요.', '본문 앞 줄바꿈을 지우지 않는다(첫 줄과 다시 이을 때)');
  perform pg_temp.ok(r.distance_km = 0 and r.meet_at is null and r.capacity = 0, '장소 글은 번개 칸을 쓰지 않는다');
end $$;
call pg_temp.must_fail($q$ select public.story_create('  ', '', '여의도공원', '', 37.5, 126.9) $q$, '빈 글은 올라가지 않는다');
call pg_temp.must_fail($q$ select public.story_create('글', '', '', '', 37.5, 126.9) $q$, '장소 없이는 올라가지 않는다');
call pg_temp.must_fail($q$ select public.story_create('글', '', '여의도공원', '', null, null) $q$, '좌표 없는 장소는 받지 않는다');
call pg_temp.must_fail($q$ select public.story_create('글', '', '여의도공원', '', 123.0, 126.9) $q$, '범위를 벗어난 좌표는 받지 않는다');
call pg_temp.must_fail(format($q$ select public.story_create('%s', '', '여의도공원', '', 37.5, 126.9) $q$, repeat('가', 121)),
  '첫 줄(제목)은 120자까지');
do $$
declare v_post bigint;
begin
  -- 예전 앱의 자유 글은 지금처럼 장소를 버린다(번개 규칙 그대로)
  v_post := public.post_create('FREE', null, '예전 글', '', '여의도', 0, null, 0, 37.5, 126.9);
  perform pg_temp.ok((select lat is null and place = '' from public.post_feed where id = v_post), 'post_create 는 바뀌지 않았다');
end $$;

-- 다른 사람이 좋아요 · 댓글을 남긴 뒤 글쓴이가 고친다
call pg_temp.login('22222222-2222-2222-2222-222222222222');
do $$
begin
  perform public.post_toggle_like(pg_temp.fx('story')::bigint);
  perform public.comment_create(pg_temp.fx('story')::bigint, 0, '첫 완주 축하해요!');
end $$;
call pg_temp.must_fail(format($q$ select public.story_update(%s, '남의 글', '', '여의나루', '', 37.52, 126.93) $q$, pg_temp.fx('story')),
  '남의 글은 고칠 수 없다');
call pg_temp.login('11111111-1111-1111-1111-111111111111');
do $$
declare r record;
begin
  perform public.story_update(pg_temp.fx('story')::bigint, '퇴근하고 3km 뛰었어요.', E'\n조금 더 달렸어요.',
                              '여의나루', '여의나루역 2번 출구 주변', 37.5271, 126.9326);
  select * into r from public.post_feed where id = pg_temp.fx('story')::bigint;
  perform pg_temp.ok(r.title = '퇴근하고 3km 뛰었어요.' and r.place = '여의나루' and r.lng = 126.9326,
    '고치면 같은 글 번호에 내용 · 장소가 바뀐다');
  perform pg_temp.ok(r.likes = 1 and r.comment_count = 1, '고쳐도 좋아요 · 댓글이 그대로다');
  perform pg_temp.ok((select count(*) from public.posts where title like '퇴근하고%') = 1, '고치기는 새 글을 만들지 않는다');
end $$;
call pg_temp.must_fail(format($q$ select public.story_update(%s, '번개', '', '여의도', '', 37.5, 126.9) $q$, pg_temp.fx('post_flash')),
  '번개 글은 이 길로 고치지 않는다');
reset role;
do $$
begin
  perform pg_temp.ok(not has_function_privilege('anon',
    'public.story_create(text, text, text, text, double precision, double precision, bigint, uuid)', 'execute'), '로그인 전에는 장소 글을 쓸 수 없다');
  perform pg_temp.ok(not has_function_privilege('authenticated',
    'public.story_check(text, text, text, text, double precision, double precision)', 'execute'), '검사 함수는 앱에 열지 않는다');
end $$;

-- ══════════════════════════════════════════════════════════════════
-- 0042 신발 뽑기 무료 — 매일 무료 · 러닝으로 받는 상급 · 상급 뽑기
-- ══════════════════════════════════════════════════════════════════
reset role;
select set_config('request.jwt.claims', '', false);
insert into auth.users (id, email, raw_user_meta_data) values
  ('f9f9f9f9-f9f9-f9f9-f9f9-f9f9f9f9f9f9', 'draw@test', '{"full_name":"Draw Nine"}');
set role authenticated;
call pg_temp.login('f9f9f9f9-f9f9-f9f9-f9f9-f9f9f9f9f9f9');
do $$
declare r record; i int; v_id bigint;
begin
  perform public.economy_bootstrap();
  select * into r from public.draw_status();
  perform pg_temp.ok(r.daily_left = 3 and r.signup_left = 10, '새 계정: 오늘 무료 3회 + 가입 선물 10회');
  perform pg_temp.ok(not r.wallet_linked and r.gift_on_link = 10 and r.gift_left = 0 and r.run_left = 0,
    '지갑 전: 연결하면 상급 10회, 지금 상급은 0');
  perform pg_temp.ok(r.run_step_m = 1000 and r.run_daily_cap = 10, '러닝 1km 마다 상급 1회, 하루 10회까지');
  for i in 1..2 loop
    v_id := public.draw_free();
  end loop;
  select * into r from public.draw_status();
  perform pg_temp.ok(r.daily_left = 1 and r.signup_left = 10, '두 번 뽑으면 오늘 몫이 1회 남는다');
end $$;
call pg_temp.must_fail($q$ select public.premium_draw() $q$, '지갑을 연결하기 전에는 상급 뽑기를 못 한다');

-- 다음 날: 안 쓴 오늘 몫은 넘어가지 않고 3회가 새로 생긴다
reset role;
update public.draw_daily set day = day - 1 where user_id = 'f9f9f9f9-f9f9-f9f9-f9f9-f9f9f9f9f9f9';
set role authenticated;
call pg_temp.login('f9f9f9f9-f9f9-f9f9-f9f9-f9f9f9f9f9f9');
do $$
declare r record;
begin
  select * into r from public.draw_status();
  perform pg_temp.ok(r.daily_left = 3 and r.signup_left = 10, '다음 날에는 무료 3회가 새로 생긴다(넘어가지 않는다)');
end $$;

-- 지갑 연결 전의 러닝은 상급 뽑기를 주지 않는다
reset role;
insert into public.walk_sessions (user_id, started_at, ended_at, duration_sec, steps, distance_meters, verdict, gps_credit_m)
values ('f9f9f9f9-f9f9-f9f9-f9f9-f9f9f9f9f9f9', now() - interval '2 hours', now() - interval '1 hour', 3600, 4000, 3000, 'CLEAN', 3000);
do $$ begin
  perform pg_temp.ok(not exists (select 1 from public.draw_grants
                                  where user_id = 'f9f9f9f9-f9f9-f9f9-f9f9-f9f9f9f9f9f9' and kind = 'GIFT'),
    '지갑이 없으면 러닝으로 상급 뽑기를 받지 않는다');
end $$;

-- 지갑 연결 — 첫 연결 선물 상급 10회(선물 GIFT · Genesis 없음, 0137)
set role authenticated;
call pg_temp.login('f9f9f9f9-f9f9-f9f9-f9f9-f9f9f9f9f9f9');
select set_config('request.jwt.claims', json_build_object('aal', 'aal2', 'amr', json_build_array(
  json_build_object('method', 'totp', 'timestamp', extract(epoch from now())::bigint)))::text, false);
do $$
declare v_msg text;
begin
  v_msg := public.wallet_link_challenge();
  insert into fix (k, v) values ('nonce_draw', substring(v_msg from '확인 번호: ([0-9a-f]+)'));
end $$;
reset role;
set role stepup_attester;
select set_config('request.jwt.claims',
  (coalesce(nullif(current_setting('request.jwt.claims', true), ''), '{}')::jsonb || '{"role":"stepup_attester"}')::text, false);
do $$ begin
  perform pg_temp.ok(public.attester_wallet_link('f9f9f9f9-f9f9-f9f9-f9f9-f9f9f9f9f9f9',
    '0x9999999999999999999999999999999999999999', pg_temp.fx('nonce_draw')), '처음 연결한 지갑');
end $$;
reset role;

-- 연결하기 전에 시작한 러닝은 소급하지 않는다
insert into public.walk_sessions (user_id, started_at, ended_at, duration_sec, steps, distance_meters, verdict, gps_credit_m)
values ('f9f9f9f9-f9f9-f9f9-f9f9-f9f9f9f9f9f9', now() - interval '50 minutes', now() - interval '10 minutes', 2400, 3000, 2500, 'CLEAN', 2500);
do $$ begin
  perform pg_temp.ok((select granted from public.draw_grants
                       where user_id = 'f9f9f9f9-f9f9-f9f9-f9f9-f9f9f9f9f9f9' and kind = 'GIFT') = 10
                     and not exists (select 1 from public.draw_grants
                                      where user_id = 'f9f9f9f9-f9f9-f9f9-f9f9-f9f9f9f9f9f9' and kind in ('BONUS', 'RUN')),
    '지갑을 연결하기 전에 시작한 러닝은 세지 않는다(첫 연결 선물 10 만 — GIFT, 0137)');
end $$;

-- 연결 뒤 러닝: 2.5km → 상급 2회, 0.5km 는 다음으로. 무효 · 경로 없는 러닝은 세지 않는다
update public.wallet_links set linked_at = now() - interval '1 day'
 where user_id = 'f9f9f9f9-f9f9-f9f9-f9f9-f9f9f9f9f9f9';
insert into public.walk_sessions (user_id, started_at, ended_at, duration_sec, steps, distance_meters, verdict, gps_credit_m)
values ('f9f9f9f9-f9f9-f9f9-f9f9-f9f9f9f9f9f9', now() - interval '20 hours', now() - interval '19 hours', 3600, 4000, 2500, 'CLEAN', 2500),
       ('f9f9f9f9-f9f9-f9f9-f9f9-f9f9f9f9f9f9', now() - interval '18 hours', now() - interval '17 hours', 3600, 4000, 5000, 'VOID', 5000),
       ('f9f9f9f9-f9f9-f9f9-f9f9-f9f9f9f9f9f9', now() - interval '16 hours', now() - interval '15 hours', 3600, 4000, 5000, 'CLEAN', 0);
do $$ begin
  perform pg_temp.ok((select granted from public.draw_grants
                       where user_id = 'f9f9f9f9-f9f9-f9f9-f9f9-f9f9f9f9f9f9' and kind = 'GIFT') = 12,
    '연결 뒤 2.5km → 상급 2회(무효 · 경로 없는 러닝은 세지 않는다)');
  perform pg_temp.ok((select meters from public.premium_run_progress
                       where user_id = 'f9f9f9f9-f9f9-f9f9-f9f9-f9f9f9f9f9f9') = 500, '남은 0.5km 는 다음 러닝으로 이어진다');
end $$;
-- 0.7km 더 → 0.5 + 0.7 = 1.2km → 1회, 0.2km 남음
insert into public.walk_sessions (user_id, started_at, ended_at, duration_sec, steps, distance_meters, verdict, gps_credit_m)
values ('f9f9f9f9-f9f9-f9f9-f9f9-f9f9f9f9f9f9', now() - interval '14 hours', now() - interval '13 hours', 900, 1000, 700, 'CLEAN', 700);
do $$ begin
  perform pg_temp.ok((select granted from public.draw_grants
                       where user_id = 'f9f9f9f9-f9f9-f9f9-f9f9-f9f9f9f9f9f9' and kind = 'GIFT') = 13
                     and abs((select meters from public.premium_run_progress
                               where user_id = 'f9f9f9f9-f9f9-f9f9-f9f9-f9f9f9f9f9f9') - 200) < 0.001,
    '러닝마다 나머지를 모아 1km 가 되면 1회');
end $$;
-- 하루 한도: 한도를 4회로 낮추고 20km → 오늘 1회만 더(모두 4회), 넘은 km 는 버리고 나머지만 남는다
update public.economy_settings set value = '4' where key = 'premium_run_daily_cap';
insert into public.walk_sessions (user_id, started_at, ended_at, duration_sec, steps, distance_meters, verdict, gps_credit_m)
values ('f9f9f9f9-f9f9-f9f9-f9f9-f9f9f9f9f9f9', now() - interval '12 hours', now() - interval '9 hours', 10800, 30000, 20300, 'CLEAN', 20300);
do $$ begin
  perform pg_temp.ok((select granted from public.draw_grants
                       where user_id = 'f9f9f9f9-f9f9-f9f9-f9f9-f9f9f9f9f9f9' and kind = 'GIFT') = 14,
    '하루 한도까지만 준다');
  perform pg_temp.ok(abs((select meters from public.premium_run_progress
                           where user_id = 'f9f9f9f9-f9f9-f9f9-f9f9-f9f9f9f9f9f9') - 500) < 0.001,
    '한도를 넘은 km 는 버리고 1km 에 못 미친 나머지만 남는다');
end $$;
update public.economy_settings set value = '10' where key = 'premium_run_daily_cap';

-- 상급 뽑기: 지갑 첫 연결 · 러닝으로 받은 것 모두 선물(GIFT) 14회(0137). 모두 레어 이상 · Genesis 없음
set role authenticated;
call pg_temp.login('f9f9f9f9-f9f9-f9f9-f9f9-f9f9f9f9f9f9');
do $$
declare r record; v_first bigint; v_id bigint; i int;
begin
  select * into r from public.draw_status_v2();
  perform pg_temp.ok(r.wallet_linked and r.gift_on_link = 0 and r.gift_left = 0 and r.genesis_left = 0 and r.run_left = 0
                     and r.reward_left = 14 and r.run_today = 4 and abs(r.run_progress_m - 500) < 0.001,
    format('상급: 선물 %s · 예전 줄 %s/%s · 오늘 러닝으로 %s · 모은 거리 %sm', r.reward_left, r.gift_left, r.run_left, r.run_today, r.run_progress_m));
  v_first := public.premium_draw();
  perform pg_temp.ok((select origin = 'BONUS_DRAW' and genesis_no is null and rarity <> 'COMMON'
                        from public.my_sneakers() where id = v_first),
    '첫 상급 뽑기도 상급 표 그대로(Genesis 없음, 0137)이고 결과 신발 번호를 돌려준다');
  -- 0044: 지갑 발행 예약(BONUS_MINT) 대신 금고 발행(v3) — 신발은 앱에 남아 바로 신는다
  perform pg_temp.ok((select count(*) from public.chain_ops where sneaker_id = v_first) = 0
                     and (select chain_state = 'APP' from public.my_sneakers() where id = v_first),
    '상급 뽑기 신발은 지갑 발행 예약 없이 앱에 남는다');
  perform pg_temp.ok((select count(*) from public.my_chain_activity() where sneaker_id = v_first and kind = 'VAULT_MINT') = 1,
    '상급 뽑기 신발은 금고 발행 일이 하나 줄 선다');
  for i in 2..10 loop
    v_id := public.premium_draw();
  end loop;
  select * into r from public.draw_status_v2();
  perform pg_temp.ok(r.reward_left = 4, '10회를 쓰면 선물이 4회 남는다');
  for i in 1..4 loop
    v_id := public.premium_draw();
  end loop;
  select * into r from public.draw_status_v2();
  perform pg_temp.ok(r.reward_left = 0 and r.gift_left = 0 and r.run_left = 0, '남은 선물을 다 쓴다');
  perform pg_temp.ok((select count(*) from public.my_sneakers() where origin = 'BONUS_DRAW') = 14
                     and not exists (select 1 from public.my_sneakers() where origin = 'BONUS_DRAW' and rarity = 'COMMON'),
    '상급 뽑기 14켤레는 모두 레어 이상');
  perform pg_temp.ok(not exists (select 1 from public.my_sneakers() where origin = 'BONUS_DRAW' and faction <> 'NONE'),
    '상급 뽑기 신발에 속성이 없다(0066)');
  perform pg_temp.ok((select count(*) from public.my_sneakers() where origin = 'BONUS_DRAW' and genesis_no is not null) = 0,
    'Genesis 는 없다(0137)');
end $$;
call pg_temp.must_fail($q$ select public.premium_draw() $q$, '상급 뽑기가 남아 있지 않으면 거절');
reset role;
do $$ begin
  perform pg_temp.ok(not has_function_privilege('anon', 'public.premium_draw()', 'execute')
                     and not has_function_privilege('anon', 'public.draw_status()', 'execute'),
    '로그인 전에는 상급 뽑기 · 뽑기 현황을 부를 수 없다');
  perform pg_temp.ok(not has_table_privilege('authenticated', 'public.draw_daily', 'update')
                     and not has_table_privilege('authenticated', 'public.premium_run_progress', 'update'),
    '매일 무료 · 러닝 거리 표는 앱이 고칠 수 없다');
end $$;

\echo ''
\echo '── 앱 공지(0043) ─────────────────────────────────────────────────'
reset role;
insert into public.announcements (title, body, action, visible, published_at) values
  ('{"ko": "보이는 공지", "en": "Visible notice"}', '{"ko": "본문"}', 'DRAW', true, now() - interval '1 hour'),
  ('{"ko": "내린 공지"}', '{"ko": "본문"}', null, false, now() - interval '2 hours'),
  ('{"ko": "예약한 공지"}', '{"ko": "본문"}', null, true, now() + interval '1 day');
call pg_temp.must_fail($q$ insert into public.announcements (title) values ('{}') $q$, '제목 없는 공지는 넣을 수 없다');
call pg_temp.must_fail($q$ insert into public.announcements (title, action) values ('{"ko": "x"}', 'OPEN_URL') $q$,
  '정해 둔 앱 안 화면 말고는 버튼을 달 수 없다');
set role anon;
do $$ begin
  perform pg_temp.ok((select count(*) from public.announcements) = 1
                     and (select title->>'ko' from public.announcements) = '보이는 공지',
    '로그인 전에도 공개 · 게시된 공지만 읽힌다 — 내린 글 · 게시 전 글은 안 보인다');
end $$;
call pg_temp.must_fail($q$ insert into public.announcements (title, visible) values ('{"ko": "가짜"}', true) $q$,
  '앱(anon)은 공지를 쓸 수 없다');
reset role;
set role authenticated;
call pg_temp.login('f9f9f9f9-f9f9-f9f9-f9f9-f9f9f9f9f9f9');
do $$ begin
  perform pg_temp.ok((select count(*) from public.announcements) = 1, '로그인해도 같은 공지만 보인다');
  perform pg_temp.ok((select count(*) from public.announcements
                       where id = (select id from public.announcements where title->>'ko' = '보이는 공지')) = 1,
    '하나만 물으면 그 공지가 온다');
end $$;
call pg_temp.must_fail($q$ update public.announcements set visible = true $q$, '앱(authenticated)은 공지를 고칠 수 없다');
reset role;
update public.announcements set visible = false where title->>'ko' = '보이는 공지';
set role anon;
do $$ begin
  perform pg_temp.ok((select count(*) from public.announcements) = 0, '내리면 바로 목록에서 빠진다');
end $$;
reset role;
delete from public.announcements;

\echo ''
\echo '── 온체인 활동(0044) — 러닝 증명 · 배지 · 코스 완주 · 금고 발행 · 스탯 갱신 ──────────'
-- 0078 의 무작위 늦추기는 검사에서 끈다(바로 가져가 본다) — 늦추기 자체는 0078 검사가 본다
update public.economy_settings set value = '0' where key in ('chain_jitter_min_min', 'chain_jitter_max_min');
reset role;
select set_config('request.jwt.claims', '', false);
insert into auth.users (id, email, raw_user_meta_data) values
  ('c4c4c4c4-c4c4-c4c4-c4c4-c4c4c4c4c4c4', 'chain4@test', '{"full_name":"Chain Four"}'),
  ('c5c5c5c5-c5c5-c5c5-c5c5-c5c5c5c5c5c5', 'chain5@test', '{"full_name":"Chain Five"}');

-- 러닝 한 번 — p_day 는 오늘(한국)에서 며칠 앞인가. 경로로 잰 거리 = 인정 거리 = p_m
create or replace function pg_temp.run(p_user uuid, p_day int, p_m double precision,
  p_verdict text default 'CLEAN', p_backed int default 5000, p_mock boolean default false)
returns bigint language plpgsql as $$
declare
  v_at timestamptz := ((economy.game_day(now()) + p_day) + time '12:00') at time zone 'Asia/Seoul';
  v_id bigint;
begin
  -- (사람, 시작 시각)은 겹칠 수 없다 — 러닝마다 1분씩 뒤로
  v_at := v_at + make_interval(mins => (select count(*) from public.walk_sessions where user_id = p_user)::int);
  insert into public.walk_sessions (user_id, started_at, ended_at, duration_sec, steps, distance_meters, verdict,
                                    gps_distance_m, gps_credit_m, gps_backed, backed_steps, mock_location)
  values (p_user, v_at, v_at + interval '30 minutes', 1800, 6000, p_m, p_verdict,
          p_m, p_m, p_m >= 300, p_backed, p_mock)
  returning id into v_id;
  return v_id;
end $$;

create or replace function pg_temp.jobs(p_user uuid, p_kind text) returns bigint
language sql as $$ select count(*) from public.chain_jobs where user_id = p_user and kind = p_kind $$;

do $$
declare v_run bigint;
begin
  v_run := pg_temp.run('c4c4c4c4-c4c4-c4c4-c4c4-c4c4c4c4c4c4', -1, 5000);
  insert into fix (k, v) values ('c4_run', v_run::text);
  perform pg_temp.ok((select args = jsonb_build_object('day', economy.day_number(economy.game_day(now()) - 1),
                                                       'distance_m', 5000, 'duration_sec', 1800)
                        and status = 'QUEUED' and session_id = v_run
                        from public.chain_jobs where kind = 'RUN_PROOF' and ref = 'run:' || v_run),
    '경로로 확인한 5km 러닝 → 러닝 증명 한 줄(날짜 · 거리 · 시간)');
  perform pg_temp.ok(pg_temp.jobs('c4c4c4c4-c4c4-c4c4-c4c4-c4c4c4c4c4c4', 'BADGE') = 1
                     and exists (select 1 from public.chain_jobs where ref = 'badge:c4c4c4c4-c4c4-c4c4-c4c4-c4c4c4c4c4c4:FIRST_RUN:1'),
    '첫 러닝 배지');

  perform pg_temp.run('c4c4c4c4-c4c4-c4c4-c4c4-c4c4c4c4c4c4', -1, 5000, 'VOID');
  perform pg_temp.run('c4c4c4c4-c4c4-c4c4-c4c4-c4c4c4c4c4c4', -1, 5000, 'CLEAN', 5000, true);
  perform pg_temp.run('c4c4c4c4-c4c4-c4c4-c4c4-c4c4c4c4c4c4', -1, 150);
  perform pg_temp.run('c4c4c4c4-c4c4-c4c4-c4c4-c4c4c4c4c4c4', -1, 5000, 'FLAGGED', 0);
  perform pg_temp.ok(pg_temp.jobs('c4c4c4c4-c4c4-c4c4-c4c4-c4c4c4c4c4c4', 'RUN_PROOF') = 1,
    '무효 · 가짜 위치 · 200m 미만 · 적립 보류 러닝은 증명하지 않는다');

  perform pg_temp.run('c4c4c4c4-c4c4-c4c4-c4c4-c4c4c4c4c4c4', -1, 6000, 'FLAGGED');
  perform pg_temp.ok(pg_temp.jobs('c4c4c4c4-c4c4-c4c4-c4c4-c4c4c4c4c4c4', 'RUN_PROOF') = 2,
    '하루 상한에 걸린(FLAGGED) 러닝도 경로 거리는 진짜라 증명한다');
end $$;

update public.economy_settings set value = '2' where key = 'run_proof_user_daily';
do $$ begin
  perform pg_temp.run('c4c4c4c4-c4c4-c4c4-c4c4-c4c4c4c4c4c4', -1, 7000);
  perform pg_temp.ok(pg_temp.jobs('c4c4c4c4-c4c4-c4c4-c4c4-c4c4c4c4c4c4', 'RUN_PROOF') = 2,
    '한 사람의 하루 러닝 증명 상한');
  -- 상한에 걸린 러닝도 누적 거리에는 들어간다: 5 + 6 + 7 = 18km
  perform pg_temp.ok((select total_m from public.chain_badge_progress
                       where user_id = 'c4c4c4c4-c4c4-c4c4-c4c4-c4c4c4c4c4c4') = 18000
                     and exists (select 1 from public.chain_jobs
                                  where ref = 'badge:c4c4c4c4-c4c4-c4c4-c4c4-c4c4c4c4c4c4:DISTANCE_KM:10')
                     and not exists (select 1 from public.chain_jobs
                                      where ref = 'badge:c4c4c4c4-c4c4-c4c4-c4c4-c4c4c4c4c4c4:DISTANCE_KM:50'),
    '누적 18km → 10km 배지(50km 는 아직)');
end $$;
update public.economy_settings set value = '10' where key = 'run_proof_user_daily';

-- 처음 세는 사람은 지난 러닝으로 채운다 — 줄 세우기를 꺼 둔 동안 달린 사흘
update public.economy_settings set value = 'false' where key = 'chain_jobs_enabled';
do $$ begin
  perform pg_temp.run('c5c5c5c5-c5c5-c5c5-c5c5-c5c5c5c5c5c5', -4, 4000);
  perform pg_temp.run('c5c5c5c5-c5c5-c5c5-c5c5-c5c5c5c5c5c5', -3, 4000);
  perform pg_temp.run('c5c5c5c5-c5c5-c5c5-c5c5-c5c5c5c5c5c5', -2, 4000);
  perform pg_temp.ok(not exists (select 1 from public.chain_jobs where user_id = 'c5c5c5c5-c5c5-c5c5-c5c5-c5c5c5c5c5c5'),
    '꺼 두면 줄 세우지 않는다');
end $$;
update public.economy_settings set value = 'true' where key = 'chain_jobs_enabled';
do $$
declare r public.chain_badge_progress;
begin
  perform pg_temp.run('c5c5c5c5-c5c5-c5c5-c5c5-c5c5c5c5c5c5', -1, 4000);
  select * into r from public.chain_badge_progress where user_id = 'c5c5c5c5-c5c5-c5c5-c5c5-c5c5c5c5c5c5';
  perform pg_temp.ok(r.runs = 4 and r.total_m = 16000 and r.streak = 4 and r.last_day = economy.game_day(now()) - 1,
    format('지난 러닝으로 채운다 — %s회 · %sm · 연속 %s일', r.runs, r.total_m, r.streak));
  perform pg_temp.ok(pg_temp.jobs('c5c5c5c5-c5c5-c5c5-c5c5-c5c5c5c5c5c5', 'RUN_PROOF') = 1,
    '지난 러닝은 증명하지 않는다(이번 러닝만)');
  perform pg_temp.ok((select array_agg(args ->> 'badge' || ':' || (args ->> 'value') order by args ->> 'badge', (args ->> 'value')::int)
                        from public.chain_jobs where user_id = 'c5c5c5c5-c5c5-c5c5-c5c5-c5c5c5c5c5c5' and kind = 'BADGE')
                     = array['DISTANCE_KM:10', 'FIRST_RUN:1', 'STREAK_DAYS:3'],
    '첫 러닝 · 10km · 3일 연속 배지');
  -- 같은 날 한 번 더 · 예전 날짜를 늦게 올린 것 — 연속 날은 그대로, 배지는 두 번 생기지 않는다
  perform pg_temp.run('c5c5c5c5-c5c5-c5c5-c5c5-c5c5c5c5c5c5', -1, 4000);
  perform pg_temp.run('c5c5c5c5-c5c5-c5c5-c5c5-c5c5c5c5c5c5', -9, 4000);
  select * into r from public.chain_badge_progress where user_id = 'c5c5c5c5-c5c5-c5c5-c5c5-c5c5c5c5c5c5';
  perform pg_temp.ok(r.streak = 4 and r.runs = 6 and r.total_m = 24000, '같은 날 · 늦게 올린 예전 러닝은 연속 날을 바꾸지 않는다');
  perform pg_temp.ok(pg_temp.jobs('c5c5c5c5-c5c5-c5c5-c5c5-c5c5c5c5c5c5', 'BADGE') = 3, '배지는 한 번씩');
end $$;

-- 체인 기록이 실패해도 러닝은 저장된다 — 설정이 깨져 배지 계산이 오류를 내도 경고만
update public.economy_settings set value = '"broken"' where key = 'badge_distance_km';
do $$
declare v_run bigint;
begin
  v_run := pg_temp.run('c5c5c5c5-c5c5-c5c5-c5c5-c5c5c5c5c5c5', -1, 3000);
  perform pg_temp.ok(exists (select 1 from public.walk_sessions where id = v_run),
    '체인 기록 쪽 오류는 러닝 저장을 막지 않는다');
  perform pg_temp.ok(not exists (select 1 from public.chain_jobs where ref = 'run:' || v_run),
    '(그 러닝의 체인 기록은 함께 되돌아간다 — 반쯤 적힌 기록이 남지 않는다)');
end $$;
update public.economy_settings set value = '[10, 50, 100, 300, 500, 1000]' where key = 'badge_distance_km';

-- 코스 완주 — 서버가 확인한 완주만(course_runs), 1km 이상 코스만
do $$
declare v_long bigint; v_short bigint;
begin
  insert into public.courses (owner_id, name, distance_km, track, shared)
  values ('c4c4c4c4-c4c4-c4c4-c4c4-c4c4c4c4c4c4', '한강 2km', 2.0, '37.5,126.9;37.51,126.91', true) returning id into v_long;
  insert into public.courses (owner_id, name, distance_km, track, shared)
  values ('c4c4c4c4-c4c4-c4c4-c4c4-c4c4c4c4c4c4', '짧은 길', 0.15, '37.5,126.9;37.501,126.901', true) returning id into v_short;
  insert into public.course_runs (course_id, user_id, session_id, duration_sec)
  values (v_long, 'c4c4c4c4-c4c4-c4c4-c4c4-c4c4c4c4c4c4', pg_temp.fx('c4_run')::bigint, 700),
         (v_short, 'c4c4c4c4-c4c4-c4c4-c4c4-c4c4c4c4c4c4', pg_temp.fx('c4_run')::bigint, 200);
  insert into fix (k, v) values ('course_long', v_long::text);
  perform pg_temp.ok(pg_temp.jobs('c4c4c4c4-c4c4-c4c4-c4c4-c4c4c4c4c4c4', 'COURSE_RUN') = 1
                     and (select (args ->> 'distance_m')::int = 2000 and (args ->> 'duration_sec')::int = 700
                            from public.chain_jobs where kind = 'COURSE_RUN'
                             and user_id = 'c4c4c4c4-c4c4-c4c4-c4c4-c4c4c4c4c4c4'),
    '2km 코스 완주 → 코스 완주 증명(0.15km 코스는 올리지 않는다 — 기준 200m)');
end $$;

-- 앱은 줄을 읽지도 쓰지도 못하고, 어테스터 함수 · 가명 함수를 부르지 못한다
set role authenticated;
call pg_temp.login('c4c4c4c4-c4c4-c4c4-c4c4-c4c4c4c4c4c4');
call pg_temp.must_fail($q$ select * from public.chain_jobs $q$, '앱은 체인 일 줄을 직접 읽지 못한다');
call pg_temp.must_fail($q$ select * from public.attester_jobs_claim(array['RUN_PROOF'], 5) $q$, '어테스터가 아니면 가져가지 못한다');
call pg_temp.must_fail($q$ select economy.pseudonym('runner', 'x') $q$, '가명 함수는 앱이 부르지 못한다');
call pg_temp.must_fail($q$ select * from economy.chain_secrets $q$, 'salt 는 앱이 읽지 못한다');
call pg_temp.must_fail($q$ select * from public.admin_chain_jobs_stats() $q$, '관리자가 아니면 통계를 못 본다');
do $$
declare r record;
begin
  select count(*) filter (where status = 'PENDING') as pending, count(*) filter (where tx_hash is not null) as tx,
         count(*) as n
    into r from public.my_chain_activity() where kind in ('RUN_PROOF', 'COURSE_RUN', 'BADGE');
  -- (0078 의 러닝 정산 · 신발 주행 기록도 같은 목록에 함께 보인다 — 여기서는 0044 기록만 센다)
  perform pg_temp.ok(r.n = 5 and r.pending = 5 and r.tx = 0,
    format('내 체인 기록 — 확정 전에는 대기(%s건), 거래 번호 없음', r.n));
end $$;
reset role;

-- 어테스터: 가져가기 → 서명한 거래 적기 → 결과
-- 어테스터 역할은 표 · economy 함수를 읽지 못한다 — 부른 결과를 담아 두고 검사는 밖에서 한다
create temp table claimed (round int, job_id bigint, op_ref text, kind text, payload jsonb);
grant all on claimed to stepup_attester;
set role stepup_attester;
select set_config('request.jwt.claims',
  (coalesce(nullif(current_setting('request.jwt.claims', true), ''), '{}')::jsonb || '{"role":"stepup_attester"}')::text, false);
insert into claimed select 1, c.* from public.attester_jobs_claim(array['RUN_PROOF', 'COURSE_RUN', 'BADGE'], 50) c;
insert into claimed select 2, c.* from public.attester_jobs_claim(array['RUN_PROOF', 'COURSE_RUN', 'BADGE'], 50) c;
reset role;
do $$
declare r record; v_n int := 0;
begin
  for r in select c.*, j.user_id from claimed c join public.chain_jobs j on j.id = c.job_id
            where c.round = 1 and j.user_id in ('c4c4c4c4-c4c4-c4c4-c4c4-c4c4c4c4c4c4', 'c5c5c5c5-c5c5-c5c5-c5c5-c5c5c5c5c5c5') loop
    v_n := v_n + 1;
    perform pg_temp.ok(r.op_ref = economy.op_ref((select op_id from public.chain_jobs where id = r.job_id))
                       and r.payload ->> 'runner' = economy.person_pseudonym(r.user_id)
                       and r.payload ->> 'runner' <> economy.account_ref(r.user_id)
                       and r.payload ->> 'recipient' = '0x0000000000000000000000000000000000000000',
      format('%s: 계정 번호 대신 사람 가명(0078 — 사람마다 비밀값) · 지갑으로 받기를 켜지 않으면 받는 사람 없음', r.kind));
    if r.kind = 'RUN_PROOF' and r.job_id = (select id from public.chain_jobs where ref = 'run:' || pg_temp.fx('c4_run')) then
      perform pg_temp.ok(r.payload ->> 'run' = economy.pseudonym('run', pg_temp.fx('c4_run'))
                         and (r.payload ->> 'distance_m')::int = 5000 and (r.payload ->> 'duration_sec')::int = 1800
                         and (r.payload ->> 'day')::int = economy.day_number(economy.game_day(now()) - 1)
                         and not (r.payload ? 'lat') and not (r.payload ? 'track'),
        '러닝 증명 재료 — 가명 러닝 번호 · 거리 · 시간 · 날짜(위치 없음)');
      insert into fix (k, v) values ('job_run', r.job_id::text);
    end if;
    if r.kind = 'COURSE_RUN' then
      perform pg_temp.ok(r.payload ->> 'course' = economy.pseudonym('course', pg_temp.fx('course_long'))
                         and (r.payload ->> 'distance_m')::int = 2000,
        '코스 완주 재료 — 가명 코스 번호 · 코스 거리');
      insert into fix (k, v) values ('job_course', r.job_id::text);
    end if;
    if r.kind = 'BADGE' and r.payload ->> 'badge' = 'STREAK_DAYS' then
      insert into fix (k, v) values ('job_badge', r.job_id::text);
    end if;
  end loop;
  perform pg_temp.ok(v_n = 11, format('가져간 일 %s건(러닝 증명 5 · 코스 1 · 배지 5)', v_n));
  perform pg_temp.ok((select count(distinct c.payload ->> 'runner') from claimed c join public.chain_jobs j on j.id = c.job_id
                       where j.user_id in ('c4c4c4c4-c4c4-c4c4-c4c4-c4c4c4c4c4c4', 'c5c5c5c5-c5c5-c5c5-c5c5-c5c5c5c5c5c5')) = 2,
    '같은 사람은 늘 같은 가명, 다른 사람은 다른 가명');
  perform pg_temp.ok(not exists (select 1 from claimed a join claimed b on a.job_id = b.job_id and a.round = 1 and b.round = 2),
    '가져간 일은 2분 동안 다시 나가지 않는다');
  perform pg_temp.ok((select count(*) from public.chain_jobs where id in (select job_id from claimed) and status <> 'CLAIMED') = 0,
    '가져간 일은 CLAIMED');
end $$;

set role stepup_attester;
select set_config('request.jwt.claims',
  (coalesce(nullif(current_setting('request.jwt.claims', true), ''), '{}')::jsonb || '{"role":"stepup_attester"}')::text, false);
call pg_temp.must_fail($q$ select * from public.attester_jobs_signed('[{"id": 1, "nonce": 1, "tx": "0x12", "raw": "0x01"}]') $q$,
  '거래 번호 꼴이 틀리면 받지 않는다');
do $$
declare v_ids bigint[];
begin
  select array_agg(x) into v_ids from public.attester_jobs_signed(jsonb_build_array(
    jsonb_build_object('id', pg_temp.fx('job_run')::bigint, 'nonce', 41, 'tx', '0x' || repeat('a1', 32), 'raw', '0xf86b01'),
    jsonb_build_object('id', pg_temp.fx('job_course')::bigint, 'nonce', 42, 'tx', '0x' || repeat('a2', 32), 'raw', '0xf86b02'),
    jsonb_build_object('id', pg_temp.fx('job_badge')::bigint, 'nonce', 43, 'tx', '0x' || repeat('a3', 32), 'raw', '0xf86b03')
  )) x;
  perform pg_temp.ok(cardinality(v_ids) = 3, '가져간 일만 보냄으로 적는다');
  perform pg_temp.ok((select count(*) from public.attester_jobs_open(100) where job_id = any (v_ids)) = 3
                     and (select nonce = 41 and raw_tx = '0xf86b01' and tx_hash = '0x' || repeat('a1', 32)
                            from public.attester_jobs_open(100) where job_id = pg_temp.fx('job_run')::bigint),
    '확정을 기다리는 일 — 번호(nonce) · 서명한 거래 그대로');
  perform pg_temp.ok(not exists (select 1 from public.attester_jobs_signed(jsonb_build_array(
    jsonb_build_object('id', pg_temp.fx('job_run')::bigint, 'nonce', 99, 'tx', '0x' || repeat('b1', 32), 'raw', '0x01')))),
    '이미 보낸 일에 다른 거래를 덮어쓰지 않는다');

  perform pg_temp.ok(public.attester_jobs_result(jsonb_build_array(
    jsonb_build_object('id', pg_temp.fx('job_run')::bigint, 'status', 'CONFIRMED', 'block', 500, 'result', '0x' || repeat('ee', 32)),
    jsonb_build_object('id', pg_temp.fx('job_course')::bigint, 'status', 'RETRY', 'error', 'reverted'),
    jsonb_build_object('id', pg_temp.fx('job_badge')::bigint, 'status', 'DEAD'))) = 'OK', '결과를 받는다');
  perform public.attester_jobs_result(jsonb_build_array(
    jsonb_build_object('id', pg_temp.fx('job_run')::bigint, 'status', 'RETRY')));
  -- 가져갔지만 못 보낸 일: 체인이 받지 않을 일은 거둔다
  perform public.attester_jobs_release(jsonb_build_array(
    jsonb_build_object('id', (select min(job_id) from claimed where round = 1 and kind = 'BADGE'
                                                     and job_id <> pg_temp.fx('job_badge')::bigint),
                       'cancel', true, 'error', 'NoChange')));
end $$;
reset role;
do $$ begin
  perform pg_temp.ok((select status = 'CONFIRMED' and result = '0x' || repeat('ee', 32) and raw_tx is null and block_number = 500
                        from public.chain_jobs where id = pg_temp.fx('job_run')::bigint),
    '확정 — 증명 번호 · 블록(늦게 온 RETRY 는 확정을 되돌리지 않는다)');
  perform pg_temp.ok((select status = 'QUEUED' and attempts = 1 and next_at > now() and tx_hash is null and raw_tx is null
                        from public.chain_jobs where id = pg_temp.fx('job_course')::bigint), '되돌아간 거래 → 다시 줄에(조금 뒤)');
  perform pg_temp.ok((select status = 'SENT' and dead_checks = 1 from public.chain_jobs where id = pg_temp.fx('job_badge')::bigint),
    '번호가 다른 거래로 쓰인 것을 한 번 본 것으로는 다시 보내지 않는다');
  perform pg_temp.ok((select count(*) from public.chain_jobs where status = 'CANCELLED' and error = 'NoChange') = 1, '거둔 일');
end $$;
set role stepup_attester;
select set_config('request.jwt.claims',
  (coalesce(nullif(current_setting('request.jwt.claims', true), ''), '{}')::jsonb || '{"role":"stepup_attester"}')::text, false);
select public.attester_jobs_result(jsonb_build_array(jsonb_build_object('id', pg_temp.fx('job_badge')::bigint, 'status', 'DEAD')));
select public.attester_jobs_result(jsonb_build_array(jsonb_build_object('id', pg_temp.fx('job_badge')::bigint, 'status', 'DEAD')));
reset role;
do $$ begin
  perform pg_temp.ok((select status = 'QUEUED' and raw_tx is null and nonce is null and next_at <= now() + interval '1 second'
                        from public.chain_jobs where id = pg_temp.fx('job_badge')::bigint),
    '세 번 보면 그 거래는 죽었다 — 다시 서명하도록 곧바로 줄에');
end $$;

-- 멈춤 · 하루 상한이면 가져가지 않는다
update public.chain_jobs set lease_until = now() - interval '1 second' where status = 'CLAIMED';
update public.economy_settings set value = 'true' where key = 'chain_paused';
set role stepup_attester;
select set_config('request.jwt.claims',
  (coalesce(nullif(current_setting('request.jwt.claims', true), ''), '{}')::jsonb || '{"role":"stepup_attester"}')::text, false);
insert into claimed select 3, c.* from public.attester_jobs_claim(array['RUN_PROOF', 'COURSE_RUN', 'BADGE'], 50) c;
reset role;
update public.economy_settings set value = 'false' where key = 'chain_paused';
update public.economy_settings set value = '1' where key = 'chain_jobs_global_daily';
set role stepup_attester;
select set_config('request.jwt.claims',
  (coalesce(nullif(current_setting('request.jwt.claims', true), ''), '{}')::jsonb || '{"role":"stepup_attester"}')::text, false);
insert into claimed select 4, c.* from public.attester_jobs_claim(array['RUN_PROOF', 'COURSE_RUN', 'BADGE'], 50) c;
reset role;
update public.economy_settings set value = '20000' where key = 'chain_jobs_global_daily';
do $$ begin
  perform pg_temp.ok(not exists (select 1 from claimed where round = 3), '체인 작업을 멈추면 가져가지 않는다');
  perform pg_temp.ok(not exists (select 1 from claimed where round = 4), '하루 상한(오늘 보낸 수)이 차면 가져가지 않는다');
end $$;

set role authenticated;
call pg_temp.login('c4c4c4c4-c4c4-c4c4-c4c4-c4c4c4c4c4c4');
do $$ begin
  perform pg_temp.ok((select count(*) from public.my_chain_activity() where status = 'CONFIRMED' and tx_hash = '0x' || repeat('a1', 32)
                        and result = '0x' || repeat('ee', 32) and kind = 'RUN_PROOF' and distance_m = 5000) = 1,
    '확정된 기록만 거래 번호 · 증명 번호를 보여 준다');
end $$;
reset role;
select set_config('request.jwt.claims', '', false);

-- 금고 발행 — 0042 검사에서 뽑은 신발(무료 2 · 상급 14)이 모두 줄에 있다
do $$ begin
  perform pg_temp.ok(pg_temp.jobs('f9f9f9f9-f9f9-f9f9-f9f9-f9f9f9f9f9f9', 'VAULT_MINT')
                     = (select count(*) from public.market_sneakers
                         where owner_id = 'f9f9f9f9-f9f9-f9f9-f9f9-f9f9f9f9f9f9' and origin in ('FREE_DRAW', 'BONUS_DRAW'))
                     and pg_temp.jobs('f9f9f9f9-f9f9-f9f9-f9f9-f9f9f9f9f9f9', 'VAULT_MINT') = 16,
    '뽑은 신발마다 금고 발행 한 줄');
end $$;
-- 꺼내는 중(작업이 열린) 신발은 미룬다 — 앞 사람들의 금고 발행은 모두 뒤로 미뤄 f9 것만 가져가게
update public.chain_jobs set next_at = now() + interval '1 day'
 where kind = 'VAULT_MINT' and user_id <> 'f9f9f9f9-f9f9-f9f9-f9f9-f9f9f9f9f9f9';
insert into fix (k, v)
select 'held_shoe', min(sneaker_id)::text from public.chain_jobs
 where kind = 'VAULT_MINT' and user_id = 'f9f9f9f9-f9f9-f9f9-f9f9-f9f9f9f9f9f9';
insert into public.chain_ops (id, user_id, kind, wallet, sneaker_id, deadline)
values ('0f0f0f0f-0f0f-0f0f-0f0f-0f0f0f0f0f0f', 'f9f9f9f9-f9f9-f9f9-f9f9-f9f9f9f9f9f9', 'SNEAKER_WITHDRAW',
        '0x9999999999999999999999999999999999999999', pg_temp.fx('held_shoe')::bigint, now() + interval '10 minutes');
set role stepup_attester;
select set_config('request.jwt.claims',
  (coalesce(nullif(current_setting('request.jwt.claims', true), ''), '{}')::jsonb || '{"role":"stepup_attester"}')::text, false);
insert into claimed select 5, c.* from public.attester_jobs_claim(array['VAULT_MINT'], 1) c;
do $$
declare r record;
begin
  select * into r from claimed where round = 5;
  perform public.attester_jobs_signed(jsonb_build_array(jsonb_build_object(
    'id', r.job_id, 'nonce', 50, 'tx', '0x' || repeat('c1', 32), 'raw', '0xf86b50')));
end $$;
reset role;
do $$
declare r record; s public.market_sneakers;
begin
  select * into r from claimed where round = 5;
  select * into s from public.market_sneakers where id = (select sneaker_id from public.chain_jobs where id = r.job_id);
  insert into fix (k, v) values ('job_mint', r.job_id::text), ('mint_op', r.op_ref), ('mint_shoe', s.id::text);
  perform pg_temp.ok(s.id <> pg_temp.fx('held_shoe')::bigint
                     and (select next_at > now() + interval '9 minutes' from public.chain_jobs
                           where kind = 'VAULT_MINT' and sneaker_id = pg_temp.fx('held_shoe')::bigint),
    '꺼내는 중(작업이 열린) 신발의 금고 발행은 미룬다');
  perform pg_temp.ok(r.payload ->> 'account' = economy.pseudonym('runner', 'f9f9f9f9-f9f9-f9f9-f9f9-f9f9f9f9f9f9')
                     and (r.payload ->> 'deadline_unix')::bigint > extract(epoch from now())::bigint + 3500
                     and r.payload ->> 'faction' = s.faction and r.payload ->> 'rarity' = s.rarity
                     and (r.payload ->> 'variant')::int = s.variant and (r.payload ->> 'level')::int = s.level
                     and (r.payload ->> 'efficiency_bps')::int = s.efficiency_bps
                     and (r.payload ->> 'durability')::numeric = s.durability_pts,
    '금고 발행 재료 — 주인의 가명 · 서버 신발 값 그대로 · 1시간 유효');
end $$;

-- 보내는 중인 신발은 꺼낼 수 없다(같은 신발이 두 컨트랙트에 생기지 않게)
update public.wallet_links set changed_at = now() - interval '73 hours'
 where user_id = 'f9f9f9f9-f9f9-f9f9-f9f9-f9f9f9f9f9f9';
update public.profiles set created_at = now() - interval '8 days', gps_km = 25
 where id = 'f9f9f9f9-f9f9-f9f9-f9f9-f9f9f9f9f9f9';
update public.market_sneakers set km_run = lock_km where id = pg_temp.fx('mint_shoe')::bigint;
set role authenticated;
call pg_temp.login('f9f9f9f9-f9f9-f9f9-f9f9-f9f9f9f9f9f9');
select set_config('request.jwt.claims', json_build_object('aal', 'aal2', 'amr', json_build_array(
  json_build_object('method', 'totp', 'timestamp', extract(epoch from now())::bigint)))::text, false);
call pg_temp.must_fail(format($q$ select public.sneaker_withdraw_request(%s) $q$, pg_temp.fx('mint_shoe')),
  '금고 발행을 보내는 중인 신발은 꺼낼 수 없다');
reset role;
select set_config('request.jwt.claims', '', false);

set role stepup_attester;
select set_config('request.jwt.claims',
  (coalesce(nullif(current_setting('request.jwt.claims', true), ''), '{}')::jsonb || '{"role":"stepup_attester"}')::text, false);
do $$ begin
  perform pg_temp.ok(public.attester_jobs_result(jsonb_build_array(jsonb_build_object(
    'id', pg_temp.fx('job_mint')::bigint, 'status', 'CONFIRMED', 'block', 600, 'result', '1000001'))) = 'OK',
    '금고 발행 확정');
  -- 인덱서가 같은 발행을 늦게 보내도 그대로
  perform pg_temp.ok(public.attester_chain_event('0x' || repeat('c1', 32), 3, 600, 'VAULT_MINTED',
    jsonb_build_object('op', pg_temp.fx('mint_op'), 'tokenId', '1000001', 'account', '0x' || repeat('00', 32))) = 'CONFIRMED',
    '같은 발행의 체인 이벤트 — 그대로 확정');
end $$;
reset role;
do $$ begin
  perform pg_temp.ok((select token_id = 1000001 and chain_state = 'APP' from public.market_sneakers
                       where id = pg_temp.fx('mint_shoe')::bigint), '신발에 v3 토큰 번호가 적히고 앱에 그대로 있다');
  perform pg_temp.ok(not coalesce((economy.setting('chain_paused') #>> '{}')::boolean, false), '맞는 이벤트는 멈추지 않는다');
end $$;

-- 강화 · 수리 → 스탯 갱신(기다리는 것 하나로 모은다), 닳는 것은 올리지 않는다
update public.market_sneakers set level = level + 1 where id = pg_temp.fx('mint_shoe')::bigint;
update public.market_sneakers set level = level + 1 where id = pg_temp.fx('mint_shoe')::bigint;
update public.market_sneakers set durability_pts = durability_pts - 5 where id = pg_temp.fx('mint_shoe')::bigint;
do $$ begin
  perform pg_temp.ok((select count(*) from public.chain_jobs where kind = 'STATS_SYNC'
                       and sneaker_id = pg_temp.fx('mint_shoe')::bigint) = 1, '강화 두 번 → 기다리는 갱신 하나');
end $$;
update public.market_sneakers set level = level + 1
 where owner_id = 'f9f9f9f9-f9f9-f9f9-f9f9-f9f9f9f9f9f9' and token_id is null and level < 10;
do $$ begin
  perform pg_temp.ok((select count(*) from public.chain_jobs where kind = 'STATS_SYNC') = 1,
    '아직 체인에 없는 신발의 강화는 갱신을 만들지 않는다(발행할 때 그때 값으로)');
end $$;
set role stepup_attester;
select set_config('request.jwt.claims',
  (coalesce(nullif(current_setting('request.jwt.claims', true), ''), '{}')::jsonb || '{"role":"stepup_attester"}')::text, false);
insert into claimed select 6, c.* from public.attester_jobs_claim(array['STATS_SYNC'], 5) c;
do $$
declare r record;
begin
  select * into r from claimed where round = 6;
  perform public.attester_jobs_signed(jsonb_build_array(jsonb_build_object(
    'id', r.job_id, 'nonce', 51, 'tx', '0x' || repeat('c2', 32), 'raw', '0xf86b51')));
  perform pg_temp.ok(public.attester_chain_event('0x' || repeat('c2', 32), 1, 601, 'STATS_SYNCED',
    jsonb_build_object('op', r.op_ref, 'tokenId', '1000001', 'level', 3, 'durability', 9500)) = 'CONFIRMED',
    '스탯 갱신 이벤트로 확정');
  -- 모르는 발행은 멈춘다
  perform pg_temp.ok(public.attester_chain_event('0x' || repeat('c3', 32), 0, 602, 'VAULT_MINTED',
    jsonb_build_object('op', '0x' || repeat('0', 32) || repeat('9', 32), 'tokenId', '1000002', 'account', '0x' || repeat('11', 32)))
    = 'UNKNOWN_OP', '서버가 줄 세우지 않은 금고 발행 → 멈춤');
end $$;
reset role;
do $$
declare r record; s public.market_sneakers;
begin
  select * into r from claimed where round = 6;
  select * into s from public.market_sneakers where id = pg_temp.fx('mint_shoe')::bigint;
  perform pg_temp.ok(r.payload ->> 'token_id' = '1000001' and (r.payload ->> 'level')::int = s.level
                     and (r.payload ->> 'durability')::numeric = s.durability_pts,
    '스탯 갱신 재료 — 가져갈 때의 레벨 · 내구도');
  perform pg_temp.ok((select status from public.chain_jobs where id = r.job_id) = 'CONFIRMED', '갱신 확정');
  perform pg_temp.ok((economy.setting('chain_paused') #>> '{}')::boolean, '모르는 발행을 보면 체인 작업이 멈춘다');
end $$;
update public.economy_settings set value = 'false' where key = 'chain_paused';

-- 이미 다른 신발의 토큰 번호로 확정하려 하면 받지 않고 멈춘다
set role stepup_attester;
select set_config('request.jwt.claims',
  (coalesce(nullif(current_setting('request.jwt.claims', true), ''), '{}')::jsonb || '{"role":"stepup_attester"}')::text, false);
insert into claimed select 7, c.* from public.attester_jobs_claim(array['VAULT_MINT'], 1) c;
do $$
declare r record;
begin
  select * into r from claimed where round = 7;
  perform public.attester_jobs_signed(jsonb_build_array(jsonb_build_object(
    'id', r.job_id, 'nonce', 52, 'tx', '0x' || repeat('c4', 32), 'raw', '0xf86b52')));
  perform pg_temp.ok(public.attester_jobs_result(jsonb_build_array(jsonb_build_object(
    'id', r.job_id, 'status', 'CONFIRMED', 'block', 603, 'result', '1000001'))) = 'MISMATCH',
    '이미 다른 신발의 토큰 번호로는 확정하지 않는다');
end $$;
reset role;
do $$ begin
  perform pg_temp.ok((economy.setting('chain_paused') #>> '{}')::boolean, '어긋난 확정은 체인 작업을 멈춘다');
end $$;
update public.economy_settings set value = 'false' where key = 'chain_paused';

-- 관리자가 체인에서 작업 번호를 막으면(OpCancelled) 그 일은 거둔다
insert into fix (k, v)
select 'cancel_job', id::text from public.chain_jobs
 where kind = 'VAULT_MINT' and status = 'QUEUED' and user_id = 'f9f9f9f9-f9f9-f9f9-f9f9-f9f9f9f9f9f9'
   and sneaker_id <> pg_temp.fx('held_shoe')::bigint
 order by id limit 1;
insert into fix (k, v)
select 'cancel_op', economy.op_ref(op_id) from public.chain_jobs where id = pg_temp.fx('cancel_job')::bigint;
set role stepup_attester;
select set_config('request.jwt.claims',
  (coalesce(nullif(current_setting('request.jwt.claims', true), ''), '{}')::jsonb || '{"role":"stepup_attester"}')::text, false);
do $$ begin
  perform pg_temp.ok(public.attester_chain_event('0x' || repeat('c5', 32), 0, 604, 'OP_CANCELLED',
    jsonb_build_object('op', pg_temp.fx('cancel_op'))) = 'CANCELLED', '체인에서 막힌 작업 번호 → 거둠');
  perform pg_temp.ok((select token_id from public.attester_due_ops() where op_id = '0f0f0f0f-0f0f-0f0f-0f0f-0f0f0f0f0f0f') is null,
    '만료 목록은 토큰 번호 칸을 함께 준다');
end $$;
reset role;
delete from public.chain_ops where id = '0f0f0f0f-0f0f-0f0f-0f0f-0f0f0f0f0f0f';
do $$ begin
  perform pg_temp.ok((select status from public.chain_jobs where id = pg_temp.fx('cancel_job')::bigint) = 'CANCELLED',
    '체인에서 막힌 작업 번호의 일은 거둔다');
end $$;
update public.chain_jobs set next_at = now() where kind = 'VAULT_MINT' and status = 'QUEUED';

-- 관리자 통계
insert into public.app_admins (user_id) values ('c5c5c5c5-c5c5-c5c5-c5c5-c5c5c5c5c5c5') on conflict do nothing;
set role authenticated;
call pg_temp.login('c5c5c5c5-c5c5-c5c5-c5c5-c5c5c5c5c5c5');
do $$ begin
  perform pg_temp.ok((select confirmed_total from public.admin_chain_jobs_stats() where kind = 'RUN_PROOF') = 1
                     and (select confirmed_total from public.admin_chain_jobs_stats() where kind = 'VAULT_MINT') = 1
                     and (select count(*) from public.admin_chain_jobs_stats()) = 20,
    '관리자는 종류마다 확정 수를 본다');
end $$;
reset role;
delete from public.app_admins where user_id = 'c5c5c5c5-c5c5-c5c5-c5c5-c5c5c5c5c5c5';
select set_config('request.jwt.claims', '', false);

\echo ''
\echo '── 새 신발 도감(0045) — 70종 · 확률 · 모델 번호 ─────────────────────────'
reset role;
select set_config('request.jwt.claims', '', false);
do $$
declare
  i int;
  v_r text;
  c jsonb := '{}';
  v_key text;
begin
  perform pg_temp.ok((select count(*) from public.sneaker_models) = 70
                     and (select count(*) from public.sneaker_models where rarity = 'RARE') = 20
                     and (select count(*) from public.sneaker_models where rarity = 'EPIC') = 20
                     and (select count(*) from public.sneaker_models where rarity = 'LEGENDARY') = 10
                     and (select count(*) from public.sneaker_models where rarity = 'REDLINE' and series = 'REDLINE') = 10
                     and (select count(*) from public.sneaker_models where rarity = 'FINISH' and series = 'FINISH') = 10,
    '도감 70종 — 레어 20 · 에픽 20 · 레전더리 10 · 레드라인 10 · 피니시 10 (0066)');
  -- 씨앗 결과를 0..999 로 한 바퀴 굴리면 가중치(천분율) 그대로 나온다 (0066)
  for i in 0..999 loop
    v_key := 'F' || economy.roll_rarity_v3(i, 'FREE');
    c := jsonb_set(c, array[v_key], to_jsonb(coalesce((c ->> v_key)::int, 0) + 1));
    v_key := 'P' || economy.roll_rarity_v3(i, 'PREMIUM');
    c := jsonb_set(c, array[v_key], to_jsonb(coalesce((c ->> v_key)::int, 0) + 1));
  end loop;
  perform pg_temp.ok(c = '{"FCOMMON": 790, "FRARE": 200, "FEPIC": 10,
                           "PRARE": 600, "PEPIC": 280, "PLEGENDARY": 90, "PREDLINE": 25, "PFINISH": 5}'::jsonb,
    format('무료 일반 79 · 레어 20 · 에픽 1%%, 상급 레어 60 · 에픽 28 · 레전더리 9 · 레드라인 2.5 · 피니시 0.5%% — %s', c));
  c := '{}';
  for i in 0..399 loop
    v_key := economy.roll_rarity_v3(i, 'PREMIUM', 'EPIC');
    c := jsonb_set(c, array[v_key], to_jsonb(coalesce((c ->> v_key)::int, 0) + 1));
  end loop;
  perform pg_temp.ok(c = '{"EPIC": 280, "LEGENDARY": 90, "REDLINE": 25, "FINISH": 5}'::jsonb,
    'Genesis(에픽 이상) — 상급 표의 에픽 이상 비율 그대로');
  perform pg_temp.ok(economy.draw_kind('FREE_DRAW') = 'FREE' and economy.draw_kind('BONUS_DRAW') = 'PREMIUM'
                     and economy.draw_kind('PAID_DRAW') = 'PREMIUM',
    '무료 뽑기는 무료 표, 상급 · 예전 유료는 상급 표');
  perform pg_temp.ok(coalesce(economy.setting('premium_min_rarity') #>> '{}', '') = '', '상급 뽑기 하한은 비웠다(상급 표 전체)');
  -- 모델: 굴린 등급 안에서 번호 차례로 — 같은 등급의 모델은 모두 같은 몫
  perform pg_temp.ok((select count(distinct economy.draw_model('FINISH', g)) from generate_series(0, 9) g) = 10
                     and (select bool_and(m.rarity = 'FINISH' and m.series = 'FINISH')
                            from generate_series(0, 99) g
                            join public.sneaker_models m on m.id = economy.draw_model('FINISH', g)),
    '피니시를 굴리면 피니시 10종 중 하나 — 한 바퀴에 모두 한 번씩');
  perform pg_temp.ok((select count(distinct economy.draw_model('RARE', g)) from generate_series(0, 19) g) = 20
                     and (select count(distinct economy.draw_model('EPIC', g)) from generate_series(0, 19) g) = 20
                     and (select count(distinct economy.draw_model('LEGENDARY', g)) from generate_series(0, 9) g) = 10
                     and (select count(distinct economy.draw_model('REDLINE', g)) from generate_series(0, 9) g) = 10,
    '레어 · 에픽 20종, 레전더리 · 레드라인 10종이 한 바퀴에 한 번씩');
  perform pg_temp.ok(economy.draw_model('COMMON', 5) is null, '새 도감에 없는 등급(일반)이면 모델 없음(예전 그림)');
end $$;

-- 뽑을 수 없게 한 모델은 나오지 않는다(이미 가진 신발은 그대로)
update public.sneaker_models set active = false where id = 1301;
do $$ begin
  perform pg_temp.ok((select count(distinct economy.draw_model('LEGENDARY', g)) from generate_series(0, 99) g) = 9
                     and not exists (select 1 from generate_series(0, 99) g where economy.draw_model('LEGENDARY', g) = 1301),
    '뽑기에서 뺀 모델(active = false)은 나오지 않는다');
end $$;
update public.sneaker_models set active = true where id = 1301;

-- 도감은 누구나 읽지만 고칠 수 없다
do $$ begin
  perform pg_temp.ok(has_table_privilege('anon', 'public.sneaker_models', 'select')
                     and not has_table_privilege('authenticated', 'public.sneaker_models', 'insert')
                     and not has_table_privilege('authenticated', 'public.sneaker_models', 'update'),
    '도감은 공개(읽기만)');
end $$;

-- 새로 가입한 사람의 무료 뽑기 — 신발마다 등급이 같은 새 도감 모델, 금고 발행 일에 모델 번호
insert into auth.users (id, email, raw_user_meta_data) values
  ('c6c6c6c6-c6c6-c6c6-c6c6-c6c6c6c6c6c6', 'catalog6@test', '{"full_name":"Catalog Six"}');
set role authenticated;
call pg_temp.login('c6c6c6c6-c6c6-c6c6-c6c6-c6c6c6c6c6c6');
do $$
declare i int; v_id bigint;
begin
  perform public.economy_bootstrap();
  for i in 1..10 loop
    v_id := public.draw_free();
  end loop;
  perform pg_temp.ok((select count(*) from public.my_sneakers() where origin = 'FREE_DRAW') = 10
                     and not exists (select 1 from public.my_sneakers() s
                                      where s.origin = 'FREE_DRAW'
                                        and (s.rarity not in ('COMMON', 'RARE', 'EPIC')
                                             or (s.rarity <> 'COMMON' and (s.model_id is null
                                                 or s.rarity <> (select m.rarity from public.sneaker_models m where m.id = s.model_id)))
                                             or (s.rarity = 'COMMON' and s.model_id is not null)
                                             or s.faction <> 'NONE')),
    '무료 뽑기 10켤레 — 에픽까지, 레어 · 에픽은 등급이 같은 새 도감 모델, 일반은 모델 없음, 속성 없음 (0066)');
  perform pg_temp.ok((select model_id is null and rarity = 'COMMON' from public.my_sneakers() where origin = 'STARTER'),
    '첫 신발은 예전 그대로(일반 · 모델 번호 없음)');
end $$;
reset role;
do $$ begin
  perform pg_temp.ok((select count(*) from public.chain_jobs
                       where user_id = 'c6c6c6c6-c6c6-c6c6-c6c6-c6c6c6c6c6c6' and kind = 'VAULT_MINT') = 10,
    '뽑은 신발마다 금고 발행 일(신발 체인 기록을 켰을 때)');
end $$;
-- 무료 뽑기는 대개 일반(모델 없음, 0066)이라 상급 표로 한 켤레를 만들어 그 일을 본다 — 상급은 늘 도감 모델이 있다
insert into fix (k, v) select 'c6bonus', economy.draw_create('c6c6c6c6-c6c6-c6c6-c6c6-c6c6c6c6c6c6', 'BONUS_DRAW')::text;
select economy.vault_mint_enqueue(pg_temp.fx('c6bonus')::bigint);
update public.chain_jobs set next_at = now() + interval '1 day'
 where kind = 'VAULT_MINT' and status = 'QUEUED';
update public.chain_jobs set next_at = now() - interval '1 second'
 where kind = 'VAULT_MINT' and sneaker_id = pg_temp.fx('c6bonus')::bigint;
create temp table claimed45 (job_id bigint, op_ref text, kind text, payload jsonb);
grant all on claimed45 to stepup_attester;
set role stepup_attester;
select set_config('request.jwt.claims',
  (coalesce(nullif(current_setting('request.jwt.claims', true), ''), '{}')::jsonb || '{"role":"stepup_attester"}')::text, false);
insert into claimed45 select * from public.attester_jobs_claim(array['VAULT_MINT'], 1);
reset role;
do $$
declare r record;
begin
  select * into r from claimed45 limit 1;
  perform pg_temp.ok(r.kind = 'VAULT_MINT'
                     and (r.payload ->> 'model_id')::int = (select model_id from public.market_sneakers s
                                                            join public.chain_jobs j on j.sneaker_id = s.id
                                                           where j.id = r.job_id)
                     and (select m.rarity from public.sneaker_models m where m.id = (r.payload ->> 'model_id')::int)
                         = r.payload ->> 'rarity',
    '금고 발행 서명 재료에 새 도감 모델 번호(등급 일치)');
end $$;
update public.chain_jobs set status = 'QUEUED', lease_until = null, payload = null
 where id in (select job_id from claimed45);
update public.chain_jobs set next_at = now()
 where kind = 'VAULT_MINT' and status = 'QUEUED';
drop table claimed45;

-- ══════════════════════════════════════════════════════════════════
-- 0046 러닝 이야기 — 최근 러닝(오늘~3일 전, 한국 날짜)을 붙인다 · 요청 키로 두 번 올라가지 않는다
-- ══════════════════════════════════════════════════════════════════
\echo ''
\echo '── 러닝 이야기(0046) ────────────────────────────────────────────'
reset role;
select set_config('request.jwt.claims', '', false);
-- 한국 날짜로 오늘 · 3일 전 막 넘긴 시각(경계 안) · 4일 전 끝나기 직전(경계 밖)에 끝난 러닝
insert into fix (k, v) values
  ('sr_today', ((economy.game_day(now()))::timestamp at time zone 'Asia/Seoul')::text);
insert into auth.users (id, email) values ('46460000-0000-0000-0000-000000000046', 'never-ran@test');
insert into public.walk_sessions (user_id, started_at, ended_at, duration_sec, steps, distance_meters, verdict, track)
values
  ('11111111-1111-1111-1111-111111111111', now() - interval '47 minutes', now() - interval '31 minutes', 960, 2600, 2104.6, 'CLEAN',
   pg_temp.track(now() - interval '47 minutes', 900, 0.00003)),
  ('11111111-1111-1111-1111-111111111111',
   pg_temp.fx('sr_today')::timestamptz - interval '3 days' - interval '20 minutes',
   pg_temp.fx('sr_today')::timestamptz - interval '3 days' + interval '10 minutes', 1458, 4200, 3240, 'FLAGGED', ''),
  ('11111111-1111-1111-1111-111111111111',
   pg_temp.fx('sr_today')::timestamptz - interval '3 days' - interval '40 minutes',
   pg_temp.fx('sr_today')::timestamptz - interval '3 days' - interval '10 minutes', 1500, 4000, 3000, 'CLEAN', ''),
  ('11111111-1111-1111-1111-111111111111', now() - interval '3 hours', now() - interval '2 hours 40 minutes', 1200, 3000, 0, 'VOID', ''),
  ('22222222-2222-2222-2222-222222222222', now() - interval '52 minutes', now() - interval '36 minutes', 960, 2600, 2000, 'CLEAN', '');
insert into fix (k, v)
  select 'sr_route', id::text from public.walk_sessions
   where user_id = '11111111-1111-1111-1111-111111111111' and ended_at = (
     select max(ended_at) from public.walk_sessions where user_id = '11111111-1111-1111-1111-111111111111' and distance_meters = 2104.6);
insert into fix (k, v)
  select 'sr_nogps', id::text from public.walk_sessions
   where user_id = '11111111-1111-1111-1111-111111111111' and distance_meters = 3240;
insert into fix (k, v)
  select 'sr_old', id::text from public.walk_sessions
   where user_id = '11111111-1111-1111-1111-111111111111' and distance_meters = 3000 and duration_sec = 1500;
insert into fix (k, v)
  select 'sr_void', id::text from public.walk_sessions
   where user_id = '11111111-1111-1111-1111-111111111111' and verdict = 'VOID' and ended_at > now() - interval '3 hours';
insert into fix (k, v)
  select 'sr_other', id::text from public.walk_sessions
   where user_id = '22222222-2222-2222-2222-222222222222' and distance_meters = 2000 and duration_sec = 960;

do $$
declare v_route text;
begin
  v_route := public.story_route(pg_temp.track(now(), 600, 0.00003));
  perform pg_temp.ok(array_length(string_to_array(v_route, ';'), 1) = 64, '코스 그림은 64점으로 줄인다');
  -- 0123: 크루 러닝 지도처럼 앞뒤 300m 를 자른다(집 · 회사 자리) — 0.00003도/초 × 600초 ≈ 2km 에서 처음 · 끝 점은 300m 안쪽
  perform pg_temp.ok(split_part(v_route, ';', 1) <> '37.50000,127.00000' and split_part(v_route, ';', 64) <> '37.51800,127.00000'
                     and economy.haversine_m(37.5, 127.0, split_part(split_part(v_route, ';', 1), ',', 1)::double precision, 127.0) >= 290,
    '처음과 끝 300m 는 자른다 (0123 — 예전엔 처음과 끝 점을 남겼다)');
  perform pg_temp.ok(public.story_route('37.5,127.0,1;x,y,2;;37.6,127.1,3') = '',
    '읽을 수 없는 조각은 건너뛰고, 짧은 경로(600m 미만)는 그림이 없다 (0123)');
  perform pg_temp.ok(public.story_route('37.5,127.0,1') = '' and public.story_route('') = '' and public.story_route(null) = '',
    '점이 둘 미만이면 코스가 없다');
end $$;

set role authenticated;
call pg_temp.login('11111111-1111-1111-1111-111111111111');
do $$
declare v jsonb; v_ids bigint[]; r jsonb;
begin
  v := public.story_runs();
  perform pg_temp.ok((v ->> 'today')::date = (now() at time zone 'Asia/Seoul')::date, '오늘은 한국 날짜다');
  select array_agg((x ->> 'id')::bigint) into v_ids from jsonb_array_elements(v -> 'runs') x;
  perform pg_temp.ok(pg_temp.fx('sr_route')::bigint = any(v_ids), '오늘 끝난 러닝은 붙일 수 있다');
  perform pg_temp.ok(pg_temp.fx('sr_nogps')::bigint = any(v_ids), '3일 전(자정 넘어 끝난) 러닝도 붙일 수 있다');
  perform pg_temp.ok(not pg_temp.fx('sr_old')::bigint = any(v_ids), '4일 전에 끝난 러닝은 붙일 수 없다(시작이 아니라 끝난 날)');
  perform pg_temp.ok(not pg_temp.fx('sr_void')::bigint = any(v_ids), '무효 러닝은 붙일 수 없다');
  perform pg_temp.ok(not pg_temp.fx('sr_other')::bigint = any(v_ids), '남의 러닝은 보이지 않는다');
  perform pg_temp.ok((v ->> 'total')::int >= 3 and (v ->> 'voided')::int >= 1 and v ->> 'last_ended_at' is not null,
    '전체 완료 수 · 무효 수 · 마지막 완료 시각을 함께 준다');
  select x into r from jsonb_array_elements(v -> 'runs') x where (x ->> 'id')::bigint = pg_temp.fx('sr_route')::bigint;
  perform pg_temp.ok((r ->> 'distance_m')::int = 2105 and (r ->> 'duration_s')::int = 960
                     and array_length(string_to_array(r ->> 'route', ';'), 1) = 64, '거리 · 시간 · 코스 그림은 서버 기록의 값');
  select x into r from jsonb_array_elements(v -> 'runs') x where (x ->> 'id')::bigint = pg_temp.fx('sr_nogps')::bigint;
  perform pg_temp.ok(r ->> 'route' = '' and (r ->> 'day')::date = (now() at time zone 'Asia/Seoul')::date - 3,
    '경로 없는 러닝은 코스 그림 없이 거리 · 시간만');
end $$;

call pg_temp.login('46460000-0000-0000-0000-000000000046');
do $$
declare v jsonb;
begin
  v := public.story_runs();
  perform pg_temp.ok((v ->> 'total')::int = 0 and v -> 'last_ended_at' = 'null'::jsonb and jsonb_array_length(v -> 'runs') = 0,
    '한 번도 달리지 않았으면 전체 완료 0 · 첨부할 기록 없음');
end $$;

call pg_temp.login('11111111-1111-1111-1111-111111111111');
do $$
declare v_post bigint; r record;
begin
  v_post := public.story_create('오늘 여의도에서 2.10km 달렸어요.', '', '여의도공원', '서울 영등포구 여의공원로', 37.5260, 126.9245,
                                pg_temp.fx('sr_route')::bigint, 'aaaaaaaa-0000-0000-0000-000000000046');
  insert into fix (k, v) values ('sr_post', v_post::text);
  select * into r from public.post_feed where id = v_post;
  perform pg_temp.ok(r.run_distance_m = 2105 and r.run_duration_s = 960 and r.run_started_at is not null
                     and array_length(string_to_array(r.run_route, ';'), 1) = 64, '붙인 러닝이 글에 옮겨 적힌다');
  perform pg_temp.ok(public.story_create('오늘 여의도에서 2.10km 달렸어요.', '', '여의도공원', '', 37.5260, 126.9245,
                                         pg_temp.fx('sr_route')::bigint, 'aaaaaaaa-0000-0000-0000-000000000046') = v_post,
    '같은 요청 키로 다시 올리면 같은 글 번호(두 편이 생기지 않는다)');
  perform pg_temp.ok((select count(*) from public.posts where client_key = 'aaaaaaaa-0000-0000-0000-000000000046') = 1,
    '요청 키마다 글은 한 편');
  v_post := public.story_create('3.24km 달렸어요.', '', '마포대교', '', 37.53, 126.93, pg_temp.fx('sr_nogps')::bigint);
  select * into r from public.post_feed where id = v_post;
  perform pg_temp.ok(r.run_distance_m = 3240 and r.run_duration_s = 1458 and r.run_route = '',
    '경로 없는 러닝은 거리 · 시간만 붙는다(가짜 코스 없음)');
  v_post := public.story_create('코스 없이 쓰는 글', '', '여의도공원', '', 37.5260, 126.9245);
  select * into r from public.post_feed where id = v_post;
  perform pg_temp.ok(r.run_distance_m is null and r.run_route = '', '러닝 없이도 글을 쓸 수 있다');
end $$;
call pg_temp.must_fail(format($q$ select public.story_create('글', '', '여의도공원', '', 37.5, 126.9, %s) $q$, pg_temp.fx('sr_old')),
  '4일 전 기록은 새로 붙일 수 없다');
call pg_temp.must_fail(format($q$ select public.story_create('글', '', '여의도공원', '', 37.5, 126.9, %s) $q$, pg_temp.fx('sr_void')),
  '무효 러닝은 붙일 수 없다');
call pg_temp.must_fail(format($q$ select public.story_create('글', '', '여의도공원', '', 37.5, 126.9, %s) $q$, pg_temp.fx('sr_other')),
  '남의 러닝은 붙일 수 없다');
do $$
begin
  begin
    perform public.story_create('글', '', '여의도공원', '', 37.5, 126.9, pg_temp.fx('sr_old')::bigint);
  exception when others then
    perform pg_temp.ok(sqlerrm = 'run_expired', '기간이 지난 기록은 run_expired 로 알린다(앱이 코스만 정리하게)');
  end;
  begin
    perform public.story_create('글', '', '여의도공원', '', 37.5, 126.9, pg_temp.fx('sr_other')::bigint);
  exception when others then
    perform pg_temp.ok(sqlerrm = 'run_invalid', '붙일 수 없는 기록은 run_invalid 로 알린다');
  end;
end $$;

do $$
declare r record; v_post bigint := pg_temp.fx('sr_post')::bigint;
begin
  -- 고쳐도 러닝을 건드리지 않으면 그대로
  perform public.story_update(v_post, '오늘 여의도에서 2.10km 달렸어요!', '', '여의나루', '', 37.5271, 126.9326);
  select * into r from public.post_feed where id = v_post;
  perform pg_temp.ok(r.title = '오늘 여의도에서 2.10km 달렸어요!' and r.run_distance_m = 2105, '고쳐도 붙인 러닝은 그대로');
  perform public.story_update(v_post, r.title, '', '여의나루', '', 37.5271, 126.9326, pg_temp.fx('sr_nogps')::bigint, true);
  select * into r from public.post_feed where id = v_post;
  perform pg_temp.ok(r.run_distance_m = 3240 and r.run_route = '', '다른 기록으로 바꿀 수 있다');
  perform public.story_update(v_post, r.title, '', '여의나루', '', 37.5271, 126.9326, null, true);
  select * into r from public.post_feed where id = v_post;
  perform pg_temp.ok(r.run_distance_m is null and r.run_started_at is null and r.run_route = '', '코스만 뺄 수 있다(글 · 장소는 그대로)');
end $$;
call pg_temp.must_fail(format($q$ select public.story_update(%s, '글', '', '여의나루', '', 37.52, 126.93, %s, true) $q$,
  pg_temp.fx('sr_post'), pg_temp.fx('sr_old')), '고칠 때도 4일 전 기록을 새로 붙일 수 없다');

-- 이미 붙어 있던 기록은 기간이 지나도 숨기거나 지우지 않고, 같은 기록으로 고치면 그대로 둔다
reset role;
update public.posts
   set run_session = pg_temp.fx('sr_old')::bigint, run_distance_m = 3000, run_duration_s = 1500, run_route = '',
       run_started_at = now() - interval '4 days', run_ended_at = now() - interval '4 days'
 where id = pg_temp.fx('sr_post')::bigint;
set role authenticated;
call pg_temp.login('11111111-1111-1111-1111-111111111111');
do $$
declare r record; v_post bigint := pg_temp.fx('sr_post')::bigint;
begin
  perform public.story_update(v_post, '4일 전 이야기', '', '여의나루', '', 37.5271, 126.9326, pg_temp.fx('sr_old')::bigint, true);
  select * into r from public.post_feed where id = v_post;
  perform pg_temp.ok(r.title = '4일 전 이야기' and r.run_distance_m = 3000, '기간이 지난 첨부도 같은 기록이면 그대로 남는다');
end $$;
call pg_temp.login('22222222-2222-2222-2222-222222222222');
call pg_temp.must_fail(format($q$ select public.story_update(%s, '남의 글', '', '여의나루', '', 37.52, 126.93, null, true) $q$,
  pg_temp.fx('sr_post')), '남의 글의 러닝은 뺄 수 없다');
reset role;
do $$
begin
  perform pg_temp.ok(not has_function_privilege('anon', 'public.story_runs(integer)', 'execute'), '로그인 전에는 기록 칸을 볼 수 없다');
  perform pg_temp.ok(has_function_privilege('authenticated', 'public.story_runs(integer)', 'execute'), '앱은 기록 칸을 부를 수 있다');
  perform pg_temp.ok(not has_function_privilege('authenticated', 'public.story_attachable_run(bigint, uuid)', 'execute'),
    '첨부 검사 함수는 앱에 열지 않는다(남의 러닝을 들여다보지 못하게)');
  perform pg_temp.ok(not has_function_privilege('anon',
    'public.story_update(bigint, text, text, text, text, double precision, double precision, bigint, boolean)', 'execute'),
    '로그인 전에는 고칠 수 없다');
end $$;

-- 계정을 지우면 러닝과 러닝이 붙은 글이 함께 지워진다(서로 가리켜도 멈추지 않는다)
insert into auth.users (id, email) values ('46464646-4646-4646-4646-464646464646', 'story-runs@test');
insert into public.walk_sessions (user_id, started_at, ended_at, duration_sec, steps, distance_meters, verdict, track)
values ('46464646-4646-4646-4646-464646464646', now() - interval '30 minutes', now() - interval '10 minutes', 1200, 3000, 2500, 'CLEAN', '');
set role authenticated;
call pg_temp.login('46464646-4646-4646-4646-464646464646');
do $$
begin
  perform public.story_create('지울 글', '', '여의도공원', '', 37.5, 126.9,
    (select id from public.walk_sessions where user_id = '46464646-4646-4646-4646-464646464646'));
  perform public.account_delete();
end $$;
reset role;
do $$
begin
  perform pg_temp.ok(not exists (select 1 from public.posts where author_id = '46464646-4646-4646-4646-464646464646')
                     and not exists (select 1 from public.walk_sessions where user_id = '46464646-4646-4646-4646-464646464646'),
    '계정 삭제는 러닝이 붙은 글도 함께 지운다');
end $$;
select set_config('request.jwt.claims', '', false);

-- ════════════════════════════════════════════════════════════════════
-- 0047 크루 명함형 — 명함 칸 · 가입 신청서(문구 · 한마디 · 승인/미승인/취소) · 정원 · 모집 쉼 · 주간 목표 · 크루장 넘기기
\echo ''
\echo '── 크루 명함형(0047) ────────────────────────────────────────────'
-- ════════════════════════════════════════════════════════════════════

reset role;
insert into auth.users (id, email, raw_user_meta_data) values
  ('47000000-0000-0000-0000-000000000001', 'leader47@test', '{"full_name":"준호"}'),
  ('47000000-0000-0000-0000-000000000002', 'minsu47@test', '{"full_name":"민수"}'),
  ('47000000-0000-0000-0000-000000000003', 'doyun47@test', '{"full_name":"도윤"}'),
  ('47000000-0000-0000-0000-000000000004', 'jiyeon47@test', '{"full_name":"지연"}'),
  ('47000000-0000-0000-0000-000000000005', 'seoyeon47@test', '{"full_name":"서연"}');
-- 크루장에게 푸시를 받을 폰이 있다(가입 신청 푸시 확인용)
insert into public.push_tokens (token, user_id) values
  ('leader47-token-0000000000000000', '47000000-0000-0000-0000-000000000001');
delete from public.push_outbox;

do $$
begin
  perform pg_temp.ok(to_regclass('public.crew_join_requests') is null,
    '예전 가입 신청 표는 새 신청서 표로 옮기고 지웠다');
  perform pg_temp.ok(not has_table_privilege('authenticated', 'public.crews', 'UPDATE'),
    '크루 표는 앱이 직접 고칠 수 없다(레벨 · 정원은 함수로만)');
  perform pg_temp.ok(not has_table_privilege('authenticated', 'public.crew_applications', 'INSERT')
                     and not has_table_privilege('authenticated', 'public.crew_images', 'INSERT'),
    '신청서 · 대표 사진 표에 직접 쓰지 못한다');
  perform pg_temp.ok(not has_any_column_privilege('authenticated', 'public.crew_members', 'INSERT'),
    '크루 가입은 함수로만 — 멤버 표에 직접 넣어 모집 쉼 · 정원을 건너뛰지 못한다');
  perform pg_temp.ok(
    not has_function_privilege('anon', 'public.crew_apply(uuid, text[], text, uuid)', 'execute')
    and not has_function_privilege('anon', 'public.crew_create_card(text, text, text, integer, text, text, double precision, double precision, integer, integer, text, text[], integer, boolean, integer, uuid)', 'execute')
    and not has_function_privilege('anon', 'public.crew_application_decide(bigint, boolean)', 'execute'),
    '로그인 전에는 만들기 · 신청 · 승인을 못 부른다');
  perform pg_temp.ok(
    has_function_privilege('authenticated', 'public.crew_apply(uuid, text[], text, uuid)', 'execute')
    and has_function_privilege('authenticated', 'public.crew_roster(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'public.crew_check_profile(text, text, text, integer)', 'execute'),
    '앱은 크루 함수를 부르고, 안쪽 검사 함수는 부르지 못한다');
end $$;

set role authenticated;
call pg_temp.login('47000000-0000-0000-0000-000000000001');

do $$
declare v_crew uuid; v_again uuid;
begin
  -- 화·목(2+8) 19:30, 3–5km, 천천히 · 처음도 환영(같은 분위기를 두 번 골라도 한 번), 정원 3, 목표 160km
  v_crew := public.crew_create_card('퇴근런', '퇴근 후 가볍게 한 바퀴', '빨리보다, 꾸준히 달려요.', 1,
    '/9j/4AAQSkZJRgABAQ==', '공덕동', 37.5443, 126.9515, 10, 1170, 'D3_5', array['EASY', 'BEGINNER', 'EASY'],
    3, true, 160, 'aaaaaaaa-0000-0000-0000-000000000047');
  insert into fix (k, v) values ('cc', v_crew::text);
  v_again := public.crew_create_card('퇴근런', '', '', null, null, '', null, null, 0, null, null, '{}', 3, true, null,
    'aaaaaaaa-0000-0000-0000-000000000047');
  perform pg_temp.ok(v_again = v_crew
                     and (select count(*) from public.crews where name = '퇴근런') = 1,
    '같은 요청 키로 다시 만들어도 크루는 하나다');
  perform pg_temp.ok(
    (select leader_name = '준호' and leader_note = '빨리보다, 꾸준히 달려요.' and image_bg = 1 and has_image
            and image_ver = 1 and meet_days = 10 and meet_time = 1170 and run_distance = 'D3_5'
            and moods = array['EASY', 'BEGINNER'] and capacity = 3 and recruiting and weekly_goal_km = 160
            and level is null and join_policy = 'APPROVAL' and member_count = 1 and owned and area = '공덕동'
       from public.crew_feed where id = v_crew),
    '만든 크루가 명함 칸을 모두 가진다 · 가입은 크루장 확인 · 레벨은 비어 있다(새 크루)');
  perform pg_temp.ok((select lat = 37.54 and lng = 126.95 from public.crews where id = v_crew),
    '활동 지역 좌표는 동네 크기(약 1km)로만 남는다 — 보낸 자리 그대로가 아니다');
  perform pg_temp.ok((select data from public.crew_images where crew_id = v_crew) = '/9j/4AAQSkZJRgABAQ==',
    '대표 사진이 크루와 함께 저장된다');
  perform pg_temp.ok(
    (select count(*) from public.crew_members where crew_id = v_crew) = 1,
    '새 크루는 만든 사람 한 명부터 시작한다');
end $$;

call pg_temp.must_fail(
  $q$ select public.crew_create_card('정원 없음', '', '', null, null, '', null, null, 0, null, null, '{}', 0) $q$,
  '정원 0명으로는 만들 수 없다');
call pg_temp.must_fail(
  $q$ select public.crew_create_card('시간만', '', '', null, null, '', null, null, 0, 600, null, '{}', 5) $q$,
  '요일 없이 시간만 정할 수 없다');
call pg_temp.must_fail(
  $q$ select public.crew_create_card('빠른 크루', '', '', null, null, '', null, null, 0, null, null, array['FAST'], 5) $q$,
  '없는 분위기는 고를 수 없다');
call pg_temp.must_fail(
  $q$ select public.crew_create_card('사진 오류', '', '', null, 'hello world, not an image', '', null, null, 0, null, null, '{}', 5) $q$,
  '사진이 아닌 값은 대표 사진이 될 수 없다');
call pg_temp.must_fail(
  $q$ select public.crew_create_card('   ', '', '', null, null, '', null, null, 0, null, null, '{}', 5) $q$,
  '이름 없이는 만들 수 없다');
call pg_temp.must_fail(
  format($q$ update public.crews set level = 9 where id = '%s' $q$, pg_temp.fx('cc')),
  '크루장도 레벨을 직접 적을 수 없다');

-- 민수가 신청한다 — 문구 두 개 · 두 줄 한마디(끝 줄바꿈은 떨어진다)
call pg_temp.login('47000000-0000-0000-0000-000000000002');
do $$
declare v_crew uuid := pg_temp.fx('cc')::uuid; r jsonb; r2 jsonb; r3 jsonb; v_app jsonb;
begin
  r := public.crew_apply(v_crew, array['AFTERWORK', 'EASY'], E'퇴근 후 함께 뛰고 싶어요.\n천천히, 꾸준히 같이 달려요.\n',
    'bbbbbbbb-0000-0000-0000-000000000047');
  perform pg_temp.ok(r->>'result' = 'PENDING' and (r->>'application_id') is not null, '승인제 크루에 신청하면 대기 신청서가 생긴다');
  insert into fix (k, v) values ('cc_minsu', r->>'application_id');
  v_app := public.crew_application((r->>'application_id')::bigint);
  perform pg_temp.ok(v_app->>'message' = E'퇴근 후 함께 뛰고 싶어요.\n천천히, 꾸준히 같이 달려요.'
                     and v_app->'phrases' = '["AFTERWORK", "EASY"]'::jsonb and v_app->>'status' = 'PENDING',
    '고른 문구와 직접 쓴 한마디가 따로 그대로 남는다');
  r2 := public.crew_apply(v_crew, '{}', '다른 한마디', null);
  perform pg_temp.ok(r2->>'application_id' = r->>'application_id' and (r2->>'duplicate')::boolean,
    '기다리는 신청이 있으면 두 번 신청하지 않는다');
  r3 := public.crew_apply(v_crew, '{}', '', 'bbbbbbbb-0000-0000-0000-000000000047');
  perform pg_temp.ok(r3->>'application_id' = r->>'application_id', '같은 요청 키는 같은 신청서다');
  perform pg_temp.ok(
    (select requested and not joined and my_application_status = 'PENDING' and member_count = 1 and pending_count = 0
       from public.crew_feed where id = v_crew),
    '신청한 사람에게는 대기로 보이고 인원은 늘지 않는다');
end $$;

call pg_temp.must_fail(
  format($q$ select * from public.crew_pending_applications('%s') $q$, pg_temp.fx('cc')),
  '크루장이 아니면 신청 목록을 못 본다');
call pg_temp.must_fail(
  format($q$ select public.crew_application_decide(%s, true) $q$, pg_temp.fx('cc_minsu')),
  '신청한 사람이 스스로 승인할 수 없다');

reset role;
do $$
begin
  perform pg_temp.ok(
    (select count(*) = 1 and bool_and(kind = 'CREW_REQUEST' and args->>'name' = '민수' and args->>'crew' = '퇴근런'
                                      and link = 'crew/' || pg_temp.fx('cc') || '/requests')
       from public.push_outbox where user_id = '47000000-0000-0000-0000-000000000001'),
    '가입 신청이 들어오면 크루장에게 푸시가 간다 — 누르면 신청 목록(0086)');
end $$;
set role authenticated;

call pg_temp.login('47000000-0000-0000-0000-000000000001');
do $$
declare v_crew uuid := pg_temp.fx('cc')::uuid; r jsonb;
begin
  perform pg_temp.ok(
    (select pending_count from public.crew_feed where id = v_crew) = 1
    and (select name = '민수' and phrases = array['AFTERWORK', 'EASY'] and message like '퇴근 후 함께%'
           from public.crew_pending_applications(v_crew)),
    '크루장은 기다리는 신청의 문구와 한마디를 본다');
  r := public.crew_application_decide(pg_temp.fx('cc_minsu')::bigint, true);
  perform pg_temp.ok(r->>'status' = 'APPROVED' and (r->>'member_count')::int = 2 and (r->>'pending_count')::int = 0,
    '승인하면 인원이 한 번 늘고 신청은 목록에서 빠진다(1 → 2명)');
end $$;

call pg_temp.must_fail(
  format($q$ select public.crew_application_decide(%s, true) $q$, pg_temp.fx('cc_minsu')),
  '같은 신청을 두 번 승인할 수 없다');

-- 도윤: 신청 → 취소 → 다시 신청(새 신청서)
call pg_temp.login('47000000-0000-0000-0000-000000000003');
do $$
declare v_crew uuid := pg_temp.fx('cc')::uuid; r jsonb; c jsonb; r2 jsonb;
begin
  r := public.crew_apply(v_crew, array['BEGINNER'], '', null);
  c := public.crew_application_cancel((r->>'application_id')::bigint);
  perform pg_temp.ok(c->>'status' = 'CANCELED'
                     and (select not requested and my_application_status = 'CANCELED' from public.crew_feed where id = v_crew),
    '신청을 취소하면 방문자로 돌아간다');
  r2 := public.crew_apply(v_crew, '{}', '다시 신청해요', null);
  perform pg_temp.ok(r2->>'result' = 'PENDING' and r2->>'application_id' <> r->>'application_id',
    '취소한 뒤 다시 신청하면 새 신청서다');
  insert into fix (k, v) values ('cc_doyun', r2->>'application_id');
end $$;

-- 지연: 신청 → 미승인 → 결과 확인
call pg_temp.login('47000000-0000-0000-0000-000000000004');
do $$
declare r jsonb;
begin
  r := public.crew_apply(pg_temp.fx('cc')::uuid, '{}', '러닝이 처음인데 같이 시작하고 싶어요.', null);
  insert into fix (k, v) values ('cc_jiyeon', r->>'application_id');
end $$;
call pg_temp.login('47000000-0000-0000-0000-000000000001');
do $$
declare r jsonb;
begin
  r := public.crew_application_decide(pg_temp.fx('cc_jiyeon')::bigint, false);
  perform pg_temp.ok(r->>'status' = 'DECLINED' and (r->>'member_count')::int = 2,
    '미승인하면 인원은 그대로다(2명)');
end $$;
call pg_temp.login('47000000-0000-0000-0000-000000000004');
do $$
declare v_crew uuid := pg_temp.fx('cc')::uuid;
begin
  perform pg_temp.ok(
    (select my_application_status = 'DECLINED' and not my_application_seen and not joined from public.crew_feed where id = v_crew),
    '신청한 사람은 앱 안에서 미승인 결과를 다시 읽는다');
  perform public.crew_application_seen(pg_temp.fx('cc_jiyeon')::bigint);
  perform pg_temp.ok((select my_application_seen from public.crew_feed where id = v_crew),
    '결과를 봤다고 적으면 같은 결과 화면을 다시 띄우지 않는다');
  perform pg_temp.ok(
    (select count(*) from public.crew_applications where user_id = '47000000-0000-0000-0000-000000000003') = 0,
    '남의 신청서는 보이지 않는다');
end $$;

call pg_temp.must_fail(
  format($q$ select public.crew_application_cancel(%s) $q$, pg_temp.fx('cc_doyun')),
  '남의 신청은 취소할 수 없다');

-- 서연이 신청해 둔다 — 크루장에게만 신청자로 보인다
call pg_temp.login('47000000-0000-0000-0000-000000000005');
do $$
declare r jsonb;
begin
  r := public.crew_apply(pg_temp.fx('cc')::uuid, array['STEADY'], '', null);
  insert into fix (k, v) values ('cc_seoyeon', r->>'application_id');
end $$;
call pg_temp.login('47000000-0000-0000-0000-000000000002');
do $$
begin
  perform pg_temp.ok(
    public.crew_person(pg_temp.fx('cc')::uuid, '47000000-0000-0000-0000-000000000005')->>'role' = 'NONE'
    and public.crew_person(pg_temp.fx('cc')::uuid, '47000000-0000-0000-0000-000000000001')->>'role' = 'OWNER',
    '멤버에게 신청자는 멤버로도 신청자로도 보이지 않는다');
end $$;

call pg_temp.login('47000000-0000-0000-0000-000000000001');
do $$
declare v_crew uuid := pg_temp.fx('cc')::uuid; p jsonb; r jsonb;
begin
  p := public.crew_person(v_crew, '47000000-0000-0000-0000-000000000005');
  perform pg_temp.ok(p->>'role' = 'APPLICANT' and p->'application'->'phrases' = '["STEADY"]'::jsonb,
    '크루장은 신청자를 멤버가 아닌 신청자로 본다');
  -- 정원 3: 준호 · 민수 + 도윤 승인 → 3/3
  r := public.crew_application_decide(pg_temp.fx('cc_doyun')::bigint, true);
  perform pg_temp.ok((r->>'member_count')::int = 3 and (r->>'capacity')::int = 3, '승인하면 2/3 → 3/3');
end $$;

call pg_temp.must_fail(
  format($q$ select public.crew_application_decide(%s, true) $q$, pg_temp.fx('cc_seoyeon')),
  '정원이 찼으면 승인 직전에 막힌다');
call pg_temp.must_fail(
  format($q$ select public.crew_update_recruit('%s', 2, true) $q$, pg_temp.fx('cc')),
  '정원을 지금 인원보다 작게 정할 수 없다');

call pg_temp.login('47000000-0000-0000-0000-000000000004');
call pg_temp.must_fail(
  format($q$ select public.crew_apply('%s', '{}', '다시요', null) $q$, pg_temp.fx('cc')),
  '정원이 찬 크루에는 신청할 수 없다');

call pg_temp.login('47000000-0000-0000-0000-000000000001');
do $$
declare v_crew uuid := pg_temp.fx('cc')::uuid; r jsonb; v_before timestamptz;
begin
  perform pg_temp.ok(
    (select status from public.crew_applications where id = pg_temp.fx('cc_seoyeon')::bigint) = 'PENDING',
    '정원 때문에 막힌 신청은 기다리는 채로 남는다');
  r := public.crew_update_recruit(v_crew, 4, true);
  perform pg_temp.ok((r->>'capacity')::int = 4, '정원을 늘린다');
  r := public.crew_application_decide(pg_temp.fx('cc_seoyeon')::bigint, true);
  perform pg_temp.ok((r->>'member_count')::int = 4, '늘린 정원 안에서 승인된다(4/4)');

  -- 모집 멈춤 → 크루장 · 멤버는 그대로
  select recruit_changed_at into v_before from public.crews where id = v_crew;
  r := public.crew_set_recruiting(v_crew, false);
  perform pg_temp.ok(
    (select not recruiting and owned and member_count = 4 from public.crew_feed where id = v_crew),
    '모집을 멈춰도 크루장은 관리하고 멤버 수는 그대로다');
  perform public.crew_set_recruiting(v_crew, true);
  perform pg_temp.ok((select recruiting and recruit_changed_at >= v_before from public.crew_feed where id = v_crew),
    '모집을 다시 시작한다');
  perform public.crew_set_recruiting(v_crew, false);
end $$;

call pg_temp.login('47000000-0000-0000-0000-000000000004');
call pg_temp.must_fail(
  format($q$ select public.crew_apply('%s', '{}', '', null) $q$, pg_temp.fx('cc')),
  '모집을 쉬는 크루에는 신청할 수 없다');
call pg_temp.must_fail(
  format($q$ insert into public.crew_members (crew_id, user_id, role)
             values ('%s', '47000000-0000-0000-0000-000000000004', 'MEMBER') $q$, pg_temp.fx('cc')),
  '멤버 표에 직접 넣어서도 들어갈 수 없다');

-- 이번 주 크루 러닝: 민수 12.6km · 도윤 5km. 무효 · 지난주 · 멤버 아닌 사람 · 크루로 안 달린 러닝은 세지 않는다
reset role;
insert into public.walk_sessions (user_id, started_at, ended_at, duration_sec, steps, distance_meters, verdict, crew_id)
select u, greatest(public.crew_week_start(), now() - interval '10 minutes') + (n || ' seconds')::interval,
       greatest(public.crew_week_start(), now() - interval '10 minutes') + (n + 60 || ' seconds')::interval,
       60, 100, m, v, c
  from (values
    ('47000000-0000-0000-0000-000000000002'::uuid, 1, 12600::double precision, 'CLEAN', pg_temp.fx('cc')::uuid),
    ('47000000-0000-0000-0000-000000000003'::uuid, 2, 5000, 'CLEAN', pg_temp.fx('cc')::uuid),
    ('47000000-0000-0000-0000-000000000002'::uuid, 3, 10000, 'VOID', pg_temp.fx('cc')::uuid),
    ('47000000-0000-0000-0000-000000000004'::uuid, 4, 3000, 'CLEAN', pg_temp.fx('cc')::uuid),
    ('47000000-0000-0000-0000-000000000005'::uuid, 5, 7000, 'CLEAN', null::uuid)
  ) as t(u, n, m, v, c);
insert into public.walk_sessions (user_id, started_at, ended_at, duration_sec, steps, distance_meters, verdict, crew_id)
values ('47000000-0000-0000-0000-000000000002', public.crew_week_start() - interval '1 day',
        public.crew_week_start() - interval '1 day' + interval '30 minutes', 1800, 3000, 9000, 'CLEAN', pg_temp.fx('cc')::uuid);
set role authenticated;

call pg_temp.login('47000000-0000-0000-0000-000000000003');
do $$
declare v_crew uuid := pg_temp.fx('cc')::uuid; l jsonb;
begin
  perform pg_temp.ok(
    (select abs(week_km - 17.6) < 0.001 and week_runners = 2 from public.crew_feed where id = v_crew),
    '이번 주 목표 거리는 지금 멤버의 크루 러닝만 센다(12.6 + 5 = 17.6km, 2명)');
  l := public.crew_level(v_crew);
  perform pg_temp.ok(l->'level' = 'null'::jsonb and abs((l->>'week_km')::float - 17.6) < 0.001
                     and (l->>'week_runners')::int = 2 and (l->>'member_count')::int = 4,
    '레벨 안내는 레벨(없음)과 이번 주 활동을 따로 읽는다');
  perform pg_temp.ok(
    (select array_agg(name order by ord) = array['준호', '민수', '도윤', '서연']
       from (select name, row_number() over () as ord from public.crew_roster(v_crew)) x)
    and (select abs(week_km - 12.6) < 0.001 from public.crew_roster(v_crew) where name = '민수'),
    '멤버 목록은 크루장이 먼저, 멤버마다 이번 주 크루 러닝 거리를 준다');
end $$;

call pg_temp.login('47000000-0000-0000-0000-000000000001');
do $$
declare v_crew uuid := pg_temp.fx('cc')::uuid; g jsonb;
begin
  g := public.crew_set_goal(v_crew, 200);
  perform pg_temp.ok((g->>'weekly_goal_km')::int = 200 and abs((g->>'week_km')::float - 17.6) < 0.001,
    '목표를 바꿔도 이미 달린 거리는 그대로다');
  g := public.crew_set_goal(v_crew, null);
  perform pg_temp.ok((select weekly_goal_km is null from public.crew_feed where id = v_crew), '목표를 비울 수 있다');
  perform public.crew_set_goal(v_crew, 160);
end $$;

call pg_temp.must_fail(
  format($q$ select public.crew_set_goal('%s', 0) $q$, pg_temp.fx('cc')),
  '목표는 1km 이상이다');

-- 소개 · 모임 고치기 — 사진 바꾸기 · 지우기는 버전을 올린다
do $$
declare v_crew uuid := pg_temp.fx('cc')::uuid; r jsonb;
begin
  r := public.crew_update_profile(v_crew, '퇴근런', '퇴근 후 한 바퀴', '처음이어도 편하게 함께해요.', 2, 'REMOVE', null);
  perform pg_temp.ok((r->>'image_ver')::int = 2 and not (r->>'has_image')::boolean
                     and not exists (select 1 from public.crew_images where crew_id = v_crew),
    '사진을 지우면 이름 이미지로 돌아가고 버전이 오른다');
  r := public.crew_update_profile(v_crew, '퇴근런', '퇴근 후 한 바퀴', '처음이어도 편하게 함께해요.', 2, 'SET', 'iVBORw0KGgoAAAANSUhEUg==');
  perform pg_temp.ok((r->>'image_ver')::int = 3 and (r->>'has_image')::boolean, '새 사진을 넣는다');
  perform public.crew_update_running(v_crew, '도화동', 37.5401, 126.9496, 0, null, null, '{}');
  perform pg_temp.ok(
    (select area = '도화동' and meet_days = 0 and meet_time is null and run_distance is null and moods = '{}'
            and tagline = '퇴근 후 한 바퀴' and image_bg = 2 from public.crew_feed where id = v_crew),
    '정기 일정 없음 · 분위기 없음으로도 저장된다');
  perform pg_temp.ok((select lat = 37.54 and lng = 126.95 from public.crews where id = v_crew),
    '지역을 고쳐도 좌표는 동네 크기로 남는다');
end $$;

-- 크루장 넘기기 — 민수가 크루장, 준호는 일반 멤버로 남는다
call pg_temp.must_fail(
  format($q$ select public.crew_transfer_owner('%s', '47000000-0000-0000-0000-000000000004') $q$, pg_temp.fx('cc')),
  '멤버가 아닌 사람(미승인 신청자)에게는 넘길 수 없다');
do $$
declare v_crew uuid := pg_temp.fx('cc')::uuid; r jsonb;
begin
  r := public.crew_transfer_owner(v_crew, '47000000-0000-0000-0000-000000000002');
  perform pg_temp.ok(r->>'leader_name' = '민수'
                     and (select not owned and joined and leader_name = '민수' from public.crew_feed where id = v_crew)
                     and (select role from public.crew_members where crew_id = v_crew
                           and user_id = '47000000-0000-0000-0000-000000000001') = 'MEMBER',
    '크루장을 넘기면 나는 일반 멤버가 된다');
end $$;
call pg_temp.must_fail(
  format($q$ select public.crew_set_recruiting('%s', true) $q$, pg_temp.fx('cc')),
  '넘긴 뒤에는 모집을 관리할 수 없다');
call pg_temp.must_fail(
  format($q$ select * from public.crew_pending_applications('%s') $q$, pg_temp.fx('cc')),
  '넘긴 뒤에는 신청을 볼 수 없다');

call pg_temp.login('47000000-0000-0000-0000-000000000002');
do $$
declare v_crew uuid := pg_temp.fx('cc')::uuid; r jsonb;
begin
  perform pg_temp.ok((select owned from public.crew_feed where id = v_crew), '새 크루장이 관리한다');
  r := public.crew_member_remove(v_crew, '47000000-0000-0000-0000-000000000003');
  perform pg_temp.ok((r->>'member_count')::int = 3, '멤버를 내보내면 인원이 줄어든다(4 → 3)');
end $$;
call pg_temp.must_fail(
  format($q$ select public.crew_member_remove('%s', '47000000-0000-0000-0000-000000000002') $q$, pg_temp.fx('cc')),
  '크루장 자신은 내보낼 수 없다');
call pg_temp.must_fail(
  format($q$ select public.crew_leave('%s') $q$, pg_temp.fx('cc')),
  '크루장은 넘기기 전에 나갈 수 없다');

call pg_temp.login('47000000-0000-0000-0000-000000000005');
do $$
begin
  perform public.crew_leave(pg_temp.fx('cc')::uuid);
  perform pg_temp.ok((select not joined and member_count = 2 from public.crew_feed where id = pg_temp.fx('cc')::uuid),
    '멤버가 나가면 인원이 줄고 방문자로 보인다');
end $$;
call pg_temp.must_fail(
  format($q$ select public.crew_dissolve('%s') $q$, pg_temp.fx('cc')),
  '크루장이 아니면 해산할 수 없다');

call pg_temp.login('47000000-0000-0000-0000-000000000002');
do $$
declare v_crew uuid := pg_temp.fx('cc')::uuid;
begin
  perform public.crew_dissolve(v_crew);
  perform pg_temp.ok(not exists (select 1 from public.crew_feed where id = v_crew)
                     and not exists (select 1 from public.crew_applications where crew_id = v_crew),
    '해산하면 목록에서 사라지고 신청서도 함께 지워진다');
end $$;

reset role;
do $$
begin
  perform pg_temp.ok(not exists (select 1 from public.crew_images where crew_id = pg_temp.fx('cc')::uuid),
    '해산한 크루의 대표 사진도 지워진다');
end $$;
delete from public.push_tokens where token = 'leader47-token-0000000000000000';
select set_config('request.jwt.claims', '', false);

-- ════════════════════════════════════════════════════════════════════
-- 0048 크루 채팅 — 크루마다 방 하나 · 지금 멤버만 · 요청 키로 한 번 · 삭제/숨김이 인용 · 검색 · 사진에도 · 공지 고정 하나
\echo ''
\echo '── 크루 채팅(0048) ──────────────────────────────────────────────'
-- ════════════════════════════════════════════════════════════════════

reset role;
insert into auth.users (id, email, raw_user_meta_data) values
  ('49000000-0000-0000-0000-000000000001', 'leader48@test', '{"full_name":"준호"}'),
  ('49000000-0000-0000-0000-000000000002', 'doyun48@test', '{"full_name":"도윤"}'),
  ('49000000-0000-0000-0000-000000000003', 'minsu48@test', '{"full_name":"민수"}'),
  ('49000000-0000-0000-0000-000000000004', 'jiyeon48@test', '{"full_name":"지연"}');
-- 도윤 · 민수는 푸시를 받을 폰이 있다
insert into public.push_tokens (token, user_id) values
  ('doyun48-token-00000000000000000', '49000000-0000-0000-0000-000000000002'),
  ('minsu48-token-00000000000000000', '49000000-0000-0000-0000-000000000003');
delete from public.push_outbox;

do $$
begin
  perform pg_temp.ok(
    not has_table_privilege('authenticated', 'public.crew_chat_messages', 'SELECT')
    and not has_table_privilege('authenticated', 'public.crew_chat_messages', 'INSERT')
    and not has_table_privilege('authenticated', 'public.crew_chat_notices', 'SELECT')
    and not has_table_privilege('authenticated', 'public.crew_chat_images', 'SELECT')
    and not has_table_privilege('authenticated', 'public.crew_chat_reads', 'UPDATE'),
    '채팅 표는 앱이 직접 읽고 쓰지 못한다(함수로만)');
  perform pg_temp.ok(
    not has_function_privilege('anon', 'public.crew_chat_send(uuid, uuid, text, bigint, text)', 'execute')
    and not has_function_privilege('anon', 'public.crew_chat_sync(uuid, bigint)', 'execute')
    and has_function_privilege('authenticated', 'public.crew_chat_send(uuid, uuid, text, bigint, text)', 'execute')
    and not has_function_privilege('authenticated', 'public.crew_chat_next_rev(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'public.crew_chat_member(uuid, boolean)', 'execute'),
    '로그인 전에는 채팅 함수를 못 부르고, 안쪽 도움 함수는 앱이 부르지 못한다');
end $$;

set role authenticated;
call pg_temp.login('49000000-0000-0000-0000-000000000001');
do $$
declare v_crew uuid;
begin
  v_crew := public.crew_create_card('퇴근런', '퇴근 후 한 바퀴', '', null, null, '공덕동', null, null, 0, null, null, '{}', 30);
  insert into fix (k, v) values ('ch', v_crew::text);
end $$;

reset role;
do $$
begin
  perform pg_temp.ok(exists (select 1 from public.crew_chat_rooms r where r.crew_id = pg_temp.fx('ch')::uuid),
    '크루를 만들면 방이 함께 생긴다');
end $$;
insert into public.crew_members (crew_id, user_id, role) values
  (pg_temp.fx('ch')::uuid, '49000000-0000-0000-0000-000000000002', 'MEMBER'),
  (pg_temp.fx('ch')::uuid, '49000000-0000-0000-0000-000000000003', 'MEMBER');
set role authenticated;

-- 크루장만 있던 방 — 혼자여도 인사를 남길 수 있다
call pg_temp.login('49000000-0000-0000-0000-000000000001');
do $$
declare v_crew uuid := pg_temp.fx('ch')::uuid; r jsonb; s jsonb; v_rooms jsonb;
begin
  s := public.crew_chat_sync(v_crew, null);
  perform pg_temp.ok((s->>'reset')::boolean and jsonb_array_length(s->'messages') = 0
                     and s->'room'->>'role' = 'OWNER' and (s->'room'->>'member_count')::int = 3
                     and s->'room'->>'name' = '퇴근런' and (s->'room'->>'notify')::boolean,
    '처음 열면 방 정보(이름 · 크루장 · 지금 인원 3명 · 내 알림 켜짐)와 빈 대화');
  r := public.crew_chat_send(v_crew, 'c0000000-0000-0000-0000-000000000001', E'  오늘은 공덕역 2번 출구에서\n만나요. 7시 30분에 출발해요!  ');
  insert into fix (k, v) values ('m1', r->>'id');
  perform pg_temp.ok(r->>'body' = E'오늘은 공덕역 2번 출구에서\n만나요. 7시 30분에 출발해요!'
                     and r->>'state' = 'VISIBLE' and r->>'kind' = 'TEXT'
                     and r->>'client_id' = 'c0000000-0000-0000-0000-000000000001'
                     and (r->>'can_delete')::boolean,
    '보낸 글은 앞뒤 공백을 떼고 여러 줄을 지킨다 · 내 요청 키와 삭제 가능 여부가 온다');
  s := public.crew_chat_send(v_crew, 'c0000000-0000-0000-0000-000000000001', '다른 글');
  perform pg_temp.ok(s->>'id' = r->>'id'
                     and jsonb_array_length(public.crew_chat_sync(v_crew, null)->'messages') = 1,
    '같은 요청 키로 다시 보내면 처음 메시지 하나다(재전송 중복 없음)');
end $$;

call pg_temp.must_fail(
  format($q$ select public.crew_chat_send('%s', 'c0000000-0000-0000-0000-0000000000ff', E'  \n ') $q$, pg_temp.fx('ch')),
  '공백만 있으면 보낼 수 없다');

-- 도윤(크루원)
call pg_temp.login('49000000-0000-0000-0000-000000000002');
do $$
declare v_crew uuid := pg_temp.fx('ch')::uuid; r jsonb; s jsonb; v_rooms jsonb; v_room jsonb;
begin
  v_rooms := public.crew_chat_rooms();
  v_room := v_rooms->0;
  perform pg_temp.ok(jsonb_array_length(v_rooms) = 1 and v_room->>'crew_id' = v_crew::text
                     and v_room->>'role' = 'MEMBER' and (v_room->>'member_count')::int = 3,
    '대화 목록에는 내가 가입한 크루만 보인다(내 역할 · 지금 인원)');
  s := public.crew_chat_sync(v_crew, null);
  perform pg_temp.ok(jsonb_array_length(s->'messages') = 1 and s->'messages'->0->>'client_id' is null
                     and not (s->'messages'->0->>'can_delete')::boolean
                     and s->'room'->>'owner_id' = '49000000-0000-0000-0000-000000000001',
    '남의 메시지에는 요청 키 · 삭제 가능이 오지 않는다 · 크루장 표시는 방 정보의 크루장으로');
  insert into fix (k, v) values ('rev_a', s->>'last_rev');
  r := public.crew_chat_send(v_crew, 'c0000000-0000-0000-0000-000000000002', '좋아요! 저는 5분 정도 먼저 가 있을게요.');
  insert into fix (k, v) values ('m2', r->>'id');
  s := public.crew_chat_sync(v_crew, pg_temp.fx('rev_a')::bigint);
  perform pg_temp.ok(not (s->>'reset')::boolean and jsonb_array_length(s->'messages') = 1
                     and s->'messages'->0->>'id' = r->>'id',
    '따라오기는 마지막 변경 번호 뒤의 것만 준다');
end $$;

-- 민수가 도윤의 글에 답장
call pg_temp.login('49000000-0000-0000-0000-000000000003');
do $$
declare v_crew uuid := pg_temp.fx('ch')::uuid; r jsonb;
begin
  r := public.crew_chat_send(v_crew, 'c0000000-0000-0000-0000-000000000003', '네, 2번 출구에서 뵐게요.', pg_temp.fx('m2')::bigint);
  insert into fix (k, v) values ('m3', r->>'id');
  perform pg_temp.ok(r->'reply'->>'id' = pg_temp.fx('m2') and r->'reply'->>'author_name' = '도윤'
                     and r->'reply'->>'body' = '좋아요! 저는 5분 정도 먼저 가 있을게요.' and r->'reply'->>'state' = 'VISIBLE',
    '답장은 원문(보낸 사람 · 내용 일부)을 함께 싣는다');
  r := public.crew_chat_send(v_crew, 'c0000000-0000-0000-0000-000000000004', '공덕역에서 출발하나요? 100%_확실?');
  insert into fix (k, v) values ('m4', r->>'id');
end $$;

call pg_temp.must_fail(
  format($q$ select public.crew_chat_delete(%s) $q$, pg_temp.fx('m2')),
  '남의 메시지는 지울 수 없다');
call pg_temp.must_fail(
  format($q$ select public.crew_chat_hide(%s) $q$, pg_temp.fx('m2')),
  '크루원은 메시지를 숨길 수 없다(크루장만)');
call pg_temp.must_fail(
  format($q$ select public.crew_chat_notice_save('%s', null, '몰래 공지', '', true) $q$, pg_temp.fx('ch')),
  '크루원은 공지를 올릴 수 없다');
call pg_temp.must_fail(
  format($q$ select public.crew_chat_report(%s, 'SPAM') $q$, pg_temp.fx('m3')),
  '내 메시지는 신고하지 않는다');
call pg_temp.must_fail(
  format($q$ select public.crew_chat_report(%s, 'NOPE') $q$, pg_temp.fx('m2')),
  '정해진 신고 사유만 받는다');

do $$
begin
  perform public.crew_chat_report(pg_temp.fx('m2')::bigint, 'ABUSE');
  perform public.crew_chat_report(pg_temp.fx('m2')::bigint, 'ABUSE');
  perform pg_temp.ok(
    (select count(*) from public.crew_chat_search(pg_temp.fx('ch')::uuid, '100%_') x) = 1
    and jsonb_array_length(public.crew_chat_search(pg_temp.fx('ch')::uuid, '100%_')) = 1
    and jsonb_array_length(public.crew_chat_search(pg_temp.fx('ch')::uuid, '0%')) = 1
    and jsonb_array_length(public.crew_chat_search(pg_temp.fx('ch')::uuid, '공덕역')) = 2
    and jsonb_array_length(public.crew_chat_search(pg_temp.fx('ch')::uuid, '내일 아침')) = 0,
    '대화 검색은 이 방의 글에서 찾고(%, _ 는 글자 그대로), 없으면 빈 결과');
end $$;

reset role;
do $$
begin
  perform pg_temp.ok((select count(*) from public.content_reports r
                       where r.target_type = 'CHAT' and r.target_id = pg_temp.fx('m2') and r.reason = 'ABUSE') = 1,
    '채팅 신고는 신고함에 한 건으로 쌓인다');
end $$;
set role authenticated;

-- 도윤이 내 메시지를 지운다 → 민수의 답장 인용도 삭제 상태로 바뀐다
call pg_temp.login('49000000-0000-0000-0000-000000000002');
do $$
declare v_crew uuid := pg_temp.fx('ch')::uuid; r jsonb; s jsonb; v_reply jsonb; v_before bigint;
begin
  v_before := (public.crew_chat_sync(v_crew, null)->>'last_rev')::bigint;
  r := public.crew_chat_delete(pg_temp.fx('m2')::bigint);
  perform pg_temp.ok(r->>'state' = 'DELETED' and r->>'body' is null and not (r->>'can_delete')::boolean
                     and (r->>'seq')::bigint < v_before,
    '내 메시지를 지우면 내용 대신 삭제 표시(순서 · 시간은 그대로)');
  s := public.crew_chat_sync(v_crew, v_before);
  select m into v_reply from jsonb_array_elements(s->'messages') m where m->>'id' = pg_temp.fx('m3');
  perform pg_temp.ok(v_reply is not null and v_reply->'reply'->>'state' = 'DELETED' and v_reply->'reply'->>'body' is null,
    '지운 원문을 인용한 답장도 다시 내려오고, 인용 내용은 보이지 않는다');
  perform pg_temp.ok(jsonb_array_length(public.crew_chat_search(v_crew, '5분 정도')) = 0,
    '지운 메시지는 검색에서도 빠진다');
end $$;

-- 사진 — 방에 들어갈 수 있는 사람만 크게 본다
do $$
declare v_crew uuid := pg_temp.fx('ch')::uuid; r jsonb;
begin
  r := public.crew_chat_send(v_crew, 'c0000000-0000-0000-0000-000000000005', '크루 사진 이걸로 어때요?', null, '/9j/4AAQSkZJRgABAQ==');
  insert into fix (k, v) values ('m5', r->>'id');
  perform pg_temp.ok(r->>'kind' = 'IMAGE' and (r->>'has_image')::boolean and r->>'body' = '크루 사진 이걸로 어때요?'
                     and public.crew_chat_image((r->>'id')::bigint) = '/9j/4AAQSkZJRgABAQ==',
    '사진과 설명은 한 메시지 · 크루원은 원본을 받는다');
end $$;
call pg_temp.must_fail(
  format($q$ select public.crew_chat_send('%s', 'c0000000-0000-0000-0000-000000000006', '', null, 'not-an-image') $q$, pg_temp.fx('ch')),
  '사진이 아닌 값은 보낼 수 없다');

-- 지연(방 밖의 사람)
call pg_temp.login('49000000-0000-0000-0000-000000000004');
call pg_temp.must_fail(format($q$ select public.crew_chat_sync('%s', null) $q$, pg_temp.fx('ch')), '멤버가 아니면 대화를 읽을 수 없다');
call pg_temp.must_fail(format($q$ select public.crew_chat_send('%s', 'c0000000-0000-0000-0000-000000000007', '안녕하세요') $q$, pg_temp.fx('ch')), '멤버가 아니면 보낼 수 없다');
call pg_temp.must_fail(format($q$ select public.crew_chat_image(%s) $q$, pg_temp.fx('m5')), '멤버가 아니면 사진을 받을 수 없다');
call pg_temp.must_fail(format($q$ select public.crew_chat_search('%s', '공덕') $q$, pg_temp.fx('ch')), '멤버가 아니면 검색할 수 없다');
call pg_temp.must_fail(format($q$ select public.crew_chat_notices('%s') $q$, pg_temp.fx('ch')), '멤버가 아니면 공지를 볼 수 없다');
do $$
begin
  perform pg_temp.ok(jsonb_array_length(public.crew_chat_rooms()) = 0, '가입한 크루가 없으면 대화 목록이 비어 있다');
end $$;

-- 크루장 · 공지와 숨김
call pg_temp.login('49000000-0000-0000-0000-000000000001');
do $$
declare v_crew uuid := pg_temp.fx('ch')::uuid; n1 jsonb; n2 jsonb; again jsonb; r jsonb; s jsonb; v_line bigint;
begin
  n1 := public.crew_chat_notice_save(v_crew, null, '오늘 같이 달려요', E'오늘 저녁 7시 30분에 출발해요.\n\n공덕역 2번 출구에서 만나요.', true,
    'd0000000-0000-0000-0000-000000000001');
  again := public.crew_chat_notice_save(v_crew, null, '오늘 같이 달려요', '', true, 'd0000000-0000-0000-0000-000000000001');
  perform pg_temp.ok(again->>'id' = n1->>'id'
                     and (select count(*) from jsonb_array_elements(public.crew_chat_sync(v_crew, null)->'messages') m
                           where m->>'event' = 'NOTICE_CREATED') = 1,
    '같은 요청 키로 다시 올려도 공지 하나 · 대화의 등록 안내도 한 줄');
  s := public.crew_chat_sync(v_crew, null);
  perform pg_temp.ok(s->'room'->'pinned'->>'id' = n1->>'id' and (s->'room'->>'notice_count')::int = 1
                     and exists (select 1 from jsonb_array_elements(s->'messages') m
                                  where m->>'kind' = 'SYSTEM' and m->>'event' = 'NOTICE_CREATED' and m->>'event_name' = '준호'),
    '고정 공지가 방 위에 오고, 대화에 "준호 님이 새 공지를 등록했어요." 한 줄');
  n2 := public.crew_chat_notice_save(v_crew, null, '오늘은 러닝을 쉬어요', '오늘은 비가 와서 러닝을 쉬어요.', true);
  perform pg_temp.ok((select not (x->>'pinned')::boolean from jsonb_array_elements(public.crew_chat_notices(v_crew)) x
                        where x->>'id' = n1->>'id')
                     and (n2->>'pinned')::boolean
                     and jsonb_array_length(public.crew_chat_notices(v_crew)) = 2,
    '새 공지를 고정하면 이전 고정은 풀리고 이전 공지는 목록에 남는다');
  r := public.crew_chat_notice_save(v_crew, (n1->>'id')::bigint, '오늘 같이 달려요', '7시 30분 출발', false);
  perform pg_temp.ok(r->>'body' = '7시 30분 출발' and not (r->>'pinned')::boolean
                     and (select (x->>'pinned')::boolean from jsonb_array_elements(public.crew_chat_notices(v_crew)) x
                           where x->>'id' = n2->>'id'),
    '공지를 고쳐도 다른 공지의 고정은 그대로다');
  perform pg_temp.ok((public.crew_chat_notices(v_crew)->0->>'id') = n2->>'id',
    '공지 모아보기는 고정 공지가 먼저');
  perform public.crew_chat_notice_delete((n2->>'id')::bigint);
  s := public.crew_chat_sync(v_crew, null);
  perform pg_temp.ok(s->'room'->'pinned' = 'null'::jsonb and (s->'room'->>'notice_count')::int = 1
                     and (select count(*) from jsonb_array_elements(s->'messages') m where m->>'kind' <> 'SYSTEM') = 5,
    '공지를 지우면 공지와 고정만 사라지고 대화는 그대로다');

  -- 숨기기 — 민수의 메시지만, 민수는 그대로 멤버
  r := public.crew_chat_hide(pg_temp.fx('m4')::bigint);
  perform pg_temp.ok(r->>'state' = 'HIDDEN' and r->>'body' is null
                     and exists (select 1 from public.crew_members where crew_id = v_crew and user_id = '49000000-0000-0000-0000-000000000003'),
    '크루장이 숨기면 내용은 누구에게도 보내지 않고, 작성자의 소속은 그대로다');
  perform pg_temp.ok(jsonb_array_length(public.crew_chat_search(v_crew, '100%_')) = 0,
    '숨긴 메시지는 검색에서도 빠진다');
end $$;
call pg_temp.must_fail(
  format($q$ select public.crew_chat_hide(%s) $q$, pg_temp.fx('m1')),
  '크루장은 자기 메시지를 숨기지 않는다(삭제로 지운다)');

-- 알림 — 도윤은 이 방 알림을 끈다. 같은 방의 아직 안 나간 알림은 한 줄로 합친다
call pg_temp.login('49000000-0000-0000-0000-000000000002');
do $$
begin
  perform public.crew_chat_notify_set(pg_temp.fx('ch')::uuid, false);
  perform pg_temp.ok(not (public.crew_chat_sync(pg_temp.fx('ch')::uuid, null)->'room'->>'notify')::boolean,
    '내 채팅 알림을 끈다');
end $$;
reset role;
delete from public.push_outbox;
set role authenticated;
call pg_temp.login('49000000-0000-0000-0000-000000000001');
do $$
begin
  perform public.crew_chat_send(pg_temp.fx('ch')::uuid, 'c0000000-0000-0000-0000-000000000011', '천천히 오세요.');
  perform public.crew_chat_send(pg_temp.fx('ch')::uuid, 'c0000000-0000-0000-0000-000000000012', '같이 출발해요.');
end $$;
reset role;
do $$
begin
  perform pg_temp.ok(
    (select count(*) from public.push_outbox where user_id = '49000000-0000-0000-0000-000000000002') = 0
    and (select count(*) from public.push_outbox where user_id = '49000000-0000-0000-0000-000000000003' and kind = 'CREW_CHAT') = 1
    and (select args->>'text' from public.push_outbox where user_id = '49000000-0000-0000-0000-000000000003') = '같이 출발해요.'
    and (select link from public.push_outbox where user_id = '49000000-0000-0000-0000-000000000003') = 'crew-chat/' || pg_temp.fx('ch'),
    '알림을 끈 사람에게는 가지 않고, 켠 사람에게는 같은 방 알림이 최신 한 줄로 합쳐진다');
end $$;
set role authenticated;

-- 읽음 — 민수가 끝까지 읽으면 목록의 미확인 수가 0
call pg_temp.login('49000000-0000-0000-0000-000000000003');
do $$
declare v_crew uuid := pg_temp.fx('ch')::uuid; v_room jsonb; v_last bigint;
begin
  v_room := public.crew_chat_rooms()->0;
  perform pg_temp.ok((v_room->>'unread')::int = 3 and v_room->'last'->>'body' = '같이 출발해요.',
    '목록의 미확인 수는 내가 읽지 않은 남의 메시지만(내 메시지 · 알림 줄 · 삭제 · 숨김은 빼고)');
  v_last := (public.crew_chat_sync(v_crew, null)->>'last_rev')::bigint;
  perform public.crew_chat_read(v_crew, v_last + 100);
  v_room := public.crew_chat_rooms()->0;
  perform pg_temp.ok((v_room->>'unread')::int = 0
                     and (public.crew_chat_sync(v_crew, null)->'room'->>'my_read_seq')::bigint = v_last,
    '읽은 위치는 방의 마지막을 넘지 않고, 다 읽으면 미확인 0');
  perform pg_temp.ok(jsonb_array_length(public.crew_chat_confirm(v_crew,
                       array['c0000000-0000-0000-0000-000000000003', 'c0000000-0000-0000-0000-0000000000ee']::uuid[])) = 1,
    '연결이 끊겼을 때 보내던 메시지는 서버가 받은 것만 확인된다');
end $$;

-- 0056: 보내다 실패해 다시 보낼 알림 줄도, 메시지가 지워지면 아직 보이는 앞 메시지로 바뀐다(없으면 지운다)
reset role;
delete from public.push_outbox;
set role authenticated;
call pg_temp.login('49000000-0000-0000-0000-000000000002');
do $$
begin
  insert into fix (k, v) values ('m21', public.crew_chat_send(pg_temp.fx('ch')::uuid,
    'c0000000-0000-0000-0000-000000000021', '먼저 출발할게요.')->>'id');
end $$;
call pg_temp.login('49000000-0000-0000-0000-000000000001');
do $$
begin
  insert into fix (k, v) values ('m22', public.crew_chat_send(pg_temp.fx('ch')::uuid,
    'c0000000-0000-0000-0000-000000000022', '잘못 보냈어요.')->>'id');
end $$;
reset role;
update public.push_outbox set claimed_at = now() - interval '3 minutes', attempts = 1
 where user_id = '49000000-0000-0000-0000-000000000003' and kind = 'CREW_CHAT';
set role authenticated;
do $$
begin
  perform public.crew_chat_delete(pg_temp.fx('m22')::bigint);
end $$;
reset role;
do $$
begin
  perform pg_temp.ok(
    (select count(*) from public.push_outbox
      where user_id = '49000000-0000-0000-0000-000000000003' and kind = 'CREW_CHAT' and sent_at is null) = 1
    and (select args->>'text' from public.push_outbox
          where user_id = '49000000-0000-0000-0000-000000000003' and kind = 'CREW_CHAT') = '먼저 출발할게요.',
    '지운 메시지의 알림 줄(보내다 실패한 줄 포함)은 아직 보이는 앞 메시지로 바뀐다 (0056)');
end $$;
set role authenticated;
do $$
begin
  perform public.crew_chat_hide(pg_temp.fx('m21')::bigint);
end $$;
reset role;
do $$
begin
  perform pg_temp.ok(
    (select count(*) from public.push_outbox
      where user_id = '49000000-0000-0000-0000-000000000003' and kind = 'CREW_CHAT') = 0,
    '알릴 메시지가 모두 가려지면 알림 줄을 지운다 (0056)');
end $$;
set role authenticated;
-- 0056: 보내다 실패한 줄(옛 메시지)과 새 메시지로 기다리는 줄이 함께 있을 때 옛 메시지가 지워지면 실패한 줄은 지운다
--       (가장 새 메시지로 고치면 기다리는 줄과 같은 메시지 알림이 두 번 갔다)
call pg_temp.login('49000000-0000-0000-0000-000000000002');
do $$
begin
  insert into fix (k, v) values ('m24', public.crew_chat_send(pg_temp.fx('ch')::uuid,
    'c0000000-0000-0000-0000-000000000024', '지울 메시지예요.')->>'id');
end $$;
reset role;
update public.push_outbox set claimed_at = now() - interval '3 minutes', attempts = 1
 where user_id = '49000000-0000-0000-0000-000000000003' and kind = 'CREW_CHAT';
set role authenticated;
call pg_temp.login('49000000-0000-0000-0000-000000000001');
do $$
begin
  perform public.crew_chat_send(pg_temp.fx('ch')::uuid, 'c0000000-0000-0000-0000-000000000025', '새 소식이에요.');
end $$;
call pg_temp.login('49000000-0000-0000-0000-000000000002');
do $$
begin
  perform public.crew_chat_delete(pg_temp.fx('m24')::bigint);
end $$;
reset role;
do $$
begin
  perform pg_temp.ok(
    (select count(*) from public.push_outbox
      where user_id = '49000000-0000-0000-0000-000000000003' and kind = 'CREW_CHAT' and sent_at is null) = 1
    and (select args->>'text' from public.push_outbox
          where user_id = '49000000-0000-0000-0000-000000000003' and kind = 'CREW_CHAT') = '새 소식이에요.',
    '지운 메시지의 실패한 알림 줄은 새 메시지로 기다리는 줄이 있으면 지운다 — 같은 알림이 두 번 가지 않는다 (0056)');
end $$;
set role authenticated;
call pg_temp.login('49000000-0000-0000-0000-000000000001');
-- 내보내기 직전에 민수에게 알림이 하나 기다리고 있다
do $$
begin
  perform public.crew_chat_send(pg_temp.fx('ch')::uuid, 'c0000000-0000-0000-0000-000000000023', '곧 시작해요.');
end $$;

-- 크루장이 민수를 내보낸다 → 대화에 한 줄, 민수는 바로 참여 종료
call pg_temp.login('49000000-0000-0000-0000-000000000001');
do $$
declare v_crew uuid := pg_temp.fx('ch')::uuid; s jsonb;
begin
  perform public.crew_member_remove(v_crew, '49000000-0000-0000-0000-000000000003');
  s := public.crew_chat_sync(v_crew, null);
  perform pg_temp.ok((s->'room'->>'member_count')::int = 2
                     and s->'messages'->-1->>'event' = 'MEMBER_LEFT' and s->'messages'->-1->>'event_name' = '민수',
    '내보내면 인원이 줄고 대화에 "민수 님이 크루에서 나갔어요." 한 줄');
end $$;
call pg_temp.login('49000000-0000-0000-0000-000000000003');
call pg_temp.must_fail(format($q$ select public.crew_chat_sync('%s', null) $q$, pg_temp.fx('ch')), '내보내진 사람은 바로 대화를 읽을 수 없다');
call pg_temp.must_fail(format($q$ select public.crew_chat_image(%s) $q$, pg_temp.fx('m5')), '내보내진 사람은 사진도 받을 수 없다');
do $$
begin
  perform pg_temp.ok(jsonb_array_length(public.crew_chat_rooms()) = 0, '내보내진 사람의 대화 목록에서 방이 빠진다');
end $$;
reset role;
do $$
begin
  perform pg_temp.ok(
    (select count(*) from public.push_outbox
      where user_id = '49000000-0000-0000-0000-000000000003' and kind = 'CREW_CHAT' and sent_at is null) = 0,
    '내보내진 사람에게 기다리던 크루 채팅 알림은 보내지 않는다 (0056)');
end $$;
set role authenticated;

-- 크루장을 넘기면 숨기기 · 공지는 새 크루장만
call pg_temp.login('49000000-0000-0000-0000-000000000001');
do $$
begin
  perform public.crew_transfer_owner(pg_temp.fx('ch')::uuid, '49000000-0000-0000-0000-000000000002');
end $$;
call pg_temp.must_fail(
  format($q$ select public.crew_chat_notice_save('%s', null, '넘긴 뒤 공지', '', false) $q$, pg_temp.fx('ch')),
  '크루장을 넘긴 뒤에는 공지를 올릴 수 없다(크루원으로 돌아간다)');
do $$
begin
  perform pg_temp.ok((public.crew_chat_sync(pg_temp.fx('ch')::uuid, null)->'room'->>'role') = 'MEMBER',
    '넘긴 사람은 크루원으로 계속 대화한다');
end $$;

-- 해산하면 방과 대화 · 공지 · 사진이 함께 사라진다
call pg_temp.login('49000000-0000-0000-0000-000000000002');
do $$
begin
  perform public.crew_dissolve(pg_temp.fx('ch')::uuid);
end $$;
reset role;
do $$
begin
  perform pg_temp.ok(
    not exists (select 1 from public.crew_chat_rooms where crew_id = pg_temp.fx('ch')::uuid)
    and not exists (select 1 from public.crew_chat_messages where crew_id = pg_temp.fx('ch')::uuid)
    and not exists (select 1 from public.crew_chat_images where message_id = pg_temp.fx('m5')::bigint),
    '해산하면 방 · 대화 · 사진이 함께 지워진다');
end $$;
delete from public.push_tokens where token in ('doyun48-token-00000000000000000', 'minsu48-token-00000000000000000');
delete from public.push_outbox;
select set_config('request.jwt.claims', '', false);

-- ════════════════════════════════════════════════════════════════════
\echo '── 크루 홈(0049) ────────────────────────────────────────────────'
-- ════════════════════════════════════════════════════════════════════

reset role;
insert into auth.users (id, email, raw_user_meta_data) values
  ('4a000000-0000-0000-0000-000000000001', 'leader49@test', '{"full_name":"준호"}'),
  ('4a000000-0000-0000-0000-000000000002', 'doyun49@test', '{"full_name":"도윤"}'),
  ('4a000000-0000-0000-0000-000000000003', 'minsu49@test', '{"full_name":"민수"}'),
  ('4a000000-0000-0000-0000-000000000004', 'jiyeon49@test', '{"full_name":"지연"}'),
  ('4a000000-0000-0000-0000-000000000005', 'outside49@test', '{"full_name":"바깥"}');

do $$
begin
  perform pg_temp.ok(
    not has_table_privilege('authenticated', 'public.flash_declines', 'SELECT')
    and not has_table_privilege('authenticated', 'public.flash_declines', 'INSERT'),
    '불참 표는 앱이 직접 읽고 쓰지 못한다(함수로만)');
  perform pg_temp.ok(
    not has_function_privilege('anon', 'public.crew_home(uuid)', 'execute')
    and not has_function_privilege('anon', 'public.crew_meeting_respond(bigint, boolean)', 'execute')
    and has_function_privilege('authenticated', 'public.crew_week(uuid, date)', 'execute')
    and has_function_privilege('authenticated', 'public.crew_meeting_respond(bigint, boolean)', 'execute')
    and not has_function_privilege('authenticated', 'public.crew_home_member(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'public.crew_meeting_json(public.posts, uuid)', 'execute')
    and not has_function_privilege('authenticated', 'public.crew_week_bounds(date)', 'execute')
    and not has_function_privilege('authenticated', 'public.crew_run_route(text)', 'execute'),
    '로그인 전에는 크루 홈 함수를 못 부르고, 안쪽 도움 함수는 앱이 부르지 못한다');
end $$;

set role authenticated;
call pg_temp.login('4a000000-0000-0000-0000-000000000001');
do $$
declare v_crew uuid; v_a bigint; v_b bigint; v_free bigint;
begin
  v_crew := public.crew_create_card('퇴근런', '퇴근 후 가볍게 한 바퀴', '천천히 같이 달려요', null, null, '공덕동', null, null, 0, null, null,
                                    '{}', 30, true, 160);
  insert into fix (k, v) values ('hc', v_crew::text);
  -- 다음 러닝(3시간 뒤) · 그다음(이틀 뒤, 정원 2) · 크루 자유글
  v_a := public.post_create('FLASH', v_crew, '퇴근 후, 가볍게 3km', '처음 오셔도 괜찮아요.', '공덕역 2번 출구', 3,
                            now() + interval '3 hours', 10, 37.5446, 126.9515);
  v_b := public.post_create('FLASH', v_crew, '주말 한강 5km', '', '마포대교 남단', 5, now() + interval '2 days', 2, null, null);
  v_free := public.post_create('FREE', v_crew, '오늘 날씨 좋네요', '', null, null, null, null, null, null);
  insert into fix (k, v) values ('ma', v_a::text), ('mb', v_b::text), ('mfree', v_free::text);
end $$;

reset role;
insert into public.crew_members (crew_id, user_id, role) values
  (pg_temp.fx('hc')::uuid, '4a000000-0000-0000-0000-000000000002', 'MEMBER'),
  (pg_temp.fx('hc')::uuid, '4a000000-0000-0000-0000-000000000003', 'MEMBER'),
  (pg_temp.fx('hc')::uuid, '4a000000-0000-0000-0000-000000000004', 'MEMBER');
-- 이미 지난 크루 번개 하나와 크루 밖(전체 게시판) 번개 하나
with p as (
  insert into public.posts (author_id, category, crew_id, title, place, meet_at, capacity)
  values ('4a000000-0000-0000-0000-000000000001', 'FLASH', pg_temp.fx('hc')::uuid, '어제 달리기', '공덕역', now() - interval '1 hour', 10)
  returning id)
insert into fix (k, v) select 'mpast', id::text from p;
with p as (
  insert into public.posts (author_id, category, crew_id, title, place, meet_at, capacity)
  values ('4a000000-0000-0000-0000-000000000005', 'FLASH', null, '동네 번개', '공원', now() + interval '1 hour', 10)
  returning id)
insert into fix (k, v) select 'mglobal', id::text from p;
set role authenticated;

-- 바깥 사람의 크루와 그 번개(다른 크루의 모임)
call pg_temp.login('4a000000-0000-0000-0000-000000000005');
do $$
declare v_crew uuid;
begin
  v_crew := public.crew_create_card('다른크루', '', '', null, null, '', null, null, 0, null, null, '{}', 10);
  insert into fix (k, v) values ('oc', v_crew::text),
    ('mother', public.post_create('FLASH', v_crew, '다른 크루 번개', '', '역', 3, now() + interval '5 hours', 10, null, null)::text);
end $$;

-- 도윤(크루원) — 홈 · 모임 · 참석 응답
call pg_temp.login('4a000000-0000-0000-0000-000000000002');
do $$
declare v_crew uuid := pg_temp.fx('hc')::uuid; h jsonb; m jsonb; a jsonb;
begin
  h := public.crew_home(v_crew);
  perform pg_temp.ok(h->>'role' = 'MEMBER' and (h->>'member_count')::int = 4 and (h->>'unread')::int = 0
                     and h->'notice' = 'null'::jsonb
                     and (h->'week'->>'goal_km')::int = 160 and (h->'week'->>'km')::numeric = 0,
    '홈 — 내 역할 · 지금 인원 · 채팅 미확인 · 목표(지금 값) · 공지 없음');
  m := h->'meeting';
  perform pg_temp.ok(m->>'id' = pg_temp.fx('ma') and m->>'place' = '공덕역 2번 출구'
                     and (m->>'lat')::numeric = 37.5446 and (m->>'distance_km')::numeric = 3
                     and (m->>'attendees')::int = 1 and m->'my_response' = 'null'::jsonb
                     and m->'faces'->0->>'name' = '준호' and (m->>'host_owner')::boolean and (m->>'open')::boolean,
    '다음 러닝은 아직 시작하지 않은 가장 이른 크루 번개(지난 모임 · 자유글 · 다른 게시판은 빼고), 진행자가 첫 참석자');

  m := public.crew_meeting_respond(pg_temp.fx('ma')::bigint, true);
  perform pg_temp.ok((m->>'attendees')::int = 2 and m->>'my_response' = 'YES', '참석하면 서버가 센 인원이 하나 늘고 내 응답은 참석');
  m := public.crew_meeting_respond(pg_temp.fx('ma')::bigint, true);
  perform pg_temp.ok((m->>'attendees')::int = 2 and m->>'my_response' = 'YES', '같은 응답을 다시 보내도 인원은 그대로');
  m := public.crew_meeting_respond(pg_temp.fx('ma')::bigint, false);
  perform pg_temp.ok((m->>'attendees')::int = 1 and m->>'my_response' = 'NO', '참석 → 불참이면 인원이 돌아가고 응답은 불참 하나');
  m := public.crew_meeting_respond(pg_temp.fx('ma')::bigint, false);
  perform pg_temp.ok((m->>'attendees')::int = 1 and m->>'my_response' = 'NO', '불참을 다시 보내도 그대로');
  m := public.crew_meeting_respond(pg_temp.fx('ma')::bigint, true);
  perform pg_temp.ok((m->>'attendees')::int = 2 and m->>'my_response' = 'YES'
                     and (public.crew_meeting(pg_temp.fx('ma')::bigint)->>'my_response') = 'YES',
    '불참 → 참석으로 다시 바꿀 수 있다');

  a := public.crew_meeting_attendees(pg_temp.fx('ma')::bigint);
  perform pg_temp.ok(jsonb_array_length(a) = 2 and a->0->>'name' = '준호' and (a->0->>'host')::boolean and (a->0->>'owner')::boolean
                     and a->1->>'name' = '도윤' and not (a->1->>'host')::boolean,
    '참석자는 진행자(크루장) 먼저, 참석한 순서대로');
  perform pg_temp.ok(jsonb_array_length(public.crew_meetings_upcoming(v_crew)) = 2
                     and public.crew_meetings_upcoming(v_crew)->0->>'id' = pg_temp.fx('ma'),
    '앞으로의 크루 모임은 가까운 순(지난 모임은 빼고)');
  perform pg_temp.ok(not (public.crew_meeting(pg_temp.fx('mpast')::bigint)->>'open')::boolean,
    '지난 모임도 상세는 열리지만 접수는 닫혀 있다');
end $$;

reset role;
do $$
begin
  perform pg_temp.ok(not exists (select 1 from public.flash_declines where post_id = pg_temp.fx('ma')::bigint
                                   and user_id = '4a000000-0000-0000-0000-000000000002')
                     and (select count(*) from public.flash_participants where post_id = pg_temp.fx('ma')::bigint
                            and user_id = '4a000000-0000-0000-0000-000000000002') = 1,
    '사람마다 응답은 하나 — 참석하면 불참 기록이 지워진다');
end $$;
set role authenticated;
call pg_temp.login('4a000000-0000-0000-0000-000000000002');

call pg_temp.must_fail(format($q$ select public.crew_meeting_respond(%s, true) $q$, pg_temp.fx('mpast')), '이미 시작한 모임에는 응답할 수 없다');
call pg_temp.must_fail(format($q$ select public.crew_meeting(%s) $q$, pg_temp.fx('mglobal')), '크루 밖 번개는 크루 모임으로 열리지 않는다');
call pg_temp.must_fail(format($q$ select public.crew_meeting(%s) $q$, pg_temp.fx('mfree')), '자유글은 모임이 아니다');
call pg_temp.must_fail(format($q$ select public.crew_meeting(%s) $q$, pg_temp.fx('mother')), '다른 크루의 모임은 볼 수 없다');
call pg_temp.must_fail(format($q$ select public.crew_meeting_respond(%s, null) $q$, pg_temp.fx('ma')), '응답은 참석 · 불참 둘 중 하나');

-- 정원 2 — 민수 불참, 도윤 참석으로 다 찬 뒤 민수가 참석을 누르면 실패하고 불참이 그대로 남는다
call pg_temp.login('4a000000-0000-0000-0000-000000000003');
do $$
begin
  perform public.crew_meeting_respond(pg_temp.fx('mb')::bigint, false);
end $$;
call pg_temp.login('4a000000-0000-0000-0000-000000000002');
do $$
begin
  perform public.crew_meeting_respond(pg_temp.fx('mb')::bigint, true);
end $$;
call pg_temp.login('4a000000-0000-0000-0000-000000000003');
call pg_temp.must_fail(format($q$ select public.crew_meeting_respond(%s, true) $q$, pg_temp.fx('mb')), '정원이 찬 모임에는 참석할 수 없다(기존 참가 규칙)');
do $$
declare m jsonb := public.crew_meeting(pg_temp.fx('mb')::bigint);
begin
  perform pg_temp.ok(m->>'my_response' = 'NO' and (m->>'attendees')::int = 2 and (m->>'capacity')::int = 2,
    '저장에 실패하면 이전 응답(불참)과 인원이 그대로다');
end $$;

-- 주간 기록 — 지연 · 준호가 이번 주에, 민수가 지난주에 달렸다
reset role;
do $$
declare
  ws timestamptz := public.crew_week_start();
  span interval := now() - public.crew_week_start();
  v_crew uuid := pg_temp.fx('hc')::uuid;
  v_id bigint;
begin
  insert into public.walk_sessions (user_id, started_at, ended_at, duration_sec, steps, distance_meters, verdict, crew_id, track)
  values ('4a000000-0000-0000-0000-000000000004', ws + span * 0.25, ws + span * 0.5, 2184, 6000, 5200, 'CLEAN', v_crew,
          pg_temp.track(ws + span * 0.25, 600, 0.00003))
  returning id into v_id;
  insert into fix (k, v) values ('w1', v_id::text);
  insert into public.walk_sessions (user_id, started_at, ended_at, duration_sec, steps, distance_meters, verdict, crew_id)
  values ('4a000000-0000-0000-0000-000000000001', ws + span * 0.75, ws + span * 0.9, 1080, 3500, 3000, 'CLEAN', v_crew)
  returning id into v_id;
  insert into fix (k, v) values ('w2', v_id::text);
  -- 무효 판정 · 크루 밖 사람 · 크루 없이 달린 것은 세지 않는다
  insert into public.walk_sessions (user_id, started_at, ended_at, duration_sec, steps, distance_meters, verdict, crew_id)
  values ('4a000000-0000-0000-0000-000000000004', ws + span * 0.3, ws + span * 0.35, 600, 900, 9999, 'VOID', v_crew)
  returning id into v_id;
  insert into fix (k, v) values ('wvoid', v_id::text);
  insert into public.walk_sessions (user_id, started_at, ended_at, duration_sec, steps, distance_meters, verdict, crew_id)
  values ('4a000000-0000-0000-0000-000000000005', ws + span * 0.3, ws + span * 0.35, 600, 900, 8888, 'CLEAN', v_crew)
  returning id into v_id;
  insert into fix (k, v) values ('wout', v_id::text);
  insert into public.walk_sessions (user_id, started_at, ended_at, duration_sec, steps, distance_meters, verdict, crew_id)
  values ('4a000000-0000-0000-0000-000000000004', ws + span * 0.4, ws + span * 0.45, 600, 900, 7777, 'CLEAN', null)
  returning id into v_id;
  insert into fix (k, v) values ('wsolo', v_id::text);
  insert into public.walk_sessions (user_id, started_at, ended_at, duration_sec, steps, distance_meters, verdict, crew_id)
  values ('4a000000-0000-0000-0000-000000000003', ws - interval '1 day', ws - interval '1 day' + interval '40 minutes', 2400, 8000, 7000, 'CLEAN', v_crew);
end $$;
set role authenticated;

call pg_temp.login('4a000000-0000-0000-0000-000000000002');
do $$
declare
  v_crew uuid := pg_temp.fx('hc')::uuid;
  v_this date := (public.crew_week_start() at time zone 'Asia/Seoul')::date;
  v_today int := (now() at time zone 'Asia/Seoul')::date - (public.crew_week_start() at time zone 'Asia/Seoul')::date;
  w jsonb; p jsonb; r jsonb; v_day date;
begin
  w := public.crew_week(v_crew);
  perform pg_temp.ok((w->>'this_week')::boolean and (w->>'week_start')::date = v_this
                     and abs((w->>'km')::numeric - 8.2) < 0.0001 and (w->>'runners')::int = 2 and (w->>'goal_km')::int = 160,
    '이번 주 함께 — 지금 멤버가 이 크루로 달린 거리만(무효 · 크루 밖 사람 · 크루 없이 달린 것 제외)');
  perform pg_temp.ok(jsonb_array_length(w->'days') = 7
                     and (select count(*) from jsonb_array_elements(w->'days') d where d = 'null'::jsonb) = 6 - v_today
                     and (select count(*) from jsonb_array_elements(w->'days') with ordinality d(v, i) where i - 1 <= v_today and v = 'null'::jsonb) = 0
                     and abs((select sum(v::text::numeric) from jsonb_array_elements(w->'days') d(v) where v <> 'null'::jsonb) - 8.2) < 0.0001,
    '요일별 거리는 월 → 일, 아직 오지 않은 요일은 null(0km 와 다르다), 지난 요일의 합이 총거리');
  perform pg_temp.ok(jsonb_array_length(w->'members') = 2 and w->'members'->0->>'name' = '지연'
                     and abs((w->'members'->0->>'km')::numeric - 5.2) < 0.0001 and (w->'members'->0->>'runs')::int = 1
                     and w->'members'->1->>'name' = '준호',
    '크루원 활동은 많이 달린 순');
  perform pg_temp.ok(jsonb_array_length(w->'weeks') = 3 and (w->'weeks'->>0)::date = v_this and (w->'weeks'->>1)::date = v_this - 7,
    '고를 수 있는 주는 이번 주 · 지난주 · 2주 전');

  p := public.crew_week(v_crew, v_this - 7);
  perform pg_temp.ok(not (p->>'this_week')::boolean and abs((p->>'km')::numeric - 7) < 0.0001 and (p->>'runners')::int = 1
                     and (select count(*) from jsonb_array_elements(p->'days') d where d = 'null'::jsonb) = 0
                     and abs((p->'days'->>6)::numeric - 7) < 0.0001,
    '지난주는 끝난 한 주 — 모든 요일에 값이 있고(달리지 않은 날은 0), 일요일 7km');

  r := public.crew_runs(v_crew);
  perform pg_temp.ok(jsonb_array_length(r) = 2 and r->0->>'id' = pg_temp.fx('w2') and r->1->>'id' = pg_temp.fx('w1')
                     and r->1->>'name' = '지연' and (r->1->>'distance_m')::numeric = 5200 and (r->1->>'duration_s')::int = 2184,
    '참여 기록은 이번 주 전체를 늦게 끝난 순으로');
  perform pg_temp.ok(jsonb_array_length(public.crew_runs(v_crew, null, null, '4a000000-0000-0000-0000-000000000004')) = 1
                     and jsonb_array_length(public.crew_runs(v_crew, v_this - 7)) = 1,
    '사람 · 주를 고르면 그 기록만');
  v_day := (select (s.started_at at time zone 'Asia/Seoul')::date from public.crew_runs(v_crew, null, null, null, null, null, 1) x
              cross join lateral (select (x->0->>'started_at')::timestamptz as started_at) s);
  perform pg_temp.ok(exists (select 1 from jsonb_array_elements(public.crew_runs(v_crew, null, v_day)) e where e->>'id' = pg_temp.fx('w2'))
                     and not exists (select 1 from jsonb_array_elements(public.crew_runs(v_crew, null, v_day)) e
                                      where ((e->>'started_at')::timestamptz at time zone 'Asia/Seoul')::date <> v_day),
    '요일을 고르면 그날(한국 시간) 기록만');
  r := public.crew_runs(v_crew, null, null, null, null, null, 1);
  perform pg_temp.ok(jsonb_array_length(r) = 1 and r->0->>'id' = pg_temp.fx('w2')
                     and public.crew_runs(v_crew, null, null, null, (r->0->>'ended_at')::timestamptz, (r->0->>'id')::bigint, 1)->0->>'id'
                         = pg_temp.fx('w1'),
    '이어 읽기는 마지막 줄 다음부터(겹치거나 빠지지 않는다)');

  perform pg_temp.ok(public.crew_member_last_run(v_crew, '4a000000-0000-0000-0000-000000000004')->>'id' = pg_temp.fx('w1')
                     and public.crew_member_last_run(v_crew, '4a000000-0000-0000-0000-000000000002') is null,
    '크루원의 최근 크루 러닝(무효 제외) · 없으면 비어 있다');
  r := public.crew_run(pg_temp.fx('w1')::bigint);
  perform pg_temp.ok(r->>'name' = '지연' and (r->>'distance_m')::numeric = 5200
                     and array_length(string_to_array(r->>'route', ';'), 1) = 64
                     and split_part(split_part(r->>'route', ';', 1), ',', 1)::numeric between 37.5026 and 37.5028
                     and split_part(split_part(r->>'route', ';', 64), ',', 1)::numeric between 37.5152 and 37.5154,
    '크루 러닝 한 건 — 코스는 처음과 끝 300m 를 떼고 64점까지');
  perform pg_temp.ok((public.crew_home(v_crew)->'week'->>'km')::numeric between 8.1999 and 8.2001,
    '홈의 이번 주 함께도 같은 셈');
end $$;

call pg_temp.must_fail(format($q$ select public.crew_week('%s', '%s'::date + 1) $q$, pg_temp.fx('hc'),
  (public.crew_week_start() at time zone 'Asia/Seoul')::date), '주는 월요일로만 고른다');
call pg_temp.must_fail(format($q$ select public.crew_week('%s', '%s'::date + 7) $q$, pg_temp.fx('hc'),
  (public.crew_week_start() at time zone 'Asia/Seoul')::date), '오지 않은 주는 고를 수 없다');
call pg_temp.must_fail(format($q$ select public.crew_week('%s', '%s'::date - 84) $q$, pg_temp.fx('hc'),
  (public.crew_week_start() at time zone 'Asia/Seoul')::date), '12주보다 전은 고를 수 없다');
call pg_temp.must_fail(format($q$ select public.crew_runs('%s', null, '%s'::date + 7) $q$, pg_temp.fx('hc'),
  (public.crew_week_start() at time zone 'Asia/Seoul')::date), '고른 주 밖의 날은 고를 수 없다');
call pg_temp.must_fail(format($q$ select public.crew_run(%s) $q$, pg_temp.fx('wvoid')), '무효 판정 러닝은 크루 기록으로 열리지 않는다');
call pg_temp.must_fail(format($q$ select public.crew_run(%s) $q$, pg_temp.fx('wout')), '크루원이 아닌 사람의 러닝은 열리지 않는다');
call pg_temp.must_fail(format($q$ select public.crew_run(%s) $q$, pg_temp.fx('wsolo')), '크루 없이 달린 러닝은 열리지 않는다');

reset role;
do $$
begin
  perform pg_temp.ok(public.crew_run_route(pg_temp.track(now(), 100, 0.00003)) = '' and public.crew_run_route('') = ''
                     and public.crew_run_route('x,y;1,2') = '',
    '600m 가 안 되는 코스는 보이지 않는다(출발 · 도착이 드러나지 않게)');
end $$;
set role authenticated;

-- 크루장 — 공지에 모임 잇기 · 채팅 미확인
call pg_temp.login('4a000000-0000-0000-0000-000000000001');
do $$
declare v_crew uuid := pg_temp.fx('hc')::uuid; n jsonb; n2 jsonb;
begin
  n := public.crew_chat_notice_save(v_crew, null, '오늘도 천천히 3km 함께 달려요', '오늘 저녁 7시 30분에 만나요.', true, null,
                                    pg_temp.fx('ma')::bigint);
  perform pg_temp.ok(n->'meeting'->>'id' = pg_temp.fx('ma') and n->'meeting'->>'place' = '공덕역 2번 출구'
                     and n->'meeting'->>'title' = '퇴근 후, 가볍게 3km',
    '공지에 이 크루의 모임을 이을 수 있다');
  n2 := public.crew_chat_notice_save(v_crew, null, '처음 오시는 분들께', '만나는 장소와 준비물을 확인해 주세요.', false);
  perform pg_temp.ok(n2->'meeting' = 'null'::jsonb, '모임을 잇지 않은 공지는 모임이 비어 있다(앱이 버튼을 숨긴다)');
  insert into fix (k, v) values ('n1', n->>'id'), ('n2', n2->>'id');
  n := public.crew_chat_notice_save(v_crew, (n->>'id')::bigint, '오늘도 천천히 3km 함께 달려요', '7시 30분 출발', true);
  perform pg_temp.ok(n->'meeting'->>'id' = pg_temp.fx('ma'),
    '모임을 모르는 예전 앱이 고쳐도 이어 둔 모임은 그대로');
  perform public.crew_chat_send(v_crew, 'c4900000-0000-0000-0000-000000000001', '오늘 비 온대요. 우산 챙기세요.');
end $$;
call pg_temp.must_fail(
  format($q$ select public.crew_chat_notice_save('%s', null, '자유글 잇기', '', false, null, %s) $q$, pg_temp.fx('hc'), pg_temp.fx('mfree')),
  '자유글은 모임으로 이을 수 없다');
call pg_temp.must_fail(
  format($q$ select public.crew_chat_notice_save('%s', null, '남의 모임 잇기', '', false, null, %s) $q$, pg_temp.fx('hc'), pg_temp.fx('mother')),
  '다른 크루의 모임은 이을 수 없다');

call pg_temp.login('4a000000-0000-0000-0000-000000000002');
do $$
declare v_crew uuid := pg_temp.fx('hc')::uuid; h jsonb; v_last bigint;
begin
  h := public.crew_home(v_crew);
  perform pg_temp.ok(h->'notice'->>'id' = pg_temp.fx('n1') and h->'notice'->>'author_name' = '준호'
                     and h->'notice'->'meeting'->>'id' = pg_temp.fx('ma') and (h->>'unread')::int = 1,
    '홈의 공지는 고정 공지(없으면 최근), 채팅 미확인은 목록과 같은 셈');
  perform pg_temp.ok(public.crew_chat_notice(pg_temp.fx('n2')::bigint)->>'title' = '처음 오시는 분들께'
                     and public.crew_chat_notice(pg_temp.fx('n2')::bigint)->'meeting' = 'null'::jsonb
                     and public.crew_chat_notice(pg_temp.fx('n1')::bigint)->'meeting'->>'id' = pg_temp.fx('ma'),
    '공지는 각자의 id 로 열린다');
  perform pg_temp.ok(public.crew_chat_sync(v_crew, null)->'room'->'pinned'->'meeting'->>'id' = pg_temp.fx('ma'),
    '채팅방 위 고정 공지에도 이은 모임이 실린다');
  v_last := (public.crew_chat_sync(v_crew, null)->>'last_rev')::bigint;
  perform public.crew_chat_read(v_crew, v_last);
  perform pg_temp.ok((public.crew_home(v_crew)->>'unread')::int = 0, '채팅을 읽고 돌아오면 홈의 미확인은 0');
end $$;

-- 공지에 새로 잇는 모임은 앞으로의 모임만 — 같은 요청 키로 다시 보내면 확인 전에 먼저 돌려주고,
-- 이어 둔 모임이 시작한 뒤에 글만 고쳐도 막히지 않는다
call pg_temp.login('4a000000-0000-0000-0000-000000000001');
call pg_temp.must_fail(
  format($q$ select public.crew_chat_notice_save('%s', null, '지난 모임 잇기', '', false, null, %s) $q$, pg_temp.fx('hc'), pg_temp.fx('mpast')),
  '이미 시작한 모임은 공지에 새로 이을 수 없다');
do $$
declare v_crew uuid := pg_temp.fx('hc')::uuid; n jsonb; v_key uuid := 'c4900000-0000-0000-0000-0000000000a1';
begin
  n := public.crew_chat_notice_save(v_crew, null, '모임 공지', '곧 만나요', false, v_key, pg_temp.fx('mb')::bigint);
  insert into fix (k, v) values ('n3', n->>'id');
end $$;
reset role;
update public.posts set meet_at = now() - interval '1 minute' where id = pg_temp.fx('mb')::bigint;
set role authenticated;
call pg_temp.login('4a000000-0000-0000-0000-000000000001');
do $$
declare v_crew uuid := pg_temp.fx('hc')::uuid; n jsonb;
begin
  n := public.crew_chat_notice_save(v_crew, null, '모임 공지', '곧 만나요', false, 'c4900000-0000-0000-0000-0000000000a1', pg_temp.fx('mb')::bigint);
  perform pg_temp.ok(n->>'id' = pg_temp.fx('n3'), '같은 요청 키로 다시 보내면 모임이 시작한 뒤라도 처음 공지를 그대로 돌려준다');
  n := public.crew_chat_notice_save(v_crew, pg_temp.fx('n3')::bigint, '모임 공지', '늦으면 채팅으로', false, null,
                                    pg_temp.fx('mb')::bigint, false);
  perform pg_temp.ok(n->>'body' = '늦으면 채팅으로' and n->'meeting'->>'id' = pg_temp.fx('mb'),
    '이어 둔 모임이 시작한 뒤에도 모임을 바꾸지 않고 글만 고칠 수 있다');
  n := public.crew_chat_notice_save(v_crew, pg_temp.fx('n3')::bigint, '모임 공지', '늦으면 채팅으로', false, null, null, true);
  perform pg_temp.ok(n->'meeting' = 'null'::jsonb, '연결 안 함으로 바꾸면 모임이 풀린다');
  perform public.crew_chat_notice_delete(pg_temp.fx('n3')::bigint);
end $$;
reset role;
update public.posts set meet_at = now() + interval '2 days' where id = pg_temp.fx('mb')::bigint;

-- 신고로 가려진 모임(5건) · 내가 차단한 사람의 모임은 게시판처럼 홈 · 모임 · 공지에서 빠진다
insert into public.content_reports (reporter_id, target_type, target_id, reason)
select u, 'POST', pg_temp.fx('mb'), 'SPAM'
  from unnest(array['4a000000-0000-0000-0000-000000000001', '4a000000-0000-0000-0000-000000000002',
                    '4a000000-0000-0000-0000-000000000003', '4a000000-0000-0000-0000-000000000004',
                    '4a000000-0000-0000-0000-000000000005']::uuid[]) u;
set role authenticated;
call pg_temp.login('4a000000-0000-0000-0000-000000000002');
do $$
declare v_crew uuid := pg_temp.fx('hc')::uuid; u jsonb;
begin
  u := public.crew_meetings_upcoming(v_crew);
  perform pg_temp.ok(jsonb_array_length(u) = 1 and u->0->>'id' = pg_temp.fx('ma'), '가려진 모임은 공지에 이을 모임 목록에서 빠진다');
end $$;
call pg_temp.must_fail(format($q$ select public.crew_meeting(%s) $q$, pg_temp.fx('mb')), '가려진 모임은 열리지 않는다');
call pg_temp.must_fail(format($q$ select public.crew_meeting_respond(%s, false) $q$, pg_temp.fx('mb')), '가려진 모임에는 응답할 수 없다');
call pg_temp.must_fail(format($q$ select public.crew_meeting_attendees(%s) $q$, pg_temp.fx('mb')), '가려진 모임의 참석자는 볼 수 없다');
call pg_temp.login('4a000000-0000-0000-0000-000000000001');
call pg_temp.must_fail(
  format($q$ select public.crew_chat_notice_save('%s', null, '가려진 모임 잇기', '', false, null, %s) $q$, pg_temp.fx('hc'), pg_temp.fx('mb')),
  '가려진 모임은 공지에 이을 수 없다');
reset role;
delete from public.content_reports where target_type = 'POST' and target_id = pg_temp.fx('mb');
insert into public.user_blocks (blocker_id, blocked_id)
values ('4a000000-0000-0000-0000-000000000002', '4a000000-0000-0000-0000-000000000001');
set role authenticated;
call pg_temp.login('4a000000-0000-0000-0000-000000000002');
do $$
declare v_crew uuid := pg_temp.fx('hc')::uuid; h jsonb;
begin
  h := public.crew_home(v_crew);
  perform pg_temp.ok(h->'meeting' = 'null'::jsonb and h->'notice'->'meeting' = 'null'::jsonb
                     and jsonb_array_length(public.crew_meetings_upcoming(v_crew)) = 0,
    '차단한 사람이 연 모임은 다음 러닝 · 공지의 모임 · 모임 목록에서 빠진다');
end $$;
call pg_temp.must_fail(format($q$ select public.crew_meeting(%s) $q$, pg_temp.fx('ma')), '차단한 사람이 연 모임은 열리지 않는다');
call pg_temp.login('4a000000-0000-0000-0000-000000000003');
do $$
declare m jsonb := public.crew_meeting(pg_temp.fx('ma')::bigint);
begin
  perform pg_temp.ok(m->>'id' = pg_temp.fx('ma') and public.crew_home(pg_temp.fx('hc')::uuid)->'meeting'->>'id' = pg_temp.fx('ma'),
    '차단하지 않은 크루원에게는 그대로 보인다');
end $$;
reset role;
delete from public.user_blocks where blocker_id = '4a000000-0000-0000-0000-000000000002';
-- 준호가 도윤을 차단하면 준호가 보는 참석자 · 얼굴에서 도윤이 빠진다(인원 수는 서버가 센 그대로)
insert into public.user_blocks (blocker_id, blocked_id)
values ('4a000000-0000-0000-0000-000000000001', '4a000000-0000-0000-0000-000000000002');
set role authenticated;
call pg_temp.login('4a000000-0000-0000-0000-000000000001');
do $$
declare m jsonb := public.crew_meeting(pg_temp.fx('ma')::bigint); a jsonb := public.crew_meeting_attendees(pg_temp.fx('ma')::bigint);
begin
  perform pg_temp.ok((m->>'attendees')::int = 2 and jsonb_array_length(m->'faces') = 1 and jsonb_array_length(a) = 1
                     and a->0->>'name' = '준호',
    '차단한 사람은 참석자 명단 · 얼굴에서 빠지고 인원 수는 그대로');
end $$;
reset role;
delete from public.user_blocks where blocker_id = '4a000000-0000-0000-0000-000000000001';
set role authenticated;

-- 모임이 취소(글 삭제)되면 공지의 모임이 비고, 홈은 다음 유효 모임 → 없으면 빈 상태(주간 기록은 그대로)
call pg_temp.login('4a000000-0000-0000-0000-000000000001');
do $$
declare v_crew uuid := pg_temp.fx('hc')::uuid; h jsonb;
begin
  perform public.post_delete(pg_temp.fx('ma')::bigint);
  perform pg_temp.ok(public.crew_chat_notice(pg_temp.fx('n1')::bigint)->'meeting' = 'null'::jsonb,
    '이은 모임이 지워지면 공지의 모임이 빈다');
  perform pg_temp.ok(public.crew_home(v_crew)->'meeting'->>'id' = pg_temp.fx('mb'), '지운 모임 다음의 유효 모임이 다음 러닝');
  perform public.post_delete(pg_temp.fx('mb')::bigint);
  h := public.crew_home(v_crew);
  perform pg_temp.ok(h->'meeting' = 'null'::jsonb and (h->'week'->>'km')::numeric between 8.1999 and 8.2001,
    '예정된 모임이 없으면 모임만 비고 주간 기록은 그대로');
end $$;
call pg_temp.must_fail(format($q$ select public.crew_meeting(%s) $q$, pg_temp.fx('ma')), '지워진 모임은 열리지 않는다');

-- 크루 밖 사람 · 떠난 사람
call pg_temp.login('4a000000-0000-0000-0000-000000000005');
call pg_temp.must_fail(format($q$ select public.crew_home('%s') $q$, pg_temp.fx('hc')), '크루원이 아니면 홈을 볼 수 없다');
call pg_temp.must_fail(format($q$ select public.crew_week('%s') $q$, pg_temp.fx('hc')), '크루원이 아니면 주간 기록을 볼 수 없다');
call pg_temp.must_fail(format($q$ select public.crew_runs('%s') $q$, pg_temp.fx('hc')), '크루원이 아니면 참여 기록을 볼 수 없다');
call pg_temp.must_fail(format($q$ select public.crew_run(%s) $q$, pg_temp.fx('w1')), '크루원이 아니면 러닝 기록을 볼 수 없다');
call pg_temp.must_fail(format($q$ select public.crew_member_last_run('%s', '4a000000-0000-0000-0000-000000000004') $q$, pg_temp.fx('hc')),
  '크루원이 아니면 크루원의 기록을 볼 수 없다');
call pg_temp.must_fail(format($q$ select public.crew_meetings_upcoming('%s') $q$, pg_temp.fx('hc')), '크루원이 아니면 모임 목록을 볼 수 없다');
call pg_temp.must_fail(format($q$ select public.crew_chat_notice(%s) $q$, pg_temp.fx('n2')), '크루원이 아니면 공지를 볼 수 없다');

call pg_temp.login('4a000000-0000-0000-0000-000000000003');
do $$
begin
  perform public.crew_leave(pg_temp.fx('hc')::uuid);
end $$;
call pg_temp.must_fail(format($q$ select public.crew_home('%s') $q$, pg_temp.fx('hc')), '크루를 떠나면 바로 홈을 볼 수 없다');
do $$
begin
  begin
    perform public.crew_home(pg_temp.fx('hc')::uuid);
  exception when others then
    perform pg_temp.ok(sqlerrm = 'crew_not_member' and sqlstate = '42501', '접근이 사라지면 crew_not_member(앱은 접근 종료 화면으로)');
    return;
  end;
  perform pg_temp.ok(false, '접근이 사라지면 crew_not_member');
end $$;

call pg_temp.login('4a000000-0000-0000-0000-000000000005');
do $$
begin
  perform public.crew_dissolve(pg_temp.fx('oc')::uuid);
end $$;
call pg_temp.login('4a000000-0000-0000-0000-000000000001');
do $$
begin
  perform public.crew_dissolve(pg_temp.fx('hc')::uuid);
end $$;
reset role;
do $$
begin
  perform pg_temp.ok(not exists (select 1 from public.flash_declines d join public.posts p on p.id = d.post_id
                                  where p.crew_id = pg_temp.fx('hc')::uuid),
    '해산하면 모임과 응답이 함께 지워진다');
end $$;
-- ════════════════════════════════════════════════════════════════════
\echo '── 크루 채팅 알림 정리(0050) ────────────────────────────────────'
-- ════════════════════════════════════════════════════════════════════

reset role;
insert into auth.users (id, email, raw_user_meta_data) values
  ('50000000-0000-0000-0000-000000000001', 'leader50@test', '{"full_name":"준호"}'),
  ('50000000-0000-0000-0000-000000000002', 'doyun50@test', '{"full_name":"도윤"}'),
  ('50000000-0000-0000-0000-000000000003', 'minsu50@test', '{"full_name":"민수"}');
insert into public.push_tokens (token, user_id) values
  ('minsu50-token-00000000000000000', '50000000-0000-0000-0000-000000000003');
set role authenticated;
call pg_temp.login('50000000-0000-0000-0000-000000000001');
do $$
begin
  insert into fix (k, v) values
    ('pc', public.crew_create_card('알림크루', '', '', null, null, '공덕동', null, null, 0, null, null, '{}', 30)::text);
end $$;
reset role;
insert into public.crew_members (crew_id, user_id, role) values
  (pg_temp.fx('pc')::uuid, '50000000-0000-0000-0000-000000000002', 'MEMBER'),
  (pg_temp.fx('pc')::uuid, '50000000-0000-0000-0000-000000000003', 'MEMBER');
delete from public.push_outbox;
set role authenticated;

-- 도윤이 보낸 말 — 민수의 알림 줄에 그 메시지가 적힌다. 도윤이 지우면 아직 안 나간 알림 줄도 지운다
call pg_temp.login('50000000-0000-0000-0000-000000000002');
do $$
declare v_id bigint;
begin
  v_id := (public.crew_chat_send(pg_temp.fx('pc')::uuid, 'c5000000-0000-0000-0000-000000000001', '지울 말')->>'id')::bigint;
  insert into fix (k, v) values ('pm1', v_id::text);
end $$;
reset role;
do $$
begin
  perform pg_temp.ok((select args->>'msg' from public.push_outbox where user_id = '50000000-0000-0000-0000-000000000003'
                       and kind = 'CREW_CHAT') = pg_temp.fx('pm1'),
    '채팅 알림 줄에 어느 메시지인지 적힌다');
end $$;
set role authenticated;
call pg_temp.login('50000000-0000-0000-0000-000000000002');
do $$ begin perform public.crew_chat_delete(pg_temp.fx('pm1')::bigint); end $$;
reset role;
do $$
begin
  perform pg_temp.ok(not exists (select 1 from public.push_outbox where kind = 'CREW_CHAT'
                                  and user_id = '50000000-0000-0000-0000-000000000003'),
    '지운 메시지의 아직 안 나간 알림은 지운다(지운 글이 알림으로 나가지 않는다)');
end $$;
set role authenticated;

-- 크루장이 가린 메시지도 같다
call pg_temp.login('50000000-0000-0000-0000-000000000002');
do $$
begin
  insert into fix (k, v) values ('pm2',
    (public.crew_chat_send(pg_temp.fx('pc')::uuid, 'c5000000-0000-0000-0000-000000000002', '가릴 말')->>'id'));
end $$;
call pg_temp.login('50000000-0000-0000-0000-000000000001');
do $$ begin perform public.crew_chat_hide(pg_temp.fx('pm2')::bigint); end $$;
reset role;
do $$
begin
  perform pg_temp.ok(not exists (select 1 from public.push_outbox where kind = 'CREW_CHAT'
                                  and user_id = '50000000-0000-0000-0000-000000000003'),
    '크루장이 가린 메시지의 아직 안 나간 알림은 지운다');
end $$;
set role authenticated;

-- 더 새 메시지로 바뀐 알림 줄은 앞의 메시지를 지워도 그대로, 이미 가져간(보내는 중인) 줄은 건드리지 않는다
call pg_temp.login('50000000-0000-0000-0000-000000000002');
do $$
begin
  insert into fix (k, v) values ('pm3',
    (public.crew_chat_send(pg_temp.fx('pc')::uuid, 'c5000000-0000-0000-0000-000000000003', '먼저 한 말')->>'id'));
  insert into fix (k, v) values ('pm4',
    (public.crew_chat_send(pg_temp.fx('pc')::uuid, 'c5000000-0000-0000-0000-000000000004', '나중 한 말')->>'id'));
  perform public.crew_chat_delete(pg_temp.fx('pm3')::bigint);
end $$;
reset role;
do $$
begin
  perform pg_temp.ok((select count(*) from public.push_outbox where kind = 'CREW_CHAT'
                       and user_id = '50000000-0000-0000-0000-000000000003') = 1
                     and (select args->>'text' from public.push_outbox where kind = 'CREW_CHAT'
                            and user_id = '50000000-0000-0000-0000-000000000003') = '나중 한 말',
    '더 새 메시지로 바뀐 알림 줄은 앞의 메시지를 지워도 남는다');
end $$;
update public.push_outbox set claimed_at = now() where kind = 'CREW_CHAT' and user_id = '50000000-0000-0000-0000-000000000003';
set role authenticated;
call pg_temp.login('50000000-0000-0000-0000-000000000002');
do $$ begin perform public.crew_chat_delete(pg_temp.fx('pm4')::bigint); end $$;
reset role;
do $$
begin
  perform pg_temp.ok((select count(*) from public.push_outbox where kind = 'CREW_CHAT'
                       and user_id = '50000000-0000-0000-0000-000000000003' and claimed_at is not null) = 1,
    '이미 가져간 알림 줄은 보내는 쪽에 맡긴다');
end $$;
select set_config('request.jwt.claims', '', false);

-- ════════════════════════════════════════════════════════════════
--  신발 강화 — 재료 신발 3개 · 확률(0054, 규칙 forge-v2 — 2026-10-04 재료 규칙)
--  재료는 대상보다 한 등급 아래 · 같은 등급 · 더 높은 등급. 보정 = step × k / 2,
--  step = 20 + 4 × (min(재료 레벨, 20) − 1), k = 등급 차이 −1 → 2 · 0 → 3 · +1 → 4 · +2 → 5 · +3 → 6
-- ════════════════════════════════════════════════════════════════
reset role;
do $$ begin
  perform pg_temp.ok(economy.forge_rule_version() = 'forge-v2', '강화 규칙 버전은 forge-v2');
  perform pg_temp.ok(economy.forge_bonus_permille('LEGENDARY', 'EPIC', 10) = 56, '한 등급 아래 Lv10 +5.6%p(k=2)');
  perform pg_temp.ok(economy.forge_bonus_permille('EPIC', 'EPIC', 10) = 84, '같은 등급 Lv10 +8.4%p(k=3)');
  perform pg_temp.ok(economy.forge_bonus_permille('RARE', 'EPIC', 10) = 112, '한 등급 위 Lv10 +11.2%p(k=4)');
  perform pg_temp.ok(economy.forge_bonus_permille('COMMON', 'EPIC', 10) = 140, '두 등급 위 Lv10 +14.0%p(k=5)');
  perform pg_temp.ok(economy.forge_bonus_permille('COMMON', 'LEGENDARY', 10) = 168, '세 등급 위 Lv10 +16.8%p(k=6)');
  perform pg_temp.ok(economy.forge_bonus_permille('EPIC', 'EPIC', 1) = 30
                     and economy.forge_bonus_permille('EPIC', 'RARE', 1) = 20, 'Lv1 은 step 20 — 같은 등급 3.0%p · 한 등급 아래 2.0%p');
  perform pg_temp.ok(economy.forge_bonus_permille('LEGENDARY', 'RARE', 10) = 0
                     and economy.forge_bonus_permille('LEGENDARY', 'COMMON', 20) = 0, '두 등급 이상 아래는 보정 없음');
  perform pg_temp.ok(economy.forge_bonus_permille('EPIC', 'EPIC', 25) = economy.forge_bonus_permille('EPIC', 'EPIC', 20)
                     and economy.forge_bonus_permille('EPIC', 'EPIC', 20) = 144, '레벨 25 재료는 20 으로 센다');
  perform pg_temp.ok(economy.forge_bonus_permille('EPIC', 'EPIC', 0) = 0, '레벨 0 재료는 보정 없음');
  perform pg_temp.ok(economy.forge_base_permille(10) = 700 and economy.forge_base_permille(40) = 0, '기본 = max(0, 1000 − 30L)');
end $$;
insert into auth.users (id, email) values
  ('f0f0f0f0-0000-0000-0000-000000000001', 'forge1@test'),
  ('f0f0f0f0-0000-0000-0000-000000000002', 'forge2@test')
on conflict do nothing;
create or replace function pg_temp.shoe(p_user uuid, p_rarity text, p_level int, p_extra text default '')
returns bigint language plpgsql security definer as $$
declare v bigint;
begin
  insert into public.market_sneakers (owner_id, faction, rarity, variant, level, durability, origin,
                                      efficiency_bps, comfort_bps)
  values (p_user, 'WIND', p_rarity, 0, p_level, 100, 'PAID_DRAW',
          case p_rarity when 'LEGENDARY' then 1350 - 50 * 9 else 400 end, 900 - 20 * 9)
  returning id into v;
  if p_extra <> '' then execute format('update public.market_sneakers set %s where id = %s', p_extra, v); end if;
  return v;
end $$;
-- 예시: 레전더리 Lv10 + 에픽 Lv10(한 등급 아래 5.6) · 에픽 Lv1(2.0) · 레전더리 Lv1(같은 등급 3.0) = 70 + 10.6 = 80.6%
insert into fix (k, v) values
  ('fg_t', pg_temp.shoe('f0f0f0f0-0000-0000-0000-000000000001', 'LEGENDARY', 10)::text),
  ('fg_a', pg_temp.shoe('f0f0f0f0-0000-0000-0000-000000000001', 'EPIC', 10)::text),
  ('fg_c', pg_temp.shoe('f0f0f0f0-0000-0000-0000-000000000001', 'EPIC', 1)::text),
  ('fg_s', pg_temp.shoe('f0f0f0f0-0000-0000-0000-000000000001', 'LEGENDARY', 1)::text),
  ('fg_b', pg_temp.shoe('f0f0f0f0-0000-0000-0000-000000000001', 'RARE', 10)::text),
  ('fg_worn', pg_temp.shoe('f0f0f0f0-0000-0000-0000-000000000001', 'EPIC', 3, 'equipped = true')::text),
  ('fg_chain', pg_temp.shoe('f0f0f0f0-0000-0000-0000-000000000001', 'EPIC', 3, 'token_id = 1000123')::text),
  ('fg_listed', pg_temp.shoe('f0f0f0f0-0000-0000-0000-000000000001', 'EPIC', 3, $x$status = 'LISTED'$x$)::text),
  ('fg_low', pg_temp.shoe('f0f0f0f0-0000-0000-0000-000000000001', 'COMMON', 15)::text),
  ('fg_c1', pg_temp.shoe('f0f0f0f0-0000-0000-0000-000000000001', 'COMMON', 1)::text),
  ('fg_c2', pg_temp.shoe('f0f0f0f0-0000-0000-0000-000000000001', 'COMMON', 1)::text),
  ('fg_c3', pg_temp.shoe('f0f0f0f0-0000-0000-0000-000000000001', 'COMMON', 10)::text),
  ('fg_max', pg_temp.shoe('f0f0f0f0-0000-0000-0000-000000000001', 'COMMON', 20)::text),
  ('fg_top', pg_temp.shoe('f0f0f0f0-0000-0000-0000-000000000001', 'FINISH', 30)::text),
  ('fg_over', pg_temp.shoe('f0f0f0f0-0000-0000-0000-000000000001', 'LEGENDARY', 25)::text),
  ('fg_vault', pg_temp.shoe('f0f0f0f0-0000-0000-0000-000000000001', 'RARE', 15, 'token_id = 1000456')::text),
  ('fg_other', pg_temp.shoe('f0f0f0f0-0000-0000-0000-000000000002', 'EPIC', 5)::text);
set role authenticated;
call pg_temp.login('f0f0f0f0-0000-0000-0000-000000000001');

do $$
declare
  v jsonb;
  v_blocks jsonb;
  v_bonus jsonb;
  v_first_blocked bigint;
  v_last_usable bigint;
begin
  v := public.forge_materials(pg_temp.fx('fg_t')::bigint);
  perform pg_temp.ok((v -> 'target' ->> 'base_permille')::int = 700 and (v -> 'target' ->> 'max_level')::int = 27
                     and v -> 'target' ->> 'block' is null, '레전더리 Lv10 — 기본 70.0%, 최대 27 (0066)');
  select jsonb_object_agg(e ->> 'id', coalesce(e ->> 'block', 'OK')), jsonb_object_agg(e ->> 'id', e -> 'bonus_permille')
    into v_blocks, v_bonus from jsonb_array_elements(v -> 'materials') e;
  perform pg_temp.ok(v_blocks ->> pg_temp.fx('fg_a') = 'OK' and v_blocks ->> pg_temp.fx('fg_c') = 'OK'
                     and v_blocks ->> pg_temp.fx('fg_s') = 'OK' and v_blocks ->> pg_temp.fx('fg_over') = 'OK',
    '한 등급 아래 · 같은 등급 내 신발은 재료 후보(레벨 25 도 막지 않는다)');
  perform pg_temp.ok(v_blocks ->> pg_temp.fx('fg_b') = 'GRADE' and v_blocks ->> pg_temp.fx('fg_low') = 'GRADE'
                     and (v_bonus ->> pg_temp.fx('fg_b'))::int = 0,
    '두 등급 이상 아래 신발도 후보 목록에 보이되 GRADE 로 막힌다(0055)');
  perform pg_temp.ok(not v_blocks ? pg_temp.fx('fg_t') and not v_blocks ? pg_temp.fx('fg_other'),
    '대상 자신 · 남의 신발은 후보에 없다');
  perform pg_temp.ok(v_blocks ->> pg_temp.fx('fg_worn') = 'EQUIPPED' and v_blocks ->> pg_temp.fx('fg_chain') = 'ON_CHAIN'
                     and v_blocks ->> pg_temp.fx('fg_listed') = 'LISTED', '신는 · 체인 · 판매 중 신발은 까닭과 함께 쓸 수 없다');
  perform pg_temp.ok((v_bonus ->> pg_temp.fx('fg_a'))::int = 56 and (v_bonus ->> pg_temp.fx('fg_s'))::int = 30
                     and (v_bonus ->> pg_temp.fx('fg_over'))::int = 144,
    '후보마다 보정 — 에픽 Lv10 +5.6%p · 레전더리 Lv1 +3.0%p · 레전더리 Lv25 는 Lv20 으로 +14.4%p');
  select max(o) filter (where e ->> 'block' is null), min(o) filter (where e ->> 'block' is not null)
    into v_last_usable, v_first_blocked
    from jsonb_array_elements(v -> 'materials') with ordinality as x(e, o);
  perform pg_temp.ok(v_last_usable < v_first_blocked
                     and (v -> 'materials' -> 0 ->> 'id') = pg_temp.fx('fg_top')
                     and (v -> 'materials' -> 1 ->> 'id') = pg_temp.fx('fg_over'),
    '쓸 수 있는 후보가 먼저, 그 안에서는 보정이 큰 것부터(두 등급 위 피니시 Lv30 → 레전더리 Lv25)');

  v := public.forge_quote(pg_temp.fx('fg_t')::bigint,
         array[pg_temp.fx('fg_a'), pg_temp.fx('fg_c'), pg_temp.fx('fg_s')]::bigint[]);
  perform pg_temp.ok((v ->> 'rate_permille')::int = 806 and v ->> 'rule_version' = 'forge-v2',
    '에픽 Lv10 · 에픽 Lv1 · 레전더리 Lv1 의 최종 성공률은 80.6%');
  perform pg_temp.ok((v -> 'after' ->> 'level')::int = 11
                     and (v -> 'after' ->> 'efficiency_bps')::int = (v -> 'before' ->> 'efficiency_bps')::int
                     and (v -> 'after' ->> 'comfort_bps')::int = (v -> 'before' ->> 'comfort_bps')::int
                     and (v -> 'before' ->> 'points_total')::int = 5 * 9 + 8 * 2
                     and (v -> 'after' ->> 'points_total')::int = 5 * 10 + 8 * 2
                     and (v -> 'after' ->> 'points_free')::int = (v -> 'before' ->> 'points_free')::int + 5,
    '레전더리 Lv10 → 11 성공 시 포인트 +5(레전더리는 레벨마다 5) — 효율 · 착화감은 저절로 오르지 않는다 (0116)');
  v := public.forge_quote(pg_temp.fx('fg_t')::bigint,
         array[pg_temp.fx('fg_a'), pg_temp.fx('fg_a'), pg_temp.fx('fg_c')]::bigint[]);
  perform pg_temp.ok(v ->> 'error' = 'MATERIALS_INVALID', '같은 신발을 두 번 넣을 수 없다');
  v := public.forge_quote(pg_temp.fx('fg_t')::bigint, array[pg_temp.fx('fg_a'), pg_temp.fx('fg_c')]::bigint[]);
  perform pg_temp.ok(v ->> 'error' = 'MATERIALS_INVALID', '재료는 꼭 3개');
  v := public.forge_quote(pg_temp.fx('fg_t')::bigint,
         array[pg_temp.fx('fg_a'), pg_temp.fx('fg_b'), pg_temp.fx('fg_other')]::bigint[]);
  perform pg_temp.ok(v ->> 'error' = 'MATERIAL_UNAVAILABLE' and jsonb_array_length(v -> 'unavailable') = 2
                     and v -> 'unavailable' @> to_jsonb(pg_temp.fx('fg_b')::bigint),
    '두 등급 아래 · 남의 신발은 재료가 되지 않고 그 둘만 알려 준다');
  v := public.forge_quote(pg_temp.fx('fg_low')::bigint,
         array[pg_temp.fx('fg_c1'), pg_temp.fx('fg_c2'), pg_temp.fx('fg_c3')]::bigint[]);
  perform pg_temp.ok((v ->> 'rate_permille')::int = 550 + 30 + 30 + 84,
    '일반 신발도 일반 재료로 강화한다 — Lv15 기본 55% + 3.0 · 3.0 · 8.4 = 69.4%');
  perform pg_temp.ok(public.forge_materials(pg_temp.fx('fg_max')::bigint) -> 'target' ->> 'block' = 'MAX_LEVEL',
    '일반 Lv20 은 강화할 수 없다(일반 · 레어 최대 20, 0066)');
  perform pg_temp.ok(public.forge_materials(pg_temp.fx('fg_over')::bigint) -> 'target' ->> 'block' is null
                     and public.forge_materials(pg_temp.fx('fg_top')::bigint) -> 'target' ->> 'block' = 'MAX_LEVEL',
    '레전더리 Lv25 는 27 까지 더 오르고, 피니시 Lv30 은 끝 (0066)');
  perform pg_temp.ok(public.forge_materials(pg_temp.fx('fg_vault')::bigint) -> 'target' ->> 'max_level' = '20',
    '금고 토큰이 있어도 등급 상한(레어 20) — 신발 체인 기록은 멈춰 있다 (0066)');
  perform pg_temp.ok(public.forge_materials(pg_temp.fx('fg_other')::bigint) -> 'target' ->> 'block' = 'TARGET_GONE',
    '남의 신발은 강화 대상이 아니다');
end $$;

-- 실행: 견적 버전이 다르면 아무것도 태우지 않는다 → 맞으면 판정 · 소각 · 기록. 같은 키는 같은 결과
do $$
declare
  v_q jsonb;
  v jsonb;
  v_again jsonb;
  v_mats bigint[] := array[pg_temp.fx('fg_a'), pg_temp.fx('fg_c'), pg_temp.fx('fg_s')]::bigint[];
  v_common bigint[] := array[pg_temp.fx('fg_c1'), pg_temp.fx('fg_c2'), pg_temp.fx('fg_c3')]::bigint[];
  v_key uuid := 'aaaaaaaa-0000-0000-0000-000000000001';
begin
  v := public.forge_start(v_key, pg_temp.fx('fg_t')::bigint, v_mats, 'stale');
  perform pg_temp.ok(v ->> 'error' = 'QUOTE_CHANGED' and (v -> 'quote' ->> 'rate_permille')::int = 806,
    '확인한 견적과 다르면 실행하지 않고 새 견적을 준다');
  perform pg_temp.ok((select count(*) from public.my_sneakers() where id = any(v_mats)) = 3, '견적이 바뀌면 재료는 그대로');
  v_q := public.forge_quote(pg_temp.fx('fg_t')::bigint, v_mats);
  v := public.forge_start(v_key, pg_temp.fx('fg_t')::bigint, v_mats, v_q ->> 'quote_version');
  perform pg_temp.ok(v ->> 'status' in ('SUCCESS', 'FAILED') and (v ->> 'rate_permille')::int = 806,
    '실행하면 견적의 확률로 성공 또는 실패가 확정된다');
  perform pg_temp.ok((select count(*) from public.my_sneakers() where id = any(v_mats)) = 0, '성공 · 실패 모두 재료 3개가 내 신발에서 빠진다');
  perform pg_temp.ok((select level from public.my_sneakers() where id = pg_temp.fx('fg_t')::bigint)
                     = case when v ->> 'status' = 'SUCCESS' then 11 else 10 end
                     and (v -> 'target' ->> 'level')::int = (v ->> 'level_after')::int,
    '성공이면 레벨 11, 실패면 10 그대로 — 응답의 대상 값과 같다');
  v_again := public.forge_start(v_key, pg_temp.fx('fg_t')::bigint, v_mats, v_q ->> 'quote_version');
  perform pg_temp.ok(v_again ->> 'status' = v ->> 'status' and v_again ->> 'level_after' = v ->> 'level_after',
    '같은 요청 키로 다시 보내면 같은 결과, 다시 태우지 않는다');
  perform pg_temp.ok(public.forge_result(v_key) ->> 'status' = v ->> 'status', '결과 조회도 같은 결과');
  v_again := public.forge_start(v_key, pg_temp.fx('fg_t')::bigint, v_common, 'x');
  perform pg_temp.ok(v_again ->> 'error' = 'KEY_REUSED', '같은 키로 다른 재료를 보내면 거절');
  v := public.forge_start('aaaaaaaa-0000-0000-0000-000000000002', pg_temp.fx('fg_t')::bigint, v_mats, v_q ->> 'quote_version');
  perform pg_temp.ok(v ->> 'error' = 'MATERIAL_UNAVAILABLE', '이미 태운 재료로 새 요청을 보낼 수 없다');
  -- 결과 조회가 먼저 오면 그 키는 막힌다 — 늦게 온 같은 키의 요청은 아무것도 하지 않는다
  v := public.forge_result('aaaaaaaa-0000-0000-0000-000000000003');
  perform pg_temp.ok(v ->> 'status' = 'NOT_ACCEPTED', '기록 없는 키는 접수 안 됨으로 확정');
  v_q := public.forge_quote(pg_temp.fx('fg_low')::bigint, v_common);
  v := public.forge_start('aaaaaaaa-0000-0000-0000-000000000003', pg_temp.fx('fg_low')::bigint, v_common, v_q ->> 'quote_version');
  perform pg_temp.ok(v ->> 'status' = 'NOT_ACCEPTED'
                     and (select count(*) from public.my_sneakers() where id = any(v_common)) = 3,
    '막힌 키로 늦게 온 요청은 재료를 태우지 않는다');
  -- 일반 대상 · 일반 재료로 실제 강화
  v := public.forge_start('aaaaaaaa-0000-0000-0000-000000000006', pg_temp.fx('fg_low')::bigint, v_common, v_q ->> 'quote_version');
  perform pg_temp.ok(v ->> 'status' in ('SUCCESS', 'FAILED') and (v ->> 'rate_permille')::int = 694
                     and (select count(*) from public.my_sneakers() where id = any(v_common)) = 0,
    '일반 신발을 일반 재료 3개로 강화한다(69.4%) — 재료 3개가 탄다');
end $$;

-- 100% 는 실패가 없다 · Lv19 → 20
reset role;
insert into fix (k, v) values
  ('fg_cap', pg_temp.shoe('f0f0f0f0-0000-0000-0000-000000000001', 'EPIC', 1)::text),
  ('fg_k1', pg_temp.shoe('f0f0f0f0-0000-0000-0000-000000000001', 'LEGENDARY', 5)::text),
  ('fg_k2', pg_temp.shoe('f0f0f0f0-0000-0000-0000-000000000001', 'RARE', 1)::text),
  ('fg_k3', pg_temp.shoe('f0f0f0f0-0000-0000-0000-000000000001', 'EPIC', 1)::text),
  -- 레어는 최대 20(0066) — 레어 Lv19 를 일반 재료로
  ('fg_e', pg_temp.shoe('f0f0f0f0-0000-0000-0000-000000000001', 'RARE', 19)::text),
  ('fg_e1', pg_temp.shoe('f0f0f0f0-0000-0000-0000-000000000001', 'COMMON', 1)::text),
  ('fg_e2', pg_temp.shoe('f0f0f0f0-0000-0000-0000-000000000001', 'COMMON', 1)::text),
  ('fg_e3', pg_temp.shoe('f0f0f0f0-0000-0000-0000-000000000001', 'COMMON', 1)::text);
set role authenticated;
call pg_temp.login('f0f0f0f0-0000-0000-0000-000000000001');
do $$
declare v_q jsonb; v jsonb;
  v_k bigint[] := array[pg_temp.fx('fg_k1'), pg_temp.fx('fg_k2'), pg_temp.fx('fg_k3')]::bigint[];
  v_e bigint[] := array[pg_temp.fx('fg_e1'), pg_temp.fx('fg_e2'), pg_temp.fx('fg_e3')]::bigint[];
begin
  -- 에픽 Lv1(97%) + 레전더리 Lv5 7.2(한 등급 위) · 레어 Lv1 2.0 · 에픽 Lv1 3.0 = 109.2 → 100%
  v_q := public.forge_quote(pg_temp.fx('fg_cap')::bigint, v_k);
  perform pg_temp.ok((v_q ->> 'rate_permille')::int = 1000, '합이 100% 를 넘으면 100%');
  v := public.forge_start('aaaaaaaa-0000-0000-0000-000000000004', pg_temp.fx('fg_cap')::bigint, v_k, v_q ->> 'quote_version');
  perform pg_temp.ok(v ->> 'status' = 'SUCCESS' and (v ->> 'level_after')::int = 2, '100% 면 반드시 성공');
  v_q := public.forge_quote(pg_temp.fx('fg_e')::bigint, v_e);
  perform pg_temp.ok((v_q ->> 'rate_permille')::int = 430 + 60, '레어 Lv19 기본 43% + 일반 Lv1(한 등급 아래) 2.0%p × 3 = 49%');
  v := public.forge_start('aaaaaaaa-0000-0000-0000-000000000005', pg_temp.fx('fg_e')::bigint, v_e, v_q ->> 'quote_version');
  perform pg_temp.ok(case when v ->> 'status' = 'SUCCESS'
                       then (public.forge_materials(pg_temp.fx('fg_e')::bigint) -> 'target' ->> 'block') = 'MAX_LEVEL'
                       else (public.forge_materials(pg_temp.fx('fg_e')::bigint) -> 'target' ->> 'level') = '19' end,
    '레어 Lv19 → 20 이 되면 더는 강화할 수 없다(실패면 19 그대로)');
end $$;
call pg_temp.must_fail($q$ select * from public.forge_requests $q$, '강화 기록 표는 직접 읽지 못한다');
call pg_temp.login('f0f0f0f0-0000-0000-0000-000000000002');
do $$ begin
  perform pg_temp.ok(public.forge_result('aaaaaaaa-0000-0000-0000-000000000001') ->> 'status' = 'NOT_ACCEPTED',
    '남의 요청 키는 내 키가 아니다');
end $$;
reset role;
do $$ begin
  perform pg_temp.ok((select count(*) from public.market_sneakers
                       where id in (pg_temp.fx('fg_a')::bigint, pg_temp.fx('fg_c')::bigint, pg_temp.fx('fg_s')::bigint)
                         and owner_id is null and status = 'BURNED' and not equipped) = 3,
    '태운 재료는 주인이 비고 BURNED 로 남는다');
end $$;
select set_config('request.jwt.claims', '', false);

-- ════════════════════════════════════════════════════════════════════
--  0058 계정을 지운 사람의 크루 채팅 — 메시지 · 공지는 남고 작성자만 빈다("탈퇴한 사용자"),
--  다른 폰이 다시 받게 변경 번호가 오른다(인용한 답장도)
-- ════════════════════════════════════════════════════════════════════
\echo ''
\echo '── 탈퇴한 사용자의 크루 채팅(0058) ──────────────────────────────'
reset role;
select set_config('request.jwt.claims', '', false);
insert into auth.users (id, email, raw_user_meta_data) values
  ('58000000-0000-0000-0000-000000000001', 'leaver58@test', '{"full_name":"서진"}'),
  ('58000000-0000-0000-0000-000000000002', 'stay58@test', '{"full_name":"하린"}'),
  ('58000000-0000-0000-0000-000000000003', 'next58@test', '{"full_name":"태오"}'),
  ('58000000-0000-0000-0000-000000000004', 'gone58@test', '{"full_name":"유나"}');

-- 서진(크루장)이 크루를 만들고 공지 · 글 · 사진을 남긴다. 하린이 서진의 글에 답장한다
set role authenticated;
call pg_temp.login('58000000-0000-0000-0000-000000000001');
do $$
declare v_crew uuid;
begin
  v_crew := public.crew_create_card('새벽런', '해 뜨기 전 한 바퀴', '', null, null, '망원동', null, null, 0, null, null, '{}', 30);
  insert into fix (k, v) values ('dc', v_crew::text);
end $$;
reset role;
insert into public.crew_members (crew_id, user_id, role, joined_at) values
  (pg_temp.fx('dc')::uuid, '58000000-0000-0000-0000-000000000003', 'MEMBER', now() - interval '2 days'),
  (pg_temp.fx('dc')::uuid, '58000000-0000-0000-0000-000000000002', 'MEMBER', now() - interval '1 day'),
  (pg_temp.fx('dc')::uuid, '58000000-0000-0000-0000-000000000004', 'MEMBER', now() - interval '1 hour');
set role authenticated;
call pg_temp.login('58000000-0000-0000-0000-000000000001');
do $$
declare v_crew uuid := pg_temp.fx('dc')::uuid;
begin
  insert into fix (k, v) values ('dn', public.crew_chat_notice_save(v_crew, null, '토요일 6시 망원 한강공원', '늦으면 먼저 출발해요', true) ->> 'id');
  insert into fix (k, v) values ('dm1',
    public.crew_chat_send(v_crew, 'c5800000-0000-0000-0000-000000000001', '내일 비 오면 쉬어요') ->> 'id');
  insert into fix (k, v) values ('dm2',
    public.crew_chat_send(v_crew, 'c5800000-0000-0000-0000-000000000002', '코스 사진', null, '/9j/4AAQSkZJRgABAQ==') ->> 'id');
end $$;
call pg_temp.login('58000000-0000-0000-0000-000000000002');
do $$
declare v_crew uuid := pg_temp.fx('dc')::uuid; s jsonb;
begin
  insert into fix (k, v) values ('dr',
    public.crew_chat_send(v_crew, 'c5800000-0000-0000-0000-000000000003', '네 알겠어요', pg_temp.fx('dm1')::bigint) ->> 'id');
  s := public.crew_chat_sync(v_crew, null);
  insert into fix (k, v) values ('d_rev', s ->> 'last_rev');
end $$;

-- 서진이 앱에서 계정을 지운다
call pg_temp.login('58000000-0000-0000-0000-000000000001');
do $$ begin perform public.account_delete(); end $$;

reset role;
do $$
declare r record; v_since bigint := pg_temp.fx('d_rev')::bigint;
begin
  select * into r from public.crew_chat_messages where id = pg_temp.fx('dm1')::bigint;
  perform pg_temp.ok(found and r.author_id is null and r.body = '내일 비 오면 쉬어요' and r.client_id is null and r.rev > v_since,
    '계정을 지워도 메시지는 남고 작성자 · 요청 키만 빈다 — 변경 번호가 올라 다른 폰이 다시 받는다');
  perform pg_temp.ok(exists (select 1 from public.crew_chat_images where message_id = pg_temp.fx('dm2')::bigint),
    '탈퇴한 사용자의 사진도 남는다');
  perform pg_temp.ok((select rev from public.crew_chat_messages where id = pg_temp.fx('dr')::bigint) > v_since
                     and (select author_id from public.crew_chat_messages where id = pg_temp.fx('dr')::bigint)
                         = '58000000-0000-0000-0000-000000000002',
    '탈퇴한 사용자의 글을 인용한 답장도 다시 받는다(답장 작성자는 그대로)');
  select * into r from public.crew_chat_notices where id = pg_temp.fx('dn')::bigint;
  perform pg_temp.ok(found and r.author_id is null and r.pinned, '공지도 남는다(고정 그대로, 작성자만 빈다)');
  perform pg_temp.ok((select owner_id from public.crews where id = pg_temp.fx('dc')::uuid) = '58000000-0000-0000-0000-000000000003',
    '크루장 자리는 가장 오래된 크루원에게 넘어간다(0021 그대로)');
end $$;

set role authenticated;
call pg_temp.login('58000000-0000-0000-0000-000000000002');
do $$
declare v_crew uuid := pg_temp.fx('dc')::uuid; s jsonb; m jsonb; v_left boolean;
begin
  s := public.crew_chat_sync(v_crew, pg_temp.fx('d_rev')::bigint);
  perform pg_temp.ok(not (s ->> 'reset')::boolean, '따라오기로 받는다(처음부터 다시 받지 않는다)');
  select x into m from jsonb_array_elements(s -> 'messages') x where (x ->> 'id')::bigint = pg_temp.fx('dm1')::bigint;
  perform pg_temp.ok(m is not null and m -> 'author_id' = 'null'::jsonb and m ->> 'author_name' = '탈퇴한 사용자'
                     and (m ->> 'author_deleted')::boolean and m ->> 'body' = '내일 비 오면 쉬어요',
    '따라오기에 탈퇴한 사용자의 메시지가 이름 "탈퇴한 사용자"와 표시로 온다(내용은 그대로)');
  perform pg_temp.ok(jsonb_typeof(m -> 'can_delete') = 'boolean' and not (m ->> 'can_delete')::boolean
                     and m -> 'client_id' = 'null'::jsonb,
    '지울 수 있는가는 null 이 아니라 false 로 온다(예전 앱이 방을 읽지 못하는 일이 없게)');
  select x into m from jsonb_array_elements(s -> 'messages') x where (x ->> 'id')::bigint = pg_temp.fx('dr')::bigint;
  perform pg_temp.ok(m is not null and m -> 'reply' ->> 'author_name' = '탈퇴한 사용자'
                     and (m -> 'reply' ->> 'author_deleted')::boolean and not (m ->> 'author_deleted')::boolean
                     and (m ->> 'can_delete')::boolean,
    '답장의 인용도 "탈퇴한 사용자"로 바뀌어 온다(답장은 내 것 그대로)');
  select exists (select 1 from jsonb_array_elements(s -> 'messages') x
                  where x ->> 'kind' = 'SYSTEM' and x ->> 'event' = 'MEMBER_LEFT' and not (x ->> 'author_deleted')::boolean
                    and x -> 'author_name' = 'null'::jsonb) into v_left;
  perform pg_temp.ok(v_left, '나갔다는 알림 줄은 그대로 알림 줄이다(탈퇴한 사용자 표시 없음)');
  m := public.crew_chat_notice(pg_temp.fx('dn')::bigint);
  perform pg_temp.ok(m -> 'author_id' = 'null'::jsonb and m ->> 'author_name' = '탈퇴한 사용자' and (m ->> 'author_deleted')::boolean,
    '공지도 "탈퇴한 사용자"로 온다');
  perform pg_temp.ok((public.crew_chat_sync(v_crew, null) -> 'room' -> 'pinned' ->> 'author_name') = '탈퇴한 사용자',
    '방 정보의 고정 공지도 같다');
end $$;
call pg_temp.must_fail(format($q$ select public.crew_chat_delete(%s) $q$, pg_temp.fx('dm1')),
  '탈퇴한 사용자의 메시지는 다른 사람이 지울 수 없다');
do $$
begin
  perform public.crew_chat_report(pg_temp.fx('dm1')::bigint, 'SPAM');
  perform pg_temp.ok(true, '탈퇴한 사용자의 메시지도 신고할 수 있다');
end $$;
-- 새 크루장(태오)은 탈퇴한 사용자의 메시지를 숨길 수 있다
call pg_temp.login('58000000-0000-0000-0000-000000000003');
do $$
begin
  perform pg_temp.ok(public.crew_chat_hide(pg_temp.fx('dm2')::bigint) ->> 'state' = 'HIDDEN',
    '새 크루장은 탈퇴한 사용자의 메시지를 숨길 수 있다');
end $$;

-- 대시보드에서 계정을 지워도(0021 함수를 거치지 않아도) 같다
call pg_temp.login('58000000-0000-0000-0000-000000000004');
do $$
begin
  insert into fix (k, v) values ('dm4',
    public.crew_chat_send(pg_temp.fx('dc')::uuid, 'c5800000-0000-0000-0000-000000000004', '먼저 갈게요') ->> 'id');
end $$;
reset role;
do $$
declare v_before bigint := (select rev from public.crew_chat_messages where id = pg_temp.fx('dm4')::bigint);
begin
  delete from auth.users where id = '58000000-0000-0000-0000-000000000004';
  perform pg_temp.ok((select author_id is null and rev > v_before from public.crew_chat_messages where id = pg_temp.fx('dm4')::bigint),
    '대시보드에서 지워도 메시지는 남고 다시 받게 된다');
end $$;

-- 모양 검사는 그대로 — 알림 줄에는 작성자가 없고, 글에는 알림 종류가 없다
call pg_temp.must_fail(format($q$
  insert into public.crew_chat_messages (crew_id, seq, rev, author_id, kind, event)
  values ('%s', 999001, 999001, '58000000-0000-0000-0000-000000000002', 'SYSTEM', 'MEMBER_LEFT') $q$, pg_temp.fx('dc')),
  '알림 줄에는 작성자가 없다');
call pg_temp.must_fail(format($q$
  insert into public.crew_chat_messages (crew_id, seq, rev, kind, event, body)
  values ('%s', 999002, 999002, 'TEXT', 'MEMBER_LEFT', '글') $q$, pg_temp.fx('dc')),
  '글에는 알림 종류가 없다');
do $$
begin
  perform pg_temp.ok(not has_function_privilege('authenticated', 'public.crew_chat_on_author_gone()', 'execute')
                     and not has_function_privilege('authenticated', 'public.crew_chat_on_author_gone_replies()', 'execute'),
    '작성자 비우기 트리거 함수는 앱이 부르지 못한다');
end $$;

-- 크루가 함께 사라지는 계정 삭제(혼자인 크루장)는 막히지 않는다 — 크루가 먼저 지워지고 방 · 메시지는 뒤에 지워진다.
-- (앱에서는 메시지를 보낸 요청과 계정 삭제 요청이 따로다 — 여기서도 따로 커밋한다)
insert into auth.users (id, email) values ('58000000-0000-0000-0000-000000000005', 'solo58@test');
set role authenticated;
call pg_temp.login('58000000-0000-0000-0000-000000000005');
do $$
declare v_crew uuid;
begin
  v_crew := public.crew_create_card('혼자런', '혼자 달려요', '', null, null, '연남동', null, null, 0, null, null, '{}', 30);
  perform public.crew_chat_send(v_crew, 'c5800000-0000-0000-0000-000000000005', '혼자 인사');
  insert into fix (k, v) values ('dsolo', v_crew::text);
end $$;
do $$ begin perform public.account_delete(); end $$;
reset role;
do $$
begin
  perform pg_temp.ok(not exists (select 1 from public.crews where id = pg_temp.fx('dsolo')::uuid)
                     and not exists (select 1 from public.crew_chat_messages where crew_id = pg_temp.fx('dsolo')::uuid),
    '크루원이 없던 크루장이 지우면 크루와 대화가 함께 사라진다(전과 같다)');
end $$;
select set_config('request.jwt.claims', '', false);

-- ════════════════════════════════════════════════════════════════════
--  0059 신발 내구도(1 = 10m, 100m 마다 10) · 신발마다 다른 최대 내구도 · 레벨업 스탯 포인트
-- ════════════════════════════════════════════════════════════════════
\echo ''
\echo '── 신발 내구도 · 스탯 포인트(0059) ──────────────────────────────'
reset role;
select set_config('request.jwt.claims', '', false);

do $$
begin
  perform pg_temp.ok(economy.durability_wear(99) = 0 and economy.durability_wear(100) = 10
                     and economy.durability_wear(5090) = 500 and economy.durability_wear(null) = 0
                     and economy.durability_wear(-30) = 0,
    '100m 마다 10 닳는다 — 100m 가 안 되는 나머지는 닳지 않는다');
  -- 0116 — 새 신발로 달릴 수 있는 시간(1분 = 5): 일반 22 ~ 40분 … 피니시 99 ~ 178분, 5(1분) 단위
  perform pg_temp.ok(economy.stat_durability('COMMON', 0) = 110 and economy.stat_durability('COMMON', 1) = 200
                     and economy.stat_durability('COMMON', 0.5) = 155 and economy.stat_durability('FINISH', 1) = 890
                     and economy.durability_roll('COMMON', 0) = 110 and economy.durability_roll('COMMON', 65535) = 200,
    '최대 내구도는 등급 범위 안에서 5(1분) 단위 — 일반 110 ~ 200(22 ~ 40분) … 피니시 495 ~ 890 (0116)');
  -- 0116 — 수리비는 그 신발의 효율에 비례: 내구도 1 = 0.45 × 110걸음 × 걸음당 SUP ÷ 5 × 효율 지수 ÷ 100
  perform pg_temp.ok(round(economy.repair_cost_per_unit('COMMON', 1), 6) = round(0.45 * 110 * 0.01 / 5 * 1.4, 6)
                     and round(economy.repair_cost_per_unit('RARE', 1) / economy.repair_cost_per_unit('COMMON', 1), 2) = 1.5
                     and economy.repair_cost_per_unit('COMMON', 5) = economy.repair_cost_per_unit('COMMON', 1),
    '화면용 수리 단가 — 가운데로 뽑힌 신발의 값, 등급마다 1.5배, 레벨 표 없음 (0116)');
  perform pg_temp.ok(economy.max_level('COMMON') = 20 and economy.max_level('RARE') = 20 and economy.max_level('EPIC') = 26
                     and economy.max_level('LEGENDARY') = 27 and economy.max_level('REDLINE') = 28 and economy.max_level('FINISH') = 30,
    '최대 레벨 — 일반 · 레어 20, 에픽 26 · 레전더리 27 · 레드라인 28 · 피니시 30 (0066)');
  perform pg_temp.ok(economy.points_total_of('PAID_DRAW', 'COMMON', 20) = 2 * 19 + 3 * 4
                     and economy.points_total_of('PAID_DRAW', 'RARE', 20) = 3 * 19 + 5 * 4
                     and economy.points_total_of('PAID_DRAW', 'EPIC', 26) = 4 * 25 + 6 * 5
                     and economy.points_total_of('PAID_DRAW', 'LEGENDARY', 27) = 5 * 26 + 8 * 5
                     and economy.points_total_of('PAID_DRAW', 'REDLINE', 28) = 6 * 27 + 9 * 5
                     and economy.points_total_of('PAID_DRAW', 'FINISH', 30) = 8 * 29 + 12 * 6
                     and economy.points_total_of('PAID_DRAW', 'FINISH', 30) - economy.points_total_of('PAID_DRAW', 'FINISH', 29) = 20
                     and economy.points_total_of('PAID_DRAW', 'FINISH', 1) = 0
                     and economy.points_total_of('IMPORT', 'FINISH', 30) = 0,
    '레벨업 포인트 — 레벨마다 2 · 3 · 4 · 5 · 6 · 8, 5레벨마다 3 · 5 · 6 · 8 · 9 · 12 더 (0116)');
  perform pg_temp.ok(economy.point_rate_of('COMMON') = 100 and economy.point_rate_of('FINISH') = 180
                     and economy.dur_max_of(155, 'COMMON', 10) = 171 and economy.dur_max_of(500, 'FINISH', 10) = 590,
    '포인트 1 = 뽑은 값의 +1.0 ~ +1.8%(등급마다) — 내구도도 같은 폭 (0116)');
  perform pg_temp.ok((select lo = 0 and hi = 8000 from economy.efficiency_range('COMMON'))
                     and (select lo = 65938 and hi = 126688 from economy.efficiency_range('FINISH'))
                     and (select lo = 0 and hi = 4444 from economy.comfort_range('COMMON'))
                     and economy.stat_efficiency('RARE', 0.5) = 11000,
    '효율 지수 일반 100 ~ 180 … 피니시 759 ~ 1,367(등급마다 1.5배), 착화감 일반 100 ~ 180 (0116)');
  perform pg_temp.ok(economy.durability_factor(100) = 1 and economy.durability_factor(0.5) = 1
                     and economy.durability_factor(0) = 0,
    '적립은 남은 비율이 0 일 때만 없다 (0066)');
  perform pg_temp.ok(economy.points_total('PAID_DRAW', 5) = 16 and economy.points_total('PAID_DRAW', 1) = 0
                     and economy.points_total('IMPORT', 5) = 0 and economy.points_total('MINT', 9) = 0,
    '레벨마다 포인트 4 — 폰에서 올린 예전 신발은 없다');
  -- 위 검사들이 만든 신발 모두(뽑기 · 첫 신발 · 강화 · 체인 · 손으로 넣은 줄)
  perform pg_temp.ok(not exists (
      select 1 from public.market_sneakers s, lateral economy.durability_range(s.rarity) r
       where s.dur_base not between r.lo and r.hi or s.dur_base % 5 <> 0
          or s.dur_max <> economy.dur_max_of(s.dur_base, s.rarity, s.pts_dur)
          or s.dur_now not between 0 and s.dur_max
          or s.durability_pts <> round(100.0 * s.dur_now / s.dur_max, 2)),
    '모든 신발의 최대 내구도가 등급 범위 안이고, 남은 비율은 남은 내구도에서 나온다');
end $$;

-- (0059 의 '이미 있던 신발 옮기기' 검사는 뺐다 — 0066 이 모든 신발을 비우고 새로 시작해 옮길 신발이 없다)
insert into auth.users (id, email, raw_user_meta_data) values
  ('59000000-0000-0000-0000-000000000002', 'fresh59@test', '{"full_name":"새신발"}');

-- 새 신발 · 포인트 나누기
-- 오래 달려 보는 신발이라 레전더리 이상으로 뽑는다(0066) — 레드라인 · 피니시도 나올 수 있어 받은 포인트는 등급 표에서 읽는다
insert into fix (k, v) select 'p59', economy.draw_create('59000000-0000-0000-0000-000000000002', 'PAID_DRAW', 'LEGENDARY')::text;
update public.market_sneakers set level = 3 where id = pg_temp.fx('p59')::bigint;
with x as (
  insert into public.market_sneakers (owner_id, faction, rarity, variant, level, durability, origin,
                                      efficiency_bps, comfort_bps)
  values ('59000000-0000-0000-0000-000000000002', 'FIRE', 'LEGENDARY', 0, 30, 100, 'PAID_DRAW', 1000, 1200)
  returning id)
insert into fix (k, v) select 'l59', id::text from x;
with x as (
  insert into public.market_sneakers (owner_id, faction, rarity, variant, level, durability, origin)
  values ('59000000-0000-0000-0000-000000000002', 'WATER', 'RARE', 0, 1, 100, 'IMPORT')
  returning id)
insert into fix (k, v) select 'i59', id::text from x;
insert into fix (k, v) select 'p59pts', economy.points_total_of(s.origin, s.rarity, 3)::text
  from public.market_sneakers s where s.id = pg_temp.fx('p59')::bigint;
insert into fix (k, v) select 'p59unit', economy.repair_unit_of(s)::text
  from public.market_sneakers s where s.id = pg_temp.fx('p59')::bigint;
insert into fix (k, v) select 'p59rate', economy.point_rate_of(s.rarity)::text
  from public.market_sneakers s where s.id = pg_temp.fx('p59')::bigint;
set role authenticated;
call pg_temp.login('59000000-0000-0000-0000-000000000002');
do $$
declare
  v_id bigint := pg_temp.fx('p59')::bigint;
  r record;
  r2 record;
  v_pts int := pg_temp.fx('p59pts')::int;
begin
  select * into r from public.my_sneakers() where id = v_id;
  perform pg_temp.ok(r.durability = 100 and r.durability_now = r.durability_max and r.durability_max = r.durability_base
                     and v_pts in (10, 12, 16) and r.points_total = v_pts and r.points_free = v_pts and not r.points_respec
                     and r.efficiency_bps = r.efficiency_base_bps and r.comfort_bps = r.comfort_base_bps,
    '새 신발 — 내구도 가득, Lv3 은 포인트(레벨마다 레전더리 5 · 레드라인 6 · 피니시 8)가 남아 있고 효율 · 착화감은 레벨 1 값 그대로 (0116)');
  perform pg_temp.ok(r.repair_cost_per_unit = pg_temp.fx('p59unit')::numeric
                     and r.repair_cost_per_point = round(r.repair_cost_per_unit * r.durability_max / 100, 4),
    '수리 값 — 그 신발의 내구도 1 값(효율에 비례)과, 예전 앱이 읽는 1% 값 (0116)');
  perform pg_temp.ok(public.sneaker_points_set(v_id, 2, 1, 1, '59000000-0000-0000-00a0-000000000002') = v_pts - 4,
    '포인트 4 를 나눈다(효율 2 · 착화감 1 · 내구도 1)');
  select * into r2 from public.my_sneakers() where id = v_id;
  perform pg_temp.ok(r2.efficiency_bps = (round((10000 + r.efficiency_base_bps) * (1 + pg_temp.fx('p59rate')::int * 2 / 10000.0)) - 10000)::int
                     and r2.comfort_bps = (10000 - round((10000 - r.comfort_base_bps) / (1 + pg_temp.fx('p59rate')::int / 10000.0)))::int
                     and r2.durability_max = r.durability_base + round(r.durability_base * pg_temp.fx('p59rate')::int / 10000.0)
                     and r2.durability_now = r.durability_now + r2.durability_max - r.durability_max
                     and r2.points_free = v_pts - 4 and r2.durability = 100,
    '효율 · 착화감 · 최대 내구도는 포인트마다 뽑은 값의 등급 폭(레전더리 1.4% …)만큼 (0116)');
  perform pg_temp.ok(public.sneaker_points_set(v_id, 2, 1, 1, '59000000-0000-0000-00a0-000000000002') = v_pts - 4,
    '같은 요청 번호로 다시 보내면 처음 결과');
  perform pg_temp.ok((select points_free from public.my_sneakers() where id = v_id) = v_pts - 4, '— 한 번만 나눴다');
  perform pg_temp.ok(public.sneaker_points_set(v_id, 2, 1, 1) = v_pts - 4, '같은 값을 다시 보내도 된다');
  perform pg_temp.ok((select durability_max = r2.durability_max and points_free = v_pts - 4
                        from public.my_sneakers() where id = v_id), '— 바뀌는 것이 없다');
  insert into fix (k, v) values ('p59max', r2.durability_max::text);
end $$;
call pg_temp.must_fail(format($q$ select public.sneaker_points_set(%s, 1, 1, 1) $q$, pg_temp.fx('p59')),
  '나눈 포인트는 줄일 수 없다');
call pg_temp.must_fail(format($q$ select public.sneaker_points_set(%s, 20, 1, 1) $q$, pg_temp.fx('p59')),
  '받은 포인트보다 많이 나눌 수 없다');
call pg_temp.must_fail(format($q$ select public.sneaker_points_set(%s, 2, 1, -1) $q$, pg_temp.fx('p59')),
  '음수 포인트는 받지 않는다');
call pg_temp.must_fail(format($q$ select public.sneaker_points_set(%s, 0, 139, 0) $q$, pg_temp.fx('l59')),
  '착화감은 에너지 70% 절약까지 — 레전더리 12% + 포인트 139(1.4% 씩) 는 막힌다 (0116)');
do $$
declare v_free int;
begin
  -- 고친 뒤의 값은 다음 문장에서 읽는다(한 문장 안의 my_sneakers 는 문장이 시작될 때의 값을 본다)
  -- 레전더리 Lv30(예전 줄) — 받은 포인트 5 × 29 + 8 × 6 = 193 (0116)
  v_free := public.sneaker_points_set(pg_temp.fx('l59')::bigint, 0, 138, 0);
  perform pg_temp.ok(v_free = 55
                     and (select comfort_bps from public.my_sneakers() where id = pg_temp.fx('l59')::bigint) = 6999,
    '착화감 70% 까지는 된다 (0116)');
end $$;
call pg_temp.must_fail(format($q$ select public.sneaker_points_set(%s, 0, 0, 0) $q$, pg_temp.fx('i59')),
  '폰에서 올린 예전 신발은 포인트가 없다');
call pg_temp.login('f1f1f1f1-f1f1-f1f1-f1f1-f1f1f1f1f1f1');
call pg_temp.must_fail(format($q$ select public.sneaker_points_set(%s, 4, 0, 0) $q$, pg_temp.fx('p59')),
  '남의 신발에는 나눌 수 없다');

-- 수리 — 남은 내구도로. 일부만 고칠 수도 있고, 돌려주는 값은 예전처럼 고친 뒤의 남은 비율
reset role;
update public.market_sneakers set dur_now = dur_now - 130 where id = pg_temp.fx('p59')::bigint;
insert into public.sup_ledger (user_id, kind, amount, description)
values ('59000000-0000-0000-0000-000000000002', 'EARN_EVENT', 1000, '검사용 잔고');
set role authenticated;
call pg_temp.login('59000000-0000-0000-0000-000000000002');
do $$
declare
  v_id bigint := pg_temp.fx('p59')::bigint;
  r record;
  v_before numeric;
  v_pct numeric;
begin
  select * into r from public.my_sneakers() where id = v_id;
  perform pg_temp.ok(r.durability_now = r.durability_max - 130, '130점(26분) 닳은 신발');
  v_before := (select balance from public.my_economy());
  v_pct := public.sneaker_repair(v_id, 30, '59000000-0000-0000-00a0-000000000003');
  perform pg_temp.ok((select durability_now from public.my_sneakers() where id = v_id) = r.durability_now + 30
                     and (select balance from public.my_economy()) = v_before - round(30 * r.repair_cost_per_unit, 4)
                     and v_pct = round(100.0 * (r.durability_now + 30) / r.durability_max, 2),
    '30점(6분)만 고치면 30점 값만 — 돌려주는 값은 고친 뒤의 남은 비율');
  v_before := (select balance from public.my_economy());
  v_pct := public.sneaker_repair(v_id, null, '59000000-0000-0000-00a0-000000000004');
  perform pg_temp.ok(v_pct = 100
                     and (select durability_now = durability_max from public.my_sneakers() where id = v_id)
                     and (select balance from public.my_economy()) = v_before - round(100 * r.repair_cost_per_unit, 4),
    '비우면 가득 — 남은 100점(20분) 값');
end $$;

-- 러닝 — 신은 신발이 달린 1분마다 5 닳고(0064), 남은 비율이 0 보다 크면 적립 그대로 · 다 닳은 뒤의 걸음은 적립하지 않는다(0066)
-- 레전더리 이상(피니시면 효율 지수 1,000 넘게)이라 하루 금액 상한에 닿지 않게 잠시 연다 (0116)
reset role;
update public.economy_settings set value = '100000' where key in ('daily_earn_cap', 'upload_daily_cap');
set role authenticated;
call pg_temp.login('59000000-0000-0000-0000-000000000002');
do $$
declare
  v_id bigint := pg_temp.fx('p59')::bigint;
  r record;
  v_start timestamptz := now() - interval '6 hours';
  v_eff int;
  v_now int;
  v_dist numeric;
begin
  perform public.sneaker_equip(v_id);
  perform pg_temp.ok((select energy_max from public.my_economy()) = 10 + 29 * 2,
    '에너지 최대치는 가진 신발 가운데 가장 높은 레벨(레전더리 Lv30 — 68칸)을 따른다 (0116)');
  select efficiency_bps, durability_now into v_eff, v_now from public.my_sneakers() where id = v_id;
  select * into r from public.record_session(v_start, v_start + interval '1201 seconds', 2000, 1201,
    pg_temp.track(v_start, 1200, 0.00001), 0, 1, '', false);
  select distance_meters into v_dist from public.walk_sessions where id = r.session_id;
  perform pg_temp.ok(r.verdict = 'CLEAN' and v_dist >= 1000
                     and (select durability_now from public.my_sneakers() where id = v_id) = v_now - 100,
    format('%sm 를 1201초(20분) 달렸다 → 남은 내구도 100 줄었다(1분마다 5, 0064)', round(v_dist)));
  perform pg_temp.ok(r.points_awarded = round(2000 * 0.01 * (1 + v_eff / 10000.0), 4),
    '내구도가 남아 있으면 — 적립 그대로(나눈 효율 포인트까지 더해)');
end $$;
reset role;
update public.market_sneakers set dur_now = dur_max * 30 / 100 where id = pg_temp.fx('p59')::bigint;
set role authenticated;
call pg_temp.login('59000000-0000-0000-0000-000000000002');
do $$
declare
  v_id bigint := pg_temp.fx('p59')::bigint;
  r record;
  v_start timestamptz := now() - interval '4 hours';
  v_eff int;
begin
  select efficiency_bps into v_eff from public.my_sneakers() where id = v_id;
  perform pg_temp.ok((select durability between 29 and 30 from public.my_sneakers() where id = v_id), '남은 비율 약 30%');
  -- 레전더리 최대 약 200(40분)의 30% = 약 12분 — 10분 러닝은 다 닳지 않는다
  select * into r from public.record_session(v_start, v_start + interval '601 seconds', 1000, 601,
    pg_temp.track(v_start, 600, 0.00002), 0, 1, '', false);
  perform pg_temp.ok(r.points_awarded = round(1000 * 0.01 * (1 + v_eff / 10000.0), 4),
    '남은 비율 30% 라도 그 러닝 동안 다 닳지 않으면 적립 그대로(예전엔 30% 덜, 0066)');
end $$;
-- 남은 내구도 50(10분) 으로 20분 달렸다 — 앞의 10분 걸음만 적립
reset role;
update public.market_sneakers set dur_now = 50 where id = pg_temp.fx('p59')::bigint;
set role authenticated;
call pg_temp.login('59000000-0000-0000-0000-000000000002');
do $$
declare
  v_id bigint := pg_temp.fx('p59')::bigint;
  r record;
  v_start timestamptz := now() - interval '2 hours';
  v_eff int;
begin
  select efficiency_bps into v_eff from public.my_sneakers() where id = v_id;
  select * into r from public.record_session(v_start, v_start + interval '1201 seconds', 2000, 1201,
    pg_temp.track(v_start, 1200, 0.00001), 0, 1, '', false);
  perform pg_temp.ok(r.points_awarded = round(floor(2000 * 50 * 12 / 1201.0) * 0.01 * (1 + v_eff / 10000.0), 4)
                     and (select verdict_reason from public.walk_sessions where id = r.session_id) like '%다 닳은 뒤%'
                     and (select durability_now from public.my_sneakers() where id = v_id) = 0,
    '내구도가 다 닳은 뒤의 걸음은 적립하지 않는다 — 남은 10분 몫만, 신발은 0 (0066)');
end $$;
-- 다 닳은 신발 — 적립 없음
do $$
declare
  r record;
  v_start timestamptz := now() - interval '90 minutes';
begin
  select * into r from public.record_session(v_start, v_start + interval '301 seconds', 800, 301,
    pg_temp.track(v_start, 300, 0.00001), 0, 1, '', false);
  perform pg_temp.ok(r.points_awarded = 0
                     and (select verdict_reason from public.walk_sessions where id = r.session_id) like '%다 닳%',
    '남은 비율 0% — 적립이 없다 (0066)');
end $$;
reset role;
update public.economy_settings set value = '600' where key = 'daily_earn_cap';
update public.economy_settings set value = '1200' where key = 'upload_daily_cap';
set role authenticated;
call pg_temp.login('59000000-0000-0000-0000-000000000002');

-- 남은 비율만 바로 쓰는 예전 길도 남은 내구도로 옮겨진다(관리자 손질 등) · 표는 받은 것보다 많은 포인트를 받지 않는다
reset role;
do $$
declare s public.market_sneakers;
begin
  update public.market_sneakers set durability_pts = 50 where id = pg_temp.fx('l59')::bigint;
  select * into s from public.market_sneakers where id = pg_temp.fx('l59')::bigint;
  perform pg_temp.ok(s.dur_now = s.dur_max / 2 and s.durability_pts = 50 and s.durability = 50,
    '남은 비율을 바로 써도 남은 내구도 · 옛 정수 칸이 따라온다');
end $$;
call pg_temp.must_fail(format($q$ update public.market_sneakers set pts_eff = 5000 where id = %s $q$, pg_temp.fx('l59')),
  '받은 포인트(등급 · 레벨 표)보다 많이 나눈 줄은 표가 받지 않는다');

-- 체인(v3 금고) 신발 — 남은 비율이 오르면(수리 · 내구도 포인트) 스탯 갱신을 줄 세우고, 닳는 것은 올리지 않는다
-- 앞의 러닝으로 다 닳았다 — 체인에 올리기 전에 채워 둔다
update public.market_sneakers set dur_now = 100 where id = pg_temp.fx('p59')::bigint;
update public.market_sneakers set token_id = 1000959 where id = pg_temp.fx('p59')::bigint;
do $$
declare v_before int;
begin
  v_before := (select count(*) from public.chain_jobs where kind = 'STATS_SYNC' and sneaker_id = pg_temp.fx('p59')::bigint);
  update public.market_sneakers set dur_now = dur_now - 10 where id = pg_temp.fx('p59')::bigint;
  perform pg_temp.ok((select count(*) from public.chain_jobs where kind = 'STATS_SYNC'
                       and sneaker_id = pg_temp.fx('p59')::bigint) = v_before, '닳는 것은 체인에 올리지 않는다');
  update public.market_sneakers set dur_now = dur_now + 5 where id = pg_temp.fx('p59')::bigint;
  perform pg_temp.ok((select count(*) from public.chain_jobs where kind = 'STATS_SYNC' and status = 'QUEUED'
                       and sneaker_id = pg_temp.fx('p59')::bigint) = 1,
    '남은 내구도가 오르면 체인 스탯 갱신을 줄 세운다');
end $$;

-- 체인 메타데이터용 — 토큰의 나눈 포인트 · 최대 내구도(어테스터만)
set role authenticated;
call pg_temp.login('59000000-0000-0000-0000-000000000002');
call pg_temp.must_fail($q$ select * from public.attester_sneaker_points(1000959) $q$,
  '앱은 토큰 포인트 함수를 부를 수 없다');
reset role;
set role stepup_attester;
select set_config('request.jwt.claims',
  (coalesce(nullif(current_setting('request.jwt.claims', true), ''), '{}')::jsonb || '{"role":"stepup_attester"}')::text, false);
do $$
declare r record;
begin
  select * into r from public.attester_sneaker_points(1000959);
  perform pg_temp.ok(r.efficiency_points = 2 and r.comfort_points = 1 and r.durability_points = 1
                     and r.durability_max = pg_temp.fx('p59max')::int,
    '어테스터는 토큰의 나눈 포인트 · 최대 내구도를 읽는다');
  perform pg_temp.ok(not exists (select 1 from public.attester_sneaker_points(424242)), '모르는 토큰은 줄이 없다');
end $$;
reset role;
select set_config('request.jwt.claims', '', false);

-- ════════════════════════════════════════════════════════════════════
\echo '── 주간 리더보드(0061) ──────────────────────────────────────────'
-- ════════════════════════════════════════════════════════════════════

reset role;
insert into auth.users (id, email, raw_user_meta_data) values
  ('61000000-0000-0000-0000-000000000001', 'lb1@test', '{"full_name":"가람"}'),
  ('61000000-0000-0000-0000-000000000002', 'lb2@test', '{"full_name":"나래"}'),
  ('61000000-0000-0000-0000-000000000003', 'lb3@test', '{"full_name":"다온"}'),
  ('61000000-0000-0000-0000-000000000004', 'lb4@test', '{"full_name":"라온"}'),
  ('61000000-0000-0000-0000-000000000005', 'lb5@test', '{"full_name":"마루"}');

do $$
begin
  perform pg_temp.ok(
    not has_function_privilege('anon', 'public.weekly_runner_board(int)', 'execute')
    and not has_function_privilege('anon', 'public.weekly_crew_board(int)', 'execute')
    and has_function_privilege('authenticated', 'public.weekly_runner_board(int)', 'execute')
    and has_function_privilege('authenticated', 'public.weekly_crew_board(int)', 'execute')
    and not has_function_privilege('authenticated', 'public.lb_week_start(int)', 'execute'),
    '로그인 전에는 주간 순위를 못 부르고, 주 경계 도움 함수는 앱이 부르지 못한다');
  perform pg_temp.ok(public.lb_week_start(0) = public.crew_week_start()
                     and public.lb_week_start(-1) = public.crew_week_start() - interval '7 days'
                     and public.lb_week_start(1) = public.crew_week_start() + interval '7 days',
    '주는 크루 홈과 같은 한국 시간 월요일부터 7일');
end $$;

-- 가람 · 나래는 크루 A, 다온은 크루 B, 마루는 크루 C(이번 주 기록 없음), 라온은 크루도 기록도 없다
set role authenticated;
call pg_temp.login('61000000-0000-0000-0000-000000000001');
do $$
declare v uuid;
begin
  v := public.crew_create_card('주간A', '한 주 함께', '같이 달려요', null, null, '마포', null, null, 0, null, null, '{}', 30, true, 100);
  insert into fix (k, v) values ('lbA', v::text);
end $$;
call pg_temp.login('61000000-0000-0000-0000-000000000003');
do $$
declare v uuid;
begin
  v := public.crew_create_card('주간B', '한 주 함께', '같이 달려요', null, null, '성수', null, null, 0, null, null, '{}', 30, true, 100);
  insert into fix (k, v) values ('lbB', v::text);
end $$;
call pg_temp.login('61000000-0000-0000-0000-000000000005');
do $$
declare v uuid;
begin
  v := public.crew_create_card('주간C', '한 주 함께', '같이 달려요', null, null, '합정', null, null, 0, null, null, '{}', 30, true, 100);
  insert into fix (k, v) values ('lbC', v::text);
end $$;

reset role;
insert into public.crew_members (crew_id, user_id, role)
values (pg_temp.fx('lbA')::uuid, '61000000-0000-0000-0000-000000000002', 'MEMBER');

do $$
declare
  ws timestamptz := public.crew_week_start();
  span interval := now() - public.crew_week_start();
  a uuid := pg_temp.fx('lbA')::uuid;
  b uuid := pg_temp.fx('lbB')::uuid;
begin
  -- 이번 주 — 가람 900km(크루 A) · 나래 800km(크루 A) · 다온 800km(크루 B, 나래와 같은 거리)
  insert into public.walk_sessions (user_id, started_at, ended_at, duration_sec, steps, distance_meters, verdict, crew_id) values
    ('61000000-0000-0000-0000-000000000001', ws + span * 0.2, ws + span * 0.3, 3600, 9000, 900000, 'CLEAN', a),
    ('61000000-0000-0000-0000-000000000002', ws + span * 0.3, ws + span * 0.4, 3600, 9000, 800000, 'CLEAN', a),
    ('61000000-0000-0000-0000-000000000003', ws + span * 0.4, ws + span * 0.5, 3600, 9000, 800000, 'CLEAN', b),
    -- 무효 판정은 세지 않는다
    ('61000000-0000-0000-0000-000000000001', ws + span * 0.5, ws + span * 0.6, 600, 900, 5000000, 'VOID', a),
    -- 지난주 — 나래 600km(크루 A) · 가람 500km(크루 A) · 다온 650km(크루 B)
    ('61000000-0000-0000-0000-000000000002', ws - interval '2 days', ws - interval '2 days' + interval '1 hour', 3600, 9000, 600000, 'CLEAN', a),
    ('61000000-0000-0000-0000-000000000001', ws - interval '1 day', ws - interval '1 day' + interval '1 hour', 3600, 9000, 500000, 'CLEAN', a),
    ('61000000-0000-0000-0000-000000000003', ws - interval '3 days', ws - interval '3 days' + interval '1 hour', 3600, 9000, 1150000, 'CLEAN', b);
end $$;
set role authenticated;

call pg_temp.login('61000000-0000-0000-0000-000000000001');
do $$
declare
  r jsonb := public.weekly_runner_board(2);
  v_this date := (public.crew_week_start() at time zone 'Asia/Seoul')::date;
begin
  perform pg_temp.ok((r->>'week_start')::date = v_this and (r->>'week_end')::date = v_this + 7 and r->>'timezone' = 'Asia/Seoul'
                     and r ? 'as_of',
    '개인 순위 — 기간(시작 · 끝(제외) · 시간대)과 집계 시각이 함께 온다');
  perform pg_temp.ok((r->'me'->>'rank')::int = 1 and (r->'me'->>'meters')::numeric = 900000 and (r->'me'->>'is_me')::boolean
                     and r->'me'->>'name' = '가람' and (r->'me'->>'runs')::int = 1,
    '무효 러닝은 빼고 이번 주 거리로 1위');
  perform pg_temp.ok((r->'me'->>'previous_rank')::int = 3,
    '지난주 순위는 같은 규칙으로 다시 센 값(다온 1150 · 나래 600 · 가람 500km → 3위)');
  perform pg_temp.ok(r->'ahead' = 'null'::jsonb or r->'ahead' is null, '1위에게는 바로 앞이 없다(0위를 만들지 않는다)');
  perform pg_temp.ok(jsonb_array_length(r->'top') = 2 and (r->'top'->0->>'rank')::int = 1 and (r->'top'->1->>'rank')::int = 2,
    '상위는 요청한 수만큼, 순위 순');
  perform pg_temp.ok(jsonb_array_length(r->'nearby') = 3 and (r->'nearby'->0->>'is_me')::boolean,
    '내 앞뒤 둘 — 1위면 나와 뒤 둘');
  perform pg_temp.ok((r->>'my_meters')::numeric = 900000 and (r->>'my_runs')::int = 1 and jsonb_array_length(r->'my_run_list') = 1
                     and (r->'my_run_list'->0->>'meters')::numeric = 900000,
    '이번 주 내 러닝 — 무효를 뺀 목록과 합이 순위 거리와 같다');
  perform pg_temp.ok((r->>'total')::int >= 3, '순위에 든 전체 인원이 함께 온다');
end $$;

call pg_temp.login('61000000-0000-0000-0000-000000000003');
do $$
declare r jsonb := public.weekly_runner_board(20);
begin
  perform pg_temp.ok((r->'me'->>'rank')::int = 3 and (r->'ahead'->>'rank')::int = 2 and r->'ahead'->>'name' = '나래',
    '같은 거리면 기존 순위표처럼 이름 순 — 다온은 나래 다음');
  perform pg_temp.ok((r->'ahead'->>'meters')::numeric = (r->'me'->>'meters')::numeric,
    '바로 앞과 같은 값이면 차이 0(동점) — 앱이 같은 답의 두 값으로 뺀다');
  perform pg_temp.ok((r->'me'->>'previous_rank')::int = 1, '지난주 1위(1150km)');
  perform pg_temp.ok((r->'nearby'->0->>'rank')::int = 1 and (r->'nearby'->2->>'is_me')::boolean
                     and (select bool_and((e->>'rank')::int between 1 and 5) from jsonb_array_elements(r->'nearby') e),
    '내 앞뒤 둘 — 내 순위 ± 2 안의 줄만');
end $$;

call pg_temp.login('61000000-0000-0000-0000-000000000004');
do $$
declare r jsonb := public.weekly_runner_board(20);
begin
  perform pg_temp.ok((r->'me') = 'null'::jsonb and (r->'ahead') = 'null'::jsonb and jsonb_array_length(r->'nearby') = 0
                     and (r->>'my_meters')::numeric = 0 and (r->>'my_runs')::int = 0 and jsonb_array_length(r->'my_run_list') = 0,
    '이번 주에 달리지 않았으면 순위 없음(0위 · 가짜 줄 없음)');
  perform pg_temp.ok(r->>'my_name' = '라온', '순위가 없어도 내 이름은 온다(화면의 "라온, 이번 주 나의 순위")');
  perform pg_temp.ok(not exists (select 1 from jsonb_array_elements(r->'top') e where (e->>'meters')::numeric <= 0),
    '0 m 인 사람은 순위에 넣지 않는다');
end $$;

-- 크루 순위
call pg_temp.login('61000000-0000-0000-0000-000000000002');
do $$
declare
  c jsonb := public.weekly_crew_board(30);
  a jsonb;
begin
  select e into a from jsonb_array_elements(c->'top') e where e->>'crew_id' = pg_temp.fx('lbA');
  perform pg_temp.ok((a->>'rank')::int = 1 and (a->>'meters')::numeric = 1700000 and (a->>'runners')::int = 2,
    '크루 순위는 크루 전체 거리(지금 크루원이 그 크루로 달린 것, 무효 제외) — 1인당이 아니다');
  perform pg_temp.ok((a->>'previous_rank')::int = 2, '지난주 크루 순위(B 1150km · A 1100km → A 2위)');
  perform pg_temp.ok(c->'my_crew'->>'crew_id' = pg_temp.fx('lbA') and (c->'my_crew'->>'rank')::int = 1
                     and (c->'my_crew'->>'is_mine')::boolean,
    '우리 크루는 대표 크루(가장 먼저 가입한 크루)');
  perform pg_temp.ok(jsonb_array_length(c->'nearby') >= 2 and (c->'nearby'->0->>'rank')::int = 1,
    '우리 크루 앞뒤 둘');
  perform pg_temp.ok((c->>'week_start')::date = (public.crew_week_start() at time zone 'Asia/Seoul')::date,
    '크루 순위도 같은 주');
end $$;

call pg_temp.login('61000000-0000-0000-0000-000000000005');
do $$
declare c jsonb := public.weekly_crew_board(30);
begin
  perform pg_temp.ok(c->'my_crew'->>'crew_id' = pg_temp.fx('lbC') and c->'my_crew'->'rank' = 'null'::jsonb
                     and (c->'my_crew'->>'meters')::numeric = 0 and jsonb_array_length(c->'nearby') = 0,
    '이번 주 기록이 없는 우리 크루는 순위 없이(0위가 아니다)');
  perform pg_temp.ok(not exists (select 1 from jsonb_array_elements(c->'top') e where e->>'crew_id' = pg_temp.fx('lbC')),
    '기록 없는 크루는 순위 목록에 없다');
end $$;

call pg_temp.login('61000000-0000-0000-0000-000000000004');
do $$
declare c jsonb := public.weekly_crew_board(1);
begin
  perform pg_temp.ok(c->'my_crew' = 'null'::jsonb and jsonb_array_length(c->'nearby') = 0, '크루가 없으면 우리 크루가 없다');
  perform pg_temp.ok(jsonb_array_length(c->'top') = 1 and (c->>'total')::int >= 2, '상위는 요청한 수만큼, 전체 수는 따로');
end $$;
reset role;

-- ════════════════════════════════════════════════════════════════════
\echo '── 응답을 잃고 다시 보내도 한 번만: 거래소 · 글 · 댓글 · 좋아요 (0062) ──'
-- ════════════════════════════════════════════════════════════════════
insert into auth.users (id, email) values
  ('62000000-0000-0000-0000-000000000001', 'retry1@test'),
  ('62000000-0000-0000-0000-000000000002', 'retry2@test')
on conflict do nothing;
insert into public.sup_ledger (user_id, kind, amount, description) values
  ('62000000-0000-0000-0000-000000000002', 'EARN_WALK', 5000, '검사용');
set role authenticated;

-- 구매 입찰: 같은 요청 번호로 다시 보내도 값을 한 번만 묶는다
call pg_temp.login('62000000-0000-0000-0000-000000000002');
do $$
declare
  v_me uuid := '62000000-0000-0000-0000-000000000002';
  v_before numeric := pg_temp.bal(v_me);
  v_bid bigint;
  v_again bigint;
begin
  v_bid := public.market_bid('LIGHTNING', 'LEGENDARY', 7, 30, 120, '00620000-0000-0000-0000-000000000001');
  v_again := public.market_bid('LIGHTNING', 'LEGENDARY', 7, 30, 120, '00620000-0000-0000-0000-000000000001');
  perform pg_temp.ok(v_bid is not null and v_again = v_bid, '같은 요청 번호로 다시 건 입찰은 처음 입찰 번호를 돌려준다 (0062)');
  perform pg_temp.ok(pg_temp.bal(v_me) = v_before - 120, '같은 요청 번호로 다시 건 입찰은 값을 두 번 묶지 않는다 (0062)');
  perform pg_temp.ok(
    (select count(*) from public.market_bids where buyer_id = v_me and status = 'OPEN') = 1,
    '같은 요청 번호로는 입찰이 하나만 생긴다 (0062)');
  -- 다른 요청 번호는 새 입찰이다
  v_again := public.market_bid('LIGHTNING', 'LEGENDARY', 7, 30, 120, '00620000-0000-0000-0000-000000000002');
  perform pg_temp.ok(v_again <> v_bid and pg_temp.bal(v_me) = v_before - 240, '새 요청 번호는 새 입찰이다');
  perform public.market_cancel_bid(v_bid);
  perform public.market_cancel_bid(v_again);
  perform pg_temp.ok(pg_temp.bal(v_me) = v_before, '거둔 입찰의 값은 풀린다');
end $$;

-- 내놓기 · 즉시 구매: 같은 요청 번호로 다시 보내면 처음 결과(매물 번호 · 체결 번호)를 돌려준다
call pg_temp.login('62000000-0000-0000-0000-000000000001');
do $$
declare
  v_sn bigint;
  v_listing bigint;
begin
  v_sn := pg_temp.server_shoe(public.market_import(1, 'WATER', 'RARE', 5, 4, 1, 1, 100));
  v_listing := public.market_list(v_sn, 300, '00620000-0000-0000-0000-000000000003');
  perform pg_temp.ok(v_listing is not null, '신발을 내놓는다');
  perform pg_temp.ok(public.market_list(v_sn, 300, '00620000-0000-0000-0000-000000000003') = v_listing,
    '응답을 잃고 같은 요청 번호로 다시 내놓으면 "이미 판매 중"이 아니라 처음 매물 번호를 돌려준다 (0062)');
  insert into fix (k, v) values ('retry_listing', v_listing::text), ('retry_shoe', v_sn::text);
end $$;
call pg_temp.must_fail(
  format($q$ select public.market_list(%s, 300) $q$, pg_temp.fx('retry_shoe')),
  '번호 없이 부르는 예전 앱은 예전처럼 "이미 판매 중"');

call pg_temp.login('62000000-0000-0000-0000-000000000002');
do $$
declare
  v_me uuid := '62000000-0000-0000-0000-000000000002';
  v_before numeric := pg_temp.bal(v_me);
  v_trade bigint;
begin
  v_trade := public.market_buy_now(pg_temp.fx('retry_listing')::bigint, '00620000-0000-0000-0000-000000000004');
  perform pg_temp.ok(v_trade is not null and pg_temp.bal(v_me) = v_before - 300, '매물을 산다');
  perform pg_temp.ok(
    public.market_buy_now(pg_temp.fx('retry_listing')::bigint, '00620000-0000-0000-0000-000000000004') = v_trade,
    '응답을 잃고 같은 요청 번호로 다시 사면 "이미 끝난 매물"이 아니라 처음 체결 번호를 돌려준다 (0062)');
  perform pg_temp.ok(pg_temp.bal(v_me) = v_before - 300, '다시 보내도 한 번만 치른다 (0062)');
  perform pg_temp.ok(pg_temp.owner_of(pg_temp.fx('retry_shoe')::bigint) = v_me, '신발은 산 사람에게 간다');
end $$;

-- 글 · 댓글: 같은 요청 키로 다시 올리면 같은 글 · 댓글
call pg_temp.login('62000000-0000-0000-0000-000000000001');
do $$
declare
  v_post bigint;
  v_comment bigint;
begin
  v_post := public.post_create('FREE', null, '다시 올린 글', '응답을 잃었다', null, null, null, null, null, null,
    '00620000-0000-0000-0000-0000000000a1');
  perform pg_temp.ok(
    public.post_create('FREE', null, '다시 올린 글', '응답을 잃었다', null, null, null, null, null, null,
      '00620000-0000-0000-0000-0000000000a1') = v_post,
    '같은 요청 키로 다시 올린 글은 처음 글 번호를 돌려준다 (0062)');
  perform pg_temp.ok(
    (select count(*) from public.posts where author_id = '62000000-0000-0000-0000-000000000001') = 1,
    '같은 요청 키로는 글이 하나만 생긴다 (0062)');

  v_comment := public.comment_create(v_post, null, '같은 댓글', '00620000-0000-0000-0000-0000000000c1');
  perform pg_temp.ok(public.comment_create(v_post, null, '같은 댓글', '00620000-0000-0000-0000-0000000000c1') = v_comment,
    '같은 요청 키로 다시 단 댓글은 처음 댓글 번호를 돌려준다 (0062)');
  perform pg_temp.ok((select count(*) from public.comments where post_id = v_post) = 1, '같은 요청 키로는 댓글이 하나만 생긴다 (0062)');
  perform pg_temp.ok(public.comment_create(v_post, null, '같은 댓글') <> v_comment, '키 없이 부르는 예전 앱은 예전과 같다');

  -- 좋아요: 바라는 상태를 보내면 몇 번을 다시 보내도 같다
  perform pg_temp.ok(public.post_set_like(v_post, true), '좋아요를 누른다');
  perform pg_temp.ok(public.post_set_like(v_post, true), '다시 보내도 눌린 채다 (0062)');
  perform pg_temp.ok((select count(*) from public.post_likes where post_id = v_post) = 1, '좋아요는 하나다');
  perform pg_temp.ok(not public.post_set_like(v_post, false), '좋아요를 거둔다');
  perform pg_temp.ok(not public.post_set_like(v_post, false), '다시 보내도 거둔 채다 (0062)');
  perform pg_temp.ok((select count(*) from public.post_likes where post_id = v_post) = 0, '좋아요가 없다');

  -- 지우기: 이미 지워졌으면 다시 지워도 된 것이다
  perform public.comment_delete(v_comment);
  perform public.comment_delete(v_comment);
  perform pg_temp.ok(not exists (select 1 from public.comments where id = v_comment),
    '지운 댓글을 다시 지워도(응답을 잃고 다시 삭제) 오류가 나지 않는다 (0062)');
  insert into fix (k, v) values ('retry_post', v_post::text);
end $$;
call pg_temp.login('62000000-0000-0000-0000-000000000002');
call pg_temp.must_fail(
  format($q$ select public.post_delete(%s) $q$, pg_temp.fx('retry_post')),
  '남의 글은 여전히 지울 수 없다');
call pg_temp.login('62000000-0000-0000-0000-000000000001');
do $$
begin
  perform public.post_delete(pg_temp.fx('retry_post')::bigint);
  perform public.post_delete(pg_temp.fx('retry_post')::bigint);
  perform pg_temp.ok(not exists (select 1 from public.posts where id = pg_temp.fx('retry_post')::bigint),
    '지운 글을 다시 지워도 오류가 나지 않는다 (0062)');
end $$;
reset role;

-- ════════════════════════════════════════════════════════════════════
--  0066 신발 경제 3판 — 한 번만 비우기 · 신발 체인 기록 멈춤
-- ════════════════════════════════════════════════════════════════════
\echo ''
\echo '── 신발 경제 3판: 초기화 · 체인 멈춤(0066) ─────────────────────────'
reset role;
select set_config('request.jwt.claims', '', false);
do $$ begin
  perform pg_temp.ok(exists (select 1 from public.economy_settings where key = 'shoe_economy_v3_reset'),
    '초기화는 한 번 했다고 적혀 있다 — setup.sql 을 다시 붙여넣어도 다시 비우지 않는다');
end $$;
do $$ begin
  begin
    insert into public.market_sneakers (owner_id, faction, rarity, variant, level, durability, origin, efficiency_bps, comfort_bps)
    values ('59000000-0000-0000-0000-000000000002', 'NONE', 'FINISH', 0, 1, 100, 'PAID_DRAW', 5500, 1800);
    raise exception 'stats-fit';
  exception when others then
    perform pg_temp.ok(sqlerrm = 'stats-fit', format('피니시 최고 효율 55%% · 착화감 18%% 신발도 표에 들어간다 (%s)', sqlerrm));
  end;
end $$;
insert into auth.users (id, email, raw_user_meta_data) values
  ('66000000-0000-0000-0000-000000000001', 'reset66@test', '{"full_name":"초기화"}'),
  ('66000000-0000-0000-0000-000000000002', 'wallet66@test', '{"full_name":"지갑초기화"}');
insert into public.wallet_links (user_id, address)
values ('66000000-0000-0000-0000-000000000002', '0x6666666666666666666666666666666666666666');
begin;
-- 앞의 검사가 체인에 내보낸 신발은 운영에는 없다(사용자 확인) — 이 검사 안에서만 앱으로 돌려 둔다
update public.market_sneakers set chain_state = 'APP' where chain_state <> 'APP';
-- 비우기 전 — 신발 · SUP · 뽑기가 있다
insert into fix (k, v) select 'r66', economy.draw_create('66000000-0000-0000-0000-000000000001', 'BONUS_DRAW')::text;
insert into public.sup_ledger (user_id, kind, amount, description)
values ('66000000-0000-0000-0000-000000000001', 'EARN_EVENT', 777, '검사용 잔고');
insert into public.draw_grants (user_id, kind, granted, used) values ('66000000-0000-0000-0000-000000000001', 'FREE', 10, 7)
on conflict (user_id, kind) do update set used = 7;
do $$
declare v_users int;
begin
  perform economy.shoe_economy_v3_reset();
  select count(*) into v_users from public.profiles p join auth.users u on u.id = p.id;
  perform pg_temp.ok((select count(*) from public.market_sneakers) = v_users
                     and not exists (select 1 from public.market_sneakers
                                      where origin <> 'STARTER' or rarity <> 'COMMON' or faction <> 'NONE' or not equipped
                                         or dur_now <> dur_max or level <> 1),
    '모든 신발이 비고, 계정마다 첫 신발 하나(일반 · 속성 없음 · 신은 채로 · 가득)');
  perform pg_temp.ok(not exists (select 1 from public.sup_ledger) and economy.balance_of('66000000-0000-0000-0000-000000000001') = 0,
    'SUP 원장이 비어 잔고가 0');
  perform pg_temp.ok((select granted = 10 and used = 0 from public.draw_grants
                       where user_id = '66000000-0000-0000-0000-000000000001' and kind = 'FREE')
                     and not exists (select 1 from public.draw_grants where user_id = '66000000-0000-0000-0000-000000000001' and kind <> 'FREE'),
    '무료 뽑기 10회로 새로 — 쓴 수는 0');
  perform pg_temp.ok((select granted = 10 and genesis_granted = 1 from public.draw_grants
                       where user_id = '66000000-0000-0000-0000-000000000002' and kind = 'BONUS'),
    '지갑을 연결한 계정은 상급 10회(첫 번 Genesis)');
  perform pg_temp.ok((select count(*) from economy.backup_0066_market_sneakers where id = pg_temp.fx('r66')::bigint) = 1
                     and (select count(*) from economy.backup_0066_sup_ledger where amount = 777) = 1,
    '지운 신발 · 원장은 백업 표에 남는다');
  perform pg_temp.ok(not exists (select 1 from public.chain_jobs where kind in ('VAULT_MINT', 'STATS_SYNC')),
    '신발 체인 일도 비운다');
end $$;
rollback;
-- 체인에 나가 있는 신발이 있으면 비우지 않는다
begin;
update public.market_sneakers set chain_state = 'ON_CHAIN'
 where id = (select id from public.market_sneakers where owner_id = '66000000-0000-0000-0000-000000000001' limit 1);
insert into public.market_sneakers (owner_id, rarity, variant, level, durability, origin, chain_state)
select '66000000-0000-0000-0000-000000000001', 'RARE', 0, 1, 100, 'PAID_DRAW', 'ON_CHAIN'
 where not exists (select 1 from public.market_sneakers where chain_state = 'ON_CHAIN');
call pg_temp.must_fail($q$ select economy.shoe_economy_v3_reset() $q$, '체인에 나가 있는 신발이 있으면 초기화하지 않는다');
rollback;

-- 신발 체인 기록이 멈춰 있으면(운영 기본값) 금고 발행 · 꺼내기 · 지갑 보너스 발행이 막힌다
update public.economy_settings set value = 'false'::jsonb where key = 'shoe_chain_enabled';
insert into fix (k, v) select 'c66', economy.draw_create('66000000-0000-0000-0000-000000000002', 'BONUS_DRAW')::text;
select economy.vault_mint_enqueue(pg_temp.fx('c66')::bigint);
do $$ begin
  perform pg_temp.ok(not exists (select 1 from public.chain_jobs where sneaker_id = pg_temp.fx('c66')::bigint and kind = 'VAULT_MINT'),
    '신발 체인 기록이 멈춰 있으면 금고 발행 일을 만들지 않는다');
end $$;
set role authenticated;
call pg_temp.login('66000000-0000-0000-0000-000000000002');
call pg_temp.must_fail(format($q$ select public.sneaker_withdraw_request(%s) $q$, pg_temp.fx('c66')),
  '신발 꺼내기는 준비 중');
call pg_temp.must_fail($q$ select public.bonus_draw_request() $q$, '지갑 보너스 발행은 준비 중');
reset role;
update public.economy_settings set value = 'true'::jsonb where key = 'shoe_chain_enabled';


-- ════════════════════════════════════════════════════════════════════
--  0064 신발 내구도는 달린 시간으로 — 1분마다 5 (2026-10-17 사용자 결정)
-- ════════════════════════════════════════════════════════════════════
\echo ''
\echo '── 신발 내구도 1분마다 5(0064) ──────────────────────────────'
reset role;
select set_config('request.jwt.claims', '', false);
do $$
begin
  perform pg_temp.ok(economy.durability_wear_time(59) = 0 and economy.durability_wear_time(60) = 5
                     and economy.durability_wear_time(1201) = 100 and economy.durability_wear_time(1800) = 150
                     and economy.durability_wear_time(null) = 0 and economy.durability_wear_time(-30) = 0,
    '다 채운 1분마다 5 닳는다 — 1분이 안 되는 나머지는 닳지 않는다');
end $$;
insert into auth.users (id, email, raw_user_meta_data) values
  ('64000000-0000-0000-0000-000000000001', 'wear64@test', '{"full_name":"닳는신발"}');
insert into fix (k, v) select 'w64', economy.draw_create('64000000-0000-0000-0000-000000000001', 'PAID_DRAW', 'LEGENDARY')::text;
set role authenticated;
call pg_temp.login('64000000-0000-0000-0000-000000000001');
do $$
declare
  v_id bigint := pg_temp.fx('w64')::bigint;
  r record;
  v_now int;
  v_start timestamptz := now() - interval '12 hours';
begin
  perform public.sneaker_equip(v_id);
  select durability_now into v_now from public.my_sneakers() where id = v_id;
  -- 30분 동안 나가 있었지만 20분은 멈춰 있었다 — 달린 10분 10초만 센다
  select * into r from public.record_session(v_start, v_start + interval '1800 seconds', 900, 610,
    pg_temp.track(v_start, 600, 0.00001), 0, 1, '', false);
  perform pg_temp.ok(r.verdict <> 'VOID'
                     and (select durability_now from public.my_sneakers() where id = v_id) = v_now - 50,
    '멈춘 시간은 빼고 달린 10분만 — 남은 내구도 50 줄었다');
  -- 59초 러닝 — 1분이 안 되면 닳지 않는다
  v_start := now() - interval '9 hours';
  select * into r from public.record_session(v_start, v_start + interval '59 seconds', 80, 59,
    pg_temp.track(v_start, 59, 0.00001), 0, 1, '', false);
  perform pg_temp.ok(r.verdict <> 'VOID'
                     and (select durability_now from public.my_sneakers() where id = v_id) = v_now - 50,
    '1분이 안 되는 러닝은 닳지 않는다');
  -- 무효 러닝(가짜 위치)은 닳지 않는다
  v_start := now() - interval '6 hours';
  select * into r from public.record_session(v_start, v_start + interval '1201 seconds', 2000, 1201,
    pg_temp.track(v_start, 1200, 0.00001), 0, 1, '', true);
  perform pg_temp.ok(r.verdict = 'VOID'
                     and (select durability_now from public.my_sneakers() where id = v_id) = v_now - 50,
    '무효 러닝은 닳지 않는다');
end $$;
reset role;

-- ════════════════════════════════════════════════════════════════════
--  0065 과속이 30초 넘게 이어지면 멈추고 패널티 — 남은 내구도 절반 · 10분 러닝 금지 (2026-10-17 사용자 결정)
-- ════════════════════════════════════════════════════════════════════
\echo ''
\echo '── 과속 정지 패널티(0065) ───────────────────────────────────'
reset role;
select set_config('request.jwt.claims', '', false);
insert into auth.users (id, email, raw_user_meta_data) values
  ('65000000-0000-0000-0000-000000000001', 'speed65@test', '{"full_name":"과속"}');
-- 피니시(405 ~ 495) — 절반을 깎고 20분(100) 달려도 0 아래로 가지 않게(레전더리 180 ~ 220 은 절반이 100 아래일 수 있다)
insert into fix (k, v) select 'o65', economy.draw_create('65000000-0000-0000-0000-000000000001', 'PAID_DRAW', 'FINISH')::text;
set role authenticated;
call pg_temp.login('65000000-0000-0000-0000-000000000001');
call pg_temp.must_fail($q$insert into public.run_penalties (user_id, run_started_at, stopped_at, banned_until)
  values ('65000000-0000-0000-0000-000000000001', now(), now(), now())$q$, '패널티 표에 직접 쓸 수 없다');
call pg_temp.must_fail($q$select public.report_overspeed_stop(now() - interval '1 hour', now() + interval '1 hour')$q$,
  '미래에 멈췄다는 신고는 받지 않는다');
call pg_temp.must_fail($q$select public.report_overspeed_stop(now() - interval '1 hour', now() - interval '2 hours')$q$,
  '시작보다 먼저 멈췄다는 신고는 받지 않는다');
do $$
declare
  v_id bigint := pg_temp.fx('o65')::bigint;
  r record;
  j json;
  v_now int;
  v_start timestamptz := now() - interval '5 hours';
  v_stop timestamptz := now() - interval '5 hours' + interval '1201 seconds';
begin
  perform public.sneaker_equip(v_id);
  select durability_now into v_now from public.my_sneakers() where id = v_id;
  j := public.report_overspeed_stop(v_start, v_stop);
  perform pg_temp.ok((j->>'durability_before')::int = v_now and (j->>'durability_after')::int = v_now / 2
                     and (select durability_now from public.my_sneakers() where id = v_id) = v_now / 2
                     and (j->>'banned_until')::timestamptz = v_stop + interval '10 minutes',
    '과속으로 멈췄다 — 남은 내구도가 절반, 멈춘 때부터 10분 러닝 금지');
  j := public.report_overspeed_stop(v_start, v_stop);
  perform pg_temp.ok((select durability_now from public.my_sneakers() where id = v_id) = v_now / 2
                     and (j->>'durability_after')::int = v_now / 2,
    '같은 러닝을 다시 신고해도 한 번만 깎는다');
  -- 멈춘 러닝 자체 — 적립 규칙은 그대로, 판정에 까닭을 남긴다
  select * into r from public.record_session(v_start, v_stop, 2000, 1201,
    pg_temp.track(v_start, 1200, 0.00001), 0, 1, '', false);
  perform pg_temp.ok(r.verdict = 'FLAGGED' and r.points_awarded > 0
                     and (select verdict_reason from public.walk_sessions where id = r.session_id) like '%과속이 이어져%'
                     and (select durability_now from public.my_sneakers() where id = v_id) = (v_now - 100) / 2,
    '멈춘 러닝은 FLAGGED 로 남고 적립 · 닳기는 그대로 — 패널티는 닳은 뒤 남은 것의 절반(0110)');
  -- 금지 시간(멈춘 뒤 5분)에 시작한 러닝은 무효
  select * into r from public.record_session(v_stop + interval '5 minutes', v_stop + interval '9 minutes', 400, 240,
    pg_temp.track(v_stop + interval '5 minutes', 240, 0.00001), 0, 1, '', false);
  perform pg_temp.ok(r.verdict = 'VOID' and r.points_awarded = 0
                     and (select verdict_reason from public.walk_sessions where id = r.session_id) like '%러닝 금지 시간%',
    '러닝 금지 10분 안에 시작한 러닝은 무효');
  -- 금지 시간이 지난 뒤(멈춘 뒤 11분)는 그대로
  select * into r from public.record_session(v_stop + interval '11 minutes', v_stop + interval '15 minutes', 400, 240,
    pg_temp.track(v_stop + interval '11 minutes', 240, 0.00001), 0, 1, '', false);
  perform pg_temp.ok(r.verdict <> 'VOID', '금지 시간이 지나면 다시 적립된다');
  perform pg_temp.ok((select count(*) from public.run_penalties) = 1, '내 패널티 기록은 읽을 수 있다');
end $$;
reset role;

-- ════════════════════════════════════════════════════════════════════
--  0068 러닝 정산 점검 — 거리와 상관없이 1분마다 5 · 상한에 걸린 러닝의 에너지 ·
--  자정을 넘긴 목표 보너스 · 경로 없는 초대 적립 · 코칭 거리 (2026-10-19)
-- ════════════════════════════════════════════════════════════════════
\echo ''
\echo '── 러닝 정산 점검(0068) ──────────────────────────────────────'
reset role;
select set_config('request.jwt.claims', '', false);
insert into auth.users (id, email, raw_user_meta_data) values
  ('68000000-0000-0000-0000-000000000001', 'life68@test', '{"full_name":"신발수명"}'),
  ('68000000-0000-0000-0000-000000000002', 'cap68@test', '{"full_name":"상한"}'),
  ('68000000-0000-0000-0000-000000000003', 'idle68@test', '{"full_name":"주머니"}'),
  ('68000000-0000-0000-0000-000000000004', 'goal68@test', '{"full_name":"자정"}'),
  ('68000000-0000-0000-0000-000000000005', 'inviter68@test', '{"full_name":"초대한"}'),
  ('68000000-0000-0000-0000-000000000006', 'invitee68@test', '{"full_name":"초대받은"}'),
  ('68000000-0000-0000-0000-000000000007', 'coach68@test', '{"full_name":"코칭"}');
-- 어제(한국 시각) 10시 — 검사가 도는 시각과 상관없이 러닝이 한 게임의 하루에 들고 올릴 수 있는 7일 안이다
insert into fix (k, v) values
  ('d68', (economy.game_day_start(economy.game_day(now()) - 1) + interval '10 hours')::text);
-- 신발 둘 — 등급마다 최대 내구도가 달라(0066) 검사에 맞는 내구도로 맞춰 둔다(최대 = 기본, 포인트 없음)
insert into fix (k, v) select 's68a', economy.draw_create('68000000-0000-0000-0000-000000000001', 'PAID_DRAW')::text;
insert into fix (k, v) select 's68c', economy.draw_create('68000000-0000-0000-0000-000000000003', 'PAID_DRAW')::text;
update public.market_sneakers set equipped = true, dur_base = 600, dur_now = 0 where id = pg_temp.fx('s68a')::bigint;
update public.market_sneakers set equipped = true, dur_base = 600, dur_now = 600 where id = pg_temp.fx('s68c')::bigint;
-- 상한 검사는 기준값으로(신규 계정 절반은 끈다) — 이 절 끝에서 되돌린다
update public.economy_settings set value = '0' where key = 'new_account_days';
do $$
begin
  perform pg_temp.ok((select dur_max = 600 and dur_now = 0 from public.market_sneakers where id = pg_temp.fx('s68a')::bigint)
                     and (select dur_max = 600 and dur_now = 600 from public.market_sneakers where id = pg_temp.fx('s68c')::bigint),
    '검사용 신발 — 최대 내구도 600(120분), 하나는 다 닳았다');
  perform pg_temp.ok(not has_function_privilege('anon', 'public.goal_claim_day(date)', 'execute')
                     and has_function_privilege('authenticated', 'public.goal_claim_day(date)', 'execute'),
    '날을 고르는 목표 보너스는 로그인한 사람만 부른다');
end $$;

-- ── 1. 다 닳은 신발(남은 내구도 0) — SUP 도 에너지도 없다(0066 수명 자르기, 판정 · 검사한 걸음은 그대로) ─────
set role authenticated;
call pg_temp.login('68000000-0000-0000-0000-000000000001');
do $$
declare r record; v_start timestamptz := pg_temp.fx('d68')::timestamptz;
begin
  select * into r from public.record_session(v_start, v_start + interval '1201 seconds', 2000, 1201,
    pg_temp.track(v_start, 1200, 0.00001), 0, 1, '', false);
  insert into fix (k, v) values ('worn68', r.session_id::text);
end $$;
reset role;
do $$
declare w public.walk_sessions;
begin
  select * into w from public.walk_sessions where id = pg_temp.fx('worn68')::bigint;
  perform pg_temp.ok(w.verdict = 'CLEAN' and w.points_awarded = 0 and w.energy_used = 0 and w.rewarded_steps = 0
                     and w.verdict_reason like '%다 닳은 뒤%',
    '다 닳은 신발로 달린 러닝은 0 SUP 이고 에너지도 쓰지 않는다 — 판정은 그대로(CLEAN)');
  perform pg_temp.ok(w.verified_steps = 2000 and w.backed_steps = 2000 and w.gps_backed,
    '검사한 걸음 · 경로가 받쳐 준 걸음은 그대로 남는다(목표 보너스 · 도전은 센다)');
  perform pg_temp.ok(not exists (select 1 from public.energy_days
                                  where user_id = '68000000-0000-0000-0000-000000000001' and used > 0),
    '그날 쓴 에너지가 없다 — 고친 뒤 다시 달려 받을 수 있다');
end $$;

-- ── 1. 신발 수명은 달린 시간과 견준다(0066 그대로) ─────────────────────────
-- 60분 켜 두고 앞 20분만 걸었다 — 남은 내구도 230(2,760초)은 달린 60분보다 짧아 2,760초 몫의 걸음만 받는다
update public.market_sneakers set dur_now = 230 where id = pg_temp.fx('s68a')::bigint;
set role authenticated;
call pg_temp.login('68000000-0000-0000-0000-000000000001');
do $$
declare r record; v_start timestamptz := pg_temp.fx('d68')::timestamptz + interval '1 hour';
begin
  select * into r from public.record_session(v_start, v_start + interval '3600 seconds', 2000, 3600,
    pg_temp.track(v_start, 1200, 0.00001), 0, 1, '', false);
  insert into fix (k, v) values ('life68a', r.session_id::text);
end $$;
reset role;
do $$
declare a public.walk_sessions;
begin
  select * into a from public.walk_sessions where id = pg_temp.fx('life68a')::bigint;
  perform pg_temp.ok(a.verdict = 'CLEAN' and a.rewarded_steps = floor(2000 * 230 * 12 / 3600.0)::int
                     and a.verdict_reason like '%다 닳은 뒤%',
    format('남은 수명 2,760초 몫(%s걸음)만 받는다 — 서 있던 시간도 수명을 쓴다', a.rewarded_steps));
  perform pg_temp.ok((select dur_now from public.market_sneakers where id = pg_temp.fx('s68a')::bigint) = 0,
    '60분 러닝은 300 닳아 남은 230 이 다 닳았다');
end $$;

-- ── 2. 상한에 걸려 덜 받은 러닝은 받은 몫만큼만 에너지를 쓴다 ─────────────────────
-- 신발 없이 2,000걸음 = 20 SUP 에 에너지 3.3333칸(600걸음에 1칸)
update public.economy_settings set value = '10' where key = 'daily_earn_cap';
set role authenticated;
call pg_temp.login('68000000-0000-0000-0000-000000000002');
do $$
declare r record; v_start timestamptz := pg_temp.fx('d68')::timestamptz;
begin
  -- 경로는 이 사람만의 것(0.0000101) — 같은 경로 검사는 모든 계정으로(0118)
  select * into r from public.record_session(v_start, v_start + interval '1201 seconds', 2000, 1201,
    pg_temp.track(v_start, 1200, 0.0000101), 0, 1, '', false);
  insert into fix (k, v) values ('cap68a', r.session_id::text);
  select * into r from public.record_session(v_start + interval '1 hour', v_start + interval '1 hour 1201 seconds',
    2000, 1201, pg_temp.track(v_start + interval '1 hour', 1200, 0.0000101), 0, 1, '', false);
  insert into fix (k, v) values ('cap68b', r.session_id::text);
end $$;
reset role;
update public.economy_settings set value = '600' where key = 'daily_earn_cap';
update public.economy_settings set value = '5' where key = 'no_gps_daily_cap';
set role authenticated;
call pg_temp.login('68000000-0000-0000-0000-000000000002');
do $$
declare r record; v_start timestamptz := pg_temp.fx('d68')::timestamptz - interval '1 day';
begin
  select * into r from public.record_session(v_start, v_start + interval '1201 seconds', 2000, 1201,
    '', 0, 1, '', false);
  insert into fix (k, v) values ('cap68c', r.session_id::text);
end $$;
reset role;
update public.economy_settings set value = '60' where key = 'no_gps_daily_cap';
do $$
declare a public.walk_sessions; b public.walk_sessions; c public.walk_sessions; v_full numeric := round(2000.0 / 600, 4);
begin
  select * into a from public.walk_sessions where id = pg_temp.fx('cap68a')::bigint;
  select * into b from public.walk_sessions where id = pg_temp.fx('cap68b')::bigint;
  select * into c from public.walk_sessions where id = pg_temp.fx('cap68c')::bigint;
  perform pg_temp.ok(a.points_awarded = 10 and a.energy_used = round(v_full * 10 / 20, 4),
    format('하루 금액 상한(10)에 걸려 20 SUP 중 10 만 받은 러닝은 에너지도 절반만 쓴다 (%s칸) (0068)', a.energy_used));
  perform pg_temp.ok(b.points_awarded = 0 and b.energy_used = 0 and b.verdict = 'FLAGGED',
    '상한을 다 쓴 날의 러닝은 에너지를 쓰지 않는다');
  perform pg_temp.ok((select used from public.energy_days where user_id = '68000000-0000-0000-0000-000000000002'
                       and day = economy.game_day(a.started_at)) = a.energy_used,
    '그날 쓴 에너지는 받은 몫만큼이다');
  perform pg_temp.ok(not c.gps_backed and c.points_awarded = 5 and c.energy_used = round(v_full * 5 / 20, 4),
    format('경로 없는 러닝의 하루 상한(5)에 걸린 러닝도 받은 몫(4분의 1)만큼만 에너지를 쓴다 (%s칸)', c.energy_used));
  perform pg_temp.ok(a.rewarded_steps = 2000 and c.rewarded_steps = 2000, '적립 걸음(하루 걸음 상한)은 그대로 센다');
end $$;

-- ── 1. 거리 · 걸음과 상관없이 달린 1분마다 5 (2026-10-19 사용자 결정 "걍 1분마다 5 닳는거로 바꿔 어떤식으로든간데") ──
set role authenticated;
call pg_temp.login('68000000-0000-0000-0000-000000000003');
do $$
declare
  v_id bigint := pg_temp.fx('s68c')::bigint;
  r record;
  v_now int;
  v_start timestamptz := pg_temp.fx('d68')::timestamptz - interval '1 day';
begin
  select durability_now into v_now from public.my_sneakers() where id = v_id;
  -- 30분 켜 두고 걸음 0 · 경로 없음(폰을 두고 왔다) — 거리 0 이어도 30분 = 150
  select * into r from public.record_session(v_start, v_start + interval '1800 seconds', 0, 1800, '', 0, 1, '', false);
  perform pg_temp.ok(r.verdict <> 'VOID' and r.points_awarded = 0
                     and (select durability_now from public.my_sneakers() where id = v_id) = v_now - 150,
    '걸음 0 · 거리 0 인 러닝도 켜 둔 30분만큼(150) 닳는다 — 예전엔 닳지 않았다 (0068)');
  -- 20분을 걸었다 — 그대로 20분(100)
  v_now := v_now - 150;
  v_start := v_start + interval '2 hours';
  select * into r from public.record_session(v_start, v_start + interval '1201 seconds', 2000, 1201,
    pg_temp.track(v_start, 1200, 0.00001), 0, 1, '', false);
  perform pg_temp.ok(r.verdict <> 'VOID' and (select durability_now from public.my_sneakers() where id = v_id) = v_now - 100,
    '걷기 · 달리기도 달린 1분마다 5');
  -- 8시간 켜 둔 채 주머니에 — 100걸음뿐이어도 8시간(2,400) 몫이라 남은 350 이 다 닳는다
  v_start := v_start + interval '1 hour';
  select * into r from public.record_session(v_start, v_start + interval '8 hours', 100, 28800, '', 0, 1, '', false);
  perform pg_temp.ok(r.verdict <> 'VOID' and (select durability_now from public.my_sneakers() where id = v_id) = 0,
    '8시간 켜 둔 러닝은 100걸음이어도 1분마다 5 — 남은 내구도가 다 닳는다 (0068)');
end $$;
reset role;

-- ── 3. 목표 보너스 — 러닝을 시작한 날(한국 시각)로 ───────────────────────
-- 그저께 낮 러닝과, 어제 23:30 에 시작해 오늘 00:10 에 끝난 러닝(어제의 목표에 든다)
update public.profiles set daily_goal = 1000 where id = '68000000-0000-0000-0000-000000000004';
-- 0118 부터 목표는 4,000 부터 — 이 검사(0068)의 셈은 예전 1,000보 목표로 두려고 그 날의 목표 줄을 1,000 으로 적어 둔다
insert into economy.goal_days (user_id, day, goal)
select '68000000-0000-0000-0000-000000000004', economy.game_day(now()) - d, 1000 from generate_series(0, 8) d
on conflict (user_id, day) do update set goal = excluded.goal;
insert into public.walk_sessions (user_id, started_at, ended_at, duration_sec, steps, verified_steps,
                                  backed_steps, gps_backed, rewarded_steps, verdict)
values
  ('68000000-0000-0000-0000-000000000004',
   economy.game_day_start(economy.game_day(now()) - 2) + interval '12 hours',
   economy.game_day_start(economy.game_day(now()) - 2) + interval '12 hours 20 minutes', 1200, 1500, 1500, 1500, true, 0, 'CLEAN'),
  ('68000000-0000-0000-0000-000000000004',
   economy.game_day_start(economy.game_day(now())) - interval '30 minutes',
   economy.game_day_start(economy.game_day(now())) + interval '10 minutes', 2400, 3000, 3000, 3000, true, 0, 'CLEAN');
-- 오늘(한국 시각 게임의 하루) — 앱 권한으로는 economy.game_day 를 부르지 못해 준비물로 둔다
insert into fix (k, v) values ('today68', economy.game_day(now())::text);
set role authenticated;
call pg_temp.login('68000000-0000-0000-0000-000000000004');
call pg_temp.must_fail($q$ select public.goal_claim() $q$,
  '자정을 넘긴 러닝은 오늘(끝난 날)의 목표에 들지 않는다');
do $$
declare v_today date := pg_temp.fx('today68')::date;
begin
  perform pg_temp.ok(public.goal_claim_day(v_today - 2) = 2.5, '그저께의 목표 보너스 — 첫날 2.5 SUP');
  perform pg_temp.ok(public.goal_claim_day(v_today - 1) = 2.75,
    '자정을 넘긴 러닝은 시작한 날(어제)의 목표로 받는다 — 그저께와 이어 2일 연속(+10%) (0068)');
end $$;
call pg_temp.must_fail(format($q$ select public.goal_claim_day('%s'::date) $q$, pg_temp.fx('today68')::date - 1),
  '같은 날의 목표 보너스는 두 번 받지 못한다');
call pg_temp.must_fail(format($q$ select public.goal_claim_day('%s'::date) $q$, pg_temp.fx('today68')::date - 8),
  '7일(올릴 수 있는 기간)보다 오래된 날은 받지 않는다');
call pg_temp.must_fail(format($q$ select public.goal_claim_day('%s'::date) $q$, pg_temp.fx('today68')::date + 1),
  '오지 않은 날은 받지 않는다');
reset role;
insert into public.walk_sessions (user_id, started_at, ended_at, duration_sec, steps, verified_steps,
                                  backed_steps, gps_backed, rewarded_steps, verdict)
values ('68000000-0000-0000-0000-000000000004',
        economy.game_day_start(economy.game_day(now())) + interval '20 minutes',
        economy.game_day_start(economy.game_day(now())) + interval '21 minutes', 60, 1000, 1000, 1000, true, 0, 'CLEAN');
set role authenticated;
call pg_temp.login('68000000-0000-0000-0000-000000000004');
do $$
begin
  perform pg_temp.ok(public.goal_claim() = 3.0,
    '예전 앱의 goal_claim() 은 오늘의 목표 — 자정 뒤에 받은 어제까지 이어 3일 연속(+20%)');
end $$;
call pg_temp.must_fail(format($q$ select public.goal_claim_day('%s'::date) $q$, pg_temp.fx('today68')::date),
  'goal_claim() 으로 받은 오늘을 goal_claim_day 로 또 받지 못한다(같은 꼬리표)');
reset role;
do $$
declare v_today date := economy.game_day(now());
begin
  perform pg_temp.ok((select count(*) = 3 and sum(amount) = 8.25 from public.sup_ledger
                       where user_id = '68000000-0000-0000-0000-000000000004' and kind = 'BONUS_GOAL'),
    '사흘 보너스가 한 번씩 — 2.5 + 2.75 + 3.0');
  perform pg_temp.ok((select occurred_at from public.sup_ledger
                       where user_id = '68000000-0000-0000-0000-000000000004' and ref = 'goal:' || (v_today - 1))
                     = economy.game_day_start(v_today) - interval '1 second',
    '지난날의 보너스는 그날의 마지막 시각으로 적힌다 — 앱의 "오늘 받은 보너스"에 섞이지 않는다');
end $$;

-- ── 4. 초대 적립 — 경로가 받쳐 준 걸음 1,000 이상인 러닝만 ───────────────────
insert into public.invite_redemptions (invitee, inviter)
values ('68000000-0000-0000-0000-000000000006', '68000000-0000-0000-0000-000000000005');
set role authenticated;
call pg_temp.login('68000000-0000-0000-0000-000000000006');
do $$
declare r record; v_start timestamptz := pg_temp.fx('d68')::timestamptz - interval '2 days';
begin
  -- 경로 없이 걸음만 2,400 — 예전엔 두 사람이 100 SUP 씩 받았다
  select * into r from public.record_session(v_start, v_start + interval '1201 seconds', 2400, 1201,
    '', 0, 1, '', false);
  perform pg_temp.ok(r.verdict <> 'VOID', '경로 없는 러닝도 러닝으로는 기록된다');
end $$;
reset role;
do $$
begin
  perform pg_temp.ok(not exists (select 1 from public.sup_ledger where kind = 'EARN_INVITE'
                                    and user_id in ('68000000-0000-0000-0000-000000000005', '68000000-0000-0000-0000-000000000006'))
                     and (select rewarded_at is null from public.invite_redemptions
                           where invitee = '68000000-0000-0000-0000-000000000006'),
    '경로 없는 러닝(걸음만 1,000 이상)으로는 초대 적립이 없고 확정도 적지 않는다 (0068)');
end $$;
-- 경로는 있지만 경로가 받쳐 준 걸음이 1,000 에 못 미친다(나머지는 경로보다 많은 걸음)
insert into public.walk_sessions (user_id, started_at, ended_at, duration_sec, steps, verdict, gps_backed, backed_steps)
values ('68000000-0000-0000-0000-000000000006', pg_temp.fx('d68')::timestamptz - interval '2 days' + interval '2 hours',
        pg_temp.fx('d68')::timestamptz - interval '2 days' + interval '2 hours 10 minutes', 600, 2400, 'FLAGGED', true, 900);
do $$
begin
  perform pg_temp.ok(not exists (select 1 from public.sup_ledger where kind = 'EARN_INVITE'
                                    and user_id in ('68000000-0000-0000-0000-000000000005', '68000000-0000-0000-0000-000000000006')),
    '경로가 받쳐 준 걸음이 1,000 에 못 미치면 초대 적립이 없다');
end $$;
set role authenticated;
call pg_temp.login('68000000-0000-0000-0000-000000000006');
do $$
declare r record; v_start timestamptz := pg_temp.fx('d68')::timestamptz - interval '2 days' + interval '4 hours';
begin
  select * into r from public.record_session(v_start, v_start + interval '1201 seconds', 2000, 1201,
    pg_temp.track(v_start, 1200, 0.00001), 0, 1, '', false);
  perform pg_temp.ok(r.verdict = 'CLEAN', '경로가 있는 러닝');
end $$;
reset role;
do $$
begin
  perform pg_temp.ok((select sum(amount) from public.sup_ledger where kind = 'EARN_INVITE'
                       and user_id = '68000000-0000-0000-0000-000000000006' and ref = 'invite:joined') = 100
                     and (select sum(amount) from public.sup_ledger where kind = 'EARN_INVITE'
                           and user_id = '68000000-0000-0000-0000-000000000005'
                           and ref = 'invite:68000000-0000-0000-0000-000000000006') = 100
                     and (select rewarded_at is not null from public.invite_redemptions
                           where invitee = '68000000-0000-0000-0000-000000000006'),
    '경로가 받쳐 준 첫 러닝에 두 사람이 100 SUP 씩 받고 확정한다');
end $$;

-- ── 5. AI 코칭 거리 — 걸음 거리가 아니라 러닝의 인정 거리(distance_meters) ─────────────
-- 지난주 화요일(한국 시각)의 러닝 넷. 걸음 거리(걸음 × 0.762)와 인정 거리가 다르다
insert into public.coaching_consents (user_id, version)
values ('68000000-0000-0000-0000-000000000007', coaching.setting_text('coaching_consent_version'));
do $$
declare
  v_day date := coaching.monday(coaching.today('Asia/Seoul')) - 6;
  v_id bigint;
  t record;
begin
  insert into fix (k, v) values ('c68_week', (v_day - 1)::text);
  for t in select * from (values
      -- 걸음 1.52km · 인정 3.24km(경로)
      ('c68a', 7, 2000, 3240.0, 1458),
      -- 걸음 2.29km · 인정 0.95km — 1km 미만
      ('c68b', 9, 3000, 950.0, 600),
      -- 인정 2.95km — 폰은 3km 를 넘겨 랩 셋을 쟀다
      ('c68c', 11, 1500, 2950.0, 1200),
      -- 인정 3.1km — 폰은 랩 둘만 쟀다
      ('c68d', 13, 4000, 3100.0, 1300)) as x(k, hour, steps, meters, secs)
  loop
    insert into public.walk_sessions (user_id, started_at, ended_at, duration_sec, steps, distance_meters, verdict)
    values ('68000000-0000-0000-0000-000000000007',
            (v_day::timestamp + make_interval(hours => t.hour)) at time zone 'Asia/Seoul',
            (v_day::timestamp + make_interval(hours => t.hour)) at time zone 'Asia/Seoul' + make_interval(secs => t.secs + 30),
            t.secs, t.steps, t.meters, 'CLEAN')
    returning id into v_id;
    insert into fix (k, v) values (t.k, v_id::text),
      (t.k || '_at', (select started_at::text from public.walk_sessions where id = v_id));
  end loop;
end $$;
set role authenticated;
call pg_temp.login('68000000-0000-0000-0000-000000000007');
do $$
begin
  perform pg_temp.ok(public.coaching_splits_put(pg_temp.fx('c68a_at')::timestamptz, array[432, 878, 1350]) = 'stored',
    '랩 수는 걸음 거리(1.52km → 1)가 아니라 인정 거리(3.24km → 3)의 정수 km 로 맞춘다 (0068)');
  perform pg_temp.ok(public.coaching_run(pg_temp.fx('c68b_at')::timestamptz, 'ko', false) ->> 'reason' = 'too_short'
                     and public.coaching_splits_put(pg_temp.fx('c68b_at')::timestamptz, array[400]) = 'too_short',
    '걸음 거리가 2.29km 여도 인정 거리가 1km 미만이면 1km 미만이다');
  perform pg_temp.ok(public.coaching_run(pg_temp.fx('c68a_at')::timestamptz, 'ko', false) ->> 'state' = 'disabled',
    '인정 거리 1km 이상 — 1km 미만으로 건너뛰지 않는다(꺼져 있어 작업은 만들지 않는다)');
  perform pg_temp.ok(public.coaching_splits_put(pg_temp.fx('c68d_at')::timestamptz, array[600]) = 'mismatch'
                     and public.coaching_splits_put(pg_temp.fx('c68d_at')::timestamptz, array[250, 500, 750, 1000, 1250]) = 'mismatch',
    '랩 수가 서버 거리의 정수 km 와 둘 이상 다르면 받지 않는다');
  perform pg_temp.ok(public.coaching_splits_put(pg_temp.fx('c68d_at')::timestamptz, array[640, 1280]) = 'stored',
    '폰이 조금 짧게 재 랩이 하나 적어도 받는다(3.1km 에 랩 둘)');
  perform pg_temp.ok(public.coaching_splits_put(pg_temp.fx('c68c_at')::timestamptz, array[400, 800, 1190]) = 'stored',
    '폰이 조금 길게 재 랩이 하나 많아도 받는다(2.95km 에 랩 셋)');
end $$;
reset role;
do $$
declare
  s public.walk_sessions;
  v jsonb;
  t record;
begin
  select * into s from public.walk_sessions where id = pg_temp.fx('c68a')::bigint;
  v := coaching.run_input(s, array[432, 878, 1350], 'ko');
  perform pg_temp.ok(v -> 'run' ->> 'distance_m' = '3240' and v -> 'run' ->> 'avg_pace_sec' = '450'
                     and v -> 'run' -> 'partial' = '{"meters": 240, "seconds": 108}'::jsonb,
    '코칭 입력의 거리 · 페이스 · 남은 구간은 인정 거리로 — 3.24km, 450초/km, 남은 0.24km 108초');
  select * into s from public.walk_sessions where id = pg_temp.fx('c68c')::bigint;
  v := coaching.run_input(s, array[400, 800, 1190], 'ko');
  perform pg_temp.ok(v -> 'run' ->> 'distance_m' = '2950' and v -> 'run' -> 'splits_sec' = '[400, 400, 390]'::jsonb
                     and v -> 'run' -> 'partial' = 'null'::jsonb,
    '랩이 서버 거리보다 하나 많아도 남은 거리가 0 아래로 가지 않는다(남은 구간 없음)');
  select * into t from coaching.week_totals('68000000-0000-0000-0000-000000000007', pg_temp.fx('c68_week')::date, 'Asia/Seoul');
  perform pg_temp.ok(t.runs = 4 and t.meters = 10240,
    format('주간 거리는 인정 거리의 합(10.24km — 걸음 거리로는 8.0km) (%s)', t.meters));
end $$;
delete from auth.users where id = '68000000-0000-0000-0000-000000000007';

update public.economy_settings set value = '7' where key = 'new_account_days';

-- ════════════════════════════════════════════════════════════════════
--  0071 크루 러닝 — 크루 · 하루 하나의 공용 체력(출발 때 최대 내구도 × 레벨 보너스) · 출발 때 참여 확정(하루 한 번) ·
--  달리는 사람마다 1분에 5 · 0 이 된 구간은 적립 없음 · 2분 뒤 인증된 인원 · 마지막 한 사람 자동 종료 · 기본 + 인원 + 레벨 (2026-10-22)
-- ════════════════════════════════════════════════════════════════════
\echo ''
\echo '── 크루 러닝 공용 체력(0071) ──────────────────────────────────'
reset role;
select set_config('request.jwt.claims', '', false);
update public.economy_settings set value = '0' where key = 'new_account_days';
-- a 진행자(인증) · b 인증 · c 인증(신발 없음) · d 미인증 · e 크루원(인증) · f 남 · y1 · y2 다른 크루
insert into auth.users (id, email, raw_user_meta_data, phone_confirmed_at) values
  ('71000000-0000-0000-0000-000000000001', 'a71@test', '{"full_name":"진행자"}', now() - interval '30 days'),
  ('71000000-0000-0000-0000-000000000002', 'b71@test', '{"full_name":"둘"}', now() - interval '30 days'),
  ('71000000-0000-0000-0000-000000000003', 'c71@test', '{"full_name":"셋"}', now() - interval '30 days'),
  ('71000000-0000-0000-0000-000000000004', 'd71@test', '{"full_name":"미인증"}', null),
  ('71000000-0000-0000-0000-000000000005', 'e71@test', '{"full_name":"다섯"}', now() - interval '30 days'),
  ('71000000-0000-0000-0000-000000000006', 'f71@test', '{"full_name":"남"}', null),
  ('71000000-0000-0000-0000-000000000011', 'y71a@test', '{"full_name":"와이하나"}', now()),
  ('71000000-0000-0000-0000-000000000012', 'y71b@test', '{"full_name":"와이둘"}', now());
insert into public.crews (id, owner_id, name)
values ('71000000-0000-0000-0000-0000000000cc', '71000000-0000-0000-0000-000000000001', '공용 체력 크루'),
       ('71000000-0000-0000-0000-0000000000dd', '71000000-0000-0000-0000-000000000011', '소진 크루');
insert into public.crew_members (crew_id, user_id, role)
select '71000000-0000-0000-0000-0000000000cc', u::uuid, 'MEMBER'
  from unnest(array['71000000-0000-0000-0000-000000000002', '71000000-0000-0000-0000-000000000003',
                    '71000000-0000-0000-0000-000000000004', '71000000-0000-0000-0000-000000000005']) u;
insert into public.crew_members (crew_id, user_id, role)
values ('71000000-0000-0000-0000-0000000000dd', '71000000-0000-0000-0000-000000000012', 'MEMBER');
-- 크루 레벨 7(450km 이상) — 체력 +36% · 보상 +6%. 649.5km 라 크루 러닝 1km 남짓이면 레벨 8
update public.crews set run_km = 649.5, level = 7 where id = '71000000-0000-0000-0000-0000000000cc';

-- 신발 — 최대 내구도 · 남은 내구도 · 효율(bps) · 신었나
create or replace function pg_temp.shoe71(p_key text, p_user uuid, p_max int, p_now int, p_eff int)
returns void language plpgsql as $$
declare v_id bigint;
begin
  v_id := economy.draw_create(p_user, 'PAID_DRAW');
  update public.market_sneakers set equipped = false where owner_id = p_user and equipped;
  update public.market_sneakers
     set equipped = true, level = 1, efficiency_bps = p_eff, comfort_bps = 0,
         pts_eff = 0, pts_comfort = 0, pts_dur = 0, dur_base = p_max, dur_now = p_now
   where id = v_id;
  insert into fix (k, v) values (p_key, v_id::text);
end $$;
-- a 최대 100 · 남은 75(T01 — 75 가 아니라 100 으로) · 효율 10%, b 최대 150, d 최대 100. c 는 신발이 없다
select pg_temp.shoe71('s71_a', '71000000-0000-0000-0000-000000000001', 100, 75, 1000);
select pg_temp.shoe71('s71_b', '71000000-0000-0000-0000-000000000002', 150, 150, 0);
select pg_temp.shoe71('s71_d', '71000000-0000-0000-0000-000000000004', 100, 100, 0);
-- d 의 둘째 신발(최대 150) — 대기실에서 골랐다가 다시 첫 신발로(마지막 고른 것만 기여, T02)
select pg_temp.shoe71('s71_d2', '71000000-0000-0000-0000-000000000004', 150, 150, 0);
update public.market_sneakers set equipped = false where id = pg_temp.fx('s71_d2')::bigint;
update public.market_sneakers set equipped = true where id = pg_temp.fx('s71_d')::bigint;

-- 대기실 — 앱과 같은 길로
set role authenticated;
call pg_temp.login('71000000-0000-0000-0000-000000000001');
do $$ begin
  insert into fix (k, v) values ('p71', public.party_open('71000000-0000-0000-0000-0000000000cc', null)::text);
  perform public.party_ready(pg_temp.fx('p71')::bigint, true);
end $$;
call pg_temp.login('71000000-0000-0000-0000-000000000002');
do $$ begin perform public.party_open('71000000-0000-0000-0000-0000000000cc', null);
  perform public.party_ready(pg_temp.fx('p71')::bigint, true); end $$;
call pg_temp.login('71000000-0000-0000-0000-000000000003');
do $$ begin perform public.party_open('71000000-0000-0000-0000-0000000000cc', null);
  perform public.party_ready(pg_temp.fx('p71')::bigint, true); end $$;
call pg_temp.login('71000000-0000-0000-0000-000000000004');
do $$ begin
  perform public.party_open('71000000-0000-0000-0000-0000000000cc', null);
  perform public.party_pick_shoe(pg_temp.fx('p71')::bigint, pg_temp.fx('s71_d2')::bigint);
  perform public.party_pick_shoe(pg_temp.fx('p71')::bigint, pg_temp.fx('s71_d')::bigint);
  perform public.party_ready(pg_temp.fx('p71')::bigint, true);
end $$;
reset role;
do $$ begin
  perform pg_temp.ok(not exists (select 1 from economy.crew_runs where party_id = pg_temp.fx('p71')::bigint)
                     and not exists (select 1 from economy.crew_day_pools where crew_id = '71000000-0000-0000-0000-0000000000cc'),
    '대기실 입장 · 신발 고르기 · 준비만으로는 참여권도 공용 체력도 쓰지 않는다(R05 · T02)');
end $$;
set role authenticated;
call pg_temp.login('71000000-0000-0000-0000-000000000001');
do $$
declare v jsonb;
begin
  v := public.crew_run_room(pg_temp.fx('p71')::bigint);
  perform pg_temp.ok((v->>'ready_count')::int = 4 and (v->'bonus_preview'->>'count')::int = 4
                     and (v->'bonus_preview'->>'pct')::numeric = 0.15 and (v->'bonus_preview'->>'next_pct')::numeric = 0.20
                     and (v->>'my_contribution')::numeric = 136 and (v->>'crew_level')::int = 7
                     and (v->'pool'->>'total')::numeric = 0 and (v->'pool'->>'remaining')::numeric = 0,
    format('대기실 미리보기 — 준비 4명 모두 +15%%(한 명 더면 +20%%, 휴대폰 인증 없음 0075) · 내 기여 100 × 1.36 = 136 · 오늘 0/0 (%s)', v - 'members' - 'rules'));
  perform pg_temp.ok(not exists (select 1 from jsonb_array_elements(v->'members') m where m ? 'phone'),
    '명단에 휴대폰 번호는 없다');
  perform public.party_start(pg_temp.fx('p71')::bigint);
end $$;
reset role;
select set_config('request.jwt.claims', '', false);

do $$
declare
  v_x uuid := '71000000-0000-0000-0000-0000000000cc';
  p economy.crew_day_pools;
begin
  select * into p from economy.crew_day_pools where crew_id = v_x and day = economy.game_day(now());
  perform pg_temp.ok(p.capacity = 476 and p.consumed = 0 and p.contributors = 4,
    format('출발 때 기여 — 최대 내구도(100 · 150 · 0 · 100) × 1.36 = 136 + 204 + 0 + 136 = %s, 4명 (T01 · T02)', p.capacity));
  perform pg_temp.ok(
    (select array_agg(c.user_id::text || ' ' || c.contribution::text || ' ' || c.state || ' ' || c.shoe_eff_bps order by c.user_id)
       from economy.crew_runs c where c.party_id = pg_temp.fx('p71')::bigint)
    = array['71000000-0000-0000-0000-000000000001 136.0000 RUNNING 1000', '71000000-0000-0000-0000-000000000002 204.0000 RUNNING 0',
            '71000000-0000-0000-0000-000000000003 0.0000 RUNNING 0', '71000000-0000-0000-0000-000000000004 136.0000 RUNNING 0'],
    '참여 · 신발 스냅샷(효율) · 기여를 출발 트랜잭션에서 한 번에 적는다');
end $$;

-- 같은 날 다른 방 — 이미 한 사람은 준비할 수 없고, 혼자는 출발할 수 없다
set role authenticated;
call pg_temp.login('71000000-0000-0000-0000-000000000005');
do $$ begin
  insert into fix (k, v) values ('p71_e', public.party_open('71000000-0000-0000-0000-0000000000cc', null)::text);
  perform public.party_ready(pg_temp.fx('p71_e')::bigint, true);
end $$;
call pg_temp.must_fail($q$ select public.party_start(pg_temp.fx('p71_e')::bigint) $q$,
  '크루 방은 준비한 크루원 2명 이상이어야 출발한다(혼자 출발 없음)');
reset role;
insert into public.party_members (party_id, user_id) values (pg_temp.fx('p71_e')::bigint, '71000000-0000-0000-0000-000000000002');
set role authenticated;
call pg_temp.login('71000000-0000-0000-0000-000000000002');
call pg_temp.must_fail($q$ select public.party_ready(pg_temp.fx('p71_e')::bigint, true) $q$,
  '오늘 크루 러닝을 출발한 사람은 다른 방에서 준비할 수 없다(하루 한 번 — 출발 때 확정)');
reset role;
select set_config('request.jwt.claims', '', false);

-- 출발을 20분 전으로 옮긴다(시계를 돌릴 수 없어 기록을 옮긴다)
do $$
declare v_at timestamptz := now() - interval '20 minutes';
begin
  insert into fix (k, v) values ('t71', v_at::text);
  update public.parties set starts_at = v_at, status = 'RUNNING' where id = pg_temp.fx('p71')::bigint;
  update public.party_runs set starts_at = v_at where party_id = pg_temp.fx('p71')::bigint;
  update economy.crew_runs set started_at = v_at, last_beat_at = v_at + interval '1 minute' where party_id = pg_temp.fx('p71')::bigint;
  update economy.crew_day_pools set settled_at = v_at where crew_id = '71000000-0000-0000-0000-0000000000cc';
end $$;

-- 사용량 — 4명 30초 = 10(각 2.5), d 쉼 뒤 30초 = 3명 7.5 (T05 · T06), 총량은 그대로(T08)
do $$
declare
  v_x uuid := '71000000-0000-0000-0000-0000000000cc';
  v_t timestamptz := pg_temp.fx('t71')::timestamptz;
  v_d date := economy.game_day(now());
  p economy.crew_day_pools;
begin
  p := economy.crew_pool_settle(v_x, v_d, v_t + interval '30 seconds');
  perform pg_temp.ok(p.consumed = 10 and p.capacity = 476,
    format('4명이 30초 — 4 × 5 ÷ 2 = 10 사용, 총량 476 그대로 (%s / %s)', p.capacity - p.consumed, p.capacity));
  update economy.crew_runs set state = 'PAUSED' where user_id = '71000000-0000-0000-0000-000000000004' and day = v_d;
  p := economy.crew_pool_settle(v_x, v_d, v_t + interval '60 seconds');
  perform pg_temp.ok(p.consumed = 17.5
                     and (select consumed from economy.crew_runs where user_id = '71000000-0000-0000-0000-000000000004' and day = v_d) = 2.5
                     and (select consumed from economy.crew_runs where user_id = '71000000-0000-0000-0000-000000000001' and day = v_d) = 5,
    '한 사람이 쉬면 그 사람은 쓰지 않고 공용 체력은 나머지만큼 준다 — 3 × 2.5 (T06)');
  p := economy.crew_pool_settle(v_x, v_d, v_t + interval '50 seconds');
  perform pg_temp.ok(p.consumed = 17.5, '지난 시각으로 다시 세도 두 번 깎지 않는다');
  update economy.crew_runs set state = 'RUNNING' where user_id = '71000000-0000-0000-0000-000000000004' and day = v_d;
end $$;

-- 2분 인원 확인 — 출발 무렵(20초)과 2분 뒤(2분 30초)에 곁이었던 a–b–c–d 무리. 인증 3명 → +10%
insert into public.party_near (party_id, user_a, user_b, first_at, last_at)
select pg_temp.fx('p71')::bigint, least(x, y), greatest(x, y),
       pg_temp.fx('t71')::timestamptz + interval '20 seconds', pg_temp.fx('t71')::timestamptz + interval '150 seconds'
  from (values ('71000000-0000-0000-0000-000000000001'::uuid, '71000000-0000-0000-0000-000000000002'::uuid),
               ('71000000-0000-0000-0000-000000000002'::uuid, '71000000-0000-0000-0000-000000000003'::uuid),
               ('71000000-0000-0000-0000-000000000003'::uuid, '71000000-0000-0000-0000-000000000004'::uuid)) as t(x, y);
set role authenticated;
call pg_temp.login('71000000-0000-0000-0000-000000000001');
do $$
declare v jsonb;
begin
  v := public.crew_run_beat(pg_temp.fx('p71')::bigint, 'RUNNING');
  perform pg_temp.ok((v->>'crew_run')::boolean and v->'bonus'->>'status' = 'CONFIRMED' and (v->'bonus'->>'count')::int = 4
                     and (v->'bonus'->>'pct')::numeric = 0.15 and (v->'level'->>'pct')::numeric = 0.06
                     and (v->>'participants')::int = 4 and (v->'pool'->>'total')::numeric = 476
                     and v->>'earning_state' = 'ACCRUING',
    format('2분 뒤 — 함께 출발한 크루원 넷 모두 +15%%(거리 · 인증 상관없이, 0075), 레벨 +6%% (%s)', v - 'pool'));
end $$;
call pg_temp.login('71000000-0000-0000-0000-000000000004');
do $$
declare v jsonb;
begin
  v := public.crew_run_beat(pg_temp.fx('p71')::bigint, 'PAUSED');
  perform pg_temp.ok(v->>'state' = 'PAUSED' and (v->'bonus'->>'count')::int = 4 and (v->'bonus'->>'verified')::boolean
                     and v->>'earning_state' = 'PAUSED',
    '휴대폰 인증은 보지 않는다 — 넷 모두 인원에 든다(0075)');
end $$;
-- 끝내기 — a · b · c 가 끝내면 쉬고 있는 d 가 마지막 한 사람으로 자동 종료(T37)
call pg_temp.login('71000000-0000-0000-0000-000000000002');
do $$ begin perform public.crew_run_beat(pg_temp.fx('p71')::bigint, 'ENDED'); end $$;
call pg_temp.login('71000000-0000-0000-0000-000000000003');
do $$ begin perform public.crew_run_beat(pg_temp.fx('p71')::bigint, 'ENDED'); end $$;
call pg_temp.login('71000000-0000-0000-0000-000000000004');
do $$
declare v jsonb;
begin
  v := public.crew_run_beat(pg_temp.fx('p71')::bigint, 'PAUSED');
  perform pg_temp.ok(v->>'state' = 'PAUSED' and (v->>'not_ended')::int = 2,
    '둘이 남았으면 아직 아무도 자동 종료하지 않는다 — 쉬는 사람도 끝난 것이 아니다');
end $$;
call pg_temp.login('71000000-0000-0000-0000-000000000001');
-- a 의 러닝 — 출발 5초 뒤부터 10분 1,500걸음. 하루 금액 상한을 5 로 낮춰도 크루 보상은 막지 않는다(T20)
reset role;
update public.economy_settings set value = '5' where key = 'daily_earn_cap';
set role authenticated;
call pg_temp.login('71000000-0000-0000-0000-000000000001');
do $$
declare r record; v_at timestamptz := pg_temp.fx('t71')::timestamptz + interval '5 seconds';
begin
  select * into r from public.record_session(v_at, v_at + interval '600 seconds', 1500, 600,
    pg_temp.track(v_at, 600, 0.00002), 0, 1, '', false);
  insert into fix (k, v) values ('r71_a', r.session_id::text);
end $$;
call pg_temp.login('71000000-0000-0000-0000-000000000004');
do $$
declare v jsonb;
begin
  v := public.crew_run_beat(pg_temp.fx('p71')::bigint, 'RUNNING');
  perform pg_temp.ok(v->>'state' = 'ENDED' and v->>'terminal_reason' = 'LAST_PARTICIPANT_END' and v->>'earning_state' = 'ENDED',
    '다른 사람이 모두 끝내 혼자 남은 사람은 서버가 끝낸다 — 늦게 온 "달리는 중"이 되살리지 않는다(T37 · T41)');
end $$;
reset role;
update public.economy_settings set value = '600' where key = 'daily_earn_cap';
select set_config('request.jwt.claims', '', false);

do $$
declare
  s public.walk_sessions;
  c economy.crew_runs;
  v_x uuid := '71000000-0000-0000-0000-0000000000cc';
  v_base numeric;
begin
  select * into s from public.walk_sessions where id = pg_temp.fx('r71_a')::bigint;
  select * into c from economy.crew_runs where user_id = s.user_id and day = economy.game_day(now());
  v_base := round(1500 * 0.01 * 1.1, 4);
  perform pg_temp.ok(s.energy_pool = 'CREW' and s.crew_id = v_x and s.energy_used = 0 and s.party_size = 4
                     and c.base_sup = v_base and c.headcount_sup = round(v_base * 0.15, 4) and c.level_sup = round(v_base * 0.06, 4)
                     and c.total_sup = s.points_awarded and s.points_awarded = v_base + round(v_base * 0.15, 4) + round(v_base * 0.06, 4),
    format('보상 = 기본 %s(고른 신발 효율 10%%) + 인원 15%% + 레벨 6%% = %s — 하루 상한 5 와 상관없다 (T17 · T20)', c.base_sup, s.points_awarded));
  perform pg_temp.ok((select dur_now from public.market_sneakers where id = pg_temp.fx('s71_a')::bigint) = 75
                     and not exists (select 1 from public.energy_days where user_id = s.user_id),
    '크루 러닝은 개인 신발 내구도 · 개인 에너지를 쓰지 않는다(T09)');
  perform pg_temp.ok(c.session_id = s.id and c.state = 'ENDED' and c.xp_m = round(s.distance_meters::numeric, 1)
                     and c.level_before = 7 and c.level_after = 8
                     and (select level from public.crews where id = v_x) = 8
                     and exists (select 1 from economy.crew_level_events where crew_id = v_x and level = 8),
    format('경험치는 내 거리(%sm) — 649.5km 를 넘겨 레벨 8, 레벨 업 기록 한 번 (T21)', c.xp_m));
end $$;
-- 같은 러닝을 다시 올리면 원래 결과 — 지급 · 경험치가 늘지 않는다(T21 · T42)
set role authenticated;
call pg_temp.login('71000000-0000-0000-0000-000000000001');
do $$
declare r record; v_km numeric; v_at timestamptz := pg_temp.fx('t71')::timestamptz + interval '5 seconds';
begin
  select run_km into v_km from public.crews where id = '71000000-0000-0000-0000-0000000000cc';
  select * into r from public.record_session(v_at, v_at + interval '600 seconds', 1500, 600,
    pg_temp.track(v_at, 600, 0.00002), 0, 1, '', false);
  perform pg_temp.ok(r.session_id = pg_temp.fx('r71_a')::bigint
                     and (select run_km from public.crews where id = '71000000-0000-0000-0000-0000000000cc') = v_km
                     and (select count(*) from public.sup_ledger where session_id = r.session_id) = 1,
    '같은 러닝을 다시 올려도 결과 · 지급 · 경험치는 한 번');
end $$;
do $$
declare v jsonb; t jsonb;
begin
  v := public.crew_run_result(pg_temp.fx('t71')::timestamptz + interval '5 seconds');
  perform pg_temp.ok((v->>'settled')::boolean and (v->'reward'->>'headcount_pct')::numeric = 0.15
                     and (v->'reward'->>'total')::numeric = (v->'reward'->>'base')::numeric + (v->'reward'->>'headcount')::numeric
                                                             + (v->'reward'->>'level')::numeric
                     and (v->'xp'->>'level_before')::int = 7 and (v->'xp'->>'level_after')::int = 8
                     and (v->'pool_usage'->>'contribution')::numeric = 136 and (v->'pool_usage'->>'personal_durability_delta')::int = 0
                     and (v->>'participants')::int = 4,
    '결과 — 기본 · 인원 · 레벨의 합이 원장과 같고, 기여 · 사용 · 레벨 전후를 준다');
  t := public.crew_run_today('71000000-0000-0000-0000-0000000000cc');
  perform pg_temp.ok((t->'mine'->>'used_today')::boolean and t->'mine'->>'state' = 'ENDED'
                     and (t->'pool'->>'total')::numeric = 476 and (t->'pool'->>'contributors')::int = 4
                     and not (t->'rules'->>'requires_phone')::boolean and (t->>'verified')::boolean
                     and (t->>'crew_level')::int = 8 and (t->'level_event'->>'level')::int = 8,
    '크루 홈 — 오늘 참여함(끝남) · 오늘 공용 체력 476 · 기여 4명 · 레벨 8');
end $$;
reset role;
select set_config('request.jwt.claims', '', false);

-- 소진 — 다른 크루 · 공용 체력 5 · 둘이 달린다(1분에 10) → 30초에 0. 뒤 30초 걸음은 적립하지 않는다(T10 · T11)
do $$
declare
  v_y uuid := '71000000-0000-0000-0000-0000000000dd';
  y1 uuid := '71000000-0000-0000-0000-000000000011';
  y2 uuid := '71000000-0000-0000-0000-000000000012';
  v_at timestamptz := now() - interval '10 minutes';
  v_d date := economy.game_day(now() - interval '10 minutes');
  v_p bigint;
  p economy.crew_day_pools;
begin
  insert into public.parties (crew_id, host_id, status, starts_at, crew_level) values (v_y, y1, 'RUNNING', v_at, 1) returning id into v_p;
  insert into fix (k, v) values ('p71_y', v_p::text), ('t71_y', v_at::text);
  insert into public.party_members (party_id, user_id, ready) values (v_p, y1, true), (v_p, y2, true);
  insert into public.party_runs (party_id, user_id, starts_at) values (v_p, y1, v_at), (v_p, y2, v_at);
  insert into economy.crew_day_pools (crew_id, day, capacity, contributors, settled_at) values (v_y, v_d, 5, 2, v_at);
  insert into economy.crew_runs (user_id, day, crew_id, party_id, started_at, last_beat_at, crew_level, contribution)
  values (y1, v_d, v_y, v_p, v_at, v_at + interval '60 seconds', 1, 2.5), (y2, v_d, v_y, v_p, v_at, v_at + interval '60 seconds', 1, 2.5);
  p := economy.crew_pool_settle(v_y, v_d, v_at + interval '30 seconds');
  perform pg_temp.ok(p.consumed = 5 and p.exhausted_at = v_at + interval '30 seconds'
                     and exists (select 1 from economy.crew_pool_empty where crew_id = v_y and from_at = v_at + interval '30 seconds'),
    '공용 체력 5 를 둘이 쓰면 30초에 0 — 0 이 된 때를 적는다');
  p := economy.crew_pool_settle(v_y, v_d, v_at + interval '60 seconds');
  perform pg_temp.ok(p.consumed = 5 and p.capacity = 5, '0 아래로 내려가지 않는다');
end $$;
set role authenticated;
call pg_temp.login('71000000-0000-0000-0000-000000000011');
do $$
declare r record; v_at timestamptz := pg_temp.fx('t71_y')::timestamptz;
begin
  select * into r from public.record_session(v_at, v_at + interval '60 seconds', 200, 60,
    pg_temp.track(v_at, 60, 0.00002), 0, 1, '', false);
  insert into fix (k, v) values ('r71_y', r.session_id::text);
end $$;
reset role;
select set_config('request.jwt.claims', '', false);
do $$
declare s public.walk_sessions;
begin
  select * into s from public.walk_sessions where id = pg_temp.fx('r71_y')::bigint;
  perform pg_temp.ok(s.energy_pool = 'CREW' and s.rewarded_steps = 100 and s.verdict_reason like '%크루 체력을 다 썼습니다%'
                     -- 0075 부터 둘이 함께 출발하면 2분 전에 끝내도 인원 보너스(2명)가 붙는다 — 기본은 100걸음 몫 그대로
                     and s.points_awarded = round(100 * 0.01, 4) + round(round(100 * 0.01, 4) * economy.crew_headcount_bonus(2), 4),
    format('0 이 된 뒤의 경로 거리만큼 적립 걸음을 뺀다 — 200 중 앞 30초 %s걸음, 기록은 그대로 (T10 · T11)', s.rewarded_steps));
end $$;

-- 서버가 끝낸 참여(리뷰 고침) — 마지막 한 사람으로 끝난 d 가 폰이 끊긴 채 계속 달린 기록을 올리면, 끝난 때 + 60초 뒤의 기록은
-- 크루 보상 · 경험치에서 뺀다(서버는 그 뒤로 d 의 공용 체력을 세지 않았다)
update economy.crew_runs set ended_at = pg_temp.fx('t71')::timestamptz + interval '5 minutes'
 where user_id = '71000000-0000-0000-0000-000000000004' and party_id = pg_temp.fx('p71')::bigint;
set role authenticated;
call pg_temp.login('71000000-0000-0000-0000-000000000004');
do $$
declare r record; v_at timestamptz := pg_temp.fx('t71')::timestamptz + interval '5 seconds';
begin
  select * into r from public.record_session(v_at, v_at + interval '600 seconds', 1500, 600,
    pg_temp.track(v_at, 600, 0.00002), 0, 1, '', false);
  insert into fix (k, v) values ('r71_d', r.session_id::text);
end $$;
reset role;
select set_config('request.jwt.claims', '', false);
do $$
declare s public.walk_sessions; c economy.crew_runs;
begin
  select * into s from public.walk_sessions where id = pg_temp.fx('r71_d')::bigint;
  select * into c from economy.crew_runs where session_id = s.id;
  perform pg_temp.ok(s.energy_pool = 'CREW' and s.rewarded_steps between 870 and 900
                     and s.verdict_reason like '%크루 러닝이 끝난 뒤의 기록은 크루 보상에서 뺐습니다%'
                     and c.terminal_reason = 'LAST_PARTICIPANT_END'
                     and c.xp_m between round((s.distance_meters * 0.58)::numeric, 1) and round((s.distance_meters * 0.60)::numeric, 1),
    format('서버가 끝낸 뒤(+60초)의 기록은 크루 보상 · 경험치에서 뺀다 — 1,500 중 %s걸음 · 거리 %sm 중 %sm',
           s.rewarded_steps, round(s.distance_meters::numeric, 1), c.xp_m));
end $$;

-- 기여 0 인 출발(리뷰 고침) — 공용 체력이 처음부터 0 이면 달리는 동안 0 인 구간을 열고, 적립하지 않는다(새 하루 0/0 표시는 그대로)
-- 경로 없는 러닝의 0 몫은 서버가 센 달린 초 중 0 이던 초로 — 일시정지한 시간과 상관없다(리뷰 고침)
insert into auth.users (id, email, raw_user_meta_data, phone_confirmed_at) values
  ('71000000-0000-0000-0000-000000000021', 'z71a@test', '{"full_name":"영하나"}', now()),
  ('71000000-0000-0000-0000-000000000022', 'z71b@test', '{"full_name":"영둘"}', now()),
  ('71000000-0000-0000-0000-000000000023', 'z71c@test', '{"full_name":"쉼"}', now());
insert into public.crews (id, owner_id, name)
values ('71000000-0000-0000-0000-0000000000ee', '71000000-0000-0000-0000-000000000021', '빈 체력 크루'),
       ('71000000-0000-0000-0000-0000000000ff', '71000000-0000-0000-0000-000000000023', '쉬는 크루');
do $$
declare
  v_z uuid := '71000000-0000-0000-0000-0000000000ee';
  v_w uuid := '71000000-0000-0000-0000-0000000000ff';
  z1 uuid := '71000000-0000-0000-0000-000000000021';
  z2 uuid := '71000000-0000-0000-0000-000000000022';
  w1 uuid := '71000000-0000-0000-0000-000000000023';
  v_at timestamptz := now() - interval '25 minutes';
  v_d date := economy.game_day(now() - interval '25 minutes');
  v_p bigint;
  v_q bigint;
  p economy.crew_day_pools;
  c economy.crew_runs;
begin
  insert into public.parties (crew_id, host_id, status, starts_at, crew_level) values (v_z, z1, 'RUNNING', v_at, 1) returning id into v_p;
  insert into public.party_members (party_id, user_id, ready) values (v_p, z1, true), (v_p, z2, true);
  insert into public.party_runs (party_id, user_id, starts_at) values (v_p, z1, v_at), (v_p, z2, v_at);
  insert into economy.crew_day_pools (crew_id, day, capacity, contributors, settled_at) values (v_z, v_d, 0, 2, v_at);
  insert into economy.crew_runs (user_id, day, crew_id, party_id, started_at, last_beat_at, crew_level, contribution)
  values (z1, v_d, v_z, v_p, v_at, v_at + interval '60 seconds', 1, 0), (z2, v_d, v_z, v_p, v_at, v_at + interval '60 seconds', 1, 0);
  p := economy.crew_pool_settle(v_z, v_d, v_at + interval '30 seconds');
  select * into c from economy.crew_runs where user_id = z1 and day = v_d;
  perform pg_temp.ok(p.capacity = 0 and p.consumed = 0 and p.exhausted_at = v_at
                     and exists (select 1 from economy.crew_pool_empty where crew_id = v_z and from_at = v_at and to_at is null)
                     and c.active_sec = 30 and c.empty_sec = 30
                     and (economy.crew_pool_json(v_z, v_d)->>'total')::numeric = 0,
    '기여 0 으로 출발하면 달리는 동안 0 인 구간을 연다 — 총량은 0 그대로(새 하루와 같은 0/0)');
  p := economy.crew_pool_settle(v_z, v_d, v_at + interval '60 seconds');
  perform pg_temp.ok((select count(*) from economy.crew_pool_empty where crew_id = v_z) = 1,
    '0 인 구간은 한 번만 연다');
  insert into fix (k, v) values ('t71_z', v_at::text);

  -- 쉬는 크루 — 20분 러닝 중 서버가 센 달린 초 600 · 그중 0 이던 초 150. 쉬는 동안(10분 뒤부터) 0 이 됐다
  insert into public.parties (crew_id, host_id, status, starts_at, crew_level) values (v_w, w1, 'RUNNING', v_at, 1) returning id into v_q;
  insert into public.party_members (party_id, user_id, ready) values (v_q, w1, true);
  insert into public.party_runs (party_id, user_id, starts_at) values (v_q, w1, v_at);
  insert into economy.crew_day_pools (crew_id, day, capacity, consumed, contributors, settled_at, exhausted_at)
  values (v_w, v_d, 37.5, 37.5, 1, v_at + interval '1200 seconds', v_at + interval '600 seconds');
  insert into economy.crew_pool_empty (crew_id, day, from_at) values (v_w, v_d, v_at + interval '600 seconds');
  insert into economy.crew_runs (user_id, day, crew_id, party_id, started_at, last_beat_at, crew_level, contribution, consumed,
                                 active_sec, empty_sec)
  values (w1, v_d, v_w, v_q, v_at, v_at + interval '1200 seconds', 1, 37.5, 37.5, 600, 150);
end $$;
set role authenticated;
call pg_temp.login('71000000-0000-0000-0000-000000000021');
do $$
declare r record; v_at timestamptz := pg_temp.fx('t71_z')::timestamptz;
begin
  select * into r from public.record_session(v_at, v_at + interval '60 seconds', 200, 60, '', 0, 1, '', false);
  insert into fix (k, v) values ('r71_z', r.session_id::text);
end $$;
call pg_temp.login('71000000-0000-0000-0000-000000000023');
do $$
declare r record; v_at timestamptz := pg_temp.fx('t71_z')::timestamptz;
begin
  -- 앱은 멈춘 시간을 뺀 달린 초를 보낸다(벽시계 1,200초 중 쉰 600초를 뺀 600) — 서버가 센 달린 초와 같다.
  -- 0117 부터 서버가 세지 못한 달린 시간은 정산 때 체력에서 쓴다(아래 "경제 함께 뛰기 고침")
  select * into r from public.record_session(v_at, v_at + interval '1200 seconds', 1000, 600, '', 0, 1, '', false);
  insert into fix (k, v) values ('r71_w', r.session_id::text);
end $$;
reset role;
select set_config('request.jwt.claims', '', false);
do $$
declare z public.walk_sessions; w public.walk_sessions;
begin
  select * into z from public.walk_sessions where id = pg_temp.fx('r71_z')::bigint;
  select * into w from public.walk_sessions where id = pg_temp.fx('r71_w')::bigint;
  perform pg_temp.ok(z.energy_pool = 'CREW' and z.rewarded_steps = 0 and z.points_awarded = 0
                     and z.verdict_reason like '%크루 체력을 다 썼습니다%',
    format('공용 체력이 처음부터 0 이면 적립하지 않는다 — %s걸음 · %s SUP', z.rewarded_steps, z.points_awarded));
  perform pg_temp.ok(w.energy_pool = 'CREW' and w.rewarded_steps = 750,
    format('경로가 없으면 달린 초 600 중 0 이던 150 초만 뺀다(벽시계 절반이 아니다) — 1,000 중 %s걸음', w.rewarded_steps));
end $$;

-- 규칙 함수 — 인원 보너스 표(구간 하나) · 레벨 표(T13 ~ T16 · T18)
do $$ begin
  perform pg_temp.ok(
    (select array_agg(economy.crew_headcount_bonus(n) order by n) from generate_series(0, 21) n)
    = array[0, 0, 0.05, 0.10, 0.15, 0.20, 0.50, 0.52, 0.54, 0.56, 0.58, 0.60, 0.62, 0.64, 0.66, 0.68, 0.70, 0.72, 0.74, 0.76,
            1.50, 1.50]::numeric[],
    '인원 보너스 — 0 · 1명 0, 2 ~ 5명 5%씩, 6명 50%, 7 ~ 19명 +2%씩, 20명 150% (T13 · T14)');
  perform pg_temp.ok(economy.crew_level_for_km(449.999) = 6 and economy.crew_level_for_km(450) = 7
                     and economy.crew_level_for_km(19.999) = 1 and economy.crew_level_for_km(20) = 2
                     and economy.crew_level_for_km(10000) = 20 and economy.crew_level_km(21) is null
                     and economy.crew_level_stamina(7) = 0.36 and economy.crew_level_reward(7) = 0.06
                     and economy.crew_level_stamina(20) = 1.14 and economy.crew_level_reward(20) = 0.19,
    '레벨 표 — 449.999km Lv6 · 450km Lv7, Lv7 36% · 6%, Lv20 114% · 19% (T15 · T16)');
  perform pg_temp.ok(round(100 * (1 + economy.crew_headcount_bonus(20) + economy.crew_level_reward(20)), 2) = 269.00
                     and round(48 * (1 + economy.crew_headcount_bonus(6) + economy.crew_level_reward(7)), 2) = 74.88,
    '보상 결합은 더하기 — 20명 Lv20 100 → 269, 6명 Lv7 48 → 74.88 (T17 · T18)');
  perform pg_temp.ok(not has_table_privilege('authenticated', 'economy.crew_runs', 'select')
                     and not has_table_privilege('authenticated', 'economy.crew_day_pools', 'select')
                     and not has_function_privilege('anon', 'public.crew_run_beat(bigint, text)', 'execute')
                     and has_function_privilege('authenticated', 'public.crew_run_beat(bigint, text)', 'execute')
                     and not has_table_privilege('authenticated', 'auth.users', 'update'),
    '크루 러닝 표는 서버 함수만 — 앱은 인증 · 체력 · 보상을 직접 쓸 수 없다(T34 · T46)');
end $$;
-- 남은 크루원 · 방 사람만
set role authenticated;
call pg_temp.login('71000000-0000-0000-0000-000000000006');
call pg_temp.must_fail($q$ select public.crew_run_today('71000000-0000-0000-0000-0000000000cc') $q$,
  '크루원이 아니면 크루 러닝을 볼 수 없다');
call pg_temp.must_fail($q$ select public.crew_run_room(pg_temp.fx('p71')::bigint) $q$,
  '방에 들어오지 않은 사람은 대기실을 볼 수 없다');
do $$ begin
  perform pg_temp.ok((public.crew_run_beat(pg_temp.fx('p71')::bigint, 'RUNNING')->>'crew_run')::boolean = false,
    '참여하지 않은 사람의 상태 알림은 아무것도 바꾸지 않는다');
end $$;
reset role;
select set_config('request.jwt.claims', '', false);

-- 크루 대기실은 20명까지 — 크루원 18명을 더 넣어 e 의 방(e · b 둘)을 꽉 채운다
insert into auth.users (id, email)
select ('71100000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid, 'room71-' || n || '@test' from generate_series(1, 18) n;
insert into public.crew_members (crew_id, user_id, role)
select '71000000-0000-0000-0000-0000000000cc', ('71100000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid, 'MEMBER'
  from generate_series(1, 18) n;
insert into public.party_members (party_id, user_id)
select pg_temp.fx('p71_e')::bigint, ('71100000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid from generate_series(1, 18) n;
set role authenticated;
call pg_temp.login('71000000-0000-0000-0000-000000000003');
do $$ begin
  perform pg_temp.ok(public.party_open('71000000-0000-0000-0000-0000000000cc', null) <> pg_temp.fx('p71_e')::bigint,
    '꽉 찬(20명) 크루 대기실에 오는 사람은 새 방을 연다(T24)');
end $$;
call pg_temp.login('71000000-0000-0000-0000-000000000005');
do $$ begin
  perform pg_temp.ok(public.party_open('71000000-0000-0000-0000-0000000000cc', null) = pg_temp.fx('p71_e')::bigint,
    '새 방이 열린 뒤에도 앞 방 사람은 제 방으로 돌아간다');
end $$;
reset role;
select set_config('request.jwt.claims', '', false);

-- 곁 거리 — 크루 방 500m · 번개 200m. 셋 · 다섯이 400m 떨어져 달린다
do $$
declare
  v_c bigint; v_f bigint;
  c uuid := '71000000-0000-0000-0000-000000000003';
  h uuid := '71000000-0000-0000-0000-000000000005';
begin
  insert into public.parties (crew_id, host_id, status, starts_at)
  values ('71000000-0000-0000-0000-0000000000cc', c, 'RUNNING', now() - interval '1 minute') returning id into v_c;
  insert into public.parties (flash_post_id, host_id, status, starts_at)
  values (pg_temp.fx('post_flash')::bigint, c, 'RUNNING', now() - interval '1 minute') returning id into v_f;
  insert into public.party_members (party_id, user_id) values (v_c, c), (v_c, h), (v_f, c), (v_f, h);
  insert into public.party_runs (party_id, user_id, starts_at) values
    (v_c, c, now() - interval '1 minute'), (v_c, h, now() - interval '1 minute'),
    (v_f, c, now() - interval '1 minute'), (v_f, h, now() - interval '1 minute');
  insert into fix (k, v) values ('p71_near_c', v_c::text), ('p71_near_f', v_f::text);
end $$;
set role authenticated;
call pg_temp.login('71000000-0000-0000-0000-000000000003');
do $$ begin
  perform public.party_ping(pg_temp.fx('p71_near_c')::bigint, 37.5, 127.0);
  perform public.party_ping(pg_temp.fx('p71_near_f')::bigint, 37.5, 127.0);
end $$;
call pg_temp.login('71000000-0000-0000-0000-000000000005');
do $$ begin
  perform public.party_ping(pg_temp.fx('p71_near_c')::bigint, 37.5036, 127.0);
  perform public.party_ping(pg_temp.fx('p71_near_f')::bigint, 37.5036, 127.0);
end $$;
reset role;
do $$ begin
  perform pg_temp.ok(exists (select 1 from public.party_near where party_id = pg_temp.fx('p71_near_c')::bigint)
                     and not exists (select 1 from public.party_near where party_id = pg_temp.fx('p71_near_f')::bigint),
    '400m 떨어져 달리면 크루 방은 곁(500m 안)이고 번개 방은 아니다(200m 그대로)');
end $$;
select set_config('request.jwt.claims', '', false);
update public.economy_settings set value = '7' where key = 'new_account_days';

-- ════════════════════════════════════════════════════════════════════
--  0072 크루 러닝 대기실 — 이름 · 코스 · 열린 대기실 목록 · 골라 들어가기 · 진행자 코스 바꾸기(준비 풀림) ·
--  코스 판 맞대고 출발(6초 뒤) · 출발 때 이름 · 코스를 참여 기록에 (2026-10-24)
-- ════════════════════════════════════════════════════════════════════
\echo ''
\echo '── 크루 러닝 대기실(0072) ─────────────────────────────────────'
reset role;
select set_config('request.jwt.claims', '', false);
-- o 크루장 · m1 · m2 · m3 크루원 · x 다른 사람
insert into auth.users (id, email, raw_user_meta_data) values
  ('72000000-0000-0000-0000-000000000001', 'o72@test', '{"full_name":"크루장"}'),
  ('72000000-0000-0000-0000-000000000002', 'm72a@test', '{"full_name":"하나"}'),
  ('72000000-0000-0000-0000-000000000003', 'm72b@test', '{"full_name":"둘"}'),
  ('72000000-0000-0000-0000-000000000004', 'm72c@test', '{"full_name":"셋"}'),
  ('72000000-0000-0000-0000-000000000009', 'x72@test', '{"full_name":"남"}');
insert into public.crews (id, owner_id, name)
values ('72000000-0000-0000-0000-0000000000cc', '72000000-0000-0000-0000-000000000001', '대기실 크루');
insert into public.crew_members (crew_id, user_id, role)
select '72000000-0000-0000-0000-0000000000cc', u::uuid, 'MEMBER'
  from unnest(array['72000000-0000-0000-0000-000000000002', '72000000-0000-0000-0000-000000000003',
                    '72000000-0000-0000-0000-000000000004']) u;
insert into fix (k, v) values
  ('t72', '37.5260,126.9230;37.5281,126.9311;37.5302,126.9402'),
  ('t72b', '37.5100,127.0500;37.5120,127.0560');

set role authenticated;
-- 크루장이 아닌 크루원도 이름 · 코스를 붙여 연다(R06 · T23). 연 것만으로 참여는 쓰이지 않는다
call pg_temp.login('72000000-0000-0000-0000-000000000002');
do $$
declare v json; c jsonb;
begin
  insert into fix (k, v) values ('p72', public.party_create('72000000-0000-0000-0000-0000000000cc', '  여의도   퇴근런 ',
    '여의도 강변 5km', 5.0, pg_temp.fx('t72'))::text);
  v := public.party_state(pg_temp.fx('p72')::bigint);
  perform pg_temp.ok(v->>'name' = '여의도 퇴근런' and v->>'course_name' = '여의도 강변 5km'
                     and (v->>'course_km')::numeric = 5 and (v->>'course_rev')::int = 1
                     and (v->>'host_id')::uuid = '72000000-0000-0000-0000-000000000002' and v->>'status' = 'LOBBY',
    format('크루원이 연 대기실 — 이름(공백 정리) · 코스 · 코스 판 1 · 연 사람이 진행자 (%s)', v::jsonb - 'members'));
  perform pg_temp.ok(v::jsonb ? 'course_track' = false, '2초마다 묻는 방 상태에는 경로를 싣지 않는다');
  c := public.party_course(pg_temp.fx('p72')::bigint);
  perform pg_temp.ok(c->>'course_track' = pg_temp.fx('t72') and (c->>'course_rev')::int = 1, '방 코스 경로는 party_course 로 받는다');
end $$;
reset role;
do $$ begin
  perform pg_temp.ok(not exists (select 1 from economy.crew_runs where user_id = '72000000-0000-0000-0000-000000000002'),
    '대기실을 연 것만으로 하루 한 번 참여는 쓰이지 않는다(T23)');
end $$;
set role authenticated;
call pg_temp.must_fail($q$ select public.party_create('72000000-0000-0000-0000-0000000000cc', '', '코스', 1, pg_temp.fx('t72')) $q$,
  '이름 없는 대기실은 열지 않는다');
call pg_temp.must_fail($q$ select public.party_create('72000000-0000-0000-0000-0000000000cc', repeat('가', 31), '코스', 1, pg_temp.fx('t72')) $q$,
  '이름은 30자까지');
call pg_temp.must_fail($q$ select public.party_create('72000000-0000-0000-0000-0000000000cc', '이름', '코스', 1, '37.5,127.0') $q$,
  '경로가 점 둘 이상이 아니면 코스로 받지 않는다');
call pg_temp.must_fail($q$ select public.party_create('72000000-0000-0000-0000-0000000000cc', '이름', '코스', 1, '37.5,127.0;abc') $q$,
  '경로 형식이 아니면 받지 않는다');
call pg_temp.login('72000000-0000-0000-0000-000000000009');
call pg_temp.must_fail($q$ select public.party_create('72000000-0000-0000-0000-0000000000cc', '남의 방', '코스', 1, pg_temp.fx('t72')) $q$,
  '크루원이 아니면 대기실을 열 수 없다(T25)');
call pg_temp.must_fail($q$ select public.party_rooms('72000000-0000-0000-0000-0000000000cc') $q$,
  '크루원이 아니면 열린 대기실 목록을 볼 수 없다');
call pg_temp.must_fail($q$ select public.party_join(pg_temp.fx('p72')::bigint) $q$,
  '크루원이 아니면 방 번호를 알아도 들어갈 수 없다(T25)');

-- 목록 — 크루원은 열린 대기실을 본다(경로 포함)
call pg_temp.login('72000000-0000-0000-0000-000000000003');
do $$
declare v jsonb; r jsonb;
begin
  v := public.party_rooms('72000000-0000-0000-0000-0000000000cc');
  r := v->'rooms'->0;
  perform pg_temp.ok(jsonb_array_length(v->'rooms') = 1 and (r->>'id')::bigint = pg_temp.fx('p72')::bigint
                     and r->>'name' = '여의도 퇴근런' and (r->>'members_count')::int = 1 and (r->>'capacity')::int = 20
                     and r->>'host_name' = '하나' and not (r->>'mine')::boolean and r->>'course_track' = pg_temp.fx('t72')
                     and not (v->>'done_today')::boolean,
    format('열린 대기실 목록 — 이름 · 진행자 · 1 / 20명 · 코스 경로 (%s)', r - 'course_track'));
  -- 골라 들어간다 — 두 번 불러도 같다
  perform pg_temp.ok(public.party_join(pg_temp.fx('p72')::bigint) = pg_temp.fx('p72')::bigint
                     and public.party_join(pg_temp.fx('p72')::bigint) = pg_temp.fx('p72')::bigint,
    '고른 대기실에 들어간다(여러 번 불러도 한 번)');
  perform public.party_ready(pg_temp.fx('p72')::bigint, true);
  v := public.party_rooms('72000000-0000-0000-0000-0000000000cc');
  perform pg_temp.ok((v->'rooms'->0->>'mine')::boolean and (v->'rooms'->0->>'members_count')::int = 2
                     and (v->'rooms'->0->>'ready_count')::int = 1,
    '들어간 방은 목록에 내 방으로 · 2명 · 준비 1명');
end $$;
call pg_temp.login('72000000-0000-0000-0000-000000000004');
do $$ begin perform public.party_join(pg_temp.fx('p72')::bigint); end $$;

-- 진행자만 코스를 바꾼다. 바꾸면 코스 판이 오르고 진행자를 뺀 모두의 준비가 풀린다(D14)
call pg_temp.must_fail($q$ select public.party_set_course(pg_temp.fx('p72')::bigint, '다른 코스', 2, pg_temp.fx('t72b')) $q$,
  '진행자가 아니면 코스를 바꿀 수 없다(T68)');
call pg_temp.login('72000000-0000-0000-0000-000000000002');
do $$
declare v_rev int;
begin
  perform public.party_ready(pg_temp.fx('p72')::bigint, true);
  v_rev := public.party_set_course(pg_temp.fx('p72')::bigint, '선유도 2km', 2.0, pg_temp.fx('t72b'));
  perform pg_temp.ok(v_rev = 2, '코스를 바꾸면 코스 판이 2 로');
end $$;
reset role;
do $$ begin
  perform pg_temp.ok(
    (select array_agg(m.user_id::text || ':' || m.ready order by m.joined_at) from public.party_members m
      where m.party_id = pg_temp.fx('p72')::bigint)
    = array['72000000-0000-0000-0000-000000000002:true', '72000000-0000-0000-0000-000000000003:false',
            '72000000-0000-0000-0000-000000000004:false'],
    '코스가 바뀌면 진행자를 뺀 모두의 준비가 풀린다(새 코스를 보고 다시 준비 — D14)');
end $$;
set role authenticated;
call pg_temp.login('72000000-0000-0000-0000-000000000003');
do $$ begin perform public.party_ready(pg_temp.fx('p72')::bigint, true); end $$;
call pg_temp.login('72000000-0000-0000-0000-000000000002');
-- 진행자가 본 코스 판이 옛것이면 출발하지 않는다
call pg_temp.must_fail($q$ select public.party_start_rev(pg_temp.fx('p72')::bigint, 1) $q$,
  '코스 판이 다르면 출발하지 않는다(course_changed — T68)');
-- 진행자가 셋을 내보낸다 — 대기실에서만 빠지고 크루는 그대로, 다시 들어올 수 없다
do $$ begin perform public.party_kick(pg_temp.fx('p72')::bigint, '72000000-0000-0000-0000-000000000004'); end $$;
call pg_temp.login('72000000-0000-0000-0000-000000000004');
call pg_temp.must_fail($q$ select public.party_join(pg_temp.fx('p72')::bigint) $q$,
  '내보낸 사람은 같은 대기실에 다시 들어오지 못한다(T71)');
reset role;
do $$ begin
  perform pg_temp.ok(exists (select 1 from public.crew_members where crew_id = '72000000-0000-0000-0000-0000000000cc'
                                and user_id = '72000000-0000-0000-0000-000000000004'),
    '내보내기는 대기실에서만 — 크루 탈퇴가 아니다(T71)');
end $$;
set role authenticated;
call pg_temp.login('72000000-0000-0000-0000-000000000002');
do $$ begin perform public.party_start_rev(pg_temp.fx('p72')::bigint, 2); end $$;
reset role;
do $$
declare v_at timestamptz;
begin
  select starts_at into v_at from public.parties where id = pg_temp.fx('p72')::bigint;
  perform pg_temp.ok(v_at between now() + interval '5 seconds' and now() + interval '7 seconds',
    format('출발 시각은 6초 뒤 — 늦게 안 사람도 3 · 2 · 1 · 0 · StepUP! 을 처음부터 (%s)', v_at - now()));
end $$;
do $$ begin
  perform pg_temp.ok(
    (select array_agg(c.party_name || '|' || c.course_name || '|' || c.course_km || '|' || c.course_rev order by c.user_id)
       from economy.crew_runs c where c.party_id = pg_temp.fx('p72')::bigint)
    = array['여의도 퇴근런|선유도 2km|2.000|2', '여의도 퇴근런|선유도 2km|2.000|2'],
    '출발 때 방 이름 · 코스 · 코스 판을 참여 기록에 함께 적는다(지난 기록 상세 — 장면 59)');
end $$;

-- 출발한 방에는 늦게 들어오지 않는다 · 오늘 이미 한 사람은 새 방을 열지 않는다
set role authenticated;
call pg_temp.login('72000000-0000-0000-0000-000000000001');
call pg_temp.must_fail($q$ select public.party_join(pg_temp.fx('p72')::bigint) $q$,
  '이미 출발한 대기실에는 늦게 끼지 않는다(중도 합류 없음 — D10)');
call pg_temp.login('72000000-0000-0000-0000-000000000003');
call pg_temp.must_fail($q$ select public.party_create('72000000-0000-0000-0000-0000000000cc', '두 번째', '코스', 1, pg_temp.fx('t72')) $q$,
  '오늘 크루 러닝을 한 사람은 새 대기실을 열지 않는다(준비할 수 없는 빈 방)');
do $$ begin
  perform pg_temp.ok((public.party_rooms('72000000-0000-0000-0000-0000000000cc')->>'done_today')::boolean,
    '목록은 오늘 이미 했는지 함께 알린다');
end $$;

-- 새 대기실을 열면 출발 전 다른 대기실에서는 나온다(진행자는 다음 사람에게)
call pg_temp.login('72000000-0000-0000-0000-000000000001');
do $$ begin
  insert into fix (k, v) values ('p72_a', public.party_create('72000000-0000-0000-0000-0000000000cc', '아침 런', '선유도 2km', 2, pg_temp.fx('t72b'),
    '72000000-0000-0000-0000-00000000a001')::text);
  -- 답을 잃고 같은 요청을 다시 보냈다
  perform pg_temp.ok(public.party_create('72000000-0000-0000-0000-0000000000cc', '아침 런', '선유도 2km', 2, pg_temp.fx('t72b'),
                       '72000000-0000-0000-0000-00000000a001') = pg_temp.fx('p72_a')::bigint,
    '같은 요청 번호로 다시 열면 그때 연 방을 돌려준다');
end $$;
reset role;
do $$ begin
  perform pg_temp.ok((select count(*) from public.parties where host_id = '72000000-0000-0000-0000-000000000001' and name = '아침 런') = 1,
    '답을 잃고 다시 보내도 대기실은 하나(T03)');
end $$;
set role authenticated;
call pg_temp.login('72000000-0000-0000-0000-000000000004');
do $$ begin
  perform public.party_join(pg_temp.fx('p72_a')::bigint);
  insert into fix (k, v) values ('p72_b', public.party_create('72000000-0000-0000-0000-0000000000cc', '저녁 런', '선유도 2km', 2, pg_temp.fx('t72b'))::text);
end $$;
reset role;
do $$ begin
  perform pg_temp.ok(
    (select array_agg(m.user_id::text order by m.user_id) from public.party_members m where m.party_id = pg_temp.fx('p72_a')::bigint)
      = array['72000000-0000-0000-0000-000000000001']
    and exists (select 1 from public.party_members m where m.party_id = pg_temp.fx('p72_b')::bigint
                   and m.user_id = '72000000-0000-0000-0000-000000000004'),
    '새 대기실을 열면 앞 대기실(출발 전)에서는 나온다 — 두 방에 남지 않는다');
end $$;
-- 20명이 찬 방에는 더 들어가지 못한다
insert into auth.users (id, email)
select ('72100000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid, 'f72_' || n || '@test' from generate_series(1, 19) n;
insert into public.crew_members (crew_id, user_id, role)
select '72000000-0000-0000-0000-0000000000cc', ('72100000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid, 'MEMBER'
  from generate_series(1, 19) n;
insert into public.party_members (party_id, user_id)
select pg_temp.fx('p72_a')::bigint, ('72100000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid from generate_series(1, 19) n;
set role authenticated;
call pg_temp.login('72000000-0000-0000-0000-000000000004');
call pg_temp.must_fail($q$ select public.party_join(pg_temp.fx('p72_a')::bigint) $q$,
  '20명이 찬 대기실에는 들어가지 못한다(room_full — T24)');

-- 진행자를 넘길 때는 오늘 아직 크루 러닝을 하지 않은(준비할 수 있는) 사람이 먼저 — 오늘 이미 한 사람이 진행자가 되면
-- 그 사람은 준비할 수 없어 방이 출발하지 못한다(나가기 · 30초 넘게 안 보이는 진행자 넘기기)
call pg_temp.login('72000000-0000-0000-0000-000000000004');
do $$ begin
  insert into fix (k, v) values ('p72_h', public.party_create('72000000-0000-0000-0000-0000000000cc', '인계 런', '선유도 2km', 2, pg_temp.fx('t72b'))::text);
end $$;
-- 셋은 오늘 이미 했다(들어가 보는 것은 된다) — 먼저 들어온다
call pg_temp.login('72000000-0000-0000-0000-000000000003');
do $$ begin perform public.party_join(pg_temp.fx('p72_h')::bigint); end $$;
call pg_temp.login('72100000-0000-0000-0000-000000000001');
do $$ begin perform public.party_join(pg_temp.fx('p72_h')::bigint); end $$;
call pg_temp.login('72100000-0000-0000-0000-000000000002');
do $$ begin perform public.party_join(pg_temp.fx('p72_h')::bigint); end $$;
call pg_temp.login('72000000-0000-0000-0000-000000000004');
do $$ begin perform public.party_leave(pg_temp.fx('p72_h')::bigint); end $$;
reset role;
do $$ begin
  perform pg_temp.ok((select host_id from public.parties where id = pg_temp.fx('p72_h')::bigint) = '72100000-0000-0000-0000-000000000001',
    '진행자가 나가면 오늘 아직 달리지 않은 사람 중 먼저 들어온 사람이 진행자(오늘 이미 한 셋은 건너뛴다)');
end $$;
update public.party_members set last_seen = now() - interval '1 minute'
 where party_id = pg_temp.fx('p72_h')::bigint and user_id = '72100000-0000-0000-0000-000000000001';
set role authenticated;
call pg_temp.login('72000000-0000-0000-0000-000000000003');
do $$ begin perform public.party_state(pg_temp.fx('p72_h')::bigint); end $$;
reset role;
do $$ begin
  perform pg_temp.ok((select host_id from public.parties where id = pg_temp.fx('p72_h')::bigint) = '72100000-0000-0000-0000-000000000002',
    '30초 넘게 안 보이는 진행자는 보이는 사람 중 오늘 아직 달리지 않은 사람에게 넘긴다(먼저 들어온 셋은 오늘 이미 했다)');
end $$;

-- 요청 번호는 연 사람으로 찾는다 — 진행자가 바뀐 뒤 다시 보내도 방은 하나, 닫힌 방이면 새로 연다
set role authenticated;
call pg_temp.login('72000000-0000-0000-0000-000000000001');
do $$ begin
  insert into fix (k, v) values ('p72_k', public.party_create('72000000-0000-0000-0000-0000000000cc', '열쇠 런', '선유도 2km', 2, pg_temp.fx('t72b'),
    '72000000-0000-0000-0000-00000000a002')::text);
end $$;
call pg_temp.login('72100000-0000-0000-0000-000000000003');
do $$ begin perform public.party_join(pg_temp.fx('p72_k')::bigint); end $$;
call pg_temp.login('72000000-0000-0000-0000-000000000001');
do $$ begin
  perform public.party_leave(pg_temp.fx('p72_k')::bigint);
  perform pg_temp.ok(public.party_create('72000000-0000-0000-0000-0000000000cc', '열쇠 런', '선유도 2km', 2, pg_temp.fx('t72b'),
                       '72000000-0000-0000-0000-00000000a002') = pg_temp.fx('p72_k')::bigint,
    '진행자가 바뀐 뒤 같은 요청 번호로 다시 보내도 그때 연 방이다(새 방을 만들지 않는다)');
end $$;
reset role;
update public.parties set status = 'FINISHED' where id = pg_temp.fx('p72_k')::bigint;
set role authenticated;
call pg_temp.login('72000000-0000-0000-0000-000000000001');
do $$ begin
  perform pg_temp.ok(public.party_create('72000000-0000-0000-0000-0000000000cc', '열쇠 런', '선유도 2km', 2, pg_temp.fx('t72b'),
                       '72000000-0000-0000-0000-00000000a002') <> pg_temp.fx('p72_k')::bigint,
    '닫힌 방의 요청 번호로 다시 보내면 새 방을 연다(닫힌 방을 돌려주지 않는다)');
end $$;
call pg_temp.login('72100000-0000-0000-0000-000000000004');
do $$ begin
  begin
    perform public.party_join(pg_temp.fx('p72_k')::bigint);
    raise exception 'FAIL  닫힌 대기실에 들어갔다';
  exception when others then
    perform pg_temp.ok(sqlerrm = 'room_closed', format('닫힌 대기실은 room_closed — 앱이 "닫혔어요"로 알린다 (%s)', sqlerrm));
  end;
end $$;

-- 방 사람만 경로를 받고, 출발한 방의 코스는 바꾸지 못하고, 지도에 없는 좌표는 받지 않는다
call pg_temp.login('72000000-0000-0000-0000-000000000009');
call pg_temp.must_fail($q$ select public.party_course(pg_temp.fx('p72_h')::bigint) $q$,
  '방 사람이 아니면 방의 코스 경로를 받지 못한다');
call pg_temp.login('72000000-0000-0000-0000-000000000002');
call pg_temp.must_fail($q$ select public.party_set_course(pg_temp.fx('p72')::bigint, '바꿈', 1, pg_temp.fx('t72b')) $q$,
  '출발한 방의 코스는 바꾸지 못한다');
call pg_temp.login('72000000-0000-0000-0000-000000000001');
call pg_temp.must_fail($q$ select public.party_create('72000000-0000-0000-0000-0000000000cc', '이름', '코스', 1, '95.0,127.0;37.5,127.0') $q$,
  '위도 ±90 · 경도 ±180 밖의 좌표는 코스로 받지 않는다');
do $$
declare v_track text;
begin
  foreach v_track in array array['37.5,127.0;abc', '37.5,127.0', '37.5,127.0;37.6,181', '1e5,127.0;37.5,127.0'] loop
    begin
      perform public.party_create('72000000-0000-0000-0000-0000000000cc', '이름', '코스', 1, v_track);
      raise exception 'FAIL  코스로 받으면 안 되는 경로를 받았다: %', v_track;
    exception when others then
      if sqlerrm <> 'course_invalid' then
        raise exception 'FAIL  경로 %: course_invalid 가 아니라 %', v_track, sqlerrm;
      end if;
    end;
  end loop;
  perform pg_temp.ok(true, '틀린 경로(형식 · 점 하나 · 지도 밖 · 지수 표기)는 모두 course_invalid — 앱이 같은 까닭으로 알린다');
end $$;

-- 번개러닝 출발은 예전 그대로 4초 뒤(크루 방만 6초)
reset role;
do $$
declare v_p bigint;
begin
  insert into public.parties (flash_post_id, host_id) values (pg_temp.fx('post_flash')::bigint, '72000000-0000-0000-0000-000000000004')
  returning id into v_p;
  insert into public.party_members (party_id, user_id, ready) values (v_p, '72000000-0000-0000-0000-000000000004', true);
  insert into fix (k, v) values ('p72_flash', v_p::text);
end $$;
set role authenticated;
call pg_temp.login('72000000-0000-0000-0000-000000000004');
do $$ begin perform public.party_start(pg_temp.fx('p72_flash')::bigint); end $$;
reset role;
do $$
declare v_at timestamptz;
begin
  select starts_at into v_at from public.parties where id = pg_temp.fx('p72_flash')::bigint;
  perform pg_temp.ok(v_at between now() + interval '3 seconds' and now() + interval '5 seconds',
    format('번개러닝 출발은 예전 그대로 4초 뒤 (%s)', v_at - now()));
end $$;
reset role;
select set_config('request.jwt.claims', '', false);

-- ════════════════════════════════════════════════════════════════════
--  0073 크루 러닝 대기실 — 코스 없이 열기 · 코스 넣기 · 코스 빼기 · 같은 코스는 그대로 (2026-10-24)
-- ════════════════════════════════════════════════════════════════════
\echo ''
\echo '── 크루 러닝 대기실: 코스 없이(0073) ─────────────────────────'
-- o 크루장 · a · b 크루원
insert into auth.users (id, email, raw_user_meta_data) values
  ('73000000-0000-0000-0000-000000000001', 'o73@test', '{"full_name":"크루장"}'),
  ('73000000-0000-0000-0000-000000000002', 'm73a@test', '{"full_name":"하나"}'),
  ('73000000-0000-0000-0000-000000000003', 'm73b@test', '{"full_name":"둘"}');
insert into public.crews (id, owner_id, name)
values ('73000000-0000-0000-0000-0000000000cc', '73000000-0000-0000-0000-000000000001', '자유 코스 크루');
insert into public.crew_members (crew_id, user_id, role)
select '73000000-0000-0000-0000-0000000000cc', u::uuid, 'MEMBER'
  from unnest(array['73000000-0000-0000-0000-000000000002', '73000000-0000-0000-0000-000000000003']) u;

set role authenticated;
-- 코스 없이 연다 — 코스 칸이 모두 비면 코스 없음(코스 판 0). 목록에도 코스 없이
call pg_temp.login('73000000-0000-0000-0000-000000000002');
do $$
declare v json; r jsonb;
begin
  insert into fix (k, v) values ('p73', public.party_create('73000000-0000-0000-0000-0000000000cc', '한강 자유런', null, null, null,
    '73000000-0000-0000-0000-00000000a001')::text);
  v := public.party_state(pg_temp.fx('p73')::bigint);
  perform pg_temp.ok(v->>'name' = '한강 자유런' and v->>'course_name' is null and v->>'course_km' is null
                     and (v->>'course_rev')::int = 0 and v->>'status' = 'LOBBY',
    format('코스 없이 연 대기실 — 이름만 · 코스 없음 · 코스 판 0 (%s)', v::jsonb - 'members'));
  perform pg_temp.ok(public.party_create('73000000-0000-0000-0000-0000000000cc', '한강 자유런', null, null, null,
                       '73000000-0000-0000-0000-00000000a001') = pg_temp.fx('p73')::bigint,
    '코스 없는 방도 같은 요청 번호로 다시 열면 그 방');
  r := public.party_rooms('73000000-0000-0000-0000-0000000000cc')->'rooms'->0;
  perform pg_temp.ok((r->>'id')::bigint = pg_temp.fx('p73')::bigint and r->>'course_name' is null and r->>'course_track' is null,
    '열린 대기실 목록에 코스 없는 방(경로 없음)');
end $$;
-- 코스 칸을 일부만 채우면 받지 않는다(빈 이름 · 거리만 · 경로만)
call pg_temp.must_fail($q$ select public.party_create('73000000-0000-0000-0000-0000000000cc', '반쪽', '코스', null, null) $q$,
  '코스 이름만 있고 거리 · 경로가 없으면 course_invalid');
call pg_temp.must_fail($q$ select public.party_create('73000000-0000-0000-0000-0000000000cc', '반쪽', null, 1, null) $q$,
  '거리만 있으면 course_invalid');
call pg_temp.must_fail($q$ select public.party_create('73000000-0000-0000-0000-0000000000cc', '반쪽', ' ', null, pg_temp.fx('t72')) $q$,
  '경로는 있는데 이름이 비면 course_invalid');
do $$ begin
  begin
    perform public.party_create('73000000-0000-0000-0000-0000000000cc', '반쪽', '코스', null, null);
    raise exception 'FAIL  일부만 채운 코스로 방을 열었다';
  exception when others then
    perform pg_temp.ok(sqlerrm = 'course_invalid', format('일부만 채운 코스는 course_invalid — 앱이 같은 까닭으로 알린다 (%s)', sqlerrm));
  end;
end $$;

-- 둘이 들어와 준비 · 진행자가 코스를 넣으면 판 1 · 진행자를 뺀 준비가 풀린다
call pg_temp.login('73000000-0000-0000-0000-000000000003');
do $$ begin
  perform public.party_join(pg_temp.fx('p73')::bigint);
  perform public.party_ready(pg_temp.fx('p73')::bigint, true);
end $$;
call pg_temp.must_fail($q$ select public.party_set_course(pg_temp.fx('p73')::bigint, null, null, null) $q$,
  '진행자가 아니면 코스를 빼지도 못한다');
call pg_temp.login('73000000-0000-0000-0000-000000000002');
do $$
declare v_rev int; c jsonb;
begin
  perform public.party_ready(pg_temp.fx('p73')::bigint, true);
  v_rev := public.party_set_course(pg_temp.fx('p73')::bigint, '내가 그린 코스', 1.2, pg_temp.fx('t72'));
  c := public.party_course(pg_temp.fx('p73')::bigint);
  perform pg_temp.ok(v_rev = 1 and c->>'course_name' = '내가 그린 코스' and c->>'course_track' = pg_temp.fx('t72')
                     and (c->>'course_rev')::int = 1,
    '코스 없는 방에 진행자가 코스를 넣으면 판 1 · 경로를 받는다');
  -- 같은 코스를 다시 보냈다(답을 잃고 다시 보냄) — 판도 준비도 그대로
  perform pg_temp.ok(public.party_set_course(pg_temp.fx('p73')::bigint, ' 내가 그린 코스 ', 1.2000, pg_temp.fx('t72')) = 1,
    '같은 코스를 다시 보내면 판이 오르지 않는다');
end $$;
reset role;
do $$ begin
  perform pg_temp.ok(
    (select array_agg(m.user_id::text || ':' || m.ready order by m.joined_at) from public.party_members m
      where m.party_id = pg_temp.fx('p73')::bigint)
    = array['73000000-0000-0000-0000-000000000002:true', '73000000-0000-0000-0000-000000000003:false'],
    '코스를 넣어도 진행자를 뺀 준비가 풀린다(D14)');
end $$;
set role authenticated;
call pg_temp.login('73000000-0000-0000-0000-000000000003');
do $$ begin perform public.party_ready(pg_temp.fx('p73')::bigint, true); end $$;
call pg_temp.login('73000000-0000-0000-0000-000000000002');
-- 같은 코스를 다시 보내면 다시 준비한 사람은 그대로
do $$ begin perform public.party_set_course(pg_temp.fx('p73')::bigint, '내가 그린 코스', 1.2, pg_temp.fx('t72')); end $$;
reset role;
do $$ begin
  perform pg_temp.ok((select ready from public.party_members where party_id = pg_temp.fx('p73')::bigint
                        and user_id = '73000000-0000-0000-0000-000000000003'),
    '같은 코스를 다시 보내면 준비가 풀리지 않는다');
end $$;
set role authenticated;
call pg_temp.login('73000000-0000-0000-0000-000000000002');
do $$
declare v_rev int; v json;
begin
  -- 코스를 뺀다 — 판 2 · 코스 없음 · 준비 풀림
  v_rev := public.party_set_course(pg_temp.fx('p73')::bigint, null, null, null);
  v := public.party_state(pg_temp.fx('p73')::bigint);
  perform pg_temp.ok(v_rev = 2 and v->>'course_name' is null and v->>'course_km' is null and (v->>'course_rev')::int = 2
                     and public.party_course(pg_temp.fx('p73')::bigint)->>'course_track' is null,
    format('진행자가 코스를 빼면 판 2 · 코스 없음 (%s)', v::jsonb - 'members'));
  -- 없는 코스를 또 뺀다 — 그대로
  perform pg_temp.ok(public.party_set_course(pg_temp.fx('p73')::bigint, '', null, '') = 2,
    '없는 코스를 또 빼면 판이 오르지 않는다');
end $$;
reset role;
do $$ begin
  perform pg_temp.ok(not (select ready from public.party_members where party_id = pg_temp.fx('p73')::bigint
                            and user_id = '73000000-0000-0000-0000-000000000003'),
    '코스를 빼면 진행자를 뺀 준비가 풀린다(바뀐 것을 보고 다시 준비 — D14)');
end $$;
set role authenticated;
call pg_temp.login('73000000-0000-0000-0000-000000000003');
do $$ begin perform public.party_ready(pg_temp.fx('p73')::bigint, true); end $$;
call pg_temp.login('73000000-0000-0000-0000-000000000002');
-- 코스를 빼기 전 판으로는 출발하지 않는다 — 지금 판(코스 없음)으로 출발한다
call pg_temp.must_fail($q$ select public.party_start_rev(pg_temp.fx('p73')::bigint, 1) $q$,
  '코스를 뺀 뒤 옛 판으로는 출발하지 않는다(course_changed)');
do $$ begin perform public.party_start_rev(pg_temp.fx('p73')::bigint, 2); end $$;
reset role;
do $$ begin
  perform pg_temp.ok((select status from public.parties where id = pg_temp.fx('p73')::bigint) = 'COUNTDOWN'
                     and (select array_agg(coalesce(c.course_name, '-') || '|' || coalesce(c.course_km::text, '-') || '|' || c.course_rev
                                           order by c.user_id)
                            from economy.crew_runs c where c.party_id = pg_temp.fx('p73')::bigint)
                         = array['-|-|2', '-|-|2'],
    '코스 없는 방도 출발한다 — 참여 기록의 코스는 비고 판은 그대로');
end $$;
set role authenticated;
call pg_temp.login('73000000-0000-0000-0000-000000000002');
call pg_temp.must_fail($q$ select public.party_set_course(pg_temp.fx('p73')::bigint, null, null, null) $q$,
  '출발한 방의 코스는 빼지도 못한다');
-- 코스 없이 연 방은 판 0 그대로 출발한다(코스를 한 번도 붙이지 않음)
call pg_temp.login('73000000-0000-0000-0000-000000000001');
do $$ begin
  insert into fix (k, v) values ('p73_0', public.party_create('73000000-0000-0000-0000-0000000000cc', '판 0 런', null, null, null)::text);
  perform public.party_ready(pg_temp.fx('p73_0')::bigint, true);
end $$;
reset role;
insert into auth.users (id, email) values ('73000000-0000-0000-0000-000000000004', 'm73c@test');
insert into public.crew_members (crew_id, user_id, role)
values ('73000000-0000-0000-0000-0000000000cc', '73000000-0000-0000-0000-000000000004', 'MEMBER');
set role authenticated;
call pg_temp.login('73000000-0000-0000-0000-000000000004');
do $$ begin
  perform public.party_join(pg_temp.fx('p73_0')::bigint);
  perform public.party_ready(pg_temp.fx('p73_0')::bigint, true);
end $$;
call pg_temp.login('73000000-0000-0000-0000-000000000001');
do $$ begin perform public.party_start_rev(pg_temp.fx('p73_0')::bigint, 0); end $$;
reset role;
do $$ begin
  perform pg_temp.ok((select status from public.parties where id = pg_temp.fx('p73_0')::bigint) = 'COUNTDOWN',
    '코스 없이 연 방(판 0)도 판을 맞대고 출발한다');
end $$;
select set_config('request.jwt.claims', '', false);

-- ════════════════════════════════════════════════════════════════════
--  0074 크루 러닝 대기실 — 같이 뛰기 · 원격 뛰기 · 만나는 곳 · 출발 시각 · 정원 (2026-10-26)
-- ════════════════════════════════════════════════════════════════════
\echo ''
\echo '── 크루 러닝 대기실: 달리는 방식 · 정원(0074) ─────────────────'
reset role;
select set_config('request.jwt.claims', '', false);
insert into auth.users (id, email) values
  ('74000000-0000-0000-0000-000000000001', 'o74@test'),
  ('74000000-0000-0000-0000-000000000002', 'a74@test'),
  ('74000000-0000-0000-0000-000000000003', 'b74@test');
insert into public.crews (id, owner_id, name)
values ('74000000-0000-0000-0000-0000000000cc', '74000000-0000-0000-0000-000000000001', '방식 크루');
insert into public.crew_members (crew_id, user_id, role)
select '74000000-0000-0000-0000-0000000000cc', u::uuid, 'MEMBER'
  from unnest(array['74000000-0000-0000-0000-000000000002', '74000000-0000-0000-0000-000000000003']) u;

set role authenticated;
call pg_temp.login('74000000-0000-0000-0000-000000000001');
do $$
declare v json; r jsonb;
begin
  insert into fix (k, v) values ('p74', public.party_create_v2('74000000-0000-0000-0000-0000000000cc', '망원에서 가볍게 5km', null, null, null,
    '74000000-0000-0000-0000-00000000a001', 'TOGETHER', '  망원한강공원   시계탑 ', 37.5551, 126.8946, now() + interval '2 hours', 2)::text);
  v := public.party_state(pg_temp.fx('p74')::bigint);
  perform pg_temp.ok(v->>'run_mode' = 'TOGETHER' and v->>'meet_place' = '망원한강공원 시계탑' and (v->>'capacity')::int = 2
                     and (v->>'meet_lat')::float > 37.5 and v->>'plan_at' is not null,
    format('같이 뛰기 방 — 만나는 곳(공백 정리) · 좌표 · 출발 시각 · 정원 2 (%s)', v::jsonb - 'members'));
  r := public.party_rooms('74000000-0000-0000-0000-0000000000cc')->'rooms'->0;
  perform pg_temp.ok(r->>'run_mode' = 'TOGETHER' and (r->>'capacity')::int = 2 and r->>'meet_place' = '망원한강공원 시계탑'
                     and jsonb_array_length(r->'member_names') = 1,
    '열린 대기실 목록에 달리는 방식 · 만나는 곳 · 정원 · 앞사람 이름');
  perform pg_temp.ok(public.party_create_v2('74000000-0000-0000-0000-0000000000cc', '망원에서 가볍게 5km', null, null, null,
    '74000000-0000-0000-0000-00000000a001', 'TOGETHER', '망원한강공원 시계탑', 37.5551, 126.8946, now() + interval '2 hours', 2) = pg_temp.fx('p74')::bigint,
    '같은 요청 번호로 다시 열면 그 방(0074)');
end $$;
call pg_temp.must_fail($q$ select public.party_create_v2('74000000-0000-0000-0000-0000000000cc', '원격', null, null, null, null, 'REMOTE', '시계탑', null, null, null, null) $q$,
  '원격 뛰기 방에는 만나는 곳이 없다');
call pg_temp.must_fail($q$ select public.party_create_v2('74000000-0000-0000-0000-0000000000cc', '정원', null, null, null, null, 'TOGETHER', null, null, null, null, 1) $q$,
  '정원은 2명부터');
call pg_temp.must_fail($q$ select public.party_create_v2('74000000-0000-0000-0000-0000000000cc', '정원', null, null, null, null, 'TOGETHER', null, null, null, null, 21) $q$,
  '정원은 20명까지');
call pg_temp.must_fail($q$ select public.party_create_v2('74000000-0000-0000-0000-0000000000cc', '시각', null, null, null, null, 'TOGETHER', null, null, null, now() - interval '1 day', null) $q$,
  '지난 출발 시각은 받지 않는다');
call pg_temp.must_fail($q$ select public.party_create_v2('74000000-0000-0000-0000-0000000000cc', '방식', null, null, null, null, 'BIKE', null, null, null, null, null) $q$,
  '모르는 달리는 방식은 받지 않는다');
call pg_temp.must_fail($q$ select public.party_create_v2('74000000-0000-0000-0000-0000000000cc', '좌표', null, null, null, null, 'TOGETHER', '어딘가', 37.5, null, null, null) $q$,
  '좌표는 위도 · 경도를 함께');
-- 정원 2 — 셋째는 들어가지 못한다
call pg_temp.login('74000000-0000-0000-0000-000000000002');
do $$ begin perform public.party_join(pg_temp.fx('p74')::bigint); end $$;
call pg_temp.login('74000000-0000-0000-0000-000000000003');
do $$ begin
  begin
    perform public.party_join(pg_temp.fx('p74')::bigint);
    raise exception 'FAIL  정원이 찬 방에 들어갔다';
  exception when others then
    perform pg_temp.ok(sqlerrm = 'room_full', format('정원(2)이 찬 방은 room_full (%s)', sqlerrm));
  end;
end $$;
-- 원격 뛰기 방 — 출발하면 2분 인원 보너스를 세지 않는다
do $$ begin
  insert into fix (k, v) values ('p74_r', public.party_create_v2('74000000-0000-0000-0000-0000000000cc', '각자의 동네에서 30분', null, null, null,
    null, 'REMOTE', null, null, null, null, 8)::text);
  perform public.party_ready(pg_temp.fx('p74_r')::bigint, true);
end $$;
call pg_temp.login('74000000-0000-0000-0000-000000000002');
do $$ begin
  perform public.party_join(pg_temp.fx('p74_r')::bigint);
  perform public.party_ready(pg_temp.fx('p74_r')::bigint, true);
end $$;
call pg_temp.login('74000000-0000-0000-0000-000000000003');
do $$ begin perform public.party_start(pg_temp.fx('p74_r')::bigint); end $$;
reset role;
do $$
declare v_day date;
begin
  select day into v_day from economy.crew_runs where user_id = '74000000-0000-0000-0000-000000000003' and party_id = pg_temp.fx('p74_r')::bigint;
  perform economy.crew_run_bonus_eval('74000000-0000-0000-0000-000000000003', v_day, true);
  perform pg_temp.ok((select bonus_status from economy.crew_runs
                       where user_id = '74000000-0000-0000-0000-000000000003' and party_id = pg_temp.fx('p74_r')::bigint) = 'CONFIRMED'
                     and (select bonus_count from economy.crew_runs
                       where user_id = '74000000-0000-0000-0000-000000000003' and party_id = pg_temp.fx('p74_r')::bigint)
                         = (select count(*) from economy.crew_runs where party_id = pg_temp.fx('p74_r')::bigint)
                     and (select run_mode from public.parties where id = pg_temp.fx('p74_r')::bigint) = 'REMOTE',
    '원격 뛰기 방도 함께 출발한 크루원 모두 인원 보너스(0075 — 거리 · 원격 상관없이)');
  -- 예전 규칙(NEAR)으로 돌리면 원격 방은 다시 세지 않는다
  update public.economy_settings set value = '"NEAR"' where key = 'crew_bonus_rule';
  update economy.crew_runs set bonus_status = 'PENDING', bonus_count = 0, bonus_pct = 0, bonus_reason = null
   where user_id = '74000000-0000-0000-0000-000000000003' and party_id = pg_temp.fx('p74_r')::bigint;
  perform economy.crew_run_bonus_eval('74000000-0000-0000-0000-000000000003', v_day, true);
  perform pg_temp.ok((select bonus_status || ':' || bonus_reason from economy.crew_runs
                       where user_id = '74000000-0000-0000-0000-000000000003' and party_id = pg_temp.fx('p74_r')::bigint) = 'UNAVAILABLE:REMOTE',
    '설정 crew_bonus_rule = NEAR 면 예전 규칙(원격 방은 세지 않음)으로 돌아간다');
  update public.economy_settings set value = '"ALL"' where key = 'crew_bonus_rule';
end $$;
-- 옛 party_create 는 같이 뛰기 · 정원 20 그대로
set role authenticated;
call pg_temp.login('74000000-0000-0000-0000-000000000001');
do $$
declare v json;
begin
  insert into fix (k, v) values ('p74_old', public.party_create('74000000-0000-0000-0000-0000000000cc', '옛 앱 방', null, null, null)::text);
  v := public.party_state(pg_temp.fx('p74_old')::bigint);
  perform pg_temp.ok(v->>'run_mode' = 'TOGETHER' and (v->>'capacity')::int = 20 and v->>'meet_place' is null,
    '옛 앱의 party_create 는 같이 뛰기 · 정원 20(0074 전과 같다)');
end $$;
reset role;
select set_config('request.jwt.claims', '', false);

-- ════════════════════════════════════════════════════════════════════
--  0076 같이 뛰기 한 탭 — 번개러닝 원격 뛰기 · 함께 출발한 사람 모두 보너스 (2026-10-26)
-- ════════════════════════════════════════════════════════════════════
\echo '── 번개러닝 원격 · 함께 출발한 모두(0076) ─────────────────'
set role authenticated;
call pg_temp.login('74000000-0000-0000-0000-000000000001');
do $$
declare v_id bigint; r public.posts;
begin
  v_id := public.post_create('FLASH', null, '원격 번개', '', '여의도', 5, now() + interval '1 day', 6, 37.5, 127.0, null, 'remote');
  insert into fix (k, v) values ('p76_remote', v_id::text);
  select * into r from public.posts where id = v_id;
  perform pg_temp.ok(r.run_mode = 'REMOTE' and r.place = '' and r.lat is null and r.lng is null and r.capacity = 6,
    '원격 번개는 장소 · 좌표 없이 올라간다(0076)');
  perform pg_temp.ok((select run_mode from public.post_feed where id = v_id) = 'REMOTE', '글 목록에 달리는 방식이 보인다');
  v_id := public.post_create('FLASH', null, '같이 번개', '', '반포 한강공원', 5, now() + interval '2 hours', 4, 37.51, 126.99);
  insert into fix (k, v) values ('p76_together', v_id::text);
  perform pg_temp.ok((select run_mode from public.posts where id = v_id) = 'TOGETHER', '방식을 보내지 않으면(옛 앱) 같이 뛰기');
  v_id := public.post_create('FREE', null, '그냥 글', '', '', 0, null, 0, null, null, null, 'REMOTE');
  perform pg_temp.ok((select run_mode from public.posts where id = v_id) = 'TOGETHER', '번개가 아닌 글은 방식이 없다(같이 뛰기로 둔다)');
end $$;
call pg_temp.must_fail(
  $q$ select public.post_create('FLASH', null, '이상한 방식', '', '', 5, now() + interval '1 day', 4, null, null, null, 'FLY') $q$,
  '달리는 방식은 같이 뛰기 · 원격 뛰기 둘뿐');
reset role;
do $$
declare v_party bigint; p public.parties;
begin
  insert into public.parties (flash_post_id, host_id) values (pg_temp.fx('p76_remote')::bigint, '74000000-0000-0000-0000-000000000001')
  returning id into v_party;
  select * into p from public.parties where id = v_party;
  perform pg_temp.ok(p.run_mode = 'REMOTE' and p.meet_place is null and p.plan_at = (select meet_at from public.posts where id = p.flash_post_id),
    '원격 번개의 대기실은 원격 뛰기 · 글의 모임 시각');
  update public.parties set status = 'FINISHED' where id = v_party;
  insert into public.parties (flash_post_id, host_id) values (pg_temp.fx('p76_together')::bigint, '74000000-0000-0000-0000-000000000001')
  returning id into v_party;
  select * into p from public.parties where id = v_party;
  perform pg_temp.ok(p.run_mode = 'TOGETHER' and p.meet_place = '반포 한강공원' and p.meet_lat = 37.51,
    '같이 번개의 대기실은 만나는 곳 · 좌표를 글에서 받는다');
  update public.parties set status = 'FINISHED' where id = v_party;
end $$;
-- 보너스 인원 — 출발 명단의 모두(셋이 출발했고 곁(party_near) 기록은 없다)
do $$
declare v_at timestamptz := now() - interval '3 hours'; v_party bigint; v_size int;
begin
  insert into public.parties (flash_post_id, host_id, status, starts_at)
  values (pg_temp.fx('p76_remote')::bigint, '74000000-0000-0000-0000-000000000001', 'FINISHED', v_at)
  returning id into v_party;
  insert into public.party_runs (party_id, user_id, starts_at) values
    (v_party, '74000000-0000-0000-0000-000000000001', v_at),
    (v_party, '74000000-0000-0000-0000-000000000002', v_at),
    (v_party, '74000000-0000-0000-0000-000000000003', v_at);
  select size into v_size from economy.party_for('74000000-0000-0000-0000-000000000002', v_at + interval '3 seconds');
  perform pg_temp.ok(v_size = 3, '함께 출발한 사람 모두를 센다 — 곁(200m) · 2분 · 원격 상관없이(0076, 설정 party_bonus_rule = ALL)');
  update public.economy_settings set value = '"NEAR"' where key = 'party_bonus_rule';
  select size into v_size from economy.party_for('74000000-0000-0000-0000-000000000002', v_at + interval '3 seconds');
  perform pg_temp.ok(v_size = 1, 'NEAR 로 돌리면 예전처럼 곁에서 같이 뛴 무리만 센다');
  update public.economy_settings set value = '"ALL"' where key = 'party_bonus_rule';
end $$;
select set_config('request.jwt.claims', '', false);

-- ════════════════════════════════════════════════════════════════════
--  0077 뽑기 확률 읽기 (2026-10-26)
-- ════════════════════════════════════════════════════════════════════
\echo '── 뽑기 확률(0077) ─────────────────'
set role anon;
do $$
declare v jsonb := public.draw_odds(); f jsonb; p jsonb;
begin
  select x into f from jsonb_array_elements(v->'pools') x where x->>'pool' = 'FREE';
  select x into p from jsonb_array_elements(v->'pools') x where x->>'pool' = 'PREMIUM';
  perform pg_temp.ok(f->'odds' = '[{"rarity":"COMMON","permille":790},{"rarity":"RARE","permille":200},{"rarity":"EPIC","permille":10}]'::jsonb,
    format('무료 뽑기 확률은 뽑기가 쓰는 표 그대로 — 일반 79 · 레어 20 · 에픽 1%% (%s)', f));
  perform pg_temp.ok((select sum((o->>'permille')::int) from jsonb_array_elements(p->'odds') o) = 1000
                     and not (p->'odds' @> '[{"rarity":"COMMON"}]'),
    '상급 뽑기 확률은 합이 100% · 일반 없음');
end $$;
reset role;

-- ════════════════════════════════════════════════════════════════════
--  0078 체인 기록 넓히기 — 게임 · 러닝 · 크루 · 매일 활동 (2026-10-27)
-- ════════════════════════════════════════════════════════════════════
\echo '── 체인 기록 넓히기(0078) ─────────────────'
reset role;
select set_config('request.jwt.claims', '', false);
call pg_temp.login(null);
insert into auth.users (id, email, raw_user_meta_data) values
  ('a7800000-0000-0000-0000-000000000001', 'act1@test', '{"full_name":"Act One"}'),
  ('a7800000-0000-0000-0000-000000000002', 'act2@test', '{"full_name":"Act Two"}');

create or replace function pg_temp.act(p_user uuid, p_kind text) returns bigint
language sql as $$ select count(*) from public.chain_jobs where user_id = p_user and kind = p_kind $$;

do $$ begin
  perform pg_temp.ok((select value = '200'::jsonb from public.economy_settings where key = 'run_proof_min_m'),
    '러닝 증명 기준 1km → 200m');
  perform pg_temp.ok(exists (select 1 from public.economy_settings where key = 'chain_activity_v1_applied'),
    '기준 바꾸기는 한 번만(다시 붙여넣어도 관리자가 바꾼 값을 되돌리지 않는다)');
end $$;

-- 뽑기 — 무료 뽑기 한 번 = 기록 하나(씨앗 해시 · 뽑기 번호), 첫 신발(STARTER)은 기록하지 않는다
call pg_temp.login('a7800000-0000-0000-0000-000000000001');
do $$
declare v_id bigint; j public.chain_jobs; v jsonb;
begin
  perform public.economy_bootstrap();
  perform pg_temp.ok(pg_temp.act('a7800000-0000-0000-0000-000000000001', 'SHOE_DRAW') = 0, '첫 신발은 뽑기 기록이 아니다');
  v_id := public.draw_free();
  insert into fix (k, v) values ('a78_shoe', v_id::text);
  select * into j from public.chain_jobs where kind = 'SHOE_DRAW' and ref = 'draw:' || v_id;
  perform pg_temp.ok(found and j.sneaker_id = v_id and j.args ->> 'draw_kind' = 'FREE'
                     and (j.args ->> 'day')::int = economy.day_number(economy.game_day(now())),
    '무료 뽑기 → 뽑기 기록 한 줄(무료 · 오늘)');
  v := economy.activity_payload(j);
  perform pg_temp.ok(v ->> 'seedHash' = '0x' || (select seed_hash from public.draw_seeds where user_id = j.user_id)
                     and (v ->> 'drawNonce')::bigint = (select draw_nonce from public.market_sneakers where id = v_id)
                     and v ->> 'rarity' = (select rarity from public.market_sneakers where id = v_id)
                     and v ->> 'runner' ~ '^0x[0-9a-f]{64}$' and v ->> 'shoe' ~ '^0x[0-9a-f]{64}$'
                     and v ->> 'shoe' <> v ->> 'runner',
    format('뽑기 재료 — 씨앗 해시 · 뽑기 번호 · 등급 · 가명(%s)', v));
end $$;

-- 수리 · 포인트 — 주인의 요청 안에서만. 달려서 닳는 것 · 로그인 없는 고침(배포 · 관리자)은 기록하지 않는다
-- (나눌 포인트가 있게 레벨을 올려 둔다 — 로그인 없이 고쳤으니 기록 없음)
call pg_temp.login(null);
update public.market_sneakers set level = 5 where id = pg_temp.fx('a78_shoe')::bigint;
call pg_temp.login('a7800000-0000-0000-0000-000000000001');
do $$
declare v_id bigint := pg_temp.fx('a78_shoe')::bigint;
begin
  update public.market_sneakers set dur_now = dur_now - 40 where id = v_id;
  perform pg_temp.ok(pg_temp.act('a7800000-0000-0000-0000-000000000001', 'SHOE_REPAIR') = 0, '닳는 것은 기록하지 않는다');
  update public.market_sneakers set dur_now = dur_now + 25 where id = v_id;
  perform pg_temp.ok((select (args ->> 'points')::int = 25 and sneaker_id = v_id from public.chain_jobs
                       where user_id = 'a7800000-0000-0000-0000-000000000001' and kind = 'SHOE_REPAIR'),
    '수리 → 채운 내구도(25)');
  update public.market_sneakers set pts_eff = pts_eff + 1 where id = v_id;
  perform pg_temp.ok((select (args ->> 'efficiency')::int = 1 from public.chain_jobs
                       where user_id = 'a7800000-0000-0000-0000-000000000001' and kind = 'SHOE_POINTS'),
    '포인트 나누기 → 나눈 뒤 값');
  insert into public.forge_requests (user_id, request_key, status, target_id, material_ids, rate_permille, roll,
                                     level_before, level_after, rule_version, quote_version)
  values ('a7800000-0000-0000-0000-000000000001', gen_random_uuid(), 'SUCCESS', v_id, array[1, 2, 3]::bigint[], 600, 123, 1, 2, 'forge-v2', 'q'),
         ('a7800000-0000-0000-0000-000000000001', gen_random_uuid(), 'VOID', null, null, null, null, null, null, null, null);
  perform pg_temp.ok((select count(*) = 1 and bool_and((args ->> 'success')::boolean and (args ->> 'materials')::int = 3
                                                       and (args ->> 'level_after')::int = 2)
                        from public.chain_jobs where user_id = 'a7800000-0000-0000-0000-000000000001' and kind = 'SHOE_FORGE'),
    '강화 → 성공 · 레벨 · 재료 수(접수되지 않은 VOID 키는 없다)');
end $$;
call pg_temp.login(null);
do $$ begin
  update public.market_sneakers set dur_now = dur_now + 5, pts_comfort = pts_comfort + 1 where id = pg_temp.fx('a78_shoe')::bigint;
  perform pg_temp.ok(pg_temp.act('a7800000-0000-0000-0000-000000000001', 'SHOE_REPAIR') = 1
                     and pg_temp.act('a7800000-0000-0000-0000-000000000001', 'SHOE_POINTS') = 1,
    '로그인 없는 고침(배포 · 관리자)은 기록하지 않는다');
end $$;

-- 거래소 체결 — 산 사람의 기록, 판 사람도 가명으로
do $$
declare j public.chain_jobs; v jsonb;
begin
  insert into public.market_trades (sneaker_id, faction, rarity, variant, level, seller_id, buyer_id, price, kind)
  values (pg_temp.fx('a78_shoe')::bigint, 'NONE', 'RARE', 0, 3,
          'a7800000-0000-0000-0000-000000000002', 'a7800000-0000-0000-0000-000000000001', 12.3456, 'BY_ASK');
  select * into j from public.chain_jobs where kind = 'SHOE_TRADE' and user_id = 'a7800000-0000-0000-0000-000000000001';
  v := economy.activity_payload(j);
  perform pg_temp.ok(v ->> 'priceCenti' = '1235' and v ->> 'buyer' = v ->> 'runner'
                     and v ->> 'seller' = economy.person_pseudonym('a7800000-0000-0000-0000-000000000002')
                     and (v ->> 'level')::int = 3,
    format('거래 재료 — 값(센트) · 판 사람 · 산 사람 가명(%s)', v));
end $$;

-- 크루 가입 · 크루 러닝 완주
do $$
declare v_crew uuid := gen_random_uuid(); v_run bigint; v_void bigint; v_d date := economy.game_day(now());
begin
  insert into public.crews (id, owner_id, name) values (v_crew, 'a7800000-0000-0000-0000-000000000001', '기록 크루');
  insert into public.crew_members (crew_id, user_id) values (v_crew, 'a7800000-0000-0000-0000-000000000002');
  delete from public.crew_members where crew_id = v_crew and user_id = 'a7800000-0000-0000-0000-000000000002';
  insert into public.crew_members (crew_id, user_id) values (v_crew, 'a7800000-0000-0000-0000-000000000002');
  perform pg_temp.ok(pg_temp.act('a7800000-0000-0000-0000-000000000001', 'CREW_JOIN') = 1
                     and pg_temp.act('a7800000-0000-0000-0000-000000000002', 'CREW_JOIN') = 1,
    '크루 만들기 · 가입 → 한 번씩(나갔다 들어와도 한 번)');

  insert into economy.crew_day_pools (crew_id, day, capacity, contributors) values (v_crew, v_d, 10, 2);
  insert into economy.crew_runs (user_id, day, crew_id, party_id, started_at, active_sec) values
    ('a7800000-0000-0000-0000-000000000001', v_d, v_crew, 987001, now(), 1500),
    ('a7800000-0000-0000-0000-000000000002', v_d, v_crew, 987001, now(), 1400);
  v_run := pg_temp.run('a7800000-0000-0000-0000-000000000001', 0, 4200);
  v_void := pg_temp.run('a7800000-0000-0000-0000-000000000002', 0, 4000, 'VOID');
  update economy.crew_runs set session_id = v_run where user_id = 'a7800000-0000-0000-0000-000000000001' and day = v_d;
  update economy.crew_runs set session_id = v_void where user_id = 'a7800000-0000-0000-0000-000000000002' and day = v_d;
  perform pg_temp.ok((select (args ->> 'distance_m')::int = 4200 and (args ->> 'duration_sec')::int = 1500
                             and (args ->> 'together')::int = 2 and session_id = v_run
                        from public.chain_jobs where kind = 'CREW_RUN' and user_id = 'a7800000-0000-0000-0000-000000000001'),
    '크루 러닝 완주 → 거리 · 달린 초 · 함께 출발한 수');
  perform pg_temp.ok(pg_temp.act('a7800000-0000-0000-0000-000000000002', 'CREW_RUN') = 0, '무효 러닝과 짝지어진 크루 러닝은 기록하지 않는다');
end $$;

-- 번개러닝 출석 — 둘 이상 함께 출발했을 때만
do $$
declare v_alone bigint; v_two bigint;
begin
  insert into public.parties (flash_post_id, host_id, status, starts_at)
  values (pg_temp.fx('p76_remote')::bigint, 'a7800000-0000-0000-0000-000000000001', 'FINISHED', now()) returning id into v_alone;
  insert into public.party_runs (party_id, user_id, starts_at) values (v_alone, 'a7800000-0000-0000-0000-000000000001', now());
  perform pg_temp.ok(pg_temp.act('a7800000-0000-0000-0000-000000000001', 'FLASH_RUN') = 0, '혼자 출발한 번개는 출석 기록이 없다');
  insert into public.parties (flash_post_id, host_id, status, starts_at)
  values (pg_temp.fx('p76_remote')::bigint, 'a7800000-0000-0000-0000-000000000001', 'LOBBY', now()) returning id into v_two;
  insert into public.party_runs (party_id, user_id, starts_at) values
    (v_two, 'a7800000-0000-0000-0000-000000000001', now()), (v_two, 'a7800000-0000-0000-0000-000000000002', now());
  update public.parties set status = 'COUNTDOWN' where id = v_two;
  perform pg_temp.ok((select count(*) = 1 from public.chain_jobs where kind = 'PARTY_START' and ref = 'party_start:' || v_two),
    '방이 출발하면 진행자의 출발 명단 기록 하나');
  perform pg_temp.ok(pg_temp.act('a7800000-0000-0000-0000-000000000001', 'FLASH_RUN') = 1
                     and pg_temp.act('a7800000-0000-0000-0000-000000000002', 'FLASH_RUN') = 1
                     and (select bool_and((args ->> 'together')::int = 2) from public.chain_jobs where kind = 'FLASH_RUN'
                           and args ->> 'party_id' = v_two::text),
    '둘이 함께 출발한 번개 → 한 사람에 하나씩');
end $$;

-- 하루 걸음 — 그날이 끝난 뒤 마지막 값, 어제 · 오늘만
do $$
declare v_today bigint := economy.game_day(now()) - date '1970-01-01'; j public.chain_jobs;
begin
  insert into public.daily_steps (user_id, epoch_day, steps) values
    ('a7800000-0000-0000-0000-000000000001', v_today, 1200),
    ('a7800000-0000-0000-0000-000000000001', v_today - 10, 9000),
    ('a7800000-0000-0000-0000-000000000002', v_today, 0);
  update public.daily_steps set steps = 8400 where user_id = 'a7800000-0000-0000-0000-000000000001' and epoch_day = v_today;
  select * into j from public.chain_jobs where kind = 'DAILY_STEPS' and user_id = 'a7800000-0000-0000-0000-000000000001';
  perform pg_temp.ok(pg_temp.act('a7800000-0000-0000-0000-000000000001', 'DAILY_STEPS') = 1
                     and pg_temp.act('a7800000-0000-0000-0000-000000000002', 'DAILY_STEPS') = 0
                     and j.next_at > now() and j.next_at = economy.game_day_start(economy.game_day(now()) + 1) + interval '10 minutes',
    '오늘 걸음 → 하루 하나, 한국 자정 + 10분 뒤에 보낸다(지난 날 · 0걸음은 없다)');
  -- 0123: 목표 달성은 앱이 보낸 걸음 · 목표가 아니라 서버가 확인한 그날의 보상 걸음 · 그날의 목표로(앱이 goal=1 을 보내면 지어낼 수 있었다).
  -- 이 계정은 그날 서버가 확인한 걸음이 목표(6,000)에 못 미친다 — 앱이 8,400보라고 해도 달성이 아니다
  perform pg_temp.ok((economy.activity_payload(j) ->> 'goalMet')::boolean
                       = (economy.verified_steps_on('a7800000-0000-0000-0000-000000000001', economy.game_day(now()))
                          >= economy.goal_of('a7800000-0000-0000-0000-000000000001', economy.game_day(now())))
                     and not (economy.activity_payload(j) ->> 'goalMet')::boolean
                     and not (economy.activity_payload(j) ? 'steps')
                     and (economy.activity_payload(j) -> '_audit' ->> 'steps')::int = 8400
                     and (economy.activity_payload(j) -> '_audit' ->> 'verified')::int
                         = economy.verified_steps_on('a7800000-0000-0000-0000-000000000001', economy.game_day(now())),
    '보낼 때 그날의 마지막 값 — 체인에는 목표 달성 여부만(서버가 확인한 걸음으로), 걸음 수는 대조용 스냅숏에만 (0123)');
end $$;

-- 앱 출석 — 하루 한 번, 로그인한 사람만
call pg_temp.login('a7800000-0000-0000-0000-000000000002');
set role authenticated;
do $$ begin
  perform pg_temp.ok(public.chain_check_in() and not public.chain_check_in(), '출석 — 오늘 처음이면 true, 다시 부르면 false');
end $$;
call pg_temp.must_fail($q$ select * from public.chain_jobs $q$, '앱은 줄을 직접 읽지 못한다(출석 뒤에도)');
call pg_temp.must_fail($q$ select economy.activity_enqueue('CHECK_IN', 'x', auth.uid(), current_date, '{}') $q$,
  '앱은 줄 세우기 함수를 직접 부르지 못한다');
reset role;
call pg_temp.login(null);
set role anon;
call pg_temp.must_fail($q$ select public.chain_check_in() $q$, '로그인 없이는 출석하지 못한다');
reset role;

-- 하루 상한 · 끄기
do $$ begin
  update public.economy_settings set value = value || '{"CHECK_IN": 0}' where key = 'chain_activity_daily';
  perform pg_temp.ok(not economy.activity_enqueue('CHECK_IN', 'checkin:test-cap', 'a7800000-0000-0000-0000-000000000001',
                                                  economy.game_day(now()), '{}'), '상한 0 이면 그 종류는 꺼진다');
  update public.economy_settings set value = value || '{"CHECK_IN": 1}' where key = 'chain_activity_daily';
  perform pg_temp.ok(economy.activity_enqueue('CHECK_IN', 'checkin:a', 'a7800000-0000-0000-0000-000000000001',
                                              economy.game_day(now()), '{}')
                     and not economy.activity_enqueue('CHECK_IN', 'checkin:b', 'a7800000-0000-0000-0000-000000000001',
                                                      economy.game_day(now()), '{}'),
    '한 사람 하루 상한(출석 1)');
  update public.economy_settings set value = 'false' where key = 'chain_activity_enabled';
  perform pg_temp.ok(not economy.activity_enqueue('CREW_JOIN', 'crew_join:off', 'a7800000-0000-0000-0000-000000000001',
                                                  economy.game_day(now()), '{}'), '끄면 새로 줄 세우지 않는다');
  update public.economy_settings set value = 'true' where key = 'chain_activity_enabled';
end $$;

-- 어테스터가 새 기록을 가져간다 — 무효가 된 크루 러닝은 거둔다
update public.walk_sessions set verdict = 'VOID'
 where id = (select session_id from public.chain_jobs where kind = 'CREW_RUN' and user_id = 'a7800000-0000-0000-0000-000000000001');
update public.chain_jobs set next_at = now() - interval '1 second' where kind = 'DAILY_STEPS';
-- 앞 검사들이 남긴 다른 사람의 일은 잠시 뒤로(이 검사의 두 사람 것만 가져가게)
create temp table held_jobs as select id, next_at from public.chain_jobs
 where status = 'QUEUED' and user_id is distinct from 'a7800000-0000-0000-0000-000000000001'
   and user_id is distinct from 'a7800000-0000-0000-0000-000000000002';
update public.chain_jobs set next_at = now() + interval '1 day' where id in (select id from held_jobs);
delete from claimed;
set role stepup_attester;
select set_config('request.jwt.claims',
  (coalesce(nullif(current_setting('request.jwt.claims', true), ''), '{}')::jsonb || '{"role":"stepup_attester"}')::text, false);
insert into claimed select 5, c.* from public.attester_jobs_claim(
  array['SHOE_DRAW', 'SHOE_FORGE', 'SHOE_REPAIR', 'SHOE_POINTS', 'SHOE_TRADE', 'DRAW_SEED', 'DRAW_REVEAL', 'RUN_SETTLE',
        'SHOE_WEAR', 'CREW_RUN', 'FLASH_RUN', 'CREW_JOIN', 'PARTY_START', 'DAILY_STEPS', 'CHECK_IN'], 50) c;
reset role;
select set_config('request.jwt.claims', '', false);
do $$
declare v_kinds text[];
begin
  select array_agg(distinct c.kind order by c.kind) into v_kinds from claimed c
    join public.chain_jobs j on j.id = c.job_id where j.user_id in ('a7800000-0000-0000-0000-000000000001', 'a7800000-0000-0000-0000-000000000002');
  perform pg_temp.ok(v_kinds @> array['CHECK_IN', 'CREW_JOIN', 'DAILY_STEPS', 'DRAW_SEED', 'FLASH_RUN', 'PARTY_START',
                                      'RUN_SETTLE', 'SHOE_DRAW', 'SHOE_FORGE', 'SHOE_POINTS', 'SHOE_REPAIR', 'SHOE_TRADE'],
    format('새 기록을 가져간다(%s)', v_kinds));
  perform pg_temp.ok(not exists (select 1 from claimed c where c.round = 5
                                   and (c.payload ->> 'dataHash' !~ '^0x[0-9a-f]{64}$' or c.payload ? '_audit'
                                        or c.payload ->> 'recipient' <> '0x0000000000000000000000000000000000000000')),
    '보내는 재료마다 dataHash(소금 친 원본 해시), 스냅숏 전용 값은 빠지고, 받는 사람은 기본 비움');
  perform pg_temp.ok((select bool_and(au.data_hash = c.payload ->> 'dataHash'
                                      and au.data_hash = '0x' || encode(sha256(au.salt || convert_to(au.snapshot, 'UTF8')), 'hex')
                                      and au.snapshot like 'stepup-audit-v1|' || c.kind || '|%')
                        from claimed c join economy.chain_audit au on au.job_id = c.job_id where c.round = 5),
    '서버에 남은 소금 · 스냅숏으로 dataHash 를 다시 만들 수 있다(나중에 대조)');
  perform pg_temp.ok((select status = 'CANCELLED' from public.chain_jobs where kind = 'CREW_RUN'
                       and user_id = 'a7800000-0000-0000-0000-000000000001'),
    '무효가 된 크루 러닝은 거둔다');
  perform pg_temp.ok(not exists (select 1 from claimed c where c.round = 5
                                   and (c.payload ->> 'runner' !~ '^0x[0-9a-f]{64}$' or c.payload ? 'user_id'
                                        or c.payload::text ~* 'a7800000')),
    '재료에는 가명만 — 계정 번호가 없다');
end $$;
-- 다음 검사가 쓰지 않게 가져간 것을 돌려 둔다
update public.chain_jobs set status = 'QUEUED', lease_until = null where id in (select job_id from claimed where round = 5);

-- 다시 가져가면(임대가 끝남) 처음 봉인한 재료 그대로 — 그 사이 값이 바뀌어도 서명한 값과 스냅숏이 어긋나지 않는다
do $$
declare j public.chain_jobs; v1 jsonb; v2 jsonb;
begin
  select * into j from public.chain_jobs where kind = 'RUN_SETTLE' and user_id = 'a7800000-0000-0000-0000-000000000001' limit 1;
  v1 := economy.activity_seal(j);
  update public.walk_sessions set steps = steps + 5 where id = (j.args ->> 'session_id')::bigint;
  v2 := economy.activity_seal(j);
  perform pg_temp.ok(v1 is not null and v1 = v2 and v1 ->> 'distanceM' is not null and v1 ->> 'pointsMilli' is not null,
    '다시 봉인해도 처음 재료 그대로');
end $$;

-- 지갑으로 받기 — 켠 사람만. 사람 가명은 계정을 지우면 다시 만들 수 없다
insert into public.wallet_links (user_id, address) values ('a7800000-0000-0000-0000-000000000002', '0x' || repeat('ab', 20))
on conflict do nothing;
call pg_temp.login('a7800000-0000-0000-0000-000000000002');
set role authenticated;
do $$ begin
  perform pg_temp.ok(not (public.my_chain_settings() ->> 'wallet_recipient')::boolean
                     and (public.my_chain_settings() ->> 'wallet_linked')::boolean, '지갑으로 받기는 기본 꺼짐');
  perform public.chain_recipient_set(true);
  perform pg_temp.ok((public.my_chain_settings() ->> 'wallet_recipient')::boolean, '켤 수 있다');
end $$;
reset role;
do $$
declare v_old text := economy.person_pseudonym('a7800000-0000-0000-0000-000000000002');
begin
  perform pg_temp.ok(economy.chain_recipient('a7800000-0000-0000-0000-000000000002') = '0x' || repeat('ab', 20)
                     and economy.chain_recipient('a7800000-0000-0000-0000-000000000001') = '0x0000000000000000000000000000000000000000',
    '켠 사람만 지갑이 받는 사람');
  perform pg_temp.ok(v_old = economy.person_pseudonym('a7800000-0000-0000-0000-000000000002')
                     and v_old <> economy.person_pseudonym('a7800000-0000-0000-0000-000000000001')
                     and v_old <> economy.pseudonym('runner', 'a7800000-0000-0000-0000-000000000002'),
    '사람 가명 — 같은 사람은 늘 같고, 사람마다 다르고, 계정 번호로 만든 가명과 다르다');
  delete from economy.chain_person_keys where user_id = 'a7800000-0000-0000-0000-000000000002';
  perform pg_temp.ok(v_old <> economy.person_pseudonym('a7800000-0000-0000-0000-000000000002'),
    '비밀값이 지워지면(계정 삭제) 옛 가명을 다시 만들 수 없다');
  perform pg_temp.ok((select confdeltype = 'c' from pg_constraint
                       where conrelid = 'economy.chain_person_keys'::regclass and contype = 'f')
                     and (select bool_and(confdeltype = 'c') from pg_constraint
                           where conrelid = 'economy.chain_audit'::regclass and contype = 'f'),
    '계정을 지우면 비밀값 · 대조용 원본도 함께 지워진다(on delete cascade)');
  perform pg_temp.ok(not exists (select 1 from economy.chain_audit au join public.chain_jobs c on c.id = au.job_id
                                  where au.user_id is distinct from c.user_id),
    '대조용 원본은 그 기록의 사람에게 묶인다');
end $$;

-- 뽑기 공정성 — 씨앗 약속이 줄에 서고, 공개된 씨앗으로 누구나 같은 등급을 다시 굴린다
do $$
declare v_seed bytea := economy.random_bytes32(); v jsonb; v_rarity text;
begin
  perform pg_temp.ok(exists (select 1 from public.chain_jobs where kind = 'DRAW_SEED' and user_id = 'a7800000-0000-0000-0000-000000000001'
                                and next_at <= now() + interval '1 second'),
    '씨앗 약속은 바로 보낸다(뽑기 기록보다 먼저)');
  v := public.draw_verify(encode(v_seed, 'hex'), 7, 'FREE');
  v_rarity := economy.roll_rarity_v3(economy.bytes_int(sha256(v_seed || convert_to(':7', 'UTF8')), 0, 4), 'FREE', null);
  perform pg_temp.ok(v ->> 'rarity' = v_rarity and v ->> 'seed_hash' = encode(sha256(v_seed), 'hex'),
    format('다시 굴려 보기 = 뽑기가 쓰는 계산(%s)', v));
end $$;
call pg_temp.must_fail($q$ select public.draw_verify('zz', 1, 'FREE') $q$, '틀린 씨앗은 받지 않는다');

-- 무작위 늦추기 — 켜면 러닝 · 게임 기록은 10 ~ 60분 뒤, 씨앗 약속은 바로
update public.economy_settings set value = '10' where key = 'chain_jitter_min_min';
update public.economy_settings set value = '60' where key = 'chain_jitter_max_min';
do $$ begin
  perform economy.activity_enqueue('CREW_JOIN', 'crew_join:jitter', 'a7800000-0000-0000-0000-000000000002', economy.game_day(now()) + 1, '{}');
  perform pg_temp.ok((select next_at between now() + interval '10 minutes' and now() + interval '60 minutes'
                        from public.chain_jobs where ref = 'crew_join:jitter'),
    '보내는 시각을 10 ~ 60분 늦춘다(생활 패턴이 드러나지 않게)');
end $$;
update public.economy_settings set value = '0' where key in ('chain_jitter_min_min', 'chain_jitter_max_min');
update public.chain_jobs j set next_at = h.next_at from held_jobs h where h.id = j.id;

-- ════════════════════════════════════════════════════════════════════
--  0079 접속 코드 — 비공개 베타 · 공개 베타 (2026-10-28)
-- ════════════════════════════════════════════════════════════════════
\echo '── 접속 코드(0079) ─────────────────'
reset role;
select set_config('request.jwt.claims', '', false);
call pg_temp.login(null);
insert into auth.users (id, email) values
  ('a7900000-0000-0000-0000-000000000001', 'beta1@test'),
  ('a7900000-0000-0000-0000-000000000002', 'beta2@test'),
  ('a7900000-0000-0000-0000-000000000003', 'beta3@test'),
  ('a7900000-0000-0000-0000-000000000004', 'early@test');
insert into public.waitlist_entries (email, consented_at, receipt_hash) values
  ('early@test', now() - interval '3 days', 'r-early'), ('late@test', now(), 'r-late');

-- 로그인한 사람의 요청을 흉내 — 문지기가 보는 역할 · 경로
-- 접속 코드 절(0079 · 0113)은 0134 이전 규칙(7일 3개 · 14일 기한 · 앞 코드 그대로)으로 돈다 — 0134 는 맨 끝 절
reset role;
update public.economy_settings set value = '3' where key = 'access_user_weekly_codes';
update public.economy_settings set value = '14' where key = 'access_user_code_days';
update public.economy_settings set value = '"OLD"' where key = 'access_code_rule';
create or replace procedure pg_temp.as_app(p_user uuid, p_path text)
language plpgsql as $$
begin
  perform set_config('request.jwt.claim.sub', p_user::text, false);
  perform set_config('request.jwt.claims', jsonb_build_object('role', 'authenticated', 'sub', p_user)::text, false);
  perform set_config('request.path', p_path, false);
end $$;

do $$ begin
  perform pg_temp.ok(economy.access_mode() = 'OPEN', '기본은 열린 문 — 배포하자마자 막지 않는다');
  perform pg_temp.ok(exists (select 1 from public.economy_settings where key = 'access_v1_applied'),
    '배포 때 있던 계정은 한 번만 권한(LEGACY)');
end $$;
-- 열린 문에서는 아무도 막지 않는다
call pg_temp.as_app('a7900000-0000-0000-0000-000000000001', '/rpc/economy_bootstrap');
do $$ begin perform public.access_gate(); perform pg_temp.ok(true, '열린 문 — 권한 없는 사람도 지나간다'); end $$;

-- 비공개 베타로 닫는다(SQL Editor 처럼 로그인 없이)
call pg_temp.login(null);
select set_config('request.jwt.claims', '', false);
select public.admin_access_mode_set('CLOSED_BETA');
create temp table beta_codes as select * from public.admin_access_codes_create(2, 1, 7, '직원 초대');
select public.admin_access_code_named('qx7-testcode9', 2, null, '행사');
do $$ begin
  perform pg_temp.ok((select count(*) = 2 and bool_and(code ~ '^[A-HJ-NP-Z2-9]{4}-[A-HJ-NP-Z2-9]{4}$') from beta_codes),
    '운영자 코드 — 8자(헷갈리는 0 · O · 1 · I · L 없음), XXXX-XXXX');
end $$;
call pg_temp.must_fail($q$ select public.admin_access_mode_set('WIDE') $q$, '문은 세 가지만');

-- 권한 없는 사람은 막힌다 — 접속 코드 함수 · 계정 삭제만 지나간다
call pg_temp.as_app('a7900000-0000-0000-0000-000000000001', '/rpc/economy_bootstrap');
call pg_temp.must_fail($q$ select public.access_gate() $q$, '비공개 베타 — 권한 없는 사람의 앱 요청은 막힌다(403 access_required)');
call pg_temp.as_app('a7900000-0000-0000-0000-000000000001', '/rpc/access_redeem');
do $$ begin perform public.access_gate(); perform pg_temp.ok(true, '코드 넣기 · 상태 · 계정 삭제는 지나간다'); end $$;
call pg_temp.as_app('a7900000-0000-0000-0000-000000000001', '/rpc/account_delete');
do $$ begin perform public.access_gate(); end $$;
-- 로그인 안 한 요청(홈페이지 사전 등록)은 막지 않는다
select set_config('request.jwt.claim.sub', '', false);
select set_config('request.jwt.claims', '{"role":"anon"}', false);
select set_config('request.path', '/rpc/waitlist_register', false);
do $$ begin perform public.access_gate(); perform pg_temp.ok(true, '로그인 안 한 요청은 막지 않는다'); end $$;

-- 코드 넣기
call pg_temp.as_app('a7900000-0000-0000-0000-000000000001', '/rpc/access_status');
do $$
declare v jsonb; c text := (select code from beta_codes order by code limit 1);
begin
  v := public.access_status();
  perform pg_temp.ok(v ->> 'mode' = 'CLOSED_BETA' and not (v ->> 'granted')::boolean and not (v ->> 'can_issue')::boolean,
    format('권한 없음 상태(%s)', v));
  perform pg_temp.ok(public.access_redeem('nope-nope') ->> 'error' = 'not_found', '없는 코드');
  v := public.access_redeem(lower(replace(c, '-', ' ')));
  perform pg_temp.ok((v ->> 'ok')::boolean, '코드는 대소문자 · 띄어쓰기 · - 를 가리지 않는다');
  perform pg_temp.ok((public.access_status() ->> 'granted')::boolean and (public.access_status() ->> 'can_issue')::boolean,
    '코드로 들어오면 권한 · 내 코드 만들기');
  perform public.access_gate();
  perform pg_temp.ok(true, '권한이 생기면 앱 요청이 지나간다');
end $$;
call pg_temp.as_app('a7900000-0000-0000-0000-000000000002', '/rpc/access_redeem');
do $$
declare c text := (select code from beta_codes order by code limit 1);
begin
  perform pg_temp.ok(public.access_redeem(c) ->> 'error' = 'used_up', '1인용 코드는 한 번만');
  perform pg_temp.ok((public.access_redeem('QX7TESTCODE9') ->> 'ok')::boolean, '정한 글자 공용 코드');
end $$;

-- 하루 N개 만들기
call pg_temp.as_app('a7900000-0000-0000-0000-000000000001', '/rpc/access_code_issue');
update public.economy_settings set value = '2' where key = 'access_user_daily_codes';
do $$
declare v1 jsonb; v2 jsonb; v3 jsonb;
begin
  v1 := public.access_code_issue();
  v2 := public.access_code_issue();
  v3 := public.access_code_issue();
  perform pg_temp.ok(v1 ->> 'code' ~ '^[A-Z0-9]{4}-[A-Z0-9]{4}$' and v2 ->> 'code' <> v1 ->> 'code'
                     and v3 ->> 'error' = 'daily_limit',
    format('하루 2개까지(%s · %s · %s)', v1, v2, v3));
  insert into fix (k, v) values ('beta_user_code', v1 ->> 'code'), ('beta_user_code2', v2 ->> 'code');
  perform pg_temp.ok((select count(*) = 2 and bool_and(status = 'OPEN') from public.my_access_codes()), '내가 만든 코드 — 아직 안 씀');
  perform pg_temp.ok(public.access_redeem(v1 ->> 'code') ->> 'ok' = 'true', '(이미 권한이 있으면 코드를 쓰지 않는다)');
end $$;
call pg_temp.as_app('a7900000-0000-0000-0000-000000000003', '/rpc/access_redeem');
do $$ begin
  perform pg_temp.ok((public.access_redeem(pg_temp.fx('beta_user_code')) ->> 'ok')::boolean, '친구가 내 코드로 들어온다');
end $$;
call pg_temp.as_app('a7900000-0000-0000-0000-000000000001', '/rpc/my_access_codes');
do $$ begin
  perform pg_temp.ok((select count(*) filter (where status = 'USED' and used_at is not null) = 1 from public.my_access_codes()),
    '내 코드가 쓰였는지 보인다(누가 썼는지는 안 보인다)');
end $$;

-- 운영자 확인 · 차단
call pg_temp.login(null);
select set_config('request.jwt.claims', '', false);
do $$
declare v jsonb;
begin
  perform pg_temp.ok((select used_count = 1 and status = 'USED' and creator_email = 'beta1@test'
                        from public.admin_access_codes('USER') where code = pg_temp.fx('beta_user_code')),
    '운영자 — 사용자 코드 목록(만든 사람 · 사용 수 · 상태)');
  perform pg_temp.ok((select email = 'beta3@test' from public.admin_access_code_uses(pg_temp.fx('beta_user_code'))),
    '운영자 — 코드를 누가 언제 썼나');
  perform pg_temp.ok((select source = 'CODE' and code_creator is null and codes_issued = 2 and codes_used = 1
                        from public.admin_access_users() where email = 'beta1@test')
                     and (select code_creator = 'beta1@test' from public.admin_access_users() where email = 'beta3@test'),
    '운영자 — 권한 명단(들어온 길 · 만든 코드 · 쓰인 수)');
  v := public.admin_access_code_revoke((select code from beta_codes order by code limit 1), '유출', true);
  perform pg_temp.ok((v ->> 'users_revoked')::int = 1 and (v ->> 'codes_revoked')::int = 1,
    format('코드 차단 — 그 코드로 들어온 사람과 그 사람의 안 쓴 코드도(%s)', v));
end $$;
call pg_temp.as_app('a7900000-0000-0000-0000-000000000001', '/rpc/economy_bootstrap');
call pg_temp.must_fail($q$ select public.access_gate() $q$, '차단된 사람은 다시 막힌다');
do $$ begin
  perform pg_temp.ok(public.access_redeem('QX7TESTCODE9') ->> 'error' = 'blocked', '차단된 계정은 코드로 되살리지 못한다');
end $$;
call pg_temp.as_app('a7900000-0000-0000-0000-000000000002', '/rpc/access_redeem');
do $$ begin
  perform pg_temp.ok(public.access_redeem(pg_temp.fx('beta_user_code2')) ->> 'ok' = 'true', '(이미 권한)');
end $$;
call pg_temp.as_app('a7900000-0000-0000-0000-000000000004', '/rpc/access_redeem');
do $$ begin
  perform pg_temp.ok(public.access_redeem(pg_temp.fx('beta_user_code2')) ->> 'error' = 'revoked', '차단된 코드는 쓰지 못한다');
end $$;

-- 틀린 코드 맞혀 보기 막기
do $$
declare i int; v jsonb;
begin
  for i in 1 .. 12 loop v := public.access_redeem('WRONG' || i); end loop;
  perform pg_temp.ok(v ->> 'error' = 'too_many', '틀린 코드는 1시간 10번까지');
end $$;
delete from economy.access_attempts;

-- 공개 베타 — 고른 사전 예약자는 코드 없이
call pg_temp.login(null);
select set_config('request.jwt.claims', '', false);
select public.admin_access_mode_set('OPEN_BETA');
do $$
declare v_n int := public.admin_open_beta_invite(null, array['EARLY@test', 'nobody@test']);
begin
  perform pg_temp.ok(v_n = 1 and exists (select 1 from public.admin_open_beta_list() where email = 'early@test' and not joined),
    format('공개 베타 — 사전 예약자 중 고른다(예약하지 않은 이메일은 빠진다) — %s명, %s', v_n,
           (select jsonb_agg(to_jsonb(x)) from public.admin_open_beta_list() x)));
  perform pg_temp.ok(public.admin_open_beta_invite(1) = 1, '또는 먼저 등록한 순서로 N명');
end $$;
call pg_temp.as_app('a7900000-0000-0000-0000-000000000004', '/rpc/access_status');
do $$ begin
  perform pg_temp.ok((public.access_status() ->> 'granted')::boolean and public.access_status() ->> 'source' = 'WAITLIST'
                     and not (public.access_status() ->> 'can_issue')::boolean,
    '고른 사전 예약 이메일로 로그인하면 바로 권한(코드 만들기는 코드로 들어온 사람 · 운영자 몫)');
end $$;

-- 운영자 함수는 앱 사용자가 부르지 못한다
set role authenticated;
call pg_temp.as_app('a7900000-0000-0000-0000-000000000003', '/rpc/admin_access_codes');
call pg_temp.must_fail($q$ select * from public.admin_access_codes() $q$, '운영자 함수는 운영자만');
call pg_temp.must_fail($q$ select public.admin_access_mode_set('OPEN') $q$, '문 바꾸기도 운영자만');
call pg_temp.must_fail($q$ select * from economy.access_codes $q$, '코드 표는 앱이 읽지 못한다');
reset role;

-- 문을 다시 연다
call pg_temp.login(null);
select set_config('request.jwt.claims', '', false);
select set_config('request.path', '', false);
select public.admin_access_mode_set('OPEN');

-- ════════════════════════════════════════════════════════════════════
--  0080 기존 계정도 코드를 넣어야 들어온다 (2026-10-28)
-- ════════════════════════════════════════════════════════════════════
\echo '── 기존 계정도 코드(0080) ─────────────────'
reset role;
call pg_temp.login(null);
select set_config('request.jwt.claims', '', false);
insert into auth.users (id, email) values
  ('a8000000-0000-0000-0000-000000000001', 'staff@test'),
  ('a8000000-0000-0000-0000-000000000002', 'boss@test');
insert into economy.access_grants (user_id, source) values
  ('a8000000-0000-0000-0000-000000000001', 'LEGACY'), ('a8000000-0000-0000-0000-000000000002', 'LEGACY');
insert into public.app_admins (user_id) values ('a8000000-0000-0000-0000-000000000002') on conflict do nothing;
select public.admin_access_mode_set('CLOSED_BETA');
create temp table staff_codes as select * from public.admin_access_codes_create(2);

call pg_temp.as_app('a8000000-0000-0000-0000-000000000001', '/rpc/economy_bootstrap');
call pg_temp.must_fail($q$ select public.access_gate() $q$, '배포 때 있던 계정(LEGACY)도 코드를 넣기 전에는 막힌다');
call pg_temp.as_app('a8000000-0000-0000-0000-000000000002', '/rpc/economy_bootstrap');
call pg_temp.must_fail($q$ select public.access_gate() $q$, '운영자 계정도 앱에서는 코드를 넣어야 한다');
call pg_temp.as_app('a8000000-0000-0000-0000-000000000001', '/rpc/access_redeem');
do $$
declare v jsonb;
begin
  v := public.access_status();
  perform pg_temp.ok(not (v ->> 'granted')::boolean and not (v ->> 'can_issue')::boolean, format('LEGACY 는 권한이 아니다(%s)', v));
  v := public.access_redeem((select code from staff_codes order by code limit 1));
  perform pg_temp.ok((v ->> 'ok')::boolean and not (v ->> 'already')::boolean, '코드를 넣으면 들어온다');
  perform pg_temp.ok((select source = 'CODE' and code is not null from economy.access_grants
                       where user_id = 'a8000000-0000-0000-0000-000000000001'),
    '같은 줄이 CODE 권한으로 바뀐다(기록은 지우지 않는다)');
  perform pg_temp.ok((public.access_status() ->> 'can_issue')::boolean, '코드로 들어오면 코드 만들기');
  perform public.access_gate();
end $$;
call pg_temp.login(null);
select set_config('request.jwt.claims', '', false);
select set_config('request.path', '', false);
do $$ begin
  perform pg_temp.ok((select value = '["CODE", "ADMIN"]'::jsonb from public.economy_settings where key = 'access_issue_sources'),
    '코드 만들기는 코드 · 운영자가 준 권한만(LEGACY 빼기)');
end $$;
select public.admin_access_mode_set('OPEN');
delete from public.app_admins where user_id = 'a8000000-0000-0000-0000-000000000002';

-- ════════════════════════════════════════════════════════════════════
--  0082 대기 명단 등록 단단하게 (2026-11-02)
-- ════════════════════════════════════════════════════════════════════
\echo '── 대기 명단 검사 · 같은 곳 횟수(0082) ─────────────'
do $$
declare v jsonb;
begin
  perform pg_temp.ok(economy.waitlist_email_ok('runner.kim+1@gmail.com') and economy.waitlist_email_ok('a_b@mail.co.kr'),
    '보통 이메일은 받는다');
  perform pg_temp.ok(not economy.waitlist_email_ok('<script>alert(1)</script>@evil.com')
    and not economy.waitlist_email_ok('"onmouseover="alert(1)"@evil.com')
    and not economy.waitlist_email_ok('javascript:alert(1)@evil.com'), 'XSS 흉내는 받지 않는다');
  perform pg_temp.ok(not economy.waitlist_email_ok('baseline_test_001@example.com')
    and not economy.waitlist_email_ok('a@b.test') and not economy.waitlist_email_ok('a@localhost'), '시험용 도메인은 받지 않는다');
  perform pg_temp.ok(not economy.waitlist_email_ok('a..b@gmail.com') and not economy.waitlist_email_ok('.a@gmail.com')
    and not economy.waitlist_email_ok('a.@gmail.com') and not economy.waitlist_email_ok('a@gmail'), '모양이 틀린 주소는 받지 않는다');
  v := public.waitlist_register('<svg/onload=alert(1)>@evil.com', true);
  perform pg_temp.ok(not (v ->> 'ok')::boolean and v ->> 'message' = 'invalid waitlist registration', format('틀린 주소는 ok:false(%s)', v));
  perform pg_temp.ok(not exists (select 1 from public.waitlist_entries where email like '%evil.com'), '틀린 주소는 남지 않는다');
  perform pg_temp.ok((select value = 'true'::jsonb from public.economy_settings where key = 'waitlist_cleanup_20261102'),
    '2026-11-02 정리는 한 번만(표시)');
end $$;
select set_config('request.headers', '{"x-forwarded-for": "203.0.113.9, 10.0.0.1"}', false);
do $$
declare v jsonb; i int;
begin
  for i in 1..6 loop
    v := public.waitlist_register(format('limit%s@gmail.com', i), true);
    perform pg_temp.ok((v ->> 'ok')::boolean, format('같은 곳 %s번째는 된다', i));
  end loop;
  v := public.waitlist_register('limit7@gmail.com', true);
  perform pg_temp.ok(not (v ->> 'ok')::boolean and v ->> 'message' = 'too many waitlist attempts', format('10분 7번째는 막는다(%s)', v));
  perform pg_temp.ok(not exists (select 1 from public.waitlist_entries where email = 'limit7@gmail.com'), '막힌 등록은 남지 않는다');
  perform pg_temp.ok(not exists (select 1 from economy.waitlist_attempts where ip_hash like '%203.0.113.9%'), 'IP 원문은 남기지 않는다');
end $$;
select set_config('request.headers', '{"x-forwarded-for": "198.51.100.7"}', false);
do $$ begin
  perform pg_temp.ok((public.waitlist_register('limit8@gmail.com', true) ->> 'ok')::boolean, '다른 곳은 따로 센다');
end $$;
select set_config('request.headers', '', false);
delete from public.waitlist_entries where email like 'limit%@gmail.com';
delete from economy.waitlist_attempts;

-- ════════════════════════════════════════════════════════════════════
--  0083 대기 명단 사람 확인(워커) (2026-11-02)
-- ════════════════════════════════════════════════════════════════════
\echo '── 대기 명단 사람 확인(0083) ─────────────'
select set_config('request.jwt.claims', '', false);
call pg_temp.login('a8000000-0000-0000-0000-000000000001');
call pg_temp.must_fail($q$ select public.attester_waitlist_register('w1@gmail.com', true, '', '', '198.51.100.1') $q$,
  '어테스터가 아니면 워커용 등록을 부르지 못한다');
call pg_temp.login(null);
set role stepup_attester;
select set_config('request.jwt.claims', '{"role":"stepup_attester"}', false);
do $$
declare v jsonb; i int;
begin
  v := public.attester_waitlist_register('Worker.Ok@Gmail.com', true, '', '', '198.51.100.1');
  perform pg_temp.ok((v ->> 'ok')::boolean and length(v ->> 'receipt') = 64, format('워커가 확인한 등록은 들어간다(%s)', v));
  v := public.attester_waitlist_register('<b>@evil.com', true, '', '', '198.51.100.1');
  perform pg_temp.ok(v ->> 'message' = 'invalid waitlist registration', '워커로 와도 이메일 규칙은 같다');
  for i in 1..4 loop perform public.attester_waitlist_register(format('w%s@gmail.com', i), true, '', '', '198.51.100.1'); end loop;
  v := public.attester_waitlist_register('w9@gmail.com', true, '', '', '198.51.100.1');
  perform pg_temp.ok(v ->> 'message' = 'too many waitlist attempts', format('워커가 넘긴 IP 로 같은 곳을 센다(%s)', v));
end $$;
reset role;
select set_config('request.jwt.claims', '', false);
update public.economy_settings set value = 'true'::jsonb where key = 'waitlist_require_turnstile';
do $$ begin
  perform pg_temp.ok(public.waitlist_register('direct@gmail.com', true) ->> 'message' = 'verification required',
    '사람 확인을 켜면 공개 등록은 받지 않는다');
end $$;
update public.economy_settings set value = 'false'::jsonb where key = 'waitlist_require_turnstile';
delete from public.waitlist_entries where email in ('worker.ok@gmail.com', 'w1@gmail.com', 'w2@gmail.com', 'w3@gmail.com', 'w4@gmail.com');
delete from economy.waitlist_attempts;

-- 0084 — 프로필 이름을 서버에도(크루장 · 명단이 따라온다)
set role authenticated;
call pg_temp.login('f3f3f3f3-f3f3-f3f3-f3f3-f3f3f3f3f3f3');
do $$ begin
  perform pg_temp.ok(public.profile_name_set('  락페이스클라이밍  ') = '락페이스클라이밍', '앞뒤 공백을 뗀다');
  perform pg_temp.ok(public.profile_name_set(repeat('가', 30)) = repeat('가', 16), '16자로 자른다');
  perform pg_temp.ok(public.profile_name_set(E'\t \n') = '러너', '비면 러너');
  perform public.profile_name_set(E'새\n이름');
end $$;
reset role;
do $$ begin
  perform pg_temp.ok((select display_name from public.profiles where id = 'f3f3f3f3-f3f3-f3f3-f3f3-f3f3f3f3f3f3') = '새이름',
    '제어 문자를 빼고 프로필에 남는다');
end $$;
set role anon;
call pg_temp.must_fail($q$ select public.profile_name_set('x') $q$, '로그인 없이는 이름을 못 바꾼다');
reset role;

-- 0085 — 친구 초대 코드 멈춤: 꺼져 있으면 새 입력을 받지 않는다
update public.economy_settings set value = 'false'::jsonb where key = 'invite_enabled';
set role authenticated;
call pg_temp.login('1a1a1a1a-0000-0000-0000-000000000003');
call pg_temp.must_fail(format($q$ select public.invite_redeem('%s') $q$, pg_temp.fx('invite_code')), '친구 초대가 꺼져 있으면 코드를 받지 않는다');
reset role;

-- 0086 — 크루 가입 알림: 신청한 사람에게 결과 푸시 · 크루장 푸시는 신청 목록으로
reset role;
insert into auth.users (id, email, raw_user_meta_data) values
  ('86000000-0000-0000-0000-000000000001', 'leader86@test', '{"full_name":"크루장"}'),
  ('86000000-0000-0000-0000-000000000002', 'yes86@test', '{"full_name":"승인"}'),
  ('86000000-0000-0000-0000-000000000003', 'no86@test', '{"full_name":"미승인"}'),
  ('86000000-0000-0000-0000-000000000004', 'nophone86@test', '{"full_name":"폰없음"}');
insert into public.push_tokens (token, user_id) values
  ('leader86-token-000000000000000000', '86000000-0000-0000-0000-000000000001'),
  ('yes86-token-00000000000000000000000', '86000000-0000-0000-0000-000000000002'),
  ('no86-token-000000000000000000000000', '86000000-0000-0000-0000-000000000003');
delete from public.push_outbox;
set role authenticated;
call pg_temp.login('86000000-0000-0000-0000-000000000001');
do $$ begin
  insert into fix (k, v) values ('c86',
    public.crew_create_card('알림런', '', '', null, null, '', null, null, 0, null, null, '{}', 5)::text);
end $$;
call pg_temp.login('86000000-0000-0000-0000-000000000002');
do $$ begin insert into fix (k, v) values ('c86_yes', public.crew_apply(pg_temp.fx('c86')::uuid, '{}', '', null)->>'application_id'); end $$;
call pg_temp.login('86000000-0000-0000-0000-000000000003');
do $$ begin insert into fix (k, v) values ('c86_no', public.crew_apply(pg_temp.fx('c86')::uuid, '{}', '', null)->>'application_id'); end $$;
call pg_temp.login('86000000-0000-0000-0000-000000000004');
do $$ begin insert into fix (k, v) values ('c86_nophone', public.crew_apply(pg_temp.fx('c86')::uuid, '{}', '', null)->>'application_id'); end $$;
call pg_temp.login('86000000-0000-0000-0000-000000000001');
do $$ begin
  perform public.crew_application_decide(pg_temp.fx('c86_yes')::bigint, true);
  perform public.crew_application_decide(pg_temp.fx('c86_no')::bigint, false);
  perform public.crew_application_decide(pg_temp.fx('c86_nophone')::bigint, true);
end $$;
reset role;
do $$ begin
  perform pg_temp.ok(
    (select count(*) = 3 and bool_and(kind = 'CREW_REQUEST' and link = 'crew/' || pg_temp.fx('c86') || '/requests')
       from public.push_outbox where user_id = '86000000-0000-0000-0000-000000000001'),
    '크루장의 가입 신청 푸시는 그 크루의 신청 목록을 연다');
  perform pg_temp.ok(
    (select count(*) = 1 and bool_and(kind = 'CREW_DECIDED' and args->>'crew' = '알림런' and args->>'approved' = '1'
                                      and link = 'crew/' || pg_temp.fx('c86'))
       from public.push_outbox where user_id = '86000000-0000-0000-0000-000000000002'),
    '승인되면 신청한 사람에게 결과 푸시(승인)가 간다');
  perform pg_temp.ok(
    (select count(*) = 1 and bool_and(kind = 'CREW_DECIDED' and args->>'approved' = '0')
       from public.push_outbox where user_id = '86000000-0000-0000-0000-000000000003'),
    '미승인되어도 신청한 사람에게 결과 푸시(미승인)가 간다');
  perform pg_temp.ok(
    not exists (select 1 from public.push_outbox where user_id = '86000000-0000-0000-0000-000000000004'),
    '받을 폰이 없으면 결과 푸시를 적지 않는다');
  perform pg_temp.ok(
    exists (select 1 from public.crew_members where crew_id = pg_temp.fx('c86')::uuid
                                              and user_id = '86000000-0000-0000-0000-000000000004'),
    '푸시와 상관없이 승인은 그대로 된다');
end $$;


-- 0087 — 크루 러닝 출발: 15초 넘게 묻지 않은 준비 인원은 빼고 · 대기실 열림 푸시는 크루마다 30분에 한 번
reset role;
insert into auth.users (id, email, raw_user_meta_data) values
  ('87000000-0000-0000-0000-000000000001', 'a87@test', '{"full_name":"진행자"}'),
  ('87000000-0000-0000-0000-000000000002', 'b87@test', '{"full_name":"있음"}'),
  ('87000000-0000-0000-0000-000000000003', 'c87@test', '{"full_name":"화면꺼짐"}'),
  ('87000000-0000-0000-0000-000000000004', 'd87@test', '{"full_name":"있음둘"}'),
  ('87000000-0000-0000-0000-000000000005', 'e87@test', '{"full_name":"다섯"}'),
  ('87000000-0000-0000-0000-000000000006', 'f87@test', '{"full_name":"여섯"}');
insert into public.crews (id, owner_id, name)
values ('87000000-0000-0000-0000-0000000000cc', '87000000-0000-0000-0000-000000000001', '자리 크루');
insert into public.crew_members (crew_id, user_id, role)
select '87000000-0000-0000-0000-0000000000cc', u::uuid, 'MEMBER'
  from unnest(array['87000000-0000-0000-0000-000000000001', '87000000-0000-0000-0000-000000000002',
                    '87000000-0000-0000-0000-000000000003', '87000000-0000-0000-0000-000000000004',
                    '87000000-0000-0000-0000-000000000005', '87000000-0000-0000-0000-000000000006']) u
on conflict do nothing;
insert into public.push_tokens (token, user_id) values
  ('b87-token-0000000000000000000000000', '87000000-0000-0000-0000-000000000002'),
  ('c87-token-0000000000000000000000000', '87000000-0000-0000-0000-000000000003');
delete from public.push_outbox;
set role authenticated;
call pg_temp.login('87000000-0000-0000-0000-000000000001');
do $$ begin
  insert into fix (k, v) values ('p87', public.party_open('87000000-0000-0000-0000-0000000000cc', null)::text);
  perform public.party_ready(pg_temp.fx('p87')::bigint, true);
end $$;
call pg_temp.login('87000000-0000-0000-0000-000000000002');
do $$ begin perform public.party_open('87000000-0000-0000-0000-0000000000cc', null);
  perform public.party_ready(pg_temp.fx('p87')::bigint, true); end $$;
call pg_temp.login('87000000-0000-0000-0000-000000000003');
do $$ begin perform public.party_open('87000000-0000-0000-0000-0000000000cc', null);
  perform public.party_ready(pg_temp.fx('p87')::bigint, true); end $$;
call pg_temp.login('87000000-0000-0000-0000-000000000004');
do $$ begin perform public.party_open('87000000-0000-0000-0000-0000000000cc', null);
  perform public.party_ready(pg_temp.fx('p87')::bigint, true); end $$;
reset role;
do $$ begin
  perform pg_temp.ok(
    (select count(*) = 1 and bool_and(kind = 'PARTY_OPEN' and args->>'crew' = '자리 크루'
                                      and link = 'room/87000000-0000-0000-0000-0000000000cc/' || pg_temp.fx('p87'))
       from public.push_outbox where user_id = '87000000-0000-0000-0000-000000000002'),
    '크루 러닝 대기실이 열리면 크루원에게 푸시 — 누르면 그 대기실(room/<크루>/<방>)');
end $$;
-- 셋째는 화면이 꺼져 20초째 대기실에 묻지 않았다
update public.party_members set last_seen = now() - interval '20 seconds'
 where party_id = pg_temp.fx('p87')::bigint and user_id = '87000000-0000-0000-0000-000000000003';
-- 진행자 자신의 last_seen 이 오래돼도 누른 사람은 출발한다
update public.party_members set last_seen = now() - interval '1 minute'
 where party_id = pg_temp.fx('p87')::bigint and user_id = '87000000-0000-0000-0000-000000000001';
set role authenticated;
call pg_temp.login('87000000-0000-0000-0000-000000000001');
do $$ begin perform public.party_start(pg_temp.fx('p87')::bigint); end $$;
reset role;
do $$
declare v_day date := economy.game_day(now());
begin
  perform pg_temp.ok(
    (select array_agg(c.user_id::text order by c.user_id) from economy.crew_runs c where c.party_id = pg_temp.fx('p87')::bigint)
    = array['87000000-0000-0000-0000-000000000001', '87000000-0000-0000-0000-000000000002', '87000000-0000-0000-0000-000000000004'],
    '15초 넘게 묻지 않은 준비 인원은 출발 명단에 없다 — 진행자 · 자리에 있던 둘만 출발');
  perform pg_temp.ok(
    not exists (select 1 from economy.crew_runs c where c.user_id = '87000000-0000-0000-0000-000000000003' and c.day = v_day)
    and not exists (select 1 from public.party_members m where m.party_id = pg_temp.fx('p87')::bigint
                                                         and m.user_id = '87000000-0000-0000-0000-000000000003')
    and not exists (select 1 from public.party_runs r where r.party_id = pg_temp.fx('p87')::bigint
                                                      and r.user_id = '87000000-0000-0000-0000-000000000003'),
    '빠진 사람은 크루 러닝 줄 · 출발 명단이 없다 — 오늘을 그대로 쓴다');
  perform pg_temp.ok(
    (select d.contributors = 3 from economy.crew_day_pools d
      where d.crew_id = '87000000-0000-0000-0000-0000000000cc' and d.day = v_day),
    '공용 체력 기여도 출발한 셋만');
end $$;

-- 빠진 사람은 오늘 다른 방에서 준비할 수 있다. 남은 사람이 자리에 없으면 "2명 이상"을 채우지 못한다
set role authenticated;
call pg_temp.login('87000000-0000-0000-0000-000000000003');
do $$ begin
  insert into fix (k, v) values ('p87b', public.party_open('87000000-0000-0000-0000-0000000000cc', null)::text);
  perform public.party_ready(pg_temp.fx('p87b')::bigint, true);
end $$;
call pg_temp.login('87000000-0000-0000-0000-000000000005');
do $$ begin perform public.party_open('87000000-0000-0000-0000-0000000000cc', null);
  perform public.party_ready(pg_temp.fx('p87b')::bigint, true); end $$;
reset role;
do $$ begin
  perform pg_temp.ok(pg_temp.fx('p87b')::bigint <> pg_temp.fx('p87')::bigint
                     and (select count(*) = 2 from public.party_members m where m.party_id = pg_temp.fx('p87b')::bigint and m.ready),
    '출발 명단에서 빠진 사람은 오늘 새 대기실에서 다시 준비한다');
  perform pg_temp.ok(
    (select count(*) = 1 from public.push_outbox where user_id = '87000000-0000-0000-0000-000000000002' and kind = 'PARTY_OPEN'),
    '같은 크루의 대기실이 30분 안에 또 열려도 푸시는 다시 가지 않는다');
end $$;
update public.party_members set last_seen = now() - interval '20 seconds'
 where party_id = pg_temp.fx('p87b')::bigint and user_id = '87000000-0000-0000-0000-000000000005';
set role authenticated;
call pg_temp.login('87000000-0000-0000-0000-000000000003');
call pg_temp.must_fail($q$ select public.party_start(pg_temp.fx('p87b')::bigint) $q$,
  '자리에 없는 준비 인원은 "2명 이상"에 들지 않는다');
reset role;
do $$ begin
  perform pg_temp.ok(
    (select status = 'LOBBY' from public.parties where id = pg_temp.fx('p87b')::bigint)
    and not exists (select 1 from economy.crew_runs c where c.party_id = pg_temp.fx('p87b')::bigint),
    '출발하지 못한 방은 대기실 그대로 · 누구의 오늘도 쓰지 않는다');
end $$;
-- 30분이 지나면 다음 대기실은 다시 알린다
update economy.crew_party_push set sent_at = now() - interval '31 minutes'
 where crew_id = '87000000-0000-0000-0000-0000000000cc';
insert into public.parties (crew_id, host_id) values ('87000000-0000-0000-0000-0000000000cc', '87000000-0000-0000-0000-000000000006');
do $$ begin
  perform pg_temp.ok(
    (select count(*) = 2 from public.push_outbox where user_id = '87000000-0000-0000-0000-000000000002' and kind = 'PARTY_OPEN'),
    '30분이 지나면 크루 러닝 대기실 열림 푸시가 다시 간다');
end $$;


-- 0088 — 푸시를 누르면 그 글 · 번개로: 댓글 · 답글은 post/<글>(번개 글이면 flash/<글>), 크루 번개는 flash/<글>
reset role;
delete from public.push_outbox;
do $$
declare v_free bigint; v_flash bigint; v_c bigint;
begin
  -- 86..02(c86 크루원)가 크루 번개를 올린다 → 크루장 86..01 에게(폰 없는 86..04 는 빼고)
  insert into public.posts (author_id, crew_id, category, title, body)
  values ('86000000-0000-0000-0000-000000000002', pg_temp.fx('c86')::uuid, 'FLASH', '푸시 번개', '')
  returning id into v_flash;
  perform pg_temp.ok(
    (select count(*) = 1 and bool_and(kind = 'CREW_FLASH' and link = 'flash/' || v_flash::text)
       from public.push_outbox where user_id = '86000000-0000-0000-0000-000000000001'),
    '크루 번개 푸시는 그 번개를 연다(0088)');

  -- 86..02 가 86..01 의 글에 댓글 → post/<글>, 86..01 이 답글 → 86..02 에게 post/<글>
  delete from public.push_outbox;
  insert into public.posts (author_id, category, title, body)
  values ('86000000-0000-0000-0000-000000000001', 'FREE', '푸시 글', '') returning id into v_free;
  insert into public.comments (post_id, author_id, body)
  values (v_free, '86000000-0000-0000-0000-000000000002', '좋아요') returning id into v_c;
  insert into public.comments (post_id, parent_id, author_id, body)
  values (v_free, v_c, '86000000-0000-0000-0000-000000000001', '고마워요');
  perform pg_temp.ok(
    (select count(*) = 1 and bool_and(kind = 'COMMENT' and link = 'post/' || v_free::text)
       from public.push_outbox where user_id = '86000000-0000-0000-0000-000000000001'),
    '댓글 푸시는 그 글을 연다(0088)');
  perform pg_temp.ok(
    (select count(*) = 1 and bool_and(kind = 'REPLY' and link = 'post/' || v_free::text)
       from public.push_outbox where user_id = '86000000-0000-0000-0000-000000000002'),
    '답글 푸시도 그 글을 연다(0088)');

  -- 번개 글에 달린 댓글은 번개 상세로
  delete from public.push_outbox;
  insert into public.comments (post_id, author_id, body)
  values (v_flash, '86000000-0000-0000-0000-000000000001', '저도 갈게요');
  perform pg_temp.ok(
    (select count(*) = 1 and bool_and(kind = 'COMMENT' and link = 'flash/' || v_flash::text)
       from public.push_outbox where user_id = '86000000-0000-0000-0000-000000000002'),
    '번개 글의 댓글 푸시는 그 번개를 연다(0088)');
end $$;

-- ════════════════════════════════════════════════════════════════════
--  0089 러닝은 출발 때 신은 신발로 · 판정 까닭을 돌려준다 (2026-11-04)
-- ════════════════════════════════════════════════════════════════════
\echo ''
\echo '── 출발 신발 · 판정 까닭(0089) ─────────────────────────────'
reset role;
call pg_temp.login(null);
select set_config('request.jwt.claims', '', false);
do $$ begin
  perform pg_temp.ok((select count(*) = 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                       where n.nspname = 'public' and p.proname = 'record_session'),
    'record_session 은 하나뿐이다 — 예전 9칸 함수가 남아 호출이 모호해지지 않는다(0089)');
  perform pg_temp.ok(has_function_privilege('authenticated',
      'public.record_session(timestamptz, timestamptz, int, int, text, int, int, text, boolean, bigint)', 'execute')
    and not has_function_privilege('anon',
      'public.record_session(timestamptz, timestamptz, int, int, text, int, int, text, boolean, bigint)', 'execute'),
    '새 record_session 도 로그인한 사람만 부른다(0089)');
end $$;
insert into auth.users (id, email, raw_user_meta_data) values
  ('89000000-0000-0000-0000-000000000001', 'shoe89@test', '{"full_name":"출발신발"}'),
  ('89000000-0000-0000-0000-000000000002', 'other89@test', '{"full_name":"남의신발"}');
-- 피니시 세 번(지수 1,000 넘게)이 하루에 몰려도 새 계정 절반 상한(300)에 닿지 않게 — 0116 부터 상한에 걸린 몫은 신발이 닳지 않는다
update public.profiles set created_at = now() - interval '30 days'
 where id in ('89000000-0000-0000-0000-000000000001', '89000000-0000-0000-0000-000000000002');
insert into fix (k, v) select 'a89', economy.draw_create('89000000-0000-0000-0000-000000000001', 'PAID_DRAW', 'FINISH')::text;
insert into fix (k, v) select 'b89', economy.draw_create('89000000-0000-0000-0000-000000000001', 'PAID_DRAW', 'FINISH')::text;
insert into fix (k, v) select 'x89', economy.draw_create('89000000-0000-0000-0000-000000000002', 'PAID_DRAW', 'FINISH')::text;
set role authenticated;
call pg_temp.login('89000000-0000-0000-0000-000000000001');
do $$
declare
  v_a bigint := pg_temp.fx('a89')::bigint;
  v_b bigint := pg_temp.fx('b89')::bigint;
  v_x bigint := pg_temp.fx('x89')::bigint;
  v_a0 int; v_b0 int;
  r record;
  r2 record;
  v_start timestamptz := now() - interval '20 hours';
begin
  perform public.sneaker_equip(v_a);
  select durability_now into v_a0 from public.my_sneakers() where id = v_a;
  select durability_now into v_b0 from public.my_sneakers() where id = v_b;

  -- B 를 신고 달렸고 올리기 전에 A 로 바꿨다 — B 가 닳는다(10분 = 50)
  select * into r from public.record_session(v_start, v_start + interval '601 seconds', 900, 601,
    pg_temp.track(v_start, 600, 0.00001), 0, 1, '', false, v_b);
  perform pg_temp.ok(r.verdict <> 'VOID'
                     and (select durability_now from public.my_sneakers() where id = v_b) = v_b0 - 50
                     and (select durability_now from public.my_sneakers() where id = v_a) = v_a0,
    '출발 때 신은 신발(p_sneaker)로 닳는다 — 올릴 때 신은 신발은 그대로(0089)');
  perform pg_temp.ok((select sneaker_id from public.walk_sessions where user_id = auth.uid() and started_at = v_start) = v_b,
    '러닝 기록에도 출발 때 신은 신발이 적힌다(0089)');

  -- 남의 신발 번호면 예전처럼 지금 신은 신발(A)
  v_start := now() - interval '17 hours';
  select * into r from public.record_session(v_start, v_start + interval '601 seconds', 900, 601,
    pg_temp.track(v_start, 600, 0.00002), 0, 1, '', false, v_x);
  perform pg_temp.ok(r.verdict <> 'VOID'
                     and (select durability_now from public.my_sneakers() where id = v_a) = v_a0 - 50
                     and (select sneaker_id from public.walk_sessions where user_id = auth.uid() and started_at = v_start) = v_a,
    '내 신발이 아닌 번호는 쓰지 않는다 — 지금 신은 신발로(0089)');

  -- 예전 앱(p_sneaker 없이 9칸) — 그대로 지금 신은 신발
  v_start := now() - interval '14 hours';
  select * into r from public.record_session(v_start, v_start + interval '601 seconds', 900, 601,
    pg_temp.track(v_start, 600, 0.00003), 0, 1, '', false);
  perform pg_temp.ok(r.verdict <> 'VOID'
                     and (select durability_now from public.my_sneakers() where id = v_a) = v_a0 - 100,
    '예전 앱의 호출(신발 번호 없이)도 받는다 — 지금 신은 신발로(0089)');
  perform pg_temp.ok(r.verdict_reason is not null, '판정 까닭 칸이 온다(까닭이 없으면 빈 글자)');

  -- 무효 러닝의 까닭을 돌려주고, 같은 러닝을 다시 올리면 같은 까닭을 돌려준다
  v_start := now() - interval '11 hours';
  select * into r from public.record_session(v_start, v_start + interval '601 seconds', 900, 601,
    pg_temp.track(v_start, 600, 0.00004), 0, 1, '', true, v_b);
  perform pg_temp.ok(r.verdict = 'VOID' and r.verdict_reason = '가짜 위치가 감지되었습니다'
                     and (select durability_now from public.my_sneakers() where id = v_b) = v_b0 - 50,
    '무효 러닝은 까닭을 돌려주고 출발 신발도 닳지 않는다(0089)');
  select * into r2 from public.record_session(v_start, v_start + interval '601 seconds', 900, 601,
    pg_temp.track(v_start, 600, 0.00004), 0, 1, '', true, v_b);
  perform pg_temp.ok(r2.session_id = r.session_id and r2.verdict_reason = r.verdict_reason,
    '다시 올린 러닝은 처음 까닭 그대로(0089)');
end $$;
reset role;

-- ── 11.11 워킹데이(0090) — 걸음 인증 제출 · 검토 · 합계 · 응모권 ──
insert into fix (k, v) select 'wd-key', economy.walkingday_reviewer_new('검사');
-- 대기 → 검토 흐름을 보려고 자동 승인(0099)은 끄고 시작한다. 자동 승인은 맨 끝에서 따로 본다
update public.economy_settings set value = 'false'::jsonb where key = 'walkingday_auto_approve';
update public.economy_settings set value = 'false'::jsonb where key = 'walkingday_today_only';
update public.economy_settings set value = '"2020-01-01T00:00:00+09:00"'::jsonb where key = 'walkingday_open_from';
-- 받는 기간 끝(운영 값 11/11 15:00)이 지나도 검사가 돌게 멀리 미룬다
update public.economy_settings set value = '"2099-01-01T00:00:00+09:00"'::jsonb where key = 'walkingday_open_until';
-- 전화번호 꼭 받기(0100)는 끄고 시작한다(옛 검사는 번호 없이 낸다). 전화번호는 맨 끝에서 따로 본다
update public.economy_settings set value = 'false'::jsonb where key = 'walkingday_require_phone';
-- 이벤트 중의 받는 문 검사 — 0127 이 닫은 문을 이 절에서만 다시 연다(절 끝에서 다시 닫는다)
grant execute on function public.walkingday_invite_link(text, text, text, boolean) to anon, authenticated;
grant execute on function public.walkingday_proof_submit(text, int, int, text, boolean, text, text) to anon, authenticated;
grant execute on function public.walkingday_sns_submit(text, text, text, boolean, text, text) to anon, authenticated;
set role anon;
do $$
declare
  v_img text := 'data:image/jpeg;base64,' || repeat('QUJD', 40);
  v_today int := ((now() at time zone 'Asia/Seoul')::date - date '1970-01-01')::int;
  r jsonb;
begin
  perform pg_temp.ok(public.walkingday_proof_submit('nobody@runnermail.com', 20764, 12000, v_img, true)->>'code' = 'not_registered',
    '사전 등록하지 않은 이메일은 받지 않는다');
  perform pg_temp.ok(public.walkingday_proof_submit('friend@runnermail.com', 20764, 12000, v_img, false)->>'code' = 'consent',
    '동의 없이는 받지 않는다');
  perform pg_temp.ok(public.walkingday_proof_submit('friend@runnermail.com', 20764, 12000, 'data:text/html;base64,PHNjcmlwdD4=' || repeat('A', 100), true)->>'code' = 'image',
    '그림이 아닌 글은 받지 않는다');
  perform pg_temp.ok(public.walkingday_proof_submit('friend@runnermail.com', 20769, 12000, v_img, true)->>'code' = 'day',
    '기간 밖 날짜는 받지 않는다');
  r := public.walkingday_proof_submit('friend@runnermail.com', 20764, 12000, v_img, true);
  if v_today >= 20764 then
    perform pg_temp.ok((r->>'ok')::boolean, '기간 안 날짜는 받는다');
  else
    perform pg_temp.ok(r->>'code' = 'day', '아직 오지 않은 날은 받지 않는다');
  end if;
  call pg_temp.must_fail('select * from economy.walkingday_proofs', '공개 역할은 제출 기록을 읽지 못한다');
  call pg_temp.must_fail('select public.walkingday_review_list(''wrong-key'')', '검토 키가 틀리면 목록을 못 본다');
end $$;
reset role;
-- 날짜 검사를 넘어 검토 · 응모권을 보려고 줄을 직접 넣는다(친구는 Referrer 의 추천으로 등록했다)
insert into economy.walkingday_proofs (entry_id, epoch_day, steps, image)
select id, 20768, 9000, 'data:image/jpeg;base64,' || repeat('QUJD', 40) from public.waitlist_entries where email = 'friend@runnermail.com'
on conflict (entry_id, epoch_day) do nothing;
set role anon;
do $$
declare
  v_key text := pg_temp.fx('wd-key');
  v_id bigint;
  v_before bigint;
  v_entries jsonb;
  v_friend jsonb;
  v_ref jsonb;
begin
  select (x->>'id')::bigint into v_id from jsonb_array_elements(public.walkingday_review_list(v_key)) x where (x->>'day')::int = 20768;
  perform pg_temp.ok(v_id is not null, '검토 목록에 제출이 보인다');
  v_before := (select total from public.walkingday_total());
  perform pg_temp.ok(v_before >= 9000, '제출한 걸음(대기)도 바로 공개 합계에 들어간다(0095)');
  perform pg_temp.ok((public.walkingday_review_set(v_key, v_id, 'approved', 11500)->>'ok')::boolean, '승인하며 걸음 수를 고친다');
  perform pg_temp.ok((select total from public.walkingday_total()) = v_before + 2500, '승인하며 고친 걸음 수가 공개 합계에 그대로 들어간다');
  perform public.walkingday_review_set(v_key, v_id, 'rejected');
  perform pg_temp.ok((select total from public.walkingday_total()) = v_before - 9000, '거절된 걸음은 공개 합계에서 빠진다(0095)');
  perform public.walkingday_review_set(v_key, v_id, 'approved', 11500);
  v_entries := public.walkingday_review_entries(v_key);
  select x into v_friend from jsonb_array_elements(v_entries) x where x->>'email' = 'friend@runnermail.com';
  select x into v_ref from jsonb_array_elements(v_entries) x where x->>'email' = 'referrer@runnermail.com';
  perform pg_temp.ok((v_friend->>'tickets')::int = 9, '11/11 달성 친구: 등록 1 + 인증 3 + 당일 3 + 초대받음 2');
  perform pg_temp.ok((v_ref->>'tickets')::int = 3 and (v_ref->>'friends')::int = 1, '초대한 사람: 등록 1 + 친구 1명 2');
  perform pg_temp.ok((public.walkingday_review_summary(v_key)->>'approved')::int >= 1, '검토 요약');
end $$;
reset role;
-- 5일 개근(0092): 나머지 네 날도 기준(0097 부터 1,111)걸음 이상 승인되면 응모권 합계 × 1.5(올림). 하루라도 모자라면 그대로
insert into economy.walkingday_proofs (entry_id, epoch_day, steps, status, reviewed_at, reviewed_by)
select w.id, d, case when d = 20767 then 1000 else 12000 end, 'approved', now(), '검사'
from public.waitlist_entries w cross join generate_series(20764, 20767) d
where w.email = 'friend@runnermail.com'
on conflict (entry_id, epoch_day) do update
  set steps = excluded.steps, status = 'approved', reviewed_at = now(), reviewed_by = '검사';
set role anon;
do $$
declare v_friend jsonb; v_ref jsonb;
begin
  select x into v_friend from jsonb_array_elements(public.walkingday_review_entries(pg_temp.fx('wd-key'))) x where x->>'email' = 'friend@runnermail.com';
  perform pg_temp.ok((v_friend->>'approved_days')::int = 4 and (v_friend->>'tickets')::int = 9,
    '기준 걸음(1,111)이 모자란 날은 달성 일수에 넣지 않는다 — 4일이면 개근 아님(0092)');
end $$;
reset role;
update economy.walkingday_proofs p set steps = 12000
  from public.waitlist_entries w where w.id = p.entry_id and w.email = 'friend@runnermail.com' and p.epoch_day = 20767;
set role anon;
do $$
declare v_entries jsonb; v_friend jsonb; v_ref jsonb;
begin
  v_entries := public.walkingday_review_entries(pg_temp.fx('wd-key'));
  select x into v_friend from jsonb_array_elements(v_entries) x where x->>'email' = 'friend@runnermail.com';
  select x into v_ref from jsonb_array_elements(v_entries) x where x->>'email' = 'referrer@runnermail.com';
  perform pg_temp.ok((v_friend->>'approved_days')::int = 5 and (v_friend->>'tickets')::int = 14,
    '5일 개근: 9장 × 1.5 = 13.5 → 14장(0092)');
  perform pg_temp.ok((v_ref->>'tickets')::int = 3, '개근은 본인 응모권만 — 초대한 사람은 그대로(0092)');
end $$;
reset role;

-- ── 11.11 워킹데이 SNS 게시물 링크(0093) — 제출 · 하루 3개 · 같은 게시물 한 번 · 검토 · 명단 ──
update public.economy_settings set value = '"2099-01-01T00:00:00+09:00"'::jsonb where key = 'walkingday_open_until';
set role anon;
do $$
declare
  v_key text := pg_temp.fx('wd-key');
  r jsonb;
  v_id bigint;
  v_roster jsonb;
begin
  perform pg_temp.ok(public.walkingday_sns_submit('sns@runnermail.com', 'https://x.com/stepup/status/123456789', '', false)->>'code' = 'consent',
    'SNS: 동의 없이는 받지 않는다');
  perform pg_temp.ok(public.walkingday_sns_submit('sns@runnermail.com', 'https://example.com/post/1', '', true)->>'code' = 'url',
    'SNS: X · 인스타 · 스레드 게시물 주소가 아니면 받지 않는다');
  perform pg_temp.ok(public.walkingday_sns_submit('sns@runnermail.com', 'https://www.instagram.com/p/AbCdE123/', '', true)->>'code' = 'account',
    'SNS: 인스타는 계정 아이디가 있어야 한다');
  r := public.walkingday_sns_submit('SNS@runnermail.com', 'https://x.com/StepUp_Run/status/123456789?s=20', '', true);
  perform pg_temp.ok((r->>'ok')::boolean and r->>'channel' = 'x' and r->>'account' = 'stepup_run' and (r->>'today')::int = 1,
    'SNS: X 링크에서 계정을 읽는다(사전 등록 안 한 이메일도 받는다)');
  perform pg_temp.ok(public.walkingday_sns_submit('other@runnermail.com', 'https://twitter.com/stepup_run/status/123456789', '', true)->>'code' = 'duplicate',
    'SNS: 같은 게시물은 다른 이메일로도 한 번만');
  r := public.walkingday_sns_submit('sns@runnermail.com', 'instagram.com/reel/AbCdE123?igsh=x', '@My.Insta', true);
  perform pg_temp.ok((r->>'ok')::boolean and r->>'account' = 'my.insta', 'SNS: 인스타 릴스 · 아이디는 @ 를 떼고 소문자');
  r := public.walkingday_sns_submit('sns@runnermail.com', 'https://www.threads.net/@Run.Er/post/C1a2B3c4D', '', true);
  perform pg_temp.ok((r->>'ok')::boolean and r->>'account' = 'run.er' and (r->>'today')::int = 3, 'SNS: 스레드 · 오늘 세 번째');
  perform pg_temp.ok(public.walkingday_sns_submit('sns@runnermail.com', 'https://x.com/stepup_run/status/987654321', '', true)->>'code' = 'day_limit',
    'SNS: 한 이메일 하루 3개까지');
  call pg_temp.must_fail('select * from economy.walkingday_sns', '공개 역할은 SNS 제출 기록을 읽지 못한다');
  call pg_temp.must_fail('select public.walkingday_sns_list(''wrong-key'')', '검토 키가 틀리면 SNS 목록을 못 본다');

  select (x->>'id')::bigint into v_id from jsonb_array_elements(public.walkingday_sns_list(v_key)) x where x->>'channel' = 'instagram';
  perform pg_temp.ok(v_id is not null, 'SNS: 검토 목록에 보인다');
  perform pg_temp.ok((public.walkingday_sns_set(v_key, v_id, 'approved', null, 'my_insta')->>'ok')::boolean, 'SNS: 승인하며 계정 아이디를 고친다');
  perform pg_temp.ok(public.walkingday_sns_set(v_key, v_id, 'approved', null, '이상한 아이디')->>'code' = 'account', 'SNS: 틀린 아이디로는 못 고친다');
  v_roster := public.walkingday_sns_roster(v_key);
  perform pg_temp.ok(jsonb_array_length(v_roster) = 1 and v_roster->0->>'account' = 'my_insta' and (v_roster->0->>'posts')::int = 1
                     and v_roster->0->>'email' = 'sns@runnermail.com', 'SNS 명단: 승인된 것만 계정마다 묶는다');
  perform pg_temp.ok((public.walkingday_review_summary(v_key)->>'sns_approved')::int = 1 and (public.walkingday_review_summary(v_key)->>'sns_pending')::int = 2,
    'SNS: 검토 요약에 대기 · 승인 수');
end $$;
reset role;

-- ── 11.11 워킹데이 내 초대 링크(0094) — 코드 · 초대 수 · 인정 수 ──
set role anon;
do $$
declare r jsonb;
begin
  r := public.walkingday_invite_link('Referrer@runnermail.com');
  perform pg_temp.ok((r->>'ok')::boolean and r->>'code' = pg_temp.fx('waitlist-ref') and (r->>'invited')::int = 1 and (r->>'counted')::int = 1,
    '내 초대 링크: 코드 · 내 링크로 등록한 친구 1 · 11,111걸음 승인된 친구 1(0094)');
  perform pg_temp.ok(public.walkingday_invite_link('nobody@runnermail.com')->>'code' = 'not_registered', '내 초대 링크: 사전 등록 안 한 이메일');
  perform pg_temp.ok(public.walkingday_invite_link('bad')->>'code' = 'email', '내 초대 링크: 틀린 이메일');
end $$;
reset role;

-- ── 11.11 워킹데이 공개 리더보드(0096) — 가린 이메일만 ──
set role anon;
do $$
declare v jsonb := public.walkingday_leaderboard();
begin
  perform pg_temp.ok(v->'invite'->0->>'who' = 're**r@***' and (v->'invite'->0->>'friends')::int = 1 and (v->'invite'->0->>'rank')::int = 1,
    '리더보드: 초대 1위는 이메일을 가려서(흔하지 않은 도메인도 가림)(0096)');
  perform pg_temp.ok(v->'steps'->0->>'who' = 'fr**d@***' and (v->'steps'->0->>'days')::int = 5, '리더보드: 걸음 순위는 승인된 걸음 합(0096)');
  perform pg_temp.ok(v::text !~ 'runnermail', '리더보드: 이메일 원문은 나가지 않는다(0096)');
end $$;
reset role;

-- ── 11.11 워킹데이 자동 승인(0099) — 내자마자 승인 · 고쳐 내기 · 거절 뒤엔 대기 · 담당자 승인은 잠금 ──
update public.economy_settings set value = 'true'::jsonb where key = 'walkingday_auto_approve';
set role anon;
do $$
declare
  v_key text := pg_temp.fx('wd-key');
  v_img text := 'data:image/jpeg;base64,' || repeat('QUJD', 40);
  v_today int := ((now() at time zone 'Asia/Seoul')::date - date '1970-01-01')::int;
  r jsonb;
  v_id bigint;
begin
  if v_today >= 20764 then
    r := public.walkingday_proof_submit('referrer@runnermail.com', 20764, 3000, v_img, true);
    perform pg_temp.ok((r->>'ok')::boolean and r->>'status' = 'approved', '자동 승인: 걸음 인증은 내자마자 승인(0099)');
    r := public.walkingday_proof_submit('referrer@runnermail.com', 20764, 4000, v_img, true);
    perform pg_temp.ok((r->>'ok')::boolean and r->>'status' = 'approved', '자동 승인된 날은 다시 내서 고칠 수 있다(0099)');
    select (x->>'id')::bigint into v_id from jsonb_array_elements(public.walkingday_review_list(v_key, 'approved')) x
     where x->>'email' = 'referrer@runnermail.com' and (x->>'day')::int = 20764 and (x->>'steps')::int = 4000 and x->>'reviewed_by' = '자동';
    perform pg_temp.ok(v_id is not null, '자동 승인된 제출은 검수 페이지 승인 목록에 확인자 「자동」으로 보인다(0099)');
    perform pg_temp.ok((public.walkingday_review_set(v_key, v_id, 'rejected')->>'ok')::boolean, '담당자는 자동 승인을 거절할 수 있다(0099)');
    perform pg_temp.ok((public.walkingday_review_summary(v_key)->>'auto')::boolean, '검토 요약에 자동 승인 켜짐이 보인다(0099)');
    r := public.walkingday_proof_submit('referrer@runnermail.com', 20764, 5000, v_img, true);
    perform pg_temp.ok((r->>'ok')::boolean and r->>'status' = 'pending', '거절된 날을 다시 내면 자동 승인 없이 대기(0099)');
    r := public.walkingday_proof_submit('referrer@runnermail.com', 20764, 5100, v_img, true);
    perform pg_temp.ok((r->>'ok')::boolean and r->>'status' = 'pending', '거절된 날은 또 다시 내도 대기 — 자동 승인을 되찾지 못한다(0099)');
    perform public.walkingday_review_set(v_key, v_id, 'pending');
    perform pg_temp.ok((select x->>'status' from jsonb_array_elements(public.walkingday_review_list(v_key, 'pending')) x where (x->>'id')::bigint = v_id) = 'pending',
      '담당자가 대기로 되돌린 줄은 자동 승인되지 않는다(0099)');
    r := public.walkingday_proof_submit('referrer@runnermail.com', 20764, 5200, v_img, true);
    perform pg_temp.ok(r->>'status' = 'pending', '담당자가 대기로 돌린 날을 다시 내도 대기(0099)');
    perform public.walkingday_review_set(v_key, v_id, 'approved');
    perform pg_temp.ok(public.walkingday_proof_submit('referrer@runnermail.com', 20764, 6000, v_img, true)->>'code' = 'approved',
      '담당자가 직접 승인한 날은 다시 낼 수 없다(0099)');
  end if;
  r := public.walkingday_sns_submit('sns2@runnermail.com', 'https://x.com/run_two/status/555555555', '', true);
  perform pg_temp.ok((r->>'ok')::boolean and r->>'status' = 'approved', '자동 승인: SNS 게시물도 내자마자 승인(0099)');
end $$;
reset role;
update public.economy_settings set value = 'false'::jsonb where key = 'walkingday_auto_approve';
set role anon;
do $$
declare r jsonb;
begin
  r := public.walkingday_sns_submit('sns2@runnermail.com', 'https://x.com/run_two/status/666666666', '', true);
  perform pg_temp.ok((r->>'ok')::boolean and r->>'status' = 'pending', '자동 승인을 끄면 다시 대기로 받는다(0099)');
end $$;
reset role;

-- ── 11.11 워킹데이 전화번호(0100) — 세 탭 모두 · 모양 맞추기 · 덮어쓰지 않기 · 검토에 보이기 ──
do $$
begin
  perform pg_temp.ok(economy.walkingday_phone('010-1234-5678') = '010-1234-5678' and economy.walkingday_phone('01012345678') = '010-1234-5678'
                     and economy.walkingday_phone('+82 10 1234 5678') = '010-1234-5678' and economy.walkingday_phone('011.123.4567') = '011-123-4567',
    '전화번호: 하이픈 · 띄어쓰기 · +82 를 010-1234-5678 모양으로(0100)');
  perform pg_temp.ok(economy.walkingday_phone('02-123-4567') is null and economy.walkingday_phone('010-123') is null and economy.walkingday_phone('') is null,
    '전화번호: 휴대폰 번호가 아니면 받지 않는다(0100)');
end $$;
update public.economy_settings set value = 'true'::jsonb where key = 'walkingday_require_phone';
set role anon;
do $$
declare
  v_key text := pg_temp.fx('wd-key');
  v_img text := 'data:image/jpeg;base64,' || repeat('QUJD', 40);
  v_today int := ((now() at time zone 'Asia/Seoul')::date - date '1970-01-01')::int;
  r jsonb;
  v jsonb;
begin
  perform pg_temp.ok(public.walkingday_sns_submit('sns3@runnermail.com', 'https://x.com/run_three/status/777777771', '', true)->>'code' = 'phone',
    '전화번호: SNS 게시물은 번호 없이 받지 않는다(0100)');
  perform pg_temp.ok(public.walkingday_sns_submit('sns3@runnermail.com', 'https://x.com/run_three/status/777777771', '', true, '', '12345')->>'code' = 'phone',
    '전화번호: 틀린 번호는 받지 않는다(0100)');
  r := public.walkingday_sns_submit('sns3@runnermail.com', 'https://x.com/run_three/status/777777771', '', true, '', '010 1234 5678');
  perform pg_temp.ok((r->>'ok')::boolean, '전화번호: 번호와 함께 SNS 게시물을 받는다(0100)');
  r := public.walkingday_sns_submit('sns3@runnermail.com', 'https://x.com/run_three/status/777777772', '', true, '', '010-9999-0000');
  perform pg_temp.ok((r->>'ok')::boolean, '전화번호: 같은 이메일의 다른 번호도 받는다(0100)');

  perform pg_temp.ok(public.walkingday_invite_link('referrer@runnermail.com')->>'code' = 'phone', '전화번호: 내 초대 링크도 번호 없이는 안 준다(0100)');
  perform pg_temp.ok(public.walkingday_invite_link('referrer@runnermail.com', '', '010-2222-3333')->>'code' = 'consent',
    '전화번호: 내 초대 링크는 번호를 받으니 동의도 받는다(0100)');
  r := public.walkingday_invite_link('referrer@runnermail.com', '', '010-2222-3333', true);
  perform pg_temp.ok((r->>'ok')::boolean and r->>'code' = pg_temp.fx('waitlist-ref'), '전화번호: 번호 · 동의와 함께면 내 초대 링크(0100)');

  perform pg_temp.ok(public.walkingday_proof_submit('referrer@runnermail.com', 20764, 12000, v_img, true)->>'code' = 'phone',
    '전화번호: 걸음 인증도 번호 없이 받지 않는다(0100)');
  if v_today >= 20765 then
    r := public.walkingday_proof_submit('referrer@runnermail.com', 20765, 12000, v_img, true, '', '01022223333');
    perform pg_temp.ok((r->>'ok')::boolean, '전화번호: 번호와 함께 걸음 인증을 받는다(0100)');
  end if;

  call pg_temp.must_fail('select * from economy.walkingday_contacts', '공개 역할은 전화번호를 읽지 못한다');
  call pg_temp.must_fail('select economy.walkingday_phones(''sns3@runnermail.com'')', '공개 역할은 번호 함수를 부르지 못한다');

  select x into v from jsonb_array_elements(public.walkingday_sns_list(v_key)) x where x->>'email' = 'sns3@runnermail.com' limit 1;
  perform pg_temp.ok(v->>'phone' = '010-9999-0000, 010-1234-5678', '검토: SNS 카드에 그 이메일의 번호가 모두(최근 것부터)(0100)');
  select x into v from jsonb_array_elements(public.walkingday_review_entries(v_key)) x where x->>'email' = 'referrer@runnermail.com';
  perform pg_temp.ok(v->>'phone' = '010-2222-3333' and (v->>'tickets')::int >= 1, '검토: 응모권 명단에 전화번호(0100)');
end $$;
reset role;
do $$
begin
  perform pg_temp.ok((select count(*) from economy.walkingday_contacts where email = 'sns3@runnermail.com') = 2,
    '전화번호: 한 이메일의 번호는 덮어쓰지 않고 둘 다 남는다(0100)');
  perform pg_temp.ok((select count(*) from economy.walkingday_contacts where email = 'referrer@runnermail.com' and phone = '010-2222-3333') = 1,
    '전화번호: 같은 번호는 한 줄(0100)');
end $$;

-- 0101 오늘 날짜만
update public.economy_settings set value = 'true'::jsonb where key = 'walkingday_today_only';
set role anon;
do $$
declare
  v_img text := 'data:image/jpeg;base64,' || repeat('QUJD', 40);
  v_today int := ((now() at time zone 'Asia/Seoul')::date - date '1970-01-01')::int;
  r jsonb;
begin
  r := public.walkingday_proof_submit('referrer@runnermail.com', 20764, 12000, v_img, true, '', '01022223333');
  perform pg_temp.ok(r->>'code' = 'day', '오늘 날짜만: 지난 날짜는 거절한다(0101)');
  if v_today between 20765 and 20768 then
    r := public.walkingday_proof_submit('referrer@runnermail.com', v_today, 12000, v_img, true, '', '01022223333');
    perform pg_temp.ok((r->>'ok')::boolean, '오늘 날짜만: 오늘 날짜는 받는다(0101)');
  end if;
end $$;
reset role;
revoke all on function public.walkingday_invite_link(text, text, text, boolean) from public, anon, authenticated;
revoke all on function public.walkingday_proof_submit(text, int, int, text, boolean, text, text) from public, anon, authenticated;
revoke all on function public.walkingday_sns_submit(text, text, text, boolean, text, text) from public, anon, authenticated;
update public.economy_settings set value = 'false'::jsonb where key = 'walkingday_today_only';

-- ── 11.11 워킹데이 당첨자 발표(0102) — 1인 1경품 · 자리 수 · 오타 막기 · 발표 전엔 안 보임 · 가린 이메일만 ──
set role anon;
do $$
declare
  v_key text := pg_temp.fx('wd-key');
  r jsonb;
  v jsonb;
begin
  perform pg_temp.ok(public.walkingday_winners() = '{"published": false}'::jsonb, '당첨자: 발표 전에는 명단이 안 나간다(0102)');
  call pg_temp.must_fail('select public.walkingday_review_winners(''wrong-key'')', '당첨자: 검토 키가 틀리면 명단을 못 본다');
  call pg_temp.must_fail('select public.walkingday_review_winners_set(''wrong-key'', ''[]''::jsonb)', '당첨자: 검토 키가 틀리면 저장 못 한다');
  call pg_temp.must_fail('select * from economy.walkingday_winners', '당첨자: 공개 역할은 당첨자 표를 읽지 못한다');

  perform pg_temp.ok(public.walkingday_review_winners_publish(v_key, true)->>'code' = 'empty', '당첨자: 빈 명단은 발표하지 않는다(0102)');
  r := public.walkingday_review_winners_set(v_key, '[{"email":"nobody@runnermail.com","prize":"pepero"}]');
  perform pg_temp.ok(r->>'code' = 'unknown' and r->>'email' = 'nobody@runnermail.com', '당첨자: 이벤트에 없던 이메일(오타)은 저장하지 않는다(0102)');
  r := public.walkingday_review_winners_set(v_key, '[{"email":"friend@runnermail.com","prize":"mat","place":1},{"email":"Friend@runnermail.com ","prize":"pepero"}]');
  perform pg_temp.ok(r->>'code' = 'duplicate' and r->>'email' = 'friend@runnermail.com', '당첨자: 1인 1경품 — 대소문자 · 공백이 달라도 같은 사람(0102)');
  r := public.walkingday_review_winners_set(v_key, '[{"email":"friend@runnermail.com","prize":"mat"},{"email":"referrer@runnermail.com","prize":"mat"}]');
  perform pg_temp.ok(r->>'code' = 'seats' and r->>'prize' = 'mat', '당첨자: 경품 자리 수를 넘으면 저장하지 않는다(0102)');
  perform pg_temp.ok(public.walkingday_review_winners_set(v_key, '[{"email":"friend@runnermail.com","prize":"car"}]')->>'code' = 'prize',
    '당첨자: 없는 경품은 받지 않는다(0102)');

  r := public.walkingday_review_winners_set(v_key, '[{"email":"Friend@runnermail.com","prize":"mat","place":1},{"email":"sns@runnermail.com","prize":"pepero"},{"email":"referrer@runnermail.com","prize":"roller","place":2}]');
  perform pg_temp.ok((r->>'ok')::boolean and (r->>'count')::int = 3, '당첨자: 사전 등록 · SNS 제출 이메일로 명단을 저장한다(0102)');
  perform pg_temp.ok(public.walkingday_winners() = '{"published": false}'::jsonb, '당첨자: 저장만 해서는 페이지에 안 나간다(0102)');
  v := public.walkingday_review_winners(v_key);
  perform pg_temp.ok(v->>'published' = 'false' and jsonb_array_length(v->'rows') = 3 and v->'rows'->0->>'prize' = 'mat'
                     and v->'rows'->0->>'email' = 'friend@runnermail.com', '당첨자: 검토 페이지는 원문 이메일 · 경품 순서로(0102)');

  perform pg_temp.ok((public.walkingday_review_winners_publish(v_key, true)->>'published')::boolean, '당첨자: 페이지에 발표한다(0102)');
  v := public.walkingday_winners();
  perform pg_temp.ok((v->>'published')::boolean and v->'prizes'->'mat'->>0 = 'fr**d@***' and v->'prizes'->'roller'->>0 = 're**r@***'
                     and jsonb_array_length(v->'prizes'->'pepero') = 1, '당첨자: 발표 뒤 경품마다 가린 이메일(0102)');
  perform pg_temp.ok(v::text !~ 'runnermail' and v::text !~ '010-', '당첨자: 이메일 원문 · 번호는 나가지 않는다(0102)');

  r := public.walkingday_review_winners_set(v_key, '[{"email":"friend@runnermail.com","prize":"mat","place":1}]');
  perform pg_temp.ok((r->>'ok')::boolean and jsonb_array_length(public.walkingday_winners()->'prizes'->'mat') = 1
                     and public.walkingday_winners()->'prizes'->'pepero' is null, '당첨자: 발표 뒤에도 명단을 바꾸면 페이지가 따라간다(0102)');
  perform pg_temp.ok(not (public.walkingday_review_winners_publish(v_key, false)->>'published')::boolean, '당첨자: 발표를 내린다(0102)');
  perform pg_temp.ok(public.walkingday_winners() = '{"published": false}'::jsonb, '당첨자: 발표를 내리면 다시 안 보인다(0102)');
end $$;
reset role;

-- ── 홈페이지 미니게임 StepUp 레이스(0103) — 시작 번호 · 서버 시간보다 빠른 기록 막기 · 한 번만 · 사람마다 최고 기록 ──
-- 0123 이 예전 레이스를 닫았다(race_open = false — 홈 링크도 없다) — 셈을 보려고 이 절에서만 연다
update public.economy_settings set value = 'true'::jsonb where key = 'race_open';
set role anon;
do $$
declare r jsonb;
begin
  r := public.race_start();
  perform pg_temp.ok((r->>'ok')::boolean and r->>'run' is not null, '레이스: 시작 번호를 준다(0103)');
  insert into fix (k, v) values ('race-run1', r->>'run');
  perform pg_temp.ok(public.race_finish((r->>'run')::uuid, repeat('a', 32), '러너킹', 60000, array[20000, 20000, 20000])->>'code' = 'time',
    '레이스: 서버가 본 시간보다 짧은 기록은 받지 않는다(0103)');
  r := public.race_start(); insert into fix (k, v) values ('race-run2', r->>'run');
  r := public.race_start(); insert into fix (k, v) values ('race-run3', r->>'run');
  call pg_temp.must_fail('select * from economy.race_scores', '공개 역할은 레이스 기록 표를 읽지 못한다');
end $$;
reset role;
update economy.race_runs set started_at = now() - interval '5 minutes'
 where id in (pg_temp.fx('race-run1')::uuid, pg_temp.fx('race-run2')::uuid, pg_temp.fx('race-run3')::uuid);
set role anon;
do $$
declare r jsonb; v jsonb;
begin
  perform pg_temp.ok(public.race_finish(pg_temp.fx('race-run1')::uuid, repeat('a', 32), '<b>', 60000, array[20000, 20000, 20000])->>'code' = 'name',
    '레이스: 이름은 2~12자 한글 · 영문 · 숫자만(0103)');
  perform pg_temp.ok(public.race_finish(pg_temp.fx('race-run1')::uuid, repeat('a', 32), '러너킹', 30000, array[10000, 10000, 10000])->>'code' = 'time',
    '레이스: 판별 하한보다 빠른 판은 받지 않는다(0103)');
  perform pg_temp.ok(public.race_finish(pg_temp.fx('race-run1')::uuid, repeat('a', 32), '러너킹', 70000, array[20000, 20000, 20000])->>'code' = 'time',
    '레이스: 판별 합이 합계와 다르면 받지 않는다(0103)');
  r := public.race_finish(pg_temp.fx('race-run1')::uuid, repeat('a', 32), ' 러너  킹 ', 66000, array[23000, 20000, 23000]);
  perform pg_temp.ok((r->>'ok')::boolean and (r->>'rank')::int = 1 and (r->>'best_ms')::int = 66000, '레이스: 기록을 받고 내 자리를 돌려준다(0103)');
  perform pg_temp.ok(public.race_finish(pg_temp.fx('race-run1')::uuid, repeat('a', 32), '러너킹', 66000, array[23000, 20000, 23000])->>'code' = 'used',
    '레이스: 같은 번호로 두 번 올리지 못한다(0103)');
  r := public.race_finish(pg_temp.fx('race-run2')::uuid, repeat('a', 32), '러너킹', 80000, array[30000, 25000, 25000]);
  perform pg_temp.ok((r->>'ok')::boolean and (r->>'best_ms')::int = 66000 and not (r->>'is_best')::boolean, '레이스: 느린 기록은 내 최고 기록을 바꾸지 않는다(0103)');
  r := public.race_finish(pg_temp.fx('race-run3')::uuid, repeat('b', 32), 'Speedy', 70000, array[25000, 20000, 25000]);
  perform pg_temp.ok((r->>'rank')::int = 2, '레이스: 다른 사람은 2위(0103)');
  v := public.race_board(repeat('b', 32), 50);
  perform pg_temp.ok((v->>'players')::int = 2 and jsonb_array_length(v->'top') = 2 and v->'top'->0->>'name' = '러너 킹'
                     and (v->'top'->0->>'ms')::int = 66000 and (v->'top'->1->>'me')::boolean and (v->'me'->>'rank')::int = 2,
    '레이스: 순위표는 사람마다 최고 기록 하나 · 내 자리 표시(0103)');
  perform pg_temp.ok(v::text !~ repeat('a', 32) and v::text !~ '"player"', '레이스: 기기 토큰은 순위표에 나가지 않는다(0103)');
end $$;
reset role;

-- ── StepUP 타워(0104) — 참가 · 하루 1판 · SNS 로 한 판 더 · 구간 기록 · 점수 · 오늘/역대 순위 ──
do $$
begin
  -- web/lab-mja9j66fef/tower-rules.js 의 towerScore 와 같은 값(node 로 센 값)
  perform pg_temp.ok(economy.tower_score(2, array[15000, 20000], 40, false, 0, true, 3) = 2748
                     and economy.tower_score(5, array[15000, 14000, 13000, 13000, 25000], 0, true, 1, false, 2) = 8049
                     and economy.tower_score(0, '{}', 999, false, 0, false, 0) = 80
                     and economy.tower_score(5, array[60000, 60000, 60000, 60000, 60000], 0, true, 7, true, 30) = 6345,
    '타워: 서버 점수 = 게임 점수 규칙(0104)');
end $$;
set role anon;
do $$
declare r jsonb;
begin
  perform pg_temp.ok(public.tower_join('friend@runnermail.com', '<b>')->>'code' = 'name', '타워: 닉네임 2~12자 한글 · 영문 · 숫자(0104)');
  r := public.tower_join('friend@runnermail.com', ' 탑  러너 ');
  perform pg_temp.ok((r->>'ok')::boolean and r->>'name' = '탑 러너' and (r->>'runs_left')::int = 1 and (r->>'sns_left')::int = 3, '타워: 참가 · 오늘 1판(0104)');
  r := public.tower_start('friend@runnermail.com');
  perform pg_temp.ok((r->>'ok')::boolean and (r->>'runs_left')::int = 0, '타워: 시작하면 그날 판을 쓴다(0104)');
  insert into fix (k, v) values ('tower-run1', r->>'run');
  perform pg_temp.ok(public.tower_start('friend@runnermail.com')->>'code' = 'no_runs', '타워: 하루 1판(0104)');
  perform pg_temp.ok(public.tower_ping((r->>'run')::uuid, 1, 15000)->>'code' = 'time', '타워: 서버가 본 시간보다 빠른 구간은 거절(0104)');
  call pg_temp.must_fail('select * from economy.tower_runs', '공개 역할은 타워 기록 표를 읽지 못한다');
end $$;
reset role;
update economy.tower_runs set started_at = now() - interval '2 minutes', last_at = now() - interval '2 minutes' where id = pg_temp.fx('tower-run1')::uuid;
set role anon;
do $$
declare r jsonb; v_run uuid := pg_temp.fx('tower-run1')::uuid;
begin
  perform pg_temp.ok(public.tower_ping(v_run, 2, 15000)->>'code' = 'section', '타워: 구간은 차례대로(0104)');
  perform pg_temp.ok(public.tower_ping(v_run, 1, 5000)->>'code' = 'time', '타워: 하한보다 빠른 구간은 거절(0104)');
  r := public.tower_ping(v_run, 1, 15000);
  perform pg_temp.ok((r->>'ok')::boolean and (r->>'score')::int = 1330, '타워: 구간 통과 · 점수가 남는다(0104)');
  r := public.tower_end(v_run, 40, false, 3, 1);
  perform pg_temp.ok((r->>'ok')::boolean and (r->>'score')::int = 1504 and (r->>'rank_today')::int = 1,
    '타워: 끝 — 못 끝낸 판은 순위 보너스 없이 서버가 다시 센다(0104)');
  perform pg_temp.ok(public.tower_end(v_run, 40, false, 3, 1)->>'code' = 'used', '타워: 같은 판 두 번 끝내지 못함(0104)');
  perform pg_temp.ok(public.tower_sns_submit('friend@runnermail.com', 'https://x.com/tower_run/status/111111111', '', false)->>'code' = 'consent', '타워 SNS: 동의(0104)');
  perform pg_temp.ok(public.tower_sns_submit('friend@runnermail.com', 'https://example.com/x', '', true)->>'code' = 'url', '타워 SNS: 게시물 링크만(0104)');
  r := public.tower_sns_submit('friend@runnermail.com', 'https://x.com/tower_run/status/111111111', '', true);
  perform pg_temp.ok((r->>'runs_left')::int = 1 and (r->>'sns_left')::int = 2, '타워 SNS: 링크 하나에 한 판 더(0104)');
  perform pg_temp.ok(public.tower_sns_submit('friend@runnermail.com', 'https://twitter.com/tower_run/status/111111111', '', true)->>'code' = 'duplicate', '타워 SNS: 같은 게시물 한 번(0104)');
  perform public.tower_sns_submit('friend@runnermail.com', 'https://x.com/tower_run/status/222222222', '', true);
  perform public.tower_sns_submit('friend@runnermail.com', 'https://x.com/tower_run/status/333333333', '', true);
  perform pg_temp.ok(public.tower_sns_submit('friend@runnermail.com', 'https://x.com/tower_run/status/444444444', '', true)->>'code' = 'day_limit', '타워 SNS: 하루 3번(0104)');
  perform pg_temp.ok((public.tower_status('friend@runnermail.com')->>'runs_left')::int = 3, '타워: 오늘 남은 판 = 1 + SNS 3 − 시작 1(0104)');
  perform public.tower_join('referrer@runnermail.com', '두번째');
  r := public.tower_start('referrer@runnermail.com');
  perform pg_temp.ok((r->>'ok')::boolean, '타워: 다른 사람 시작(0104)');
  r := public.tower_board('referrer@runnermail.com');
  perform pg_temp.ok(jsonb_array_length(r->'today') = 2 and r->'today'->0->>'name' = '탑 러너' and (r->'today'->1->>'me')::boolean
                     and (r->'me_today'->>'rank')::int = 2 and (r->>'players')::int = 2 and r::text !~ 'runnermail',
    '타워: 오늘 순위 · 내 자리, 이메일은 안 나간다(0104)');
end $$;
do $$
declare r jsonb;
begin
  r := public.tower_join('guest@runnermail.com', '손님 러너');
  perform pg_temp.ok((r->>'ok')::boolean and (r->>'runs_left')::int = 1, '타워: 사전 등록 안 한 이메일도 게임 손님으로 참가(0115)');
  perform pg_temp.ok((public.tower_start('guest@runnermail.com')->>'ok')::boolean, '타워: 게임 손님도 오늘의 도전을 시작한다(0115)');
  perform pg_temp.ok(public.tower_join('bad', '러너')->>'code' = 'email', '타워: 이메일 모양이 아니면 거절(0115)');
end $$;
reset role;

-- ════════════════════════════════════════════════════════════════════
--  0106 아이템 — 가방 · 운영자 지급 · 러닝 아이템 · 보상 이벤트 (2026-11-17)
-- ════════════════════════════════════════════════════════════════════
\echo ''
\echo '── 아이템 · 운영자 지급 · 보상 이벤트(0106) ─────────────────'
reset role;
call pg_temp.login(null);
select set_config('request.jwt.claims', '', false);
insert into auth.users (id, email, raw_user_meta_data) values
  ('10600000-0000-0000-0000-000000000001', 'Runner106@Test.com', '{"full_name":"아이템러너"}'),
  ('10600000-0000-0000-0000-000000000002', 'quiet106@test.com', '{"full_name":"조용한러너"}');
insert into fix (k, v) select 'shoe106', economy.draw_create('10600000-0000-0000-0000-000000000001', 'PAID_DRAW', 'FINISH')::text;
insert into fix (k, v) select 'ops106', economy.ops_key_new('검사 운영자');
-- 0114 부터 운영자 함수는 로그인한 세션 번호만 받는다 — 키로 한 번 로그인해 둔다(키는 큰 일의 다시 확인에 쓴다)
insert into fix (k, v) select 'ops106s', public.ops_login(pg_temp.fx('ops106'))->>'session';
insert into public.push_tokens (token, user_id) values
  ('token-106-runner-aaaaaaaaaaaaaaaa', '10600000-0000-0000-0000-000000000001'),
  ('token-106-quiet-aaaaaaaaaaaaaaaaa', '10600000-0000-0000-0000-000000000002');
-- 두 번째 사람은 이벤트 소식을 껐다
insert into public.notify_prefs (user_id, event_news) values ('10600000-0000-0000-0000-000000000002', false)
on conflict (user_id) do update set event_news = false;
delete from public.push_outbox;
do $$ begin
  -- 0146 의 프리미엄 상자(QUEST_BOX — 가방에 드는 상자)는 빼고 센다
  perform pg_temp.ok((select count(*) = 5 from economy.item_kinds where enabled and kind <> 'QUEST_BOX'), '아이템 종류 다섯(0106)');
  perform pg_temp.ok(not has_table_privilege('authenticated', 'economy.item_batches', 'select')
                     and not has_table_privilege('anon', 'public.user_items', 'select')
                     and not has_table_privilege('authenticated', 'public.user_items', 'insert')
                     and not has_table_privilege('authenticated', 'public.user_items', 'update'),
    '가방은 읽기만 · 지급 기록은 앱이 못 본다(0106)');
  perform pg_temp.ok(not has_function_privilege('anon', 'public.items_me()', 'execute')
                     and not has_function_privilege('anon', 'public.item_use(text, uuid, bigint)', 'execute')
                     and not has_function_privilege('anon', 'public.run_items_use(timestamptz, text[])', 'execute')
                     and not has_function_privilege('authenticated', 'economy.item_add(uuid, text, int)', 'execute')
                     and not has_function_privilege('anon', 'economy.ops_key_new(text)', 'execute'),
    '아이템 함수는 로그인한 사람만 · 넣기와 키 만들기는 서버만(0106)');
end $$;

-- 운영자: 지급
set role anon;
do $$
declare
  v_key text := pg_temp.fx('ops106s');
  r jsonb;
begin
  call pg_temp.must_fail($q$select public.ops_overview('wrong-key')$q$, '틀린 키로는 운영자 함수를 못 부른다(0106)');
  r := public.ops_item_grant(v_key, '10600000-0000-0000-0000-0000000000a1', 'RUN_BOOSTER', 2, '출시 기념',
                             array[' runner106@test.com ', 'nobody106@test.com']);
  perform pg_temp.ok((r->>'ok')::boolean and (r->>'users')::int = 1 and r->'missing' = '["nobody106@test.com"]'::jsonb,
    '이메일 명단으로 지급 — 대소문자 · 공백 무시, 못 찾은 이메일은 돌려준다(0106)');
  r := public.ops_item_grant(v_key, '10600000-0000-0000-0000-0000000000a1', 'RUN_BOOSTER', 2, '출시 기념',
                             array['runner106@test.com']);
  perform pg_temp.ok((r->>'replay')::boolean, '같은 요청 번호의 지급은 다시 주지 않는다(0106)');
  perform pg_temp.ok(public.ops_item_grant(v_key, gen_random_uuid(), 'NOPE', 1, '사유 있음', array['runner106@test.com'])->>'code' = 'kind'
                     and public.ops_item_grant(v_key, gen_random_uuid(), 'RUN_BOOSTER', 100, '사유 있음', array['runner106@test.com'])->>'code' = 'qty'
                     and public.ops_item_grant(v_key, gen_random_uuid(), 'RUN_BOOSTER', 1, '', array['runner106@test.com'])->>'code' = 'reason'
                     and public.ops_item_grant(v_key, gen_random_uuid(), 'RUN_BOOSTER', 1, '사유 있음', array['nobody106@test.com'])->>'code' = 'no_target',
    '지급 검사 — 종류 · 개수 · 사유 · 받을 사람(0106)');
  perform public.ops_item_grant(v_key, gen_random_uuid(), 'REWARD_DOUBLE', 1, '검사 지급', array['runner106@test.com'], null, false);
  perform public.ops_item_grant(v_key, gen_random_uuid(), 'ENERGY_DRINK', 1, '검사 지급', array['runner106@test.com'], null, false);
  perform public.ops_item_grant(v_key, gen_random_uuid(), 'DURABILITY_RESET', 1, '검사 지급', array['runner106@test.com'], null, false);
  perform public.ops_item_grant(v_key, gen_random_uuid(), 'ENERGY_RESET', 1, '검사 지급', array['runner106@test.com'], null, false);
  r := public.ops_user_find(v_key, 'runner106');
  perform pg_temp.ok(jsonb_array_length(r) = 1 and (r->0->'items'->>'RUN_BOOSTER')::int = 2 and r->0->>'name' = '아이템러너',
    '운영자 사람 찾기 — 이메일 일부 · 가진 아이템(0106)');
  r := public.ops_overview(v_key);
  perform pg_temp.ok(r->>'actor' = '검사 운영자' and jsonb_array_length(r->'kinds') = 6 /* 0146 프리미엄 상자 포함 */ and jsonb_array_length(r->'batches') >= 5,
    '운영자 한눈에 — 종류 · 최근 지급(0106)');
end $$;
reset role;
do $$ begin
  perform pg_temp.ok((select qty from public.user_items where user_id = '10600000-0000-0000-0000-000000000001' and kind = 'RUN_BOOSTER') = 2,
    '지급은 한 번만 가방에 들어간다(0106)');
  perform pg_temp.ok((select count(*) = 1 and bool_and(link = 'bag' and args->>'item' = 'RUN_BOOSTER' and args->>'qty' = '2')
                        from public.push_outbox where kind = 'ITEM_GRANTED'),
    '지급 푸시는 한 번 · 푸시를 끈 지급은 보내지 않는다(0106)');
  perform pg_temp.ok((select count(*) >= 5 from public.admin_audit where action = 'ops_item_grant' and detail->>'by' = '검사 운영자'),
    '지급은 감사 기록에 남는다(0106)');
end $$;

-- 앱: 가방 · 러닝 아이템
set role authenticated;
call pg_temp.login('10600000-0000-0000-0000-000000000001');
do $$
declare
  v_shoe bigint := pg_temp.fx('shoe106')::bigint;
  v_a timestamptz := now() - interval '30 hours';
  v_b timestamptz := now() - interval '28 hours';
  r jsonb;
  s record;
begin
  perform public.sneaker_equip(v_shoe);
  r := public.items_me();
  perform pg_temp.ok(jsonb_array_length(r->'items') = 6 /* 0146 프리미엄 상자 포함 */ and r->'event' = 'null'::jsonb
                     and (select (x->>'qty')::int from jsonb_array_elements(r->'items') x where x->>'kind' = 'RUN_BOOSTER') = 2
                     and (select x->>'mode' from jsonb_array_elements(r->'items') x where x->>'kind' = 'ENERGY_RESET') = 'NOW',
    '내 가방 — 종류 · 개수 · 쓰는 때(0106)');
  perform pg_temp.ok((select count(*) from public.user_items) = 5, '가방은 내 것만 보인다(0106)');

  -- 아이템 없는 러닝(기준)
  select * into s from public.record_session(v_a, v_a + interval '601 seconds', 900, 601, pg_temp.track(v_a, 600, 0.00001), 0, 1, '', false, v_shoe);
  insert into fix (k, v) values ('base106', s.points_awarded::text);

  call pg_temp.must_fail(format($q$select public.run_items_use(%L, array['RUN_BOOSTER', 'REWARD_DOUBLE'])$q$, v_b),
    '같은 종류(적립 배수)는 한 러닝에 함께 못 쓴다(0106)');
  call pg_temp.must_fail(format($q$select public.run_items_use(%L, array['DURABILITY_RESET'])$q$, v_b),
    '바로 쓰는 아이템은 러닝에 못 붙인다(0106)');
  call pg_temp.must_fail(format($q$select public.run_items_use(%L, array['RUN_BOOSTER'])$q$, now() - interval '8 days'),
    '오래된 러닝에는 아이템을 못 붙인다(0106)');
  r := public.run_items_use(v_b, array['RUN_BOOSTER', 'ENERGY_DRINK']);
  perform pg_temp.ok((r->>'mult')::numeric = 1.5 and (r->>'energy_factor')::numeric = 0.5 and jsonb_array_length(r->'kinds') = 2,
    '출발 때 고른 아이템 — 적립 1.5배 · 에너지 절반(0106)');
  r := public.run_items_use(v_b, array['RUN_BOOSTER', 'ENERGY_DRINK']);
  perform pg_temp.ok((select qty from public.user_items where kind = 'RUN_BOOSTER') = 1
                     and (select qty from public.user_items where kind = 'ENERGY_DRINK') = 0,
    '같은 러닝에 다시 보내도 한 번만 빠진다(0106)');
  call pg_temp.must_fail(format($q$select public.run_items_use(%L, array['REWARD_DOUBLE'])$q$, v_b),
    '이미 적립 배수 아이템을 고른 러닝에 같은 종류를 더하지 못한다(0106)');

  select * into s from public.record_session(v_b, v_b + interval '601 seconds', 900, 601, pg_temp.track(v_b, 600, 0.00002), 0, 1, '', false, v_shoe);
  -- 기준 적립은 이미 4자리로 반올림된 값이라 × 1.5 와 0.0001 까지 어긋날 수 있다(신발 능력치를 뽑은 값에 따라 — 가끔 실패하던 것)
  perform pg_temp.ok(s.verdict <> 'VOID' and abs(s.points_awarded - pg_temp.fx('base106')::numeric * 1.5) <= 0.0002,
    '러닝 부스터를 고른 러닝은 적립 1.5배(0106)');
  call pg_temp.must_fail(format($q$select public.run_items_use(%L, array['REWARD_DOUBLE'])$q$, v_a),
    '이미 기록한 러닝에는 아이템을 못 붙인다(0106)');
end $$;
reset role;
do $$
declare
  v_user uuid := '10600000-0000-0000-0000-000000000001';
  v_a public.walk_sessions;
  v_b public.walk_sessions;
begin
  select * into v_a from public.walk_sessions where user_id = v_user and started_at < now() - interval '29 hours';
  select * into v_b from public.walk_sessions where user_id = v_user and started_at > now() - interval '29 hours';
  perform pg_temp.ok(v_a.reward_mult = 1 and v_b.reward_mult = 1.5, '적용된 배수가 러닝 기록에 남는다(0106)');
  -- 두 값은 저마다 소수 넷째 자리로 반올림된다 — 신발 착화감(뽑기마다 다름)에 따라 반의 반올림이 0.0001 어긋날 수 있다
  perform pg_temp.ok(v_a.energy_used > 0 and abs(v_b.energy_used - v_a.energy_used / 2) <= 0.0001, '에너지 드링크를 고른 러닝은 에너지를 절반만 쓴다(0106)');
  perform pg_temp.ok((select count(*) = 2 and bool_and(session_id = v_b.id) from economy.item_uses where user_id = v_user and run_started_at = v_b.started_at),
    '쓴 아이템이 그 러닝에 이어진다(0106)');
end $$;

-- 보상 이벤트
set role anon;
do $$
declare
  v_key text := pg_temp.fx('ops106s');
  r jsonb;
begin
  perform pg_temp.ok(public.ops_event_start(v_key, gen_random_uuid(), '주말 2배', 1, 24)->>'code' = 'mult'
                     and public.ops_event_start(v_key, gen_random_uuid(), '주말 2배', 6, 24)->>'code' = 'mult'
                     and public.ops_event_start(v_key, gen_random_uuid(), '주말 2배', 2, 0)->>'code' = 'hours'
                     and public.ops_event_start(v_key, gen_random_uuid(), '', 2, 24)->>'code' = 'title'
                     and public.ops_event_start(v_key, gen_random_uuid(), '주말 2배', 2, 24, now() - interval '1 hour')->>'code' = 'past',
    '보상 이벤트 검사 — 배수 · 기간 · 이름 · 시작 시각(0106)');
  r := public.ops_event_start(v_key, '10600000-0000-0000-0000-0000000000e1', '주말 2배', 2, 24);
  perform pg_temp.ok((r->>'ok')::boolean and r->'event'->>'state' = 'LIVE' and (r->'event'->>'mult')::numeric = 2, '보상 이벤트 시작(0106)');
  insert into fix (k, v) values ('event106', r->'event'->>'id');
  perform pg_temp.ok((public.ops_event_start(v_key, '10600000-0000-0000-0000-0000000000e1', '주말 2배', 2, 24)->>'replay')::boolean,
    '같은 요청 번호의 이벤트는 다시 만들지 않는다(0106)');
  perform pg_temp.ok(public.ops_event_start(v_key, gen_random_uuid(), '겹치는 이벤트', 3, 2, now() + interval '2 hours')->>'code' = 'overlap',
    '보상 이벤트는 겹치지 않는다(0106)');
end $$;
reset role;
do $$ begin
  perform pg_temp.ok((select count(*) = 1 from public.push_outbox
                       where kind = 'REWARD_EVENT' and user_id = '10600000-0000-0000-0000-000000000001'
                         and args->>'mult' = '2' and args->>'hours' = '24' and link = 'run')
                     and not exists (select 1 from public.push_outbox
                                      where kind = 'REWARD_EVENT' and user_id = '10600000-0000-0000-0000-000000000002'),
    '이벤트 시작 푸시 — 이벤트 소식을 끈 사람에게는 보내지 않는다(0106)');
end $$;
-- 이벤트가 두 시간 전에 시작한 것으로 돌려 그 사이의 러닝을 올린다
update economy.reward_events set starts_at = now() - interval '2 hours' where id = pg_temp.fx('event106')::bigint;
set role authenticated;
call pg_temp.login('10600000-0000-0000-0000-000000000001');
do $$
declare
  v_shoe bigint := pg_temp.fx('shoe106')::bigint;
  v_c timestamptz := now() - interval '90 minutes';
  r jsonb;
  s record;
begin
  r := public.items_me();
  perform pg_temp.ok((r->'event'->>'mult')::numeric = 2 and r->'event'->>'title' = '주말 2배', '앱이 지금 켜진 보상 이벤트를 읽는다(0106)');
  -- 이벤트(2배) 중에 러닝 부스터(1.5배)를 써도 겹치지 않는다 — 큰 쪽 하나
  r := public.run_items_use(v_c, array['RUN_BOOSTER']);
  perform pg_temp.ok((r->>'mult')::numeric = 2, '적립 배수는 겹치지 않는다 — 이벤트 2배와 부스터 1.5배면 2배(0106)');
  select * into s from public.record_session(v_c, v_c + interval '601 seconds', 900, 601, pg_temp.track(v_c, 600, 0.00003), 0, 1, '', false, v_shoe);
  perform pg_temp.ok(s.verdict <> 'VOID' and s.points_awarded = round(pg_temp.fx('base106')::numeric * 2, 4),
    '보상 이벤트 중에 시작한 러닝은 적립 2배(0106)');
end $$;
set role anon;
do $$
declare
  v_key text := pg_temp.fx('ops106s');
  r jsonb;
begin
  r := public.ops_event_cancel(v_key, pg_temp.fx('event106')::bigint);
  perform pg_temp.ok((r->>'ok')::boolean and r->'event'->>'state' = 'CANCELLED', '보상 이벤트 취소(0106)');
  perform pg_temp.ok(public.ops_event_cancel(v_key, pg_temp.fx('event106')::bigint)->>'code' = 'not_found', '끈 이벤트는 다시 못 끈다(0106)');
end $$;
reset role;
do $$ begin
  perform pg_temp.ok(economy.run_reward_mult('10600000-0000-0000-0000-000000000002', now()) = 1
                     and economy.run_reward_mult('10600000-0000-0000-0000-000000000002', now() - interval '1 hour') = 2,
    '취소한 이벤트는 그때부터 꺼진다 — 그 전에 시작한 러닝은 그대로(0106)');
end $$;

-- 바로 쓰는 아이템
-- 오늘(한국 날짜) 쓴 에너지가 있게 — 위 러닝들이 자정 앞뒤로 갈려도 검사가 흔들리지 않는다
insert into public.energy_days (user_id, day, used)
values ('10600000-0000-0000-0000-000000000001', economy.game_day(now()), 3)
on conflict (user_id, day) do update set used = public.energy_days.used + 3;
set role authenticated;
call pg_temp.login('10600000-0000-0000-0000-000000000001');
do $$
declare
  v_shoe bigint := pg_temp.fx('shoe106')::bigint;
  v_now int; v_max int;
  r jsonb;
begin
  select durability_now, durability_max into v_now, v_max from public.my_sneakers() where id = v_shoe;
  perform pg_temp.ok(v_now = v_max - 150, '러닝 세 번(10분씩)에 150 닳았다(0106 준비)');
  call pg_temp.must_fail($q$select public.item_use('RUN_BOOSTER', gen_random_uuid())$q$, '러닝 아이템은 바로 못 쓴다(0106)');
  r := public.item_use('DURABILITY_RESET', '10600000-0000-0000-0000-0000000000d1');
  perform pg_temp.ok((r->>'left')::int = 0 and not (r->>'replay')::boolean
                     and (select durability_now = durability_max from public.my_sneakers() where id = v_shoe),
    '내구도 초기화권 — 신은 신발 내구도가 가득(0106)');
  r := public.item_use('DURABILITY_RESET', '10600000-0000-0000-0000-0000000000d1');
  perform pg_temp.ok((r->>'replay')::boolean and (r->>'left')::int = 0, '같은 요청 번호로 다시 오면 다시 쓰지 않는다(0106)');
  call pg_temp.must_fail($q$select public.item_use('DURABILITY_RESET', gen_random_uuid())$q$, '없는 아이템은 못 쓴다(0106)');
  r := public.item_use('ENERGY_RESET', gen_random_uuid());
  perform pg_temp.ok((r->>'left')::int = 0, '하루 할당량 초기화권을 썼다(0106)');
end $$;
reset role;
do $$
declare v_user uuid := '10600000-0000-0000-0000-000000000001';
begin
  perform pg_temp.ok(economy.energy_left(v_user, economy.game_day(now())) = economy.energy_max(v_user),
    '하루 할당량 초기화권 — 오늘 에너지가 가득(0106)');
end $$;

-- 가득 찬 신발 · 안 쓴 에너지에는 아이템이 사라지지 않는다, 지급 되돌리기
set role anon;
do $$
declare v_key text := pg_temp.fx('ops106s'); r jsonb;
begin
  perform public.ops_item_grant(v_key, gen_random_uuid(), 'DURABILITY_RESET', 1, '검사 지급', array['runner106@test.com'], null, false);
  perform public.ops_item_grant(v_key, gen_random_uuid(), 'ENERGY_RESET', 1, '검사 지급', array['runner106@test.com'], null, false);
  r := public.ops_item_grant(v_key, '10600000-0000-0000-0000-0000000000b1', 'ENERGY_DRINK', 3, '되돌릴 지급', array['runner106@test.com'], null, false);
  insert into fix (k, v) values ('batch106', r->>'batch');
  r := public.ops_item_grant(v_key, gen_random_uuid(), 'RUN_BOOSTER', 1, '전체 지급', null, 'ALL', false, pg_temp.fx('ops106'));
  perform pg_temp.ok((r->>'ok')::boolean and (r->>'users')::int >= 2, '전체에게 지급(0106)');
  perform pg_temp.ok(public.ops_item_grant(v_key, gen_random_uuid(), 'RUN_BOOSTER', 1, '대상 오류', null, 'EVERYONE')->>'code' = 'audience',
    '모르는 대상은 거절(0106)');
end $$;
set role authenticated;
call pg_temp.login('10600000-0000-0000-0000-000000000001');
do $$
declare r jsonb;
begin
  call pg_temp.must_fail($q$select public.item_use('DURABILITY_RESET', gen_random_uuid())$q$, '내구도가 가득한 신발에는 초기화권을 쓰지 않는다(0106)');
  call pg_temp.must_fail($q$select public.item_use('ENERGY_RESET', gen_random_uuid())$q$, '오늘 쓴 에너지가 없으면 초기화권을 쓰지 않는다(0106)');
  perform pg_temp.ok((select qty from public.user_items where kind = 'DURABILITY_RESET') = 1
                     and (select qty from public.user_items where kind = 'ENERGY_RESET') = 1,
    '못 쓴 아이템은 가방에 그대로(0106)');
  -- 되돌릴 지급 3개 가운데 하나를 러닝에 쓴다
  r := public.run_items_use(now() - interval '10 minutes', array['ENERGY_DRINK']);
  perform pg_temp.ok((select qty from public.user_items where kind = 'ENERGY_DRINK') = 2, '에너지 드링크 하나를 썼다(0106 준비)');
end $$;
set role anon;
do $$
declare v_key text := pg_temp.fx('ops106s'); r jsonb;
begin
  r := public.ops_grant_revoke(v_key, pg_temp.fx('batch106')::bigint, pg_temp.fx('ops106'));
  perform pg_temp.ok((r->>'ok')::boolean and (r->>'taken')::int = 2 and (r->>'short')::int = 1,
    '지급 되돌리기 — 갖고 있는 만큼만 거두고 이미 쓴 것은 센다(0106)');
  perform pg_temp.ok(public.ops_grant_revoke(v_key, pg_temp.fx('batch106')::bigint, pg_temp.fx('ops106'))->>'code' = 'revoked', '되돌린 지급은 다시 못 되돌린다(0106)');
end $$;
reset role;
do $$ begin
  perform pg_temp.ok((select qty from public.user_items where user_id = '10600000-0000-0000-0000-000000000001' and kind = 'ENERGY_DRINK') = 0,
    '되돌린 뒤 가방에서 빠졌다(0106)');
end $$;
-- 계정을 지우면 가방 · 받은 기록 · 쓴 기록도 지워진다
delete from auth.users where id = '10600000-0000-0000-0000-000000000002';
do $$ begin
  perform pg_temp.ok(not exists (select 1 from public.user_items where user_id = '10600000-0000-0000-0000-000000000002')
                     and not exists (select 1 from economy.item_grants where user_id = '10600000-0000-0000-0000-000000000002'),
    '계정을 지우면 가방과 받은 기록도 지워진다(0106)');
end $$;

-- ════════════════════════════════════════════════════════════════════
--  0107 거래소를 도감 모델 단위로 — 판매하기가 그 모델 장으로 (2026-11-17)
-- ════════════════════════════════════════════════════════════════════
\echo ''
\echo '── 거래소 모델 단위(0107) ─────────────────────────────────'
reset role;
call pg_temp.login(null);
select set_config('request.jwt.claims', '', false);
insert into auth.users (id, email) values
  ('10700000-0000-0000-0000-000000000001', 'seller107@test.com'),
  ('10700000-0000-0000-0000-000000000002', 'buyer107@test.com');
insert into public.sup_ledger (user_id, kind, amount, description) values
  ('10700000-0000-0000-0000-000000000002', 'EARN_WALK', 5000, '검사용');
-- 같은 "NONE · 레어 · 3" 줄에 서로 다른 두 모델(타비 1119 · 패커블 1120) — 0066 뒤 신발은 변형이 그림과 상관없다
create or replace function pg_temp.shoe107(p_model int, p_level int default 1) returns bigint
language plpgsql security definer as $$
declare v bigint;
begin
  insert into public.market_sneakers (owner_id, faction, rarity, variant, level, durability, origin, model_id)
  values ('10700000-0000-0000-0000-000000000001', 'NONE', 'RARE', 3, p_level, 100, 'PAID_DRAW', p_model)
  returning id into v;
  return v;
end $$;
insert into fix (k, v) values
  ('tabi107', pg_temp.shoe107(1119, 3)::text),
  ('pack107', pg_temp.shoe107(1120, 3)::text),
  ('tabi107b', pg_temp.shoe107(1119, 1)::text);
do $$ begin
  perform pg_temp.ok(not has_function_privilege('anon', 'public.market_bid_model(int, int, numeric, uuid)', 'execute')
                     and has_function_privilege('authenticated', 'public.market_bid_model(int, int, numeric, uuid)', 'execute')
                     and not has_function_privilege('anon', 'public.market_my_bids_v2()', 'execute'),
    '모델 입찰 · 내 입찰은 로그인한 사람만(0107)');
  perform pg_temp.ok(has_table_privilege('authenticated', 'public.market_quotes_v2', 'select')
                     and has_table_privilege('authenticated', 'public.market_asks_v2', 'select')
                     and has_column_privilege('authenticated', 'public.market_sneakers', 'model_id', 'select')
                     and not has_column_privilege('authenticated', 'public.market_sneakers', 'owner_id', 'select'),
    '모델 번호는 열고 주인은 그대로 가린다(0107)');
end $$;

-- 산 사람이 타비에 모델 입찰 — 아직 매물이 없어 기다린다
set role authenticated;
call pg_temp.login('10700000-0000-0000-0000-000000000002');
do $$
declare v_bid bigint;
begin
  call pg_temp.must_fail($q$ select public.market_bid_model(9999, 1, 300) $q$, '없는 모델에는 걸 수 없다(0107)');
  call pg_temp.must_fail($q$ select public.market_bid_model(1119, 0, 300) $q$, '레벨 조건이 1 아래면 거절(0107)');
  v_bid := public.market_bid_model(1119, 2, 300);
  perform pg_temp.ok(v_bid is not null
                     and (select model_id = 1119 and faction = 'NONE' and rarity = 'RARE' and variant = 0
                            from public.market_bid_book_v2 where bid_id = v_bid),
    '모델에 건 입찰 — 등급은 모델이 정한다(0107)');
  perform pg_temp.ok((select count(*) from public.market_my_bids_v2() where model_id = 1119) = 1, '내 입찰에 모델 번호(0107)');
  -- 모델 입찰은 (NONE, 레어, 0)으로 적힌다 — 예전 앱의 그 장에 섞여 보이면 눌러도 "모델이 다릅니다"다
  perform pg_temp.ok(not exists (select 1 from public.market_bid_book where bid_id = v_bid)
                     and not exists (select 1 from public.market_quotes
                                      where faction = 'NONE' and rarity = 'RARE' and variant = 0 and bid is not null)
                     and (select bid from public.market_quotes_v2 where model_id = 1119) = 300,
    '모델 입찰은 예전 장부 · 시세판에 섞이지 않고 2판에만 보인다(0107)');
  insert into fix (k, v) values ('bid107', v_bid::text);
end $$;

-- 판 사람: 같은 줄의 다른 모델(패커블)은 타비 입찰에 팔리지 않는다
call pg_temp.login('10700000-0000-0000-0000-000000000001');
do $$
declare v_listing bigint;
begin
  call pg_temp.must_fail(
    format($q$ select public.market_sell_now(%s, %s) $q$, pg_temp.fx('pack107'), pg_temp.fx('bid107')),
    '같은 줄이라도 다른 모델은 모델 입찰에 팔 수 없다(0107)');
  call pg_temp.must_fail(
    format($q$ select public.market_sell_now(%s, %s) $q$, pg_temp.fx('tabi107b'), pg_temp.fx('bid107')),
    '같은 모델이라도 레벨 조건이 모자라면 못 판다(0107)');
  v_listing := public.market_list(pg_temp.fx('pack107')::bigint, 200);
  perform pg_temp.ok(v_listing is not null, '다른 모델을 입찰보다 싸게 내놓아도 타비 입찰에 체결되지 않고 매물로 남는다(0107)');
  insert into fix (k, v) values ('packlisting107', v_listing::text);
  -- 타비는 입찰 값 이하로 내놓으면 바로 그 입찰에 팔린다
  v_listing := public.market_list(pg_temp.fx('tabi107')::bigint, 250);
  perform pg_temp.ok(v_listing is null, '같은 모델은 걸려 있던 입찰에 바로 팔린다(0107)');
end $$;

reset role;
do $$ begin
  perform pg_temp.ok((select model_id from public.market_trades where sneaker_id = pg_temp.fx('tabi107')::bigint) = 1119
                     and (select price from public.market_trades where sneaker_id = pg_temp.fx('tabi107')::bigint) = 300,
    '체결 줄에 모델이 저절로 적힌다 · 값은 입찰 값(0107)');
  perform pg_temp.ok((select status from public.market_bids where id = pg_temp.fx('bid107')::bigint) = 'FILLED', '모델 입찰은 채워졌다(0107)');
end $$;

-- 시세판 2판: 같은 줄의 두 모델이 따로 한 줄씩
set role authenticated;
call pg_temp.login('10700000-0000-0000-0000-000000000002');
do $$ begin
  perform pg_temp.ok((select last_price from public.market_quotes_v2 where model_id = 1119) = 300
                     and (select ask from public.market_quotes_v2 where model_id = 1119) is null
                     and (select ask from public.market_quotes_v2 where model_id = 1120) = 200
                     and not exists (select 1 from public.market_quotes_v2 where model_id is null and faction = 'NONE'
                                       and rarity = 'RARE' and variant = 3),
    '시세판 2판은 모델마다 한 줄 — 같은 줄의 다른 모델이 섞이지 않는다(0107)');
  perform pg_temp.ok((select count(*) from public.market_asks_v2 where model_id = 1120) = 1
                     and (select count(*) from public.market_asks_v2 where model_id = 1119) = 0,
    '매물 장부도 모델로 고른다(0107)');
  perform pg_temp.ok((select count(*) from public.market_my_trades_v2() where model_id = 1119 and not sold) = 1, '내 거래에 모델 번호(0107)');
  -- 패커블 매물 값(200)보다 비싸게 패커블에 걸면 그 매물을 바로 산다
  perform pg_temp.ok(public.market_bid_model(1120, 1, 220) is null, '매물이 있으면 기다리지 않는다(0107)');
end $$;
reset role;
do $$ begin
  perform pg_temp.ok((select status from public.market_listings where id = pg_temp.fx('packlisting107')::bigint) = 'SOLD'
                     and (select price from public.market_trades where sneaker_id = pg_temp.fx('pack107')::bigint) = 200
                     and (select owner_id from public.market_sneakers where id = pg_temp.fx('pack107')::bigint)
                         = '10700000-0000-0000-0000-000000000002',
    '모델 입찰은 그 모델 매물을 바로 산다 — 값은 매물 값(0107)');
end $$;
-- 예전 앱이 거는 입찰(속성 × 등급 × 변형)은 예전 뜻 그대로 — 그 줄의 어느 모델이든
set role authenticated;
call pg_temp.login('10700000-0000-0000-0000-000000000002');
do $$ begin
  insert into fix (k, v) values ('oldbid107', public.market_bid('NONE', 'RARE', 3, 1, 150)::text);
end $$;
call pg_temp.login('10700000-0000-0000-0000-000000000001');
do $$ begin
  perform pg_temp.ok(public.market_sell_now(pg_temp.fx('tabi107b')::bigint, pg_temp.fx('oldbid107')::bigint) is not null,
    '예전 입찰은 그 줄의 신발이면 어느 모델이든 받는다(0107)');
end $$;
reset role;
-- 강화 재료로 태운 신발(0054 — 줄은 BURNED 로 남는다)은 "보유"에 세지 않는다
do $$
declare
  v_v2 int := (select supply from public.market_quotes_v2 where model_id = 1119);
  v_v1 int := (select supply from public.market_quotes where faction = 'NONE' and rarity = 'RARE' and variant = 3);
  v_burned bigint := pg_temp.shoe107(1119, 1);
begin
  update public.market_sneakers set owner_id = null, status = 'BURNED' where id = v_burned;
  perform pg_temp.ok(v_v2 >= 2 and (select supply from public.market_quotes_v2 where model_id = 1119) = v_v2
                     and (select supply from public.market_quotes where faction = 'NONE' and rarity = 'RARE' and variant = 3) = v_v1,
    '태운 신발은 보유 수에 세지 않는다 — 2판 · 예전 시세판 모두(0107)');
end $$;

-- ════════════════════════════════════════════════════════════════════
--  0108 거래소 거래 멈춤 — 새 매물 · 새 입찰 · 체결을 받지 않고, 거두기는 된다 (2026-11-17)
-- ════════════════════════════════════════════════════════════════════
\echo ''
\echo '── 거래소 거래 멈춤(0108) ─────────────────────────────────'
reset role;
call pg_temp.login(null);
select set_config('request.jwt.claims', '', false);
-- 멈추기 전에 매물 하나 · 입찰 하나를 걸어 둔다(멈춘 뒤에도 거둘 수 있어야 한다)
insert into fix (k, v) values ('lock108', pg_temp.shoe107(1101, 1)::text), ('keep108', pg_temp.shoe107(1102, 1)::text);
set role authenticated;
call pg_temp.login('10700000-0000-0000-0000-000000000001');
do $$ begin
  insert into fix (k, v) values ('listing108', public.market_list(pg_temp.fx('lock108')::bigint, 400)::text);
end $$;
call pg_temp.login('10700000-0000-0000-0000-000000000002');
do $$ begin
  -- keep108(1102) 이 받을 수 있는 입찰 — 멈춘 동안 즉시 판매가 막히는 것은 멈춤 때문이어야 한다
  insert into fix (k, v) values ('bid108', public.market_bid_model(1102, 1, 100)::text);
end $$;
reset role;
do $$ begin
  perform pg_temp.ok(exists (select 1 from public.economy_settings where key = 'market_trading_enabled'), '거래 멈춤 설정이 있다(0108)');
end $$;
update public.economy_settings set value = 'false'::jsonb where key = 'market_trading_enabled';

set role authenticated;
call pg_temp.login('10700000-0000-0000-0000-000000000001');
call pg_temp.must_fail(format($q$ select public.market_list(%s, 300) $q$, pg_temp.fx('keep108')),
  '멈춘 동안 판매 등록은 안 된다(0108)');
call pg_temp.login('10700000-0000-0000-0000-000000000002');
call pg_temp.must_fail(format($q$ select public.market_buy_now(%s) $q$, pg_temp.fx('listing108')),
  '멈춘 동안 즉시 구매는 안 된다(0108)');
call pg_temp.must_fail($q$ select public.market_bid_model(1102, 1, 500) $q$, '멈춘 동안 모델 입찰은 안 된다(0108)');
call pg_temp.must_fail($q$ select public.market_bid('NONE', 'RARE', 3, 1, 500) $q$, '멈춘 동안 예전 입찰도 안 된다(0108)');
-- 거절 코드는 22023(HTTP 400) — 55000 은 PostgREST 가 500 으로 보내 앱이 "연결이 끊겼어요 · 다시 누르세요"로 읽는다
do $$ begin
  perform public.market_bid_model(1102, 1, 500);
  perform pg_temp.ok(false, '멈춤 거절이 나와야 한다(0108)');
exception when others then
  perform pg_temp.ok(sqlstate = '22023' and sqlerrm like '%거래소를 쉬고%',
    '멈춤 거절은 앱이 까닭을 읽는 코드로 온다 — ' || sqlstate || '(0108)');
end $$;
call pg_temp.login('10700000-0000-0000-0000-000000000001');
do $$
declare v_before numeric;
begin
  call pg_temp.must_fail(format($q$ select public.market_sell_now(%s, %s) $q$, pg_temp.fx('keep108'), pg_temp.fx('bid108')),
    '멈춘 동안 즉시 판매도 안 된다(0108)');
  perform public.market_cancel_listing(pg_temp.fx('listing108')::bigint);
end $$;
call pg_temp.login('10700000-0000-0000-0000-000000000002');
do $$
declare v_before numeric := pg_temp.bal('10700000-0000-0000-0000-000000000002');
begin
  perform public.market_cancel_bid(pg_temp.fx('bid108')::bigint);
  perform pg_temp.ok(pg_temp.bal('10700000-0000-0000-0000-000000000002') = v_before + 100,
    '멈춘 동안에도 걸어 둔 입찰은 거두고 묶인 SUP 를 돌려받는다(0108)');
end $$;
reset role;
do $$ begin
  perform pg_temp.ok((select status from public.market_listings where id = pg_temp.fx('listing108')::bigint) = 'CANCELLED'
                     and (select status from public.market_sneakers where id = pg_temp.fx('lock108')::bigint) = 'OWNED',
    '멈춘 동안에도 올린 매물은 거둔다(0108)');
  perform pg_temp.ok(not exists (select 1 from public.market_trades where sneaker_id in (pg_temp.fx('lock108')::bigint, pg_temp.fx('keep108')::bigint)),
    '멈춘 동안 체결된 것이 없다(0108)');
end $$;
-- 다시 열면 거래가 된다
update public.economy_settings set value = 'true'::jsonb where key = 'market_trading_enabled';
set role authenticated;
call pg_temp.login('10700000-0000-0000-0000-000000000001');
do $$ begin
  perform pg_temp.ok(public.market_list(pg_temp.fx('keep108')::bigint, 300) is not null, '다시 열면 판매 등록이 된다(0108)');
end $$;
reset role;

-- 0111 — 친구 초대 코드 "찾을 수 없어요"는 22023(4xx — 앱이 까닭을 보인다). P0002 는 PostgREST 가 500 으로 보낸다
update public.economy_settings set value = 'true'::jsonb where key = 'invite_enabled';
set role authenticated;
call pg_temp.login('1a1a1a1a-0000-0000-0000-000000000003');
do $$
declare v_state text;
begin
  begin
    perform public.invite_redeem('STEP-ZZZZZZ');
  exception when others then
    v_state := sqlstate;
  end;
  perform pg_temp.ok(v_state = '22023', format('없는 초대 코드는 22023 으로 거절한다(0111, 받은 값 %s)', coalesce(v_state, '통과')));
end $$;
reset role;
update public.economy_settings set value = 'false'::jsonb where key = 'invite_enabled';

\echo ''
\echo '── 신발 고침: 강화 수 · 획득일 · 과속 패널티 순서(0110) ─────────────'
reset role;
call pg_temp.login(null);
select set_config('request.jwt.claims', '', false);
do $$ begin
  perform pg_temp.ok((select count(*) = 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                       where n.nspname = 'public' and p.proname = 'report_overspeed_stop'),
    'report_overspeed_stop 은 하나뿐이다 — 예전 두 칸 함수가 남지 않는다(0110)');
  perform pg_temp.ok(not has_function_privilege('anon', 'public.report_overspeed_stop(timestamptz, timestamptz, bigint)', 'execute')
                     and not has_function_privilege('anon', 'public.my_forge_successes()', 'execute')
                     and not has_function_privilege('anon', 'public.my_sneaker_dates()', 'execute')
                     and has_function_privilege('authenticated', 'public.my_forge_successes()', 'execute')
                     and has_function_privilege('authenticated', 'public.my_sneaker_dates()', 'execute'),
    '새 함수는 로그인한 사람만 부른다(0110)');
end $$;
insert into auth.users (id, email, raw_user_meta_data) values
  ('11000000-0000-0000-0000-000000000001', 'shoe110@test', '{"full_name":"신발고침"}'),
  ('11000000-0000-0000-0000-000000000002', 'other110@test', '{"full_name":"남"}');
insert into fix (k, v) select 'a110', economy.draw_create('11000000-0000-0000-0000-000000000001', 'PAID_DRAW', 'FINISH')::text;
insert into fix (k, v) select 'b110', economy.draw_create('11000000-0000-0000-0000-000000000001', 'PAID_DRAW', 'FINISH')::text;
insert into fix (k, v) select 'x110', economy.draw_create('11000000-0000-0000-0000-000000000002', 'PAID_DRAW', 'FINISH')::text;

-- #7 성공한 강화 수 — 성공만 센다(실패 · 막아 둔 키 · 남의 강화는 빼고)
insert into public.forge_requests (user_id, request_key, status) values
  ('11000000-0000-0000-0000-000000000001', gen_random_uuid(), 'SUCCESS'),
  ('11000000-0000-0000-0000-000000000001', gen_random_uuid(), 'SUCCESS'),
  ('11000000-0000-0000-0000-000000000001', gen_random_uuid(), 'FAILED'),
  ('11000000-0000-0000-0000-000000000001', gen_random_uuid(), 'VOID'),
  ('11000000-0000-0000-0000-000000000002', gen_random_uuid(), 'SUCCESS');

-- #16 획득일 — A 는 만든 날, B 는 만든 뒤 거래소에서 산 날
update public.market_sneakers set created_at = '2026-01-02 09:00:00+09' where id = pg_temp.fx('a110')::bigint;
update public.market_sneakers set created_at = '2026-01-01 09:00:00+09' where id = pg_temp.fx('b110')::bigint;
insert into public.market_trades (sneaker_id, faction, rarity, variant, level, seller_id, buyer_id, price, kind, traded_at)
select s.id, s.faction, s.rarity, s.variant, s.level, '11000000-0000-0000-0000-000000000002',
       '11000000-0000-0000-0000-000000000001', 1, 'BY_ASK', '2026-03-04 09:00:00+09'
  from public.market_sneakers s where s.id = pg_temp.fx('b110')::bigint;

set role authenticated;
call pg_temp.must_fail($q$select public.my_forge_successes()$q$, '로그인 없이는 강화 수를 묻지 못한다(0110)');
call pg_temp.login('11000000-0000-0000-0000-000000000001');
do $$
declare
  v_a bigint := pg_temp.fx('a110')::bigint;
  v_b bigint := pg_temp.fx('b110')::bigint;
  v_x bigint := pg_temp.fx('x110')::bigint;
begin
  perform pg_temp.ok(public.my_forge_successes() = 2, '성공한 강화만 센다 — 실패 · 막아 둔 키 · 남의 강화는 빼고(0110)');
  perform pg_temp.ok((select acquired_at from public.my_sneaker_dates() where id = v_a) = '2026-01-02 09:00:00+09'
                     and (select acquired_at from public.my_sneaker_dates() where id = v_b) = '2026-03-04 09:00:00+09',
    '획득일 — 만든 날, 거래소에서 샀으면 산 날(0110)');
  perform pg_temp.ok(not exists (select 1 from public.my_sneaker_dates() where id = v_x)
                     and (select count(*) from public.my_sneaker_dates()) = (select count(*) from public.my_sneakers()),
    '획득일은 내 신발만 — my_sneakers 와 같은 신발(0110)');
end $$;

-- #11 과속 패널티는 그 러닝의 신발로, 그 러닝을 평소처럼 정산한 뒤
reset role;
-- B 는 거의 닳은 신발(50 — 10분) — 절반(25 — 5분)이면 6분 러닝의 수명이 잘린다
update public.market_sneakers set dur_now = 50 where id = pg_temp.fx('b110')::bigint;
set role authenticated;
call pg_temp.login('11000000-0000-0000-0000-000000000001');
do $$
declare
  v_a bigint := pg_temp.fx('a110')::bigint;
  v_b bigint := pg_temp.fx('b110')::bigint;
  v_x bigint := pg_temp.fx('x110')::bigint;
  v_a0 int;
  j json;
  r record;
  v_start timestamptz := now() - interval '30 hours';
begin
  perform public.sneaker_equip(v_a);
  select durability_now into v_a0 from public.my_sneakers() where id = v_a;

  -- B 를 신고 출발해 과속으로 멈췄다(신고가 러닝보다 먼저) — 지금 신은 A 가 아니라 B 가 절반
  j := public.report_overspeed_stop(v_start, v_start + interval '361 seconds', v_b);
  perform pg_temp.ok((j->>'sneaker_id')::bigint = v_b and (j->>'durability_before')::int = 50
                     and (select durability_now from public.my_sneakers() where id = v_b) = 25
                     and (select durability_now from public.my_sneakers() where id = v_a) = v_a0,
    '과속 패널티는 출발 신발(p_sneaker)로 — 지금 신은 신발은 그대로(0110)');
  -- 멈춘 러닝(6분 = 닳음 30)은 신고 전 내구도(50 — 10분)로 정산 — 수명이 잘리지 않는다. 끝값 = (50 − 30) / 2 = 10
  select * into r from public.record_session(v_start, v_start + interval '361 seconds', 600, 361,
    pg_temp.track(v_start, 360, 0.00001), 0, 1, '', false, v_b);
  perform pg_temp.ok(r.verdict = 'FLAGGED' and r.points_awarded > 0 and r.verdict_reason like '%과속이 이어져%'
                     and r.verdict_reason not like '%내구도가 다 닳은 뒤%',
    '멈춘 러닝은 신고 전 내구도로 정산한다 — 깎인 내구도로 수명을 자르지 않는다(0110)');
  perform pg_temp.ok((select durability_now from public.my_sneakers() where id = v_b) = 10
                     and (select durability_now from public.my_sneakers() where id = v_a) = v_a0,
    '패널티는 그 러닝이 닳게 한 뒤 남은 것의 절반 — (50 − 30) / 2 = 10(0110)');

  -- 러닝이 먼저 올라가고 신고가 뒤에 왔다 — 그 러닝의 신발(A)을 닳은 뒤 값의 절반으로. 지금 신은 B 는 그대로
  v_start := now() - interval '26 hours';
  select * into r from public.record_session(v_start, v_start + interval '601 seconds', 900, 601,
    pg_temp.track(v_start, 600, 0.00002), 0, 1, '', false, v_a);
  perform pg_temp.ok(r.verdict <> 'VOID' and (select durability_now from public.my_sneakers() where id = v_a) = v_a0 - 50,
    '신고 전에 올라간 러닝은 평소처럼 닳는다(0110)');
  perform public.sneaker_equip(v_b);
  j := public.report_overspeed_stop(v_start, v_start + interval '601 seconds');
  perform pg_temp.ok((j->>'sneaker_id')::bigint = v_a
                     and (select durability_now from public.my_sneakers() where id = v_a) = (v_a0 - 50) / 2
                     and (select durability_now from public.my_sneakers() where id = v_b) = 10,
    '이미 올라간 러닝의 신고는 그 러닝의 신발로 — 닳은 뒤 남은 것의 절반, 예전 앱의 두 칸 호출도 받는다(0110)');

  -- 남의 신발 번호면 예전처럼 지금 신은 신발(B)
  v_start := now() - interval '22 hours';
  j := public.report_overspeed_stop(v_start, v_start + interval '60 seconds', v_x);
  perform pg_temp.ok((j->>'sneaker_id')::bigint = v_b and (select durability_now from public.my_sneakers() where id = v_b) = 5,
    '내 신발이 아닌 번호는 쓰지 않는다 — 지금 신은 신발로(0110)');
end $$;
reset role;

-- ═══ 0109 — 크루 · 번개 러닝 버그 고침 ═════════════════════════════════
reset role;
insert into auth.users (id, email, raw_user_meta_data) values
  ('10900000-0000-0000-0000-000000000001', 'a109@test', '{"full_name":"진행109"}'),
  ('10900000-0000-0000-0000-000000000002', 'b109@test', '{"full_name":"잠든폰"}'),
  ('10900000-0000-0000-0000-000000000003', 'c109@test', '{"full_name":"셋109"}');
insert into public.crews (id, owner_id, name)
values ('10900000-0000-0000-0000-0000000000cc', '10900000-0000-0000-0000-000000000001', '고침 크루'),
       ('10900000-0000-0000-0000-0000000000dd', '10900000-0000-0000-0000-000000000003', '다른 크루');
insert into public.crew_members (crew_id, user_id, role)
select '10900000-0000-0000-0000-0000000000cc', u::uuid, 'MEMBER'
  from unnest(array['10900000-0000-0000-0000-000000000001', '10900000-0000-0000-0000-000000000002']) u
on conflict do nothing;
insert into public.crew_members (crew_id, user_id, role)
values ('10900000-0000-0000-0000-0000000000dd', '10900000-0000-0000-0000-000000000003', 'MEMBER')
on conflict do nothing;
update public.profiles set display_name = '잠든폰' where id = '10900000-0000-0000-0000-000000000002';

-- #2 상대 폰이 잠들었다(20초째 묻지 않음) — 거절은 아무것도 바꾸지 않고 까닭(자리에 없는 사람)을 알린다
set role authenticated;
call pg_temp.login('10900000-0000-0000-0000-000000000001');
do $$ begin
  insert into fix (k, v) values ('p109', public.party_open('10900000-0000-0000-0000-0000000000cc', null)::text);
  perform public.party_ready(pg_temp.fx('p109')::bigint, true);
end $$;
call pg_temp.login('10900000-0000-0000-0000-000000000002');
do $$ begin perform public.party_open('10900000-0000-0000-0000-0000000000cc', null);
  perform public.party_ready(pg_temp.fx('p109')::bigint, true); end $$;
reset role;
update public.party_members set last_seen = now() - interval '20 seconds'
 where party_id = pg_temp.fx('p109')::bigint and user_id = '10900000-0000-0000-0000-000000000002';
set role authenticated;
call pg_temp.login('10900000-0000-0000-0000-000000000001');
do $$
declare v_detail text;
begin
  begin
    perform public.party_start(pg_temp.fx('p109')::bigint);
  exception when others then
    get stacked diagnostics v_detail = pg_exception_detail;
    perform pg_temp.ok(sqlstate = '23514' and sqlerrm = 'crew_run_need_two' and v_detail like '%잠든폰%',
      '혼자 남는 출발은 crew_run_need_two · 자리에 없는 사람 이름과 함께 거절 — ' || sqlstate || ' ' || coalesce(v_detail, '') || '(0109)');
    return;
  end;
  perform pg_temp.ok(false, '자리에 없는 사람을 빼면 혼자인 방은 출발하지 못해야 한다(0109)');
end $$;
reset role;
do $$ begin
  perform pg_temp.ok(
    (select status = 'LOBBY' from public.parties where id = pg_temp.fx('p109')::bigint)
    and (select count(*) = 2 from public.party_members m where m.party_id = pg_temp.fx('p109')::bigint and m.ready),
    '거절된 출발은 대기실 · 준비를 바꾸지 않는다 — 돌아온 사람은 그대로 함께 출발한다(0109)');
end $$;

-- #3 출발 시각을 정한 방은 그 시각 30분 뒤까지 "아무도 안 봄"으로 닫지 않는다 · 6시간 상한도 그 시각부터
insert into public.parties (crew_id, host_id, plan_at) values
  ('10900000-0000-0000-0000-0000000000dd', '10900000-0000-0000-0000-000000000003', now() + interval '3 hours');
insert into fix (k, v) select 'plan109', max(id)::text from public.parties where crew_id = '10900000-0000-0000-0000-0000000000dd';
insert into public.parties (crew_id, host_id, plan_at) values
  ('10900000-0000-0000-0000-0000000000dd', '10900000-0000-0000-0000-000000000003', now() - interval '40 minutes');
insert into fix (k, v) select 'past109', max(id)::text from public.parties where crew_id = '10900000-0000-0000-0000-0000000000dd';
insert into public.parties (crew_id, host_id, plan_at, created_at) values
  ('10900000-0000-0000-0000-0000000000dd', '10900000-0000-0000-0000-000000000003', now() + interval '1 hour', now() - interval '7 hours');
insert into fix (k, v) select 'old109', max(id)::text from public.parties where crew_id = '10900000-0000-0000-0000-0000000000dd';
insert into public.parties (crew_id, host_id) values
  ('10900000-0000-0000-0000-0000000000dd', '10900000-0000-0000-0000-000000000003');
insert into fix (k, v) select 'idle109', max(id)::text from public.parties where crew_id = '10900000-0000-0000-0000-0000000000dd';
insert into public.party_members (party_id, user_id, last_seen)
select x.id, '10900000-0000-0000-0000-000000000003', now() - interval '20 minutes'
  from public.parties x where x.crew_id = '10900000-0000-0000-0000-0000000000dd'
on conflict (party_id, user_id) do update set last_seen = excluded.last_seen;
do $$ begin
  perform economy.party_close_stale('10900000-0000-0000-0000-0000000000dd');
  perform pg_temp.ok((select status = 'LOBBY' from public.parties where id = pg_temp.fx('plan109')::bigint),
    '정한 출발 시각이 남은 대기실은 20분 동안 아무도 안 봐도 열려 있다(0109)');
  perform pg_temp.ok((select status = 'LOBBY' from public.parties where id = pg_temp.fx('old109')::bigint),
    '7시간 전에 만들었어도 정한 시각이 남았으면 열려 있다 — 6시간은 정한 시각부터(0109)');
  perform pg_temp.ok((select status = 'FINISHED' from public.parties where id = pg_temp.fx('past109')::bigint),
    '정한 시각이 30분 넘게 지났고 아무도 안 보면 닫는다(0109)');
  perform pg_temp.ok((select status = 'FINISHED' from public.parties where id = pg_temp.fx('idle109')::bigint),
    '시각을 정하지 않은 방은 예전처럼 10분 아무도 안 보면 닫는다(0109)');
end $$;
-- 번개 · 예전 앱의 방 열기(party_open)는 모든 방을 함께 닫는다 — 같은 기준
set role authenticated;
call pg_temp.login('10900000-0000-0000-0000-000000000001');
do $$ begin perform public.party_open('10900000-0000-0000-0000-0000000000cc', null); end $$;
reset role;
do $$ begin
  perform pg_temp.ok((select status = 'LOBBY' from public.parties where id = pg_temp.fx('plan109')::bigint),
    '다른 크루가 방을 열어도 정한 시각이 남은 대기실은 닫지 않는다(0109)');
end $$;

-- 돌아왔다 — 함께 출발한다
update public.party_members set last_seen = now()
 where party_id = pg_temp.fx('p109')::bigint and user_id = '10900000-0000-0000-0000-000000000002';
set role authenticated;
call pg_temp.login('10900000-0000-0000-0000-000000000001');
do $$ begin perform public.party_start(pg_temp.fx('p109')::bigint); end $$;
reset role;
-- 기여를 정해 둔다(신발 없는 계정은 0) — 공용 체력 100 = 50 + 50
update economy.crew_runs set contribution = 50 where party_id = pg_temp.fx('p109')::bigint;
update economy.crew_day_pools set capacity = 100, contributors = 2
 where crew_id = '10900000-0000-0000-0000-0000000000cc' and day = economy.game_day(now());

-- #5 출발을 놓친 사람(박동 · 올린 러닝 없음)은 오늘 크루 러닝을 푼다 — 달린 사람은 풀지 않는다
set role authenticated;
call pg_temp.login('10900000-0000-0000-0000-000000000001');
do $$ begin
  perform public.crew_run_beat(pg_temp.fx('p109')::bigint, 'RUNNING');
  perform pg_temp.ok(public.crew_run_release(pg_temp.fx('p109')::bigint) = false,
    '달린 소식이 있는 사람의 크루 러닝은 풀지 않는다(0109)');
end $$;
call pg_temp.login('10900000-0000-0000-0000-000000000002');
do $$ begin
  perform pg_temp.ok(public.crew_run_release(pg_temp.fx('p109')::bigint) = true, '출발을 놓친 사람은 크루 러닝을 푼다(0109)');
  perform pg_temp.ok(public.crew_run_release(pg_temp.fx('p109')::bigint) = true, '다시 불러도 같다(0109)');
end $$;
reset role;
do $$
declare v_day date := economy.game_day(now());
begin
  perform pg_temp.ok(
    not exists (select 1 from economy.crew_runs c where c.user_id = '10900000-0000-0000-0000-000000000002' and c.day = v_day)
    and not exists (select 1 from public.party_runs r where r.party_id = pg_temp.fx('p109')::bigint
                                                      and r.user_id = '10900000-0000-0000-0000-000000000002')
    and exists (select 1 from economy.crew_runs c where c.user_id = '10900000-0000-0000-0000-000000000001' and c.day = v_day),
    '푼 사람은 참여 줄 · 출발 명단이 없다 — 달린 사람은 그대로(0109)');
  perform pg_temp.ok(
    (select d.capacity = 50 and d.contributors = 1 and d.consumed <= d.capacity from economy.crew_day_pools d
      where d.crew_id = '10900000-0000-0000-0000-0000000000cc' and d.day = v_day),
    '공용 체력에서 푼 사람의 기여를 뺀다(0109)');
end $$;
-- 푼 사람은 오늘 다른 대기실에서 다시 준비할 수 있다
set role authenticated;
call pg_temp.login('10900000-0000-0000-0000-000000000002');
do $$ begin
  perform public.party_leave(pg_temp.fx('p109')::bigint);
  insert into fix (k, v) values ('p109b', public.party_open('10900000-0000-0000-0000-0000000000cc', null)::text);
  perform public.party_ready(pg_temp.fx('p109b')::bigint, true);
end $$;
reset role;
do $$ begin
  perform pg_temp.ok((select m.ready from public.party_members m where m.party_id = pg_temp.fx('p109b')::bigint
                        and m.user_id = '10900000-0000-0000-0000-000000000002'),
    '크루 러닝을 푼 사람은 오늘 다시 준비할 수 있다(0109)');
end $$;

-- #9 출발한 번개는 글을 지우지 못한다(방 · 출발 명단이 함께 지워져 달리던 사람의 보너스가 없어졌다)
set role authenticated;
call pg_temp.login('10900000-0000-0000-0000-000000000003');
do $$
declare v_post bigint; v_lobby bigint;
begin
  v_post := public.post_create('FLASH', null, '출발할 번개', '', '반포', 5, now() + interval '1 hour', 4, 37.51, 126.99);
  insert into fix (k, v) values ('post109', v_post::text);
  insert into fix (k, v) values ('fp109', public.party_open(null, v_post)::text);
  perform public.party_ready(pg_temp.fx('fp109')::bigint, true);
  perform public.party_start(pg_temp.fx('fp109')::bigint);
  v_lobby := public.post_create('FLASH', null, '대기 번개', '', '반포', 5, now() + interval '1 hour', 4, 37.51, 126.99);
  perform public.party_open(null, v_lobby);
  perform public.post_delete(v_lobby);
  perform pg_temp.ok(not exists (select 1 from public.posts where id = v_lobby), '대기실만 열린 번개는 취소(지우기)된다(0109)');
end $$;
do $$ begin
  begin
    perform public.post_delete(pg_temp.fx('post109')::bigint);
  exception when others then
    perform pg_temp.ok(sqlstate = '22023' and sqlerrm like '%출발한 번개%',
      '출발한 번개 취소는 앱이 까닭을 읽는 코드(22023)로 거절 — ' || sqlstate || '(0109)');
    return;
  end;
  perform pg_temp.ok(false, '출발한 번개는 지우지 못해야 한다(0109)');
end $$;
reset role;
do $$ begin
  perform pg_temp.ok(exists (select 1 from public.posts where id = pg_temp.fx('post109')::bigint)
                     and exists (select 1 from public.party_runs where party_id = pg_temp.fx('fp109')::bigint),
    '거절된 취소는 글 · 출발 명단을 그대로 둔다(0109)');
end $$;

-- #13 방이 출발하기 전에 끝난 러닝은 그 방의 러닝이 아니다(1분 여유)
do $$
declare v_at timestamptz;
begin
  select r.starts_at into v_at from public.party_runs r
   where r.party_id = pg_temp.fx('fp109')::bigint and r.user_id = '10900000-0000-0000-0000-000000000003';
  insert into fix (k, v) values ('at109', v_at::text);
  -- 0117 부터 방의 러닝은 출발 2분 앞 ~ 3분 뒤에 시작한 것만이라 창 안에서 시작 · 출발 전에 끝난 러닝으로 잰다
  perform pg_temp.ok((select f.party_id from economy.party_for('10900000-0000-0000-0000-000000000003', v_at - interval '110 seconds',
                                                               v_at - interval '65 seconds') f) is null,
    '출발 1분 넘게 전에 끝난 혼자 러닝은 방의 러닝으로 셈하지 않는다(0109)');
  perform pg_temp.ok((select f.party_id from economy.party_for('10900000-0000-0000-0000-000000000003', v_at,
                                                               v_at + interval '20 minutes') f) = pg_temp.fx('fp109')::bigint,
    '출발 시각에 시작해 뒤에 끝난 러닝은 그 방의 러닝(0109)');
  perform pg_temp.ok((select f.party_id from economy.party_for('10900000-0000-0000-0000-000000000003', v_at - interval '110 seconds') f)
                     = pg_temp.fx('fp109')::bigint,
    '예전 두 칸 호출은 끝난 시각을 보지 않는다(0109)');
  perform pg_temp.ok((select f.party_id from economy.party_for('10900000-0000-0000-0000-000000000003', v_at + interval '4 minutes',
                                                               v_at + interval '30 minutes') f) is null
                     and (select f.party_id from economy.party_for('10900000-0000-0000-0000-000000000003', v_at - interval '3 minutes',
                                                               v_at + interval '30 minutes') f) is null
                     and (select f.party_id from economy.party_for('10900000-0000-0000-0000-000000000003', v_at + interval '170 seconds',
                                                               v_at + interval '30 minutes') f) = pg_temp.fx('fp109')::bigint,
    '방의 러닝은 출발 2분 앞 ~ 3분 뒤에 시작한 것만 — 출발 4분 뒤 · 3분 앞에 시작한 러닝은 아니다(0117)');
end $$;
-- record_session 이 끝난 시각을 넘긴다 — 출발 전에 끝난 러닝은 방 번호 없이 기록된다
set role authenticated;
call pg_temp.login('10900000-0000-0000-0000-000000000003');
do $$
declare v_at timestamptz; v_sid bigint;
begin
  v_at := pg_temp.fx('at109')::timestamptz;
  select s.session_id into v_sid from public.record_session(v_at - interval '9 minutes', v_at - interval '3 minutes', 600, 360) s;
  perform pg_temp.ok(v_sid is not null and (select w.party_id is null from public.walk_sessions w where w.id = v_sid),
    '출발 전에 끝난 러닝을 올리면 방의 러닝이 되지 않는다(0109)');
end $$;
reset role;

-- ════════════════════════════════════════════════════════════════════
--  0112 거래소 매물 · 입찰 모두 거두기 · 앱 업데이트 보상(뽑기 5 + 상급 선물 1) · 나중에 보낼 알림 (2026-11-18)
-- ════════════════════════════════════════════════════════════════════
\echo ''
\echo '── 거래소 거두기 · 업데이트 보상 · 알림(0112) ─────────────────'
reset role;
call pg_temp.login(null);
select set_config('request.jwt.claims', '', false);
insert into auth.users (id, email) values
  ('11200000-0000-0000-0000-000000000001', 'reclaim-seller@test'),
  ('11200000-0000-0000-0000-000000000002', 'reclaim-buyer@test'),
  ('11200000-0000-0000-0000-000000000003', 'reclaim-both@test'),
  ('11200000-0000-0000-0000-000000000004', 'reclaim-quiet@test'),
  ('11200000-0000-0000-0000-000000000005', 'reclaim-none@test');
create or replace function pg_temp.shoe112(p_owner uuid) returns bigint
language plpgsql as $$
declare v bigint;
begin
  insert into public.market_sneakers (owner_id, faction, rarity, variant, level, durability, origin, model_id)
  values (p_owner, 'NONE', 'RARE', 3, 1, 100, 'PAID_DRAW', 1119)
  returning id into v;
  return v;
end $$;
-- 매물 · 입찰을 걸어 둔다(거래를 잠시 열고 — 운영처럼 멈춘 채로 거두는지도 본다)
update public.economy_settings set value = 'true'::jsonb where key = 'market_trading_enabled';
insert into fix (k, v) values
  ('s112a', pg_temp.shoe112('11200000-0000-0000-0000-000000000001')::text),
  ('s112b', pg_temp.shoe112('11200000-0000-0000-0000-000000000001')::text),
  ('s112c', pg_temp.shoe112('11200000-0000-0000-0000-000000000001')::text),
  ('s112d', pg_temp.shoe112('11200000-0000-0000-0000-000000000003')::text),
  ('s112e', pg_temp.shoe112('11200000-0000-0000-0000-000000000004')::text);
insert into public.market_listings (sneaker_id, seller_id, price, status) values
  (pg_temp.fx('s112a')::bigint, '11200000-0000-0000-0000-000000000001', 300, 'OPEN'),
  (pg_temp.fx('s112b')::bigint, '11200000-0000-0000-0000-000000000001', 320, 'OPEN'),
  (pg_temp.fx('s112c')::bigint, '11200000-0000-0000-0000-000000000001', 340, 'CANCELLED'),
  (pg_temp.fx('s112d')::bigint, '11200000-0000-0000-0000-000000000003', 360, 'OPEN'),
  (pg_temp.fx('s112e')::bigint, '11200000-0000-0000-0000-000000000004', 380, 'OPEN');
update public.market_sneakers set status = 'LISTED'
 where id in (pg_temp.fx('s112a')::bigint, pg_temp.fx('s112b')::bigint, pg_temp.fx('s112d')::bigint, pg_temp.fx('s112e')::bigint);
insert into public.sup_ledger (user_id, kind, amount, description) values
  ('11200000-0000-0000-0000-000000000002', 'EARN_EVENT', 1000, '검사'),
  ('11200000-0000-0000-0000-000000000003', 'EARN_EVENT', 1000, '검사');
insert into public.market_bids (buyer_id, faction, rarity, variant, min_level, price, model_id, status) values
  ('11200000-0000-0000-0000-000000000002', 'NONE', 'RARE', 3, 1, 100, null, 'OPEN'),
  ('11200000-0000-0000-0000-000000000002', 'NONE', 'RARE', 0, 1, 50.5, 1119, 'OPEN'),
  ('11200000-0000-0000-0000-000000000002', 'NONE', 'RARE', 3, 1, 70, null, 'FILLED'),
  ('11200000-0000-0000-0000-000000000003', 'NONE', 'RARE', 3, 1, 1234, null, 'OPEN');
insert into public.sup_ledger (user_id, kind, amount, description) values
  ('11200000-0000-0000-0000-000000000002', 'ESCROW_LOCK', -100, '구매 입찰'),
  ('11200000-0000-0000-0000-000000000002', 'ESCROW_LOCK', -50.5, '구매 입찰'),
  ('11200000-0000-0000-0000-000000000003', 'ESCROW_LOCK', -1234, '구매 입찰');
update public.economy_settings set value = 'false'::jsonb where key = 'market_trading_enabled';
insert into fix (k, v) values
  ('bal112b', pg_temp.bal('11200000-0000-0000-0000-000000000002')::text),
  ('bal112c', pg_temp.bal('11200000-0000-0000-0000-000000000003')::text);

do $$ begin
  perform pg_temp.ok(exists (select 1 from public.economy_settings where key = 'market_reclaim_20261118')
                     and exists (select 1 from public.economy_settings where key = 'update_reward_20261118'),
    '배포할 때 거두기 · 업데이트 보상을 한 번 했다고 적는다 — 다시 붙여넣어도 다시 하지 않는다(0112)');
  perform pg_temp.ok(not has_table_privilege('authenticated', 'economy.market_reclaim_20261118', 'select')
                     and not has_table_privilege('authenticated', 'economy.update_reward_20261118', 'select')
                     and not has_table_privilege('authenticated', 'economy.notice_sends', 'select'),
    '돌려받은 사람 · 보상 받은 사람 · 보낸 알림 표는 앱이 읽지 못한다(0112)');
end $$;

-- 처음 배포한 것처럼 표시를 지우고 한 번 돌린다
delete from public.economy_settings where key = 'market_reclaim_20261118';
do $$
declare v jsonb;
begin
  v := economy.market_reclaim_20261118();
  perform pg_temp.ok(v is not null and (v->>'listings')::int >= 4 and (v->>'bids')::int >= 3,
    '거두기 — 열린 매물 ' || (v->>'listings') || '개 · 입찰 ' || (v->>'bids') || '개(0112)');
  perform pg_temp.ok(not exists (select 1 from public.market_listings where status = 'OPEN')
                     and not exists (select 1 from public.market_bids where status = 'OPEN'),
    '열린 매물 · 열린 구매 입찰이 하나도 남지 않는다(0112)');
  perform pg_temp.ok((select bool_and(status = 'OWNED') from public.market_sneakers
                       where id in (pg_temp.fx('s112a')::bigint, pg_temp.fx('s112b')::bigint, pg_temp.fx('s112d')::bigint,
                                    pg_temp.fx('s112e')::bigint))
                     and (select owner_id from public.market_sneakers where id = pg_temp.fx('s112a')::bigint)
                         = '11200000-0000-0000-0000-000000000001',
    '내린 매물의 신발은 주인에게 그대로 돌아온다(OWNED)(0112)');
  perform pg_temp.ok((select bool_and(status = 'CANCELLED' and closed_at is not null) from public.market_listings
                       where sneaker_id in (pg_temp.fx('s112a')::bigint, pg_temp.fx('s112b')::bigint)),
    '매물은 사람이 거둔 것처럼 CANCELLED · 닫은 시각(0112)');
  perform pg_temp.ok(pg_temp.bal('11200000-0000-0000-0000-000000000002') = pg_temp.fx('bal112b')::numeric + 150.5
                     and pg_temp.bal('11200000-0000-0000-0000-000000000003') = pg_temp.fx('bal112c')::numeric + 1234,
    '입찰에 묶였던 SUP 를 모두 돌려받는다(0112)');
  perform pg_temp.ok((select count(*) from public.sup_ledger
                       where user_id = '11200000-0000-0000-0000-000000000002' and kind = 'ESCROW_UNLOCK'
                         and description = '구매 입찰 취소') = 2,
    '원장 줄은 사람이 입찰을 거둔 것과 같다(ESCROW_UNLOCK · 구매 입찰 취소)(0112)');
  perform pg_temp.ok((select status from public.market_bids
                       where buyer_id = '11200000-0000-0000-0000-000000000002' and price = 70) = 'FILLED',
    '이미 끝난 입찰 · 매물은 건드리지 않는다(0112)');
  perform pg_temp.ok((select listings = 2 and bids = 0 and refunded = 0 from economy.market_reclaim_20261118
                       where user_id = '11200000-0000-0000-0000-000000000001')
                     and (select listings = 0 and bids = 2 and refunded = 150.5 from economy.market_reclaim_20261118
                           where user_id = '11200000-0000-0000-0000-000000000002')
                     and (select listings = 1 and bids = 1 and refunded = 1234 from economy.market_reclaim_20261118
                           where user_id = '11200000-0000-0000-0000-000000000003')
                     and not exists (select 1 from economy.market_reclaim_20261118
                                      where user_id = '11200000-0000-0000-0000-000000000005'),
    '돌려받은 사람마다 매물 · 입찰 · SUP 를 적는다(0112)');
  perform pg_temp.ok(exists (select 1 from public.admin_audit where action = 'market_reclaim'),
    '거두기는 운영 기록에 남는다(0112)');
  perform pg_temp.ok(economy.market_reclaim_20261118() is null
                     and pg_temp.bal('11200000-0000-0000-0000-000000000002') = pg_temp.fx('bal112b')::numeric + 150.5,
    '두 번째는 아무것도 하지 않는다(0112)');
  perform pg_temp.ok(not exists (select 1 from public.push_outbox where kind = 'MARKET_RECLAIMED'),
    '거둘 때는 알림을 보내지 않는다(0112)');
end $$;
-- 앱이 부르는 거두기는 그대로 — 남의 매물은 거두지 못한다
set role authenticated;
call pg_temp.login('11200000-0000-0000-0000-000000000005');
do $$
declare v_listing bigint := (select id from public.market_listings where sneaker_id = pg_temp.fx('s112a')::bigint);
begin
  begin
    perform public.market_cancel_listing(v_listing);
    perform pg_temp.ok(false, '남의 매물은 거두지 못해야 한다(0112)');
  exception when others then
    perform pg_temp.ok(sqlstate = '42501', '앱의 거두기는 예전처럼 내 매물만(42501)(0112)');
  end;
end $$;
reset role;
call pg_temp.login(null);

-- 알림: 받을 폰이 있는 사람에게 한 번 · 폰이 없거나 푸시를 끈 사람은 적어 두지 않는다
insert into public.push_tokens (token, user_id, locale) values
  ('fcm-token-reclaim-seller-0001', '11200000-0000-0000-0000-000000000001', 'ko'),
  ('fcm-token-reclaim-buyer-00002', '11200000-0000-0000-0000-000000000002', 'en'),
  ('fcm-token-reclaim-quiet-00004', '11200000-0000-0000-0000-000000000004', 'ko');
insert into public.notify_prefs (user_id, push) values ('11200000-0000-0000-0000-000000000004', false);
do $$
declare v_n int;
begin
  v_n := economy.notice_send('MARKET_RECLAIMED');
  perform pg_temp.ok(v_n >= 2, '돌려받은 사람에게 알림을 넣는다 — ' || v_n || '명(0112)');
  perform pg_temp.ok((select count(*) from public.push_outbox
                       where user_id = '11200000-0000-0000-0000-000000000001' and kind = 'MARKET_RECLAIMED' and link = 'shoes'
                         and args->>'listings' = '2' and args->>'bids' = '0') = 1
                     and (select count(*) from public.push_outbox
                           where user_id = '11200000-0000-0000-0000-000000000002' and kind = 'MARKET_RECLAIMED'
                             and args->>'bids' = '2' and args->>'sup' = '150.5' and args->>'listings' = '0') = 1,
    '알림은 신발 탭으로 — 돌려받은 매물 · 입찰 · SUP 를 싣는다(0112)');
  perform pg_temp.ok(not exists (select 1 from public.push_outbox where kind = 'MARKET_RECLAIMED'
                                   and user_id in ('11200000-0000-0000-0000-000000000003', '11200000-0000-0000-0000-000000000004'))
                     and not exists (select 1 from economy.notice_sends
                                      where user_id in ('11200000-0000-0000-0000-000000000003', '11200000-0000-0000-0000-000000000004')),
    '폰이 없거나 푸시를 끈 사람에게는 넣지 않고 적어 두지도 않는다(0112)');
  perform pg_temp.ok(economy.notice_send('MARKET_RECLAIMED') = 0
                     and (select count(*) from public.push_outbox
                           where user_id = '11200000-0000-0000-0000-000000000001' and kind = 'MARKET_RECLAIMED') = 1,
    '다시 불러도 같은 사람에게 두 번 가지 않는다(0112)');
end $$;
insert into public.push_tokens (token, user_id, locale) values
  ('fcm-token-reclaim-both-000003', '11200000-0000-0000-0000-000000000003', 'ja');
-- 넣기와 세기를 한 문장에 두면 세는 쪽이 넣기 전 모습을 본다 — 따로 부른다
do $$
declare v_n int;
begin
  v_n := economy.notice_send('MARKET_RECLAIMED');
  perform pg_temp.ok(v_n = 1
                     and (select count(*) from public.push_outbox
                           where user_id = '11200000-0000-0000-0000-000000000003' and kind = 'MARKET_RECLAIMED'
                             and args->>'sup' = '1,234') = 1,
    '그 사이 폰을 등록한 사람에게만 간다 · SUP 는 천 단위 쉼표(0112)');
end $$;
-- 운영자 함수 — 운영자 · SQL Editor 만, 모르는 알림은 22023
set role authenticated;
call pg_temp.login('11200000-0000-0000-0000-000000000005');
call pg_temp.must_fail($q$ select public.admin_notice_send('MARKET_RECLAIMED') $q$, '운영자가 아니면 알림을 보내지 못한다(0112)');
reset role;
call pg_temp.login(null);
do $$
declare v_n int;
begin
  v_n := public.admin_notice_send('MARKET_RECLAIMED');
  perform pg_temp.ok(v_n = 0
                     and exists (select 1 from public.admin_audit where action = 'notice_send' and target = 'MARKET_RECLAIMED'),
    'SQL Editor(로그인 없는 postgres)에서 보낸다 — 운영 기록에 남는다(0112)');
  begin
    perform public.admin_notice_send('NOPE');
    perform pg_temp.ok(false, '모르는 알림은 거절해야 한다(0112)');
  exception when others then
    perform pg_temp.ok(sqlstate = '22023', '모르는 알림은 22023 으로 거절(0112)');
  end;
  perform pg_temp.ok(not has_function_privilege('anon', 'public.admin_notice_send(text)', 'execute')
                     and not has_function_privilege('authenticated', 'economy.notice_send(text)', 'execute'),
    '알림 보내기는 앱 · 방문자가 부르지 못한다(0112)');
end $$;

-- ── 업데이트 보상: 2026-11-18 00:00(한국) 전에 코드를 넣은 계정만 ─────────
insert into auth.users (id, email) values
  ('11200000-0000-0000-0000-00000000000a', 'reward-code@test'),
  ('11200000-0000-0000-0000-00000000000b', 'reward-late@test'),
  ('11200000-0000-0000-0000-00000000000c', 'reward-legacy@test'),
  ('11200000-0000-0000-0000-00000000000d', 'reward-blocked@test'),
  ('11200000-0000-0000-0000-00000000000e', 'reward-admin@test'),
  ('11200000-0000-0000-0000-00000000000f', 'reward-nosync@test');
insert into economy.access_codes (code, kind, max_uses) values ('UPDATE112', 'ADMIN', 100) on conflict (code) do nothing;
insert into economy.access_grants (user_id, source, code, granted_at, revoked_at) values
  ('11200000-0000-0000-0000-00000000000a', 'CODE', 'UPDATE112', timestamptz '2026-11-17 23:59:59+09', null),
  ('11200000-0000-0000-0000-00000000000b', 'CODE', 'UPDATE112', timestamptz '2026-11-18 00:00:00+09', null),
  ('11200000-0000-0000-0000-00000000000c', 'LEGACY', null, timestamptz '2026-10-28 12:00+09', null),
  ('11200000-0000-0000-0000-00000000000d', 'CODE', 'UPDATE112', timestamptz '2026-11-01 12:00+09', timestamptz '2026-11-10 12:00+09'),
  ('11200000-0000-0000-0000-00000000000e', 'ADMIN', null, timestamptz '2026-11-01 12:00+09', null),
  ('11200000-0000-0000-0000-00000000000f', 'CODE', 'UPDATE112', timestamptz '2026-11-02 12:00+09', null);
insert into public.draw_grants (user_id, kind, granted, used) values
  ('11200000-0000-0000-0000-00000000000a', 'FREE', 10, 3),
  ('11200000-0000-0000-0000-00000000000b', 'FREE', 10, 0),
  ('11200000-0000-0000-0000-00000000000c', 'FREE', 10, 0),
  ('11200000-0000-0000-0000-00000000000d', 'FREE', 10, 0),
  ('11200000-0000-0000-0000-00000000000e', 'FREE', 10, 0);
delete from public.economy_settings where key = 'update_reward_20261118';
do $$
declare v_n int;
begin
  v_n := economy.update_reward_20261118();
  perform pg_temp.ok(v_n >= 2, '업데이트 보상 — ' || v_n || '명(0112)');
  perform pg_temp.ok((select granted = 15 and used = 3 from public.draw_grants
                       where user_id = '11200000-0000-0000-0000-00000000000a' and kind = 'FREE')
                     and (select granted = 1 and used = 0 from public.draw_grants
                           where user_id = '11200000-0000-0000-0000-00000000000a' and kind = 'GIFT'),
    '코드를 넣은 계정: 무료 뽑기 +5 · 상급 뽑기 선물 1(0112)');
  perform pg_temp.ok((select granted from public.draw_grants
                       where user_id = '11200000-0000-0000-0000-00000000000f' and kind = 'FREE') = 15
                     and (select granted from public.draw_grants
                           where user_id = '11200000-0000-0000-0000-00000000000f' and kind = 'GIFT') = 1,
    '아직 첫 동기화를 못 한 계정은 가입 선물 10회 + 5 — 가입 선물을 잃지 않는다(0112)');
  perform pg_temp.ok(not exists (select 1 from public.draw_grants where kind = 'GIFT' and user_id in (
                       '11200000-0000-0000-0000-00000000000b', '11200000-0000-0000-0000-00000000000c',
                       '11200000-0000-0000-0000-00000000000d', '11200000-0000-0000-0000-00000000000e'))
                     and (select bool_and(granted = 10) from public.draw_grants where kind = 'FREE' and user_id in (
                       '11200000-0000-0000-0000-00000000000b', '11200000-0000-0000-0000-00000000000c',
                       '11200000-0000-0000-0000-00000000000d', '11200000-0000-0000-0000-00000000000e')),
    '18일 00시부터 넣은 코드 · 배포 때 있던 계정(LEGACY) · 막힌 계정 · 운영자가 준 권한은 받지 않는다(0112)');
  perform pg_temp.ok((select count(*) from economy.update_reward_20261118
                       where user_id in ('11200000-0000-0000-0000-00000000000a', '11200000-0000-0000-0000-00000000000f')
                         and free = 5 and premium = 1) = 2
                     and not exists (select 1 from economy.update_reward_20261118 where user_id = '11200000-0000-0000-0000-00000000000b'),
    '받은 사람을 적어 둔다 — 나중에 보낼 알림이 읽는다(0112)');
  perform pg_temp.ok(economy.update_reward_20261118() is null
                     and (select granted from public.draw_grants
                           where user_id = '11200000-0000-0000-0000-00000000000a' and kind = 'FREE') = 15,
    '두 번째는 주지 않는다(0112)');
end $$;

-- 상급 뽑기 선물 — 지갑 없이, 체인이 멈춰도. 다 쓰면 예전과 같은 거절
set role authenticated;
call pg_temp.login('11200000-0000-0000-0000-00000000000a');
do $$
declare r record; v_id bigint;
begin
  select * into r from public.draw_status_v2();
  perform pg_temp.ok(r.reward_left = 1 and not r.wallet_linked and r.signup_left = 12 and r.gift_left = 0 and r.run_left = 0,
    '뽑기 현황 2판에 선물 상급 뽑기 수(reward_left) — 나머지 칸은 draw_status 그대로(0112)');
  v_id := public.premium_draw();
  perform pg_temp.ok((select origin = 'BONUS_DRAW' and rarity <> 'COMMON' and genesis_no is null
                        from public.my_sneakers() where id = v_id),
    '지갑 없이 선물로 상급 뽑기 — 상급 표(레어 이상)에서 굴린다(0112)');
  select * into r from public.draw_status_v2();
  perform pg_temp.ok(r.reward_left = 0, '선물을 쓰면 reward_left 가 준다(0112)');
end $$;
do $$ begin
  perform public.premium_draw();
  perform pg_temp.ok(false, '선물을 다 쓰면 지갑 없이는 상급 뽑기를 못 해야 한다(0112)');
exception when others then
  perform pg_temp.ok(sqlstate = '23514' and sqlerrm like '%지갑%', '선물이 없으면 예전과 같은 거절(지갑 연결)(0112)');
end $$;
reset role;
update public.economy_settings set value = 'true'::jsonb where key = 'chain_paused';
set role authenticated;
call pg_temp.login('11200000-0000-0000-0000-00000000000f');
do $$ begin
  perform pg_temp.ok(public.premium_draw() is not null, '체인 작업이 멈춰 있어도 선물 상급 뽑기는 된다(0112)');
end $$;
reset role;
update public.economy_settings set value = 'false'::jsonb where key = 'chain_paused';
-- 지갑을 연결한 사람도 선물부터 — 예전 첫 연결 선물(BONUS) 줄은 그 뒤에(0137 부터는 새로 생기지 않는다 — 남은 줄을 흉내 낸다)
insert into public.draw_grants as d (user_id, kind, granted) values ('f9f9f9f9-f9f9-f9f9-f9f9-f9f9f9f9f9f9', 'BONUS', 1)
on conflict (user_id, kind) do update set granted = d.granted + 1;
insert into public.draw_grants as d (user_id, kind, granted) values ('f9f9f9f9-f9f9-f9f9-f9f9-f9f9f9f9f9f9', 'GIFT', 1)
on conflict (user_id, kind) do update set granted = d.granted + 1;
set role authenticated;
call pg_temp.login('f9f9f9f9-f9f9-f9f9-f9f9-f9f9f9f9f9f9');
do $$
declare r record;
begin
  select * into r from public.draw_status_v2();
  perform pg_temp.ok(r.wallet_linked and r.gift_left = 1 and r.reward_left = 1, '지갑 연결 · 첫 연결 선물 1 · 선물 1(0112)');
  perform public.premium_draw();
  select * into r from public.draw_status_v2();
  perform pg_temp.ok(r.gift_left = 1 and r.reward_left = 0, '선물을 먼저 쓴다 — 첫 연결 선물은 그대로(0112)');
  perform public.premium_draw();
  select * into r from public.draw_status_v2();
  perform pg_temp.ok(r.gift_left = 0 and r.reward_left = 0, '그다음은 예전처럼 지갑 혜택(0112)');
end $$;
reset role;
do $$ begin
  perform pg_temp.ok(not has_function_privilege('anon', 'public.draw_status_v2()', 'execute')
                     and has_function_privilege('authenticated', 'public.draw_status_v2()', 'execute'),
    '뽑기 현황 2판은 로그인한 사람만(0112)');
  perform pg_temp.ok((select pg_get_constraintdef(c.oid) like '%GIFT%' and c.convalidated
                        from pg_constraint c where c.conname = 'draw_grants_kind_check'),
    '뽑기 권리 종류에 GIFT — 마지막 목록은 기존 줄까지 검사한다(0112)');
end $$;

-- 업데이트 보상 알림 — 뽑기로
insert into public.push_tokens (token, user_id, locale) values
  ('fcm-token-reward-code-00000a', '11200000-0000-0000-0000-00000000000a', 'zh');
do $$
declare v_n int;
begin
  v_n := economy.notice_send('UPDATE_REWARD');
  perform pg_temp.ok(v_n >= 1
                     and (select count(*) from public.push_outbox
                           where user_id = '11200000-0000-0000-0000-00000000000a' and kind = 'UPDATE_REWARD' and link = 'draw'
                             and args->>'free' = '5' and args->>'premium' = '1') = 1
                     and not exists (select 1 from public.push_outbox where kind = 'UPDATE_REWARD'
                                       and user_id = '11200000-0000-0000-0000-00000000000b'),
    '업데이트 보상 알림은 받은 사람에게만 · 뽑기로 · 받은 수를 싣는다(0112)');
  perform pg_temp.ok(economy.notice_send('UPDATE_REWARD') = 0, '업데이트 보상 알림도 한 사람에게 한 번(0112)');
end $$;
reset role;

-- ════════════════════════════════════════════════════════════════════
--  0113 베타 초대 코드 — 하루 1개 · 지난 168시간에 3개 (2026-11-18)
-- ════════════════════════════════════════════════════════════════════
\echo '── 베타 초대 코드 하루 1개 · 7일에 3개(0113) ─────────────'
reset role;
call pg_temp.login(null);
select set_config('request.jwt.claims', '', false);
select set_config('request.path', '', false);
-- 하루 개수 3 → 1 은 한 번만, 그리고 0079 기본값(3) 그대로일 때만 — 운영자가 정한 값은 다음 배포가 덮지 않는다
-- (바꾸는 함수와 읽는 함수를 한 문장에 두면 읽는 쪽이 바꾸기 전 값을 본다 — 나눠 부른다)
do $$
declare v_changed boolean;
begin
  perform pg_temp.ok(economy.setting_num('access_user_weekly_codes') = 3
                     and exists (select 1 from public.economy_settings where key = 'access_daily_codes_0113'),
    '7일 한도 설정은 3 · 하루 개수 바꾸기는 이미 한 번 했다(0113)');
  delete from public.economy_settings where key = 'access_daily_codes_0113';
  update public.economy_settings set value = '3' where key = 'access_user_daily_codes';
  v_changed := economy.access_daily_codes_0113();
  perform pg_temp.ok(v_changed and economy.setting_num('access_user_daily_codes') = 1,
    '0079 기본값 3 그대로면 하루 1개로 바꾼다(0113)');
  update public.economy_settings set value = '3' where key = 'access_user_daily_codes';
  v_changed := economy.access_daily_codes_0113();
  perform pg_temp.ok(not v_changed and economy.setting_num('access_user_daily_codes') = 3,
    '바꾼 뒤 운영자가 다시 3 으로 돌리면 다시 올려도 덮지 않는다(0113)');
  delete from public.economy_settings where key = 'access_daily_codes_0113';
  update public.economy_settings set value = '5' where key = 'access_user_daily_codes';
  v_changed := economy.access_daily_codes_0113();
  perform pg_temp.ok(not v_changed and economy.setting_num('access_user_daily_codes') = 5
                     and exists (select 1 from public.economy_settings where key = 'access_daily_codes_0113'),
    '운영자가 이미 다른 값(5)으로 바꿨으면 그대로 둔다(0113)');
  update public.economy_settings set value = '1' where key = 'access_user_daily_codes';
end $$;

insert into auth.users (id, email) values
  ('a1130000-0000-0000-0000-000000000001', 'quota1@test'),
  ('a1130000-0000-0000-0000-000000000002', 'quota2@test');
insert into economy.access_grants (user_id, source) values ('a1130000-0000-0000-0000-000000000001', 'ADMIN');
select public.admin_access_mode_set('CLOSED_BETA');

-- 다음에 거절할 때의 코드 · 갈래 · 다음 시각 — 함수가 거절하지 않으면 state 는 null
create or replace function pg_temp.issue113() returns jsonb
language plpgsql as $$
declare v_state text; v_hint text; v_msg text; v_detail text;
begin
  begin
    perform public.access_code_issue_v2();
  exception when others then
    get stacked diagnostics v_state = returned_sqlstate, v_hint = pg_exception_hint, v_msg = message_text,
                            v_detail = pg_exception_detail;
  end;
  return jsonb_build_object('state', v_state, 'hint', v_hint, 'message', v_msg, 'detail', v_detail);
end $$;

call pg_temp.as_app('a1130000-0000-0000-0000-000000000001', '/rpc/access_code_issue_v2');
do $$
declare s jsonb; v jsonb; r jsonb;
begin
  s := public.access_status();
  perform pg_temp.ok((s ->> 'can_issue')::boolean and (s ->> 'daily_limit')::int = 1 and (s ->> 'weekly_limit')::int = 3
                     and (s ->> 'left_today')::int = 1 and (s ->> 'left_week')::int = 3 and (s ->> 'left')::int = 1
                     and s ->> 'next_at' is null and s ->> 'limited_by' is null,
    format('상태에 오늘 · 7일 남은 수(%s)(0113)', s));
  v := public.access_code_issue_v2();
  perform pg_temp.ok(v ->> 'code' ~ '^[A-Z0-9]{4}-[A-Z0-9]{4}$' and (v ->> 'left_today')::int = 0 and (v ->> 'left_week')::int = 2,
    format('새 앱 코드 만들기 — 만든 뒤 남은 수도 함께(%s)(0113)', v));
  insert into fix (k, v) values ('q113_1', v ->> 'code');
  r := pg_temp.issue113();
  perform pg_temp.ok(r ->> 'state' = '23514' and r ->> 'hint' = 'daily_limit' and r ->> 'message' like '%하루 1개%',
    format('하루 1개 — 둘째는 23514 로 거절(%s)(0113)', r));
  perform pg_temp.ok(public.access_code_issue() ->> 'error' = 'daily_limit', '예전 앱 함수는 지금처럼 답 안의 daily_limit(0113)');
  s := public.access_status();
  perform pg_temp.ok((s ->> 'left')::int = 0 and s ->> 'limited_by' = 'DAY'
                     and (s ->> 'next_at')::timestamptz = economy.game_day_start(economy.game_day(now()) + 1),
    format('하루가 막히면 다음 시각은 내일 00시(한국)(%s)(0113)', s));
end $$;

-- 지난 168시간에 셋 — 하루가 바뀌어도 7일이 막는다
do $$
declare s jsonb; v jsonb; r jsonb; v_first timestamptz;
begin
  update economy.access_codes set created_at = now() - interval '100 hours' where code = economy.access_norm(pg_temp.fx('q113_1'));
  v := public.access_code_issue_v2();
  insert into fix (k, v) values ('q113_2', v ->> 'code');
  update economy.access_codes set created_at = now() - interval '50 hours' where code = economy.access_norm(v ->> 'code');
  v := public.access_code_issue_v2();
  insert into fix (k, v) values ('q113_3', v ->> 'code');
  perform pg_temp.ok(v ->> 'code' is not null and (v ->> 'issued_week')::int = 3 and (v ->> 'left_week')::int = 0,
    format('하루 하나씩 세 번(%s)(0113)', v));
  v_first := (select created_at from economy.access_codes where code = economy.access_norm(pg_temp.fx('q113_1')));
  s := public.access_status();
  perform pg_temp.ok(s ->> 'limited_by' = 'WEEK' and (s ->> 'next_at')::timestamptz = v_first + interval '168 hours',
    format('둘 다 막히면 늦은 쪽 — 가장 오래된 코드 + 168시간(%s)(0113)', s));
  r := pg_temp.issue113();
  perform pg_temp.ok(r ->> 'state' = '23514' and r ->> 'hint' = 'weekly_limit' and r ->> 'message' like '%7일 동안 3개%'
                     and r ->> 'message' like '%부터 다시%' and (r ->> 'detail')::timestamptz = v_first + interval '168 hours',
    format('7일 셋 — 23514 와 다시 만들 수 있는 시각(%s)(0113)', r));
  perform pg_temp.ok(public.access_code_issue() ->> 'error' = 'weekly_limit', '예전 앱 함수는 weekly_limit(0113)');
  -- 오늘 만든 것이 없어도(내일이 되었다) 7일이 막는다
  update economy.access_codes set created_at = now() - interval '30 hours' where code = economy.access_norm(pg_temp.fx('q113_3'));
  s := public.access_status();
  perform pg_temp.ok((s ->> 'left_today')::int = 1 and (s ->> 'left_week')::int = 0 and (s ->> 'left')::int = 0
                     and s ->> 'limited_by' = 'WEEK' and (s ->> 'next_at')::timestamptz = v_first + interval '168 hours',
    format('하루가 바뀌어도 지난 168시간에 셋이면 막힌다(%s)(0113)', s));
  r := pg_temp.issue113();
  perform pg_temp.ok(r ->> 'hint' = 'weekly_limit', '— 만들기도 weekly_limit 로 거절(0113)');
  -- 가장 오래된 코드가 168시간을 넘기면 한 자리가 열린다
  update economy.access_codes set created_at = now() - interval '169 hours' where code = economy.access_norm(pg_temp.fx('q113_1'));
  s := public.access_status();
  perform pg_temp.ok((s ->> 'issued_week')::int = 2 and (s ->> 'left')::int = 1 and s ->> 'next_at' is null,
    format('굴러가는 7일 — 168시간이 지난 코드는 세지 않는다(%s)(0113)', s));
  v := public.access_code_issue_v2();
  perform pg_temp.ok(v ->> 'code' is not null, '한 자리가 열리면 다시 만든다(0113)');
  perform pg_temp.ok((select count(*) = 4 and bool_and(status = 'OPEN') from public.my_access_codes()),
    '이미 만든 코드는 그대로 쓸 수 있다 — 세는 창 밖으로 나가도(0113)');
end $$;
call pg_temp.as_app('a1130000-0000-0000-0000-000000000002', '/rpc/access_redeem');
do $$ begin
  perform pg_temp.ok((public.access_redeem(pg_temp.fx('q113_1')) ->> 'ok')::boolean, '168시간 전에 만든 코드로도 들어온다(0113)');
end $$;

-- 운영자가 7일 한도를 낮추면 다음 시각은 (만든 수 − 한도 + 1)번째로 오래된 코드 + 168시간 · 0 이면 만들 수 없다
call pg_temp.as_app('a1130000-0000-0000-0000-000000000001', '/rpc/access_status');
update public.economy_settings set value = '2' where key = 'access_user_weekly_codes';
do $$
declare s jsonb; r jsonb; v_second timestamptz;
begin
  v_second := (select created_at from economy.access_codes where code = economy.access_norm(pg_temp.fx('q113_3')));
  s := public.access_status();
  perform pg_temp.ok((s ->> 'issued_week')::int = 3 and (s ->> 'left_week')::int = 0
                     and (s ->> 'next_at')::timestamptz = v_second + interval '168 hours',
    format('한도 2 · 창 안에 셋 — 둘째로 오래된 코드 + 168시간(%s)(0113)', s));
  update public.economy_settings set value = '0' where key = 'access_user_weekly_codes';
  s := public.access_status();
  perform pg_temp.ok(not (s ->> 'can_issue')::boolean and s ->> 'next_at' is null and s ->> 'limited_by' is null,
    format('7일 한도 0 — 만들 수 없다(%s)(0113)', s));
  r := pg_temp.issue113();
  perform pg_temp.ok(r ->> 'state' = '42501' and r ->> 'hint' = 'not_allowed', format('권한 없음은 42501(%s)(0113)', r));
  perform pg_temp.ok(public.access_code_issue() ->> 'error' = 'not_allowed', '예전 앱 함수는 not_allowed(0113)');
end $$;
update public.economy_settings set value = '3' where key = 'access_user_weekly_codes';
set role authenticated;
call pg_temp.as_app('a1130000-0000-0000-0000-000000000001', '/rpc/access_code_issue_v2');
call pg_temp.must_fail($q$ select economy.access_code_issue_core('a1130000-0000-0000-0000-000000000001') $q$,
  '한도를 건너뛰는 안쪽 함수는 앱이 부르지 못한다(0113)');
reset role;
call pg_temp.login(null);
select set_config('request.jwt.claims', '', false);
select set_config('request.path', '', false);
select public.admin_access_mode_set('OPEN');

-- ════════════════════════════════════════════════════════════════════
--  0114 운영자 페이지 보안 — 세션 · 키 기한 · 로그인 잠금 · 다시 확인 · 하루 한도 (2026-11-18)
-- ════════════════════════════════════════════════════════════════════
\echo ''
\echo '── 운영자 페이지 보안(0114) ─────────────────────────────────'
reset role;
call pg_temp.login(null);
select set_config('request.jwt.claims', '', false);
select set_config('request.headers', '', false);
delete from economy.ops_login_fails;
delete from economy.ops_login_locks;
insert into auth.users (id, email, raw_user_meta_data) values
  ('11400000-0000-0000-0000-000000000001', 'ops114a@test.com', '{"full_name":"보안러너"}'),
  ('11400000-0000-0000-0000-000000000002', 'ops114b@test.com', '{"full_name":"보안러너둘"}');
insert into fix (k, v) select 'key114', economy.ops_key_new('보안 검사');
insert into fix (k, v) select 'key114week', economy.ops_key_new('일주일 키', 7);
insert into fix (k, v) select 'key114other', economy.ops_key_new('다른 운영자');
do $$ begin
  perform pg_temp.ok(has_function_privilege('anon', 'public.ops_login(text)', 'execute')
                     and has_function_privilege('anon', 'public.ops_logout(text)', 'execute')
                     and not has_function_privilege('anon', 'economy.ops_key_new(text, int)', 'execute')
                     and not has_function_privilege('anon', 'economy.ops_session_of(text)', 'execute')
                     and not has_function_privilege('anon', 'economy.ops_confirm(economy.ops_sessions, text, text, boolean)', 'execute')
                     and not has_table_privilege('anon', 'economy.ops_sessions', 'select')
                     and not has_table_privilege('anon', 'economy.ops_login_fails', 'select')
                     and not has_table_privilege('anon', 'economy.ops_secret', 'select'),
    '로그인 · 로그아웃만 열려 있고 세션 · 실패 기록 · 소금은 서버만(0114)');
  perform pg_temp.ok((select expires_at between now() + interval '29 days 23 hours' and now() + interval '30 days 1 minute'
                        from economy.ops_keys where label = '보안 검사')
                     and (select expires_at between now() + interval '6 days 23 hours' and now() + interval '7 days 1 minute'
                            from economy.ops_keys where label = '일주일 키'),
    '키 기한 — 예전 한 칸 호출은 30일 · 날 수를 정하면 그만큼(0114)');
  perform pg_temp.ok(not exists (select 1 from economy.ops_keys where expires_at is null), '모든 키에 기한이 있다(0114)');
  perform pg_temp.ok((select count(*) = 3 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                       where n.nspname = 'public' and p.proname in ('ops_item_grant', 'ops_grant_revoke', 'ops_event_start'))
                     and (select provolatile = 'v' from pg_proc where oid = 'public.ops_overview(text)'::regprocedure)
                     and (select provolatile = 'v' from pg_proc where oid = 'public.ops_user_find(text, text)'::regprocedure),
    '운영자 함수는 하나씩(예전 칸 수는 지웠다) · 세션 시각을 고치는 함수는 stable 이 아니다(0114)');
end $$;
call pg_temp.must_fail($q$select economy.ops_key_new('너무 긴 키', 400)$q$, '키 기한은 365일까지(0114)');

-- 세션: 로그인 · 한눈에 · 로그아웃
select set_config('request.headers', '{"cf-connecting-ip": "203.0.113.41"}', false);
set role anon;
do $$
declare
  v_key text := pg_temp.fx('key114');
  v_s text;
  r jsonb;
begin
  call pg_temp.must_fail(format($q$select public.ops_overview(%L)$q$, v_key), '키를 그대로 보내면 운영자 함수가 받지 않는다 — 로그인한 세션만(0114)');
  r := public.ops_login(' ' || v_key || ' ');
  perform pg_temp.ok((r->>'ok')::boolean and r->>'actor' = '보안 검사' and length(r->>'session') = 64 and r->>'session' <> v_key
                     and (r->>'expires_at')::timestamptz between now() + interval '7 hours 59 minutes' and now() + interval '8 hours 1 minute'
                     and (r->>'idle_min')::int = 30 and (r->>'key_expires_at')::timestamptz > now() + interval '29 days',
    '키로 로그인하면 8시간짜리 세션 번호(0114)');
  v_s := r->>'session';
  insert into fix (k, v) values ('s114', v_s);
  r := public.ops_overview(v_s);
  perform pg_temp.ok(r->>'actor' = '보안 검사' and (r->'cap'->>'limit')::int = 5000 and (r->'cap'->>'left')::int = 5000
                     and (r->'confirm'->>'recipients')::int = 200 and (r->'confirm'->>'mult')::numeric = 3
                     and (r->'confirm'->>'hours')::numeric = 48 and r->'session'->>'expires_at' is not null,
    '세션으로 한눈에 — 하루 한도 · 다시 확인 기준 · 세션 기한(0114)');
  perform pg_temp.ok(jsonb_typeof(public.ops_user_find(v_s, 'ops114')) = 'array', '세션으로 사람 찾기(0114)');
  perform pg_temp.ok((public.ops_logout(v_s)->>'ok')::boolean, '로그아웃(0114)');
  call pg_temp.must_fail(format($q$select public.ops_overview(%L)$q$, v_s), '로그아웃한 세션은 받지 않는다(0114)');
  call pg_temp.must_fail(format($q$select public.ops_user_find(%L, 'ops114')$q$, v_s), '로그아웃한 세션으로는 사람도 못 찾는다(0114)');
  perform pg_temp.ok((public.ops_logout(v_s)->>'ok')::boolean and (public.ops_logout('없는 세션')->>'ok')::boolean,
    '로그아웃은 몇 번을 불러도 된다(0114)');
end $$;
reset role;
do $$ begin
  perform pg_temp.ok(not exists (select 1 from economy.ops_sessions where token_hash = pg_temp.fx('s114'))
                     and exists (select 1 from economy.ops_sessions
                                  where token_hash = encode(sha256(convert_to(pg_temp.fx('s114'), 'UTF8')), 'hex') and ended_why = 'logout'),
    '서버에는 세션 번호의 해시만 남는다(0114)');
  perform pg_temp.ok(exists (select 1 from public.admin_audit where action = 'ops_login' and detail->>'by' = '보안 검사')
                     and exists (select 1 from public.admin_audit where action = 'ops_logout' and detail->>'by' = '보안 검사')
                     and not exists (select 1 from public.admin_audit
                                      where action like 'ops%' and (detail::text like '%' || pg_temp.fx('key114') || '%'
                                                                    or detail::text like '%' || pg_temp.fx('s114') || '%')),
    '로그인 · 로그아웃은 감사 기록에 — 키 · 세션 번호는 없이(0114)');
end $$;

-- 세션 기한: 30분 쉼 · 8시간 · 쓰면 다시 30분
set role anon;
do $$ begin
  insert into fix (k, v) values ('s114idle', public.ops_login(pg_temp.fx('key114'))->>'session');
  insert into fix (k, v) values ('s114old', public.ops_login(pg_temp.fx('key114'))->>'session');
  insert into fix (k, v) values ('s114fresh', public.ops_login(pg_temp.fx('key114'))->>'session');
end $$;
reset role;
update economy.ops_sessions set last_used_at = now() - interval '31 minutes' where token_hash = economy.ops_hash(pg_temp.fx('s114idle'));
update economy.ops_sessions set created_at = now() - interval '9 hours', expires_at = now() - interval '1 hour'
 where token_hash = economy.ops_hash(pg_temp.fx('s114old'));
update economy.ops_sessions set last_used_at = now() - interval '25 minutes' where token_hash = economy.ops_hash(pg_temp.fx('s114fresh'));
set role anon;
do $$ begin
  call pg_temp.must_fail(format($q$select public.ops_overview(%L)$q$, pg_temp.fx('s114idle')), '30분 넘게 쓰지 않은 세션은 끝난다(0114)');
  call pg_temp.must_fail(format($q$select public.ops_overview(%L)$q$, pg_temp.fx('s114old')), '8시간이 지난 세션은 끝난다(0114)');
  perform pg_temp.ok(public.ops_overview(pg_temp.fx('s114fresh'))->>'actor' = '보안 검사', '25분 쉰 세션은 아직 된다(0114)');
end $$;
reset role;
do $$ begin
  perform pg_temp.ok((select last_used_at > now() - interval '1 minute' from economy.ops_sessions
                       where token_hash = economy.ops_hash(pg_temp.fx('s114fresh'))),
    '쓰면 30분이 다시 시작된다(0114)');
end $$;

-- 키 기한 · 막은 키 — 그 키의 세션도 바로 끝난다
set role anon;
do $$ begin
  insert into fix (k, v) values ('s114week', public.ops_login(pg_temp.fx('key114week'))->>'session');
  insert into fix (k, v) values ('s114other', public.ops_login(pg_temp.fx('key114other'))->>'session');
  perform pg_temp.ok(public.ops_overview(pg_temp.fx('s114week'))->>'actor' = '일주일 키', '일주일 키로도 들어온다(0114 준비)');
end $$;
reset role;
update economy.ops_keys set expires_at = now() - interval '1 minute' where label = '일주일 키';
update economy.ops_keys set revoked_at = now() where label = '다른 운영자';
set role anon;
do $$
declare r jsonb;
begin
  call pg_temp.must_fail(format($q$select public.ops_overview(%L)$q$, pg_temp.fx('s114week')), '기한이 지난 키의 세션은 바로 끝난다(0114)');
  call pg_temp.must_fail(format($q$select public.ops_overview(%L)$q$, pg_temp.fx('s114other')), '막은 키의 세션은 바로 끝난다(0114)');
  r := public.ops_login(pg_temp.fx('key114week'));
  perform pg_temp.ok(not (r->>'ok')::boolean and r->>'code' = 'expired' and r->>'session' is null, '기한이 지난 키로는 로그인하지 못한다(0114)');
  r := public.ops_login(pg_temp.fx('key114other'));
  perform pg_temp.ok(not (r->>'ok')::boolean and r->>'code' = 'wrong' and r->>'session' is null,
    '막은 키로는 로그인하지 못한다 — 틀린 키와 같은 답(0114)');
end $$;

-- 로그인 잠금: 같은 곳 10분에 5번 → 15분
select set_config('request.headers', '{"cf-connecting-ip": "198.51.100.42"}', false);
do $$
declare r jsonb; i int;
begin
  for i in 1..4 loop
    r := public.ops_login('틀린 키 ' || i);
    perform pg_temp.ok(r->>'code' = 'wrong' and (r->>'left')::int = 5 - i, format('틀린 키 %s번째 — %s번 남았다고 알린다(0114)', i, 5 - i));
  end loop;
  r := public.ops_login('틀린 키 5');
  perform pg_temp.ok(r->>'code' = 'locked' and (r->>'until')::timestamptz > now() + interval '14 minutes' and r->>'message' like '%다시 할 수 있어요%',
    '같은 곳에서 10분에 다섯 번 틀리면 15분 동안 막는다(0114)');
  r := public.ops_login(pg_temp.fx('key114'));
  perform pg_temp.ok(r->>'code' = 'locked' and r->>'session' is null, '막힌 곳은 맞는 키로도 들어오지 못한다(0114)');
end $$;
select set_config('request.headers', '{"cf-connecting-ip": "198.51.100.43"}', false);
do $$ begin
  perform pg_temp.ok((public.ops_login(pg_temp.fx('key114'))->>'ok')::boolean, '다른 곳은 따로 센다(0114)');
end $$;
reset role;
do $$ begin
  perform pg_temp.ok((select count(*) = 5 from economy.ops_login_fails
                       where client = (select l.scope from economy.ops_login_locks l where l.scope <> 'ALL')),
    '막힌 동안의 시도는 쌓지 않는다(0114)');
  perform pg_temp.ok(not exists (select 1 from economy.ops_login_fails where client like '%198.51%' or client like '%203.0%')
                     and not exists (select 1 from economy.ops_sessions where client like '%198.51%' or client like '%203.0%')
                     and not exists (select 1 from public.admin_audit where action like 'ops%' and detail::text like '%198.51%'),
    'IP 원문은 어디에도 남기지 않는다(0114)');
  perform pg_temp.ok((select count(*) = 1 from public.admin_audit where action = 'ops_login_locked' and target = 'client')
                     and (select count(*) >= 7 from public.admin_audit where action = 'ops_login_fail'),
    '틀린 로그인 · 잠금은 감사 기록에(0114)');
end $$;
-- 15분이 지난 것처럼
update economy.ops_login_locks set until = now() - interval '1 second';
update economy.ops_login_fails set at = at - interval '16 minutes';
select set_config('request.headers', '{"cf-connecting-ip": "198.51.100.42"}', false);
set role anon;
do $$ begin
  perform pg_temp.ok((public.ops_login(pg_temp.fx('key114'))->>'ok')::boolean, '15분이 지나면 다시 들어온다(0114)');
end $$;

-- 로그인 잠금: 모든 곳(ALL) 잠금은 0123 에서 뺐다 — 누구나 곳을 바꿔 가며 30번 틀려 운영자 전체를 막을 수 있었다(키는 244비트라 맞혀 볼 수 없다)
reset role;
delete from economy.ops_login_fails;
delete from economy.ops_login_locks;
set role anon;
do $$
declare r jsonb; i int;
begin
  for i in 1..30 loop
    perform set_config('request.headers', format('{"cf-connecting-ip": "192.0.2.%s"}', i), false);
    r := public.ops_login('아무 키 ' || i);
  end loop;
  perform set_config('request.headers', '{"cf-connecting-ip": "192.0.2.200"}', false);
  r := public.ops_login(pg_temp.fx('key114'));
  perform pg_temp.ok((r->>'ok')::boolean and r->>'session' is not null,
    format('곳이 달라도 서른 번 틀린 뒤에 다른 곳의 맞는 키는 들어온다 — 모든 곳 잠금 없음 (%s) (0123)', r));
end $$;
reset role;
do $$ begin
  perform pg_temp.ok(not exists (select 1 from economy.ops_login_locks l where l.scope = 'ALL'), '모든 곳(ALL) 잠금 줄을 만들지 않는다 (0123)');
end $$;
delete from economy.ops_login_fails;
delete from economy.ops_login_locks;

-- 큰 일은 키를 한 번 더: 전체 · 기준보다 많은 사람 · 큰 배수 · 긴 이벤트 · 되돌리기
select set_config('request.headers', '{"cf-connecting-ip": "203.0.113.77"}', false);
set role anon;
do $$
declare
  v_key text := pg_temp.fx('key114');
  v_s text;
  v_req uuid := '11400000-0000-0000-0000-0000000000a1';
  r jsonb;
begin
  v_s := public.ops_login(v_key)->>'session';
  insert into fix (k, v) values ('s114c', v_s);
  r := public.ops_item_grant(v_s, v_req, 'RUN_BOOSTER', 1, '전체 검사', null, 'ALL', false);
  perform pg_temp.ok(not (r->>'ok')::boolean and r->>'code' = 'confirm_required' and r->>'message' like '전체 지급%',
    '전체 지급은 운영자 키를 한 번 더 넣어야 한다(0114)');
  r := public.ops_item_grant(v_s, v_req, 'RUN_BOOSTER', 1, '전체 검사', null, 'ALL', false, '틀린 키');
  perform pg_temp.ok(r->>'code' = 'confirm_wrong' and not (r->>'logged_out')::boolean and r->>'message' like '%2번 더%',
    '틀린 키로는 다시 확인되지 않는다(0114)');
  r := public.ops_item_grant(v_s, v_req, 'RUN_BOOSTER', 1, '전체 검사', null, 'ALL', false, pg_temp.fx('ops106'));
  perform pg_temp.ok(r->>'code' = 'confirm_wrong', '다른 운영자의 키로는 다시 확인되지 않는다 — 이 세션을 연 키만(0114)');
  r := public.ops_item_grant(v_s, v_req, 'RUN_BOOSTER', 1, '전체 검사', null, 'ALL', false, v_key);
  perform pg_temp.ok((r->>'ok')::boolean and not (r->>'replay')::boolean and (r->>'users')::int >= 2, '맞는 키로 다시 확인하면 전체 지급(0114)');
  insert into fix (k, v) values ('batch114', r->>'batch');
  r := public.ops_item_grant(v_s, v_req, 'RUN_BOOSTER', 1, '전체 검사', null, 'ALL', false);
  perform pg_temp.ok((r->>'ok')::boolean and (r->>'replay')::boolean, '같은 요청 번호는 키 없이도 처음 결과 — 두 번 주지 않는다(0114)');
  r := public.ops_item_grant(v_s, gen_random_uuid(), 'ENERGY_DRINK', 1, '한 사람', array['ops114a@test.com'], null, false, '틀린 키');
  perform pg_temp.ok(r->>'code' = 'confirm_wrong', '작은 지급이라도 넣은 키가 틀리면 하지 않는다(0114)');
  r := public.ops_item_grant(v_s, gen_random_uuid(), 'ENERGY_DRINK', 1, '한 사람', array['ops114a@test.com'], null, false);
  perform pg_temp.ok((r->>'ok')::boolean, '작은 지급은 키 없이(0114)');
end $$;
reset role;
update public.economy_settings set value = '1'::jsonb where key = 'ops_confirm_recipients';
set role anon;
do $$
declare v_s text := pg_temp.fx('s114c'); r jsonb;
begin
  r := public.ops_item_grant(v_s, gen_random_uuid(), 'ENERGY_DRINK', 1, '여럿 검사', array['ops114a@test.com', 'ops114b@test.com'], null, false);
  perform pg_temp.ok(r->>'code' = 'confirm_required' and r->>'message' like '2명에게 지급%', '기준(설정)보다 많은 사람에게 주면 키를 한 번 더(0114)');
  r := public.ops_item_grant(v_s, gen_random_uuid(), 'ENERGY_DRINK', 1, '여럿 검사', array['ops114a@test.com', 'ops114b@test.com'], null, false,
                             pg_temp.fx('key114'));
  perform pg_temp.ok((r->>'ok')::boolean and (r->>'users')::int = 2, '키를 넣으면 지급(0114)');
end $$;
reset role;
update public.economy_settings set value = '200'::jsonb where key = 'ops_confirm_recipients';
set role anon;
do $$
declare v_s text := pg_temp.fx('s114c'); v_key text := pg_temp.fx('key114'); r jsonb;
begin
  r := public.ops_event_start(v_s, gen_random_uuid(), '반짝 3배', 3, 3, null, false);
  perform pg_temp.ok(r->>'code' = 'confirm_required' and r->>'message' like '보상 ×3 · 3시간 이벤트%', '3배 이상 이벤트는 키를 한 번 더(0114)');
  r := public.ops_event_start(v_s, gen_random_uuid(), '긴 이벤트', 2, 49, null, false);
  perform pg_temp.ok(r->>'code' = 'confirm_required', '48시간 넘는 이벤트는 키를 한 번 더(0114)');
  r := public.ops_event_start(v_s, gen_random_uuid(), '보통 이벤트', 2.5, 48, null, false);
  perform pg_temp.ok((r->>'ok')::boolean, '3배 미만 · 48시간까지는 키 없이(0114)');
  perform pg_temp.ok((public.ops_event_cancel(v_s, (r->'event'->>'id')::bigint)->>'ok')::boolean, '끄기는 키 없이(0114)');
  r := public.ops_event_start(v_s, gen_random_uuid(), '반짝 3배', 3, 3, null, false, v_key);
  perform pg_temp.ok((r->>'ok')::boolean and (r->'event'->>'mult')::numeric = 3, '키를 넣으면 3배 이벤트(0114)');
  perform public.ops_event_cancel(v_s, (r->'event'->>'id')::bigint);
  r := public.ops_grant_revoke(v_s, pg_temp.fx('batch114')::bigint);
  perform pg_temp.ok(r->>'code' = 'confirm_required', '되돌리기는 늘 키를 한 번 더(0114)');
  r := public.ops_grant_revoke(v_s, pg_temp.fx('batch114')::bigint, v_key);
  perform pg_temp.ok((r->>'ok')::boolean, '키를 넣으면 되돌린다(0114)');
end $$;
reset role;
do $$ begin
  perform pg_temp.ok((select count(*) = 1 from economy.item_batches where request_id = '11400000-0000-0000-0000-0000000000a1')
                     and exists (select 1 from public.admin_audit where action = 'ops_item_grant' and detail->>'by' = '보안 검사'
                                   and detail->>'target' = 'ALL' and (detail->>'confirmed')::boolean)
                     and (select count(*) >= 3 from public.admin_audit where action = 'ops_confirm_fail' and detail->>'by' = '보안 검사'),
    '전체 지급은 한 번 · 다시 확인과 틀린 키는 감사 기록에(0114)');
end $$;
-- 이 곳이 막혀 있으면 다시 확인도 받지 않는다
insert into economy.ops_login_locks (scope, until) values (economy.ops_client(), now() + interval '5 minutes')
on conflict (scope) do update set until = excluded.until;
set role anon;
do $$ declare r jsonb;
begin
  r := public.ops_event_start(pg_temp.fx('s114c'), gen_random_uuid(), '반짝 3배', 3, 3, null, false, pg_temp.fx('key114'));
  perform pg_temp.ok(r->>'code' = 'confirm_locked', '로그인 실패로 막힌 곳에서는 다시 확인도 받지 않는다(0114)');
end $$;
reset role;
delete from economy.ops_login_fails;
delete from economy.ops_login_locks;
-- 다시 확인을 세 번 틀리면 그 세션은 끝난다
set role anon;
do $$
declare v_s text := public.ops_login(pg_temp.fx('key114'))->>'session'; r jsonb; i int;
begin
  for i in 1..3 loop
    r := public.ops_event_start(v_s, gen_random_uuid(), '반짝 3배', 3, 3, null, false, '틀린 키 ' || i);
  end loop;
  perform pg_temp.ok(r->>'code' = 'confirm_wrong' and (r->>'logged_out')::boolean and r->>'message' like '%로그아웃%',
    '다시 확인을 세 번 틀리면 로그아웃(0114)');
  call pg_temp.must_fail(format($q$select public.ops_overview(%L)$q$, v_s), '다시 확인을 세 번 틀린 세션은 받지 않는다(0114)');
end $$;
reset role;
do $$ begin
  perform pg_temp.ok((select count(*) = 3 from economy.ops_login_fails where kind = 'CONFIRM'), '틀린 다시 확인도 로그인 실패로 센다(0114)');
end $$;
delete from economy.ops_login_fails;

-- 하루 지급 한도 — 키마다 · 받는 사람 수 × 개수
update public.economy_settings set value = '10'::jsonb where key = 'ops_key_daily_units';
insert into fix (k, v) select 'key114cap', economy.ops_key_new('한도 검사');
insert into fix (k, v) select 'key114cap2', economy.ops_key_new('한도 검사 둘');
set role anon;
do $$
declare v_s text := public.ops_login(pg_temp.fx('key114cap'))->>'session'; r jsonb;
begin
  r := public.ops_item_grant(v_s, gen_random_uuid(), 'ENERGY_DRINK', 4, '한도 검사', array['ops114a@test.com', 'ops114b@test.com'], null, false);
  perform pg_temp.ok((r->>'ok')::boolean and (r->>'users')::int = 2, '2명 × 4개 = 8개 지급(0114)');
  r := public.ops_item_grant(v_s, gen_random_uuid(), 'ENERGY_DRINK', 2, '한도 검사', array['ops114a@test.com', 'ops114b@test.com'], null, false);
  perform pg_temp.ok(r->>'code' = 'cap' and (r->>'left')::int = 2 and (r->>'units')::int = 4 and r->>'message' like '%2개예요%',
    '하루 한도(10개)를 넘는 지급은 통째로 거절 — 남은 수를 알린다(0114)');
  r := public.ops_item_grant(v_s, gen_random_uuid(), 'ENERGY_DRINK', 2, '한도 검사', array['ops114a@test.com'], null, false);
  perform pg_temp.ok((r->>'ok')::boolean, '한도까지는 된다(0114)');
  r := public.ops_overview(v_s);
  perform pg_temp.ok((r->'cap'->>'used')::int = 10 and (r->'cap'->>'left')::int = 0, '한눈에 오늘 쓴 한도(0114)');
  r := public.ops_item_grant(v_s, gen_random_uuid(), 'ENERGY_DRINK', 1, '한도 검사', array['ops114a@test.com'], null, false);
  perform pg_temp.ok(r->>'code' = 'cap', '한도를 다 쓴 키는 그날 더 주지 못한다(0114)');
  r := public.ops_item_grant(public.ops_login(pg_temp.fx('key114cap2'))->>'session', gen_random_uuid(), 'ENERGY_DRINK', 1, '한도 검사',
                             array['ops114a@test.com'], null, false);
  perform pg_temp.ok((r->>'ok')::boolean, '한도는 키마다 따로(0114)');
end $$;
reset role;
do $$ begin
  perform pg_temp.ok((select units = 10 from economy.ops_key_days d join economy.ops_keys k on k.token_hash = d.key_hash
                       where k.label = '한도 검사' and d.day = economy.game_day(now()))
                     and (select count(*) = 2 from public.admin_audit where action = 'ops_grant_cap' and detail->>'by' = '한도 검사')
                     and (select count(*) = 2 from economy.item_batches where actor = '한도 검사'),
    '한도는 한국 날짜로 세고 거절은 감사 기록에 · 거절한 지급은 남지 않는다(0114)');
end $$;
update public.economy_settings set value = '5000'::jsonb where key = 'ops_key_daily_units';
select set_config('request.headers', '', false);

-- ════════════════════════════════════════════════════════════════════
--  스토어에 나가 있는 앱 판이 부르는 서버 함수 — 모두 있고, 예전 호출 그대로 된다 (2026-11-18)
--  목록: supabase/tests/store_app_functions.txt(이름 | 인자 | 돌려주는 모양). 인자는 기본값 있는 칸만 뒤에 더할 수 있고,
--  돌려주는 표는 칸을 뒤에 더하기만 된다(예전 앱은 모르는 칸을 읽지 않는다)
-- ════════════════════════════════════════════════════════════════════
reset role;
create temp table store_fns (line text);
\set store_fns_file :rundir '/store_app_functions.txt'
copy store_fns from :'store_fns_file' with (format text, delimiter E'\x01');
do $$
declare r record; v_bad text[] := '{}'; v_ok boolean; c record; v_rest text; v_n int := 0;
begin
  for r in select split_part(line, '|', 1) as name, split_part(line, '|', 2) as args,
                  substr(line, length(split_part(line, '|', 1)) + length(split_part(line, '|', 2)) + 3) as res
             from store_fns where line not like '#%' and btrim(line) <> '' loop
    v_n := v_n + 1;
    v_ok := false;
    for c in select pg_get_function_arguments(p.oid) as args, pg_get_function_result(p.oid) as res
               from pg_proc p join pg_namespace n on n.oid = p.pronamespace
              where n.nspname = 'public' and p.proname = r.name loop
      v_rest := case when c.args = r.args then ''
                     when r.args = '' then ', ' || c.args
                     when position(r.args || ', ' in c.args) = 1 then substr(c.args, length(r.args) + 1)
                     else null end;
      if v_rest is not null
         and not exists (select 1 from regexp_split_to_table(nullif(substr(v_rest, 3), ''), ', (?=[a-z_]+ )') x where x !~ 'DEFAULT')
         and (c.res = r.res or (r.res like 'TABLE(%' and position(left(r.res, length(r.res) - 1) || ', ' in c.res) = 1)) then
        v_ok := true;
      end if;
    end loop;
    if not v_ok then
      v_bad := v_bad || r.name;
    end if;
  end loop;
  perform pg_temp.ok(v_n >= 150 and cardinality(v_bad) = 0,
    format('스토어 판(v1.17.1)이 부르는 서버 함수 %s개가 모두 예전 호출 그대로 된다%s', v_n,
           case when cardinality(v_bad) > 0 then ' — 어긋남: ' || array_to_string(v_bad, ', ') else '' end));
end $$;

-- ════════════════════════════════════════════════════════════════════
--  0116 경제 4판 — 능력치 지수 · 등급 · 레벨업 포인트 · 운 · 수리 · 상자 · 운영자
-- ════════════════════════════════════════════════════════════════════
\echo ''
\echo '── 경제 4판(0116) ───────────────────────────────────────────────'
reset role;
select set_config('request.jwt.claims', '', false);
-- 4판 값으로 다시 켠다(맨 위에서 예전 검사를 위해 끈 것)
update public.economy_settings set value = v.value
  from (values ('points_per_step', '0.0118'::jsonb), ('free_repair_hours', '48'::jsonb), ('boost_shop_enabled', 'false'::jsonb),
               ('daily_free_draws', '1'::jsonb), ('run_box_steps', '[2000, 4000]'::jsonb), ('weekly_box_steps', '25000'::jsonb),
               ('streak_box_days', '7'::jsonb), ('forge_material_min_durability', '100'::jsonb), ('daily_earn_cap', '960'::jsonb),
               ('no_gps_daily_cap', '96'::jsonb), ('upload_daily_cap', '1920'::jsonb), ('earn_cap_by_shoe', 'true'::jsonb)) v(key, value)
 where public.economy_settings.key = v.key;

insert into auth.users (id, email) values
  ('b4000000-0000-0000-0000-000000000001', 'v4a@test.com'),
  ('b4000000-0000-0000-0000-000000000002', 'v4b@test.com'),
  ('b4000000-0000-0000-0000-000000000003', 'v4c@test.com');
update public.profiles set created_at = now() - interval '30 days'
 where id in ('b4000000-0000-0000-0000-000000000001', 'b4000000-0000-0000-0000-000000000002', 'b4000000-0000-0000-0000-000000000003');

-- 규칙 · 옮기기 · 운
do $$
declare p record; v_sum numeric := 0; v_min numeric := 9; v_max numeric := 0; v numeric; i int;
  w_sum numeric := 0; w_min numeric := 9; w_max numeric := 0;
begin
  select * into p from economy.v4_position('COMMON', 'PAID_DRAW', 300, 150, 50);
  perform pg_temp.ok(p.pe = 0.5 and p.pc = 0.5 and p.pd = 0.5
                     and economy.stat_efficiency('COMMON', p.pe) = 4000 and economy.stat_comfort('COMMON', p.pc) = 2857
                     and economy.stat_durability('COMMON', p.pd) = 155,
    '있는 신발은 예전 범위의 자리 그대로 — 가운데 일반은 효율 140 · 착화감 140 · 31분 (0116)');
  select * into p from economy.v4_position('LEGENDARY', 'FREE_DRAW', 2000, 1200, 220);
  perform pg_temp.ok(p.pe = 1 and p.pc = 1 and p.pd = 1 and economy.stat_efficiency('LEGENDARY', 1) = 50750,
    '예전에 가장 잘 뽑힌 신발은 새 범위에서도 꼭대기 (0116)');
  select * into p from economy.v4_position('COMMON', 'STARTER', 300, 100, 50);
  perform pg_temp.ok(p.pe = 0.5 and p.pc = 0.5 and p.pd = 0.5, '첫 신발은 가운데 (0116)');
  perform pg_temp.ok(round((10000 + economy.stat_efficiency('COMMON', 1)) / (10000.0 + economy.stat_efficiency('COMMON', 0)), 2) = 1.8
                     and round((10000 + economy.stat_efficiency('FINISH', 0)) / (10000.0 + economy.stat_efficiency('FINISH', 1)), 3) = 0.556,
    '같은 등급 안에서 가장 높은 효율 = 가장 낮은 효율의 1.8배 (0116)');
  perform pg_temp.ok(round((10000.0 + economy.stat_efficiency('RARE', 0.5)) / (10000 + economy.stat_efficiency('COMMON', 0.5)), 2) = 1.5
                     and round((10000.0 + economy.stat_efficiency('FINISH', 0.5)) / (10000 + economy.stat_efficiency('REDLINE', 0.5)), 2) = 1.5,
    '등급 하나 = 효율 1.5배 (0116)');
  perform pg_temp.ok(economy.comfort_with_points(2857, 'COMMON', 0) = 2857 and economy.comfort_with_points(0, 'COMMON', 100) = 5000,
    '착화감 포인트 — 지수 100 에 +100%(포인트 100)면 에너지 절반(5,000 bps) (0116)');
  perform pg_temp.ok(economy.tri(0.7, 1, 1.3, 0) = 0.7 and economy.tri(0.7, 1, 1.3, 1) = 1.3 and economy.tri(0.7, 1, 1.3, 0.5) = 1
                     and economy.tri(1, 1, 1, 0.3) = 1,
    '운은 삼각 분포 — 양 끝은 드물게, 가장 자주는 가운데 (0116)');
  for i in 1 .. 3000 loop
    v := economy.luck_draw('reward_luck');
    v_sum := v_sum + v; v_min := least(v_min, v); v_max := greatest(v_max, v);
    v := economy.luck_draw('wear_luck');
    w_sum := w_sum + v; w_min := least(w_min, v); w_max := greatest(w_max, v);
  end loop;
  perform pg_temp.ok(v_sum / 3000 between 0.98 and 1.02 and v_min >= 0.7 and v_max <= 1.3,
    format('보상 운 — 평균 1(%s), 0.7 ~ 1.3 (0116)', round(v_sum / 3000, 3)));
  perform pg_temp.ok(w_sum / 3000 between 0.975 and 1.025 and w_min >= 0.667 and w_max <= 1.444,
    format('닳는 양 운 — 평균 1(%s), 0.667 ~ 1.444 — 수리 부담이 번 돈의 30 ~ 65%% (0116)', round(w_sum / 3000, 3)));
end $$;

-- 뽑기 — 등급 범위 안 · 가운데가 자주(같은 씨앗 바이트 식을 2,000번 — draw_create 는 느려 몇 번만)
do $$
declare i int; v_mid int := 0; v_out int := 0; s public.market_sneakers; v_d bytea; v_p numeric;
begin
  for i in 1 .. 2000 loop
    v_d := sha256(convert_to('v4:' || i, 'UTF8'));
    v_p := (economy.bytes_int(v_d, 8, 2) + economy.bytes_int(v_d, 16, 2)) / 131070.0;
    if v_p > 1 / 3.0 and v_p < 2 / 3.0 then v_mid := v_mid + 1; end if;
  end loop;
  perform pg_temp.ok(v_mid between 1000 and 1230,
    format('가운데 1/3 에 뽑히는 몫 %s / 2,000 — 주사위 두 개(약 56%%), 고르게 뽑으면 33%% (0116)', v_mid));
  for i in 1 .. 6 loop
    select * into s from public.market_sneakers where id = economy.draw_create('b4000000-0000-0000-0000-000000000003', 'FREE_DRAW');
    if s.efficiency_bps not between (economy.efficiency_range(s.rarity)).lo and (economy.efficiency_range(s.rarity)).hi
       or s.comfort_bps not between (economy.comfort_range(s.rarity)).lo and (economy.comfort_range(s.rarity)).hi
       or s.dur_base not between (economy.durability_range(s.rarity)).lo and (economy.durability_range(s.rarity)).hi then
      v_out := v_out + 1;
    end if;
  end loop;
  perform pg_temp.ok(v_out = 0, '뽑은 능력치는 모두 새 등급 범위 안 (0116)');
  delete from public.market_sneakers where owner_id = 'b4000000-0000-0000-0000-000000000003';
end $$;

-- 첫 신발 · 무료 수리 · 수리비는 효율에 비례
set role authenticated;
call pg_temp.login('b4000000-0000-0000-0000-000000000001');
do $$
declare r record; v jsonb;
begin
  perform public.economy_bootstrap();
  select * into r from public.my_sneakers() where origin = 'STARTER';
  perform pg_temp.ok(r.efficiency_base_bps = 4000 and r.comfort_base_bps = 2857 and r.durability_max = 155 and r.equipped,
    '첫 신발 — 효율 140 · 착화감 140 · 31분 (0116)');
  perform pg_temp.ok(r.repair_cost_per_unit = 0 and r.repair_cost_per_point = 0,
    '무료 수리가 남아 있으면 신발 목록의 수리 단가는 0 — 예전 앱도 "0 SUP"로 보인다 (0116)');
  v := public.shoe_rules_v4();
  perform pg_temp.ok(jsonb_array_length(v -> 'grades') = 6 and (v ->> 'free_repair_ready')::boolean
                     and (v -> 'grades' -> 0 ->> 'points_per_level')::int = 2 and (v -> 'grades' -> 5 ->> 'point_rate_bps')::int = 180
                     and (v ->> 'boost_shop_enabled')::boolean = false,
    '새 앱이 읽는 규칙 — 등급 여섯 · 포인트 · 무료 수리 (0116)');
  insert into fix (k, v) values ('v4_starter', r.id::text);
end $$;
call pg_temp.must_fail($q$ select public.boost_buy('XP_BOOSTER') $q$, '부스터는 팔지 않는다 — 예전 앱의 가게도 막힌다 (0116)');
reset role;
update public.market_sneakers set dur_now = 5 where id = pg_temp.fx('v4_starter')::bigint;
with x as (
  insert into public.market_sneakers (owner_id, rarity, variant, level, durability, origin, efficiency_bps, comfort_bps, dur_base)
  values ('b4000000-0000-0000-0000-000000000001', 'RARE', 0, 1, 100, 'FREE_DRAW', 11000, 3333, 210) returning id)
insert into fix (k, v) select 'v4_rare', id::text from x;
update public.market_sneakers set dur_now = 10 where id = pg_temp.fx('v4_rare')::bigint;
insert into fix (k, v) select 'v4_rare_unit', economy.repair_unit_of(s)::text from public.market_sneakers s where s.id = pg_temp.fx('v4_rare')::bigint;
insert into fix (k, v) select 'v4_starter_unit', economy.repair_unit_of(s)::text from public.market_sneakers s where s.id = pg_temp.fx('v4_starter')::bigint;
do $$ begin
  perform pg_temp.ok(round(pg_temp.fx('v4_rare_unit')::numeric / pg_temp.fx('v4_starter_unit')::numeric, 4) = 1.5
                     and round(pg_temp.fx('v4_starter_unit')::numeric * 5 / (110 * 0.0118 * 1.4), 4) = 0.45,
    '수리비는 그 신발의 효율에 비례 — 걸어서 버는 돈의 45%, 효율 210 레어는 140 일반의 1.5배 (0116)');
end $$;
set role authenticated;
call pg_temp.login('b4000000-0000-0000-0000-000000000001');
do $$
declare v_pct numeric; v_bal numeric := (select balance from public.my_economy());
begin
  -- 무료 수리는 고칠 양(30)을 적어도 한 켤레 가득
  v_pct := public.sneaker_repair(pg_temp.fx('v4_starter')::bigint, 30);
  perform pg_temp.ok(v_pct = 100 and (select balance from public.my_economy()) = v_bal,
    '이틀에 한 번 무료 — 한 켤레 가득, 잔고는 그대로 (0116)');
end $$;
call pg_temp.must_fail(format($q$ select public.sneaker_repair(%s) $q$, pg_temp.fx('v4_rare')),
  '예전 앱이 무료(0 SUP)를 본 채로 곧바로 다른 신발을 고치면 한 번 멈춘다 — 값이 바뀌었다 (0116)');
reset role;
insert into public.sup_ledger (user_id, kind, amount, description) values ('b4000000-0000-0000-0000-000000000001', 'EARN_EVENT', 500, '4판 검사');
set role authenticated;
call pg_temp.login('b4000000-0000-0000-0000-000000000001');
do $$
declare v jsonb; v_bal numeric := (select balance from public.my_economy()); v_unit numeric := pg_temp.fx('v4_rare_unit')::numeric;
begin
  perform pg_temp.ok((select repair_cost_per_unit from public.my_sneakers() where id = pg_temp.fx('v4_rare')::bigint) = v_unit,
    '무료를 쓰면 신발 목록은 다시 그 신발의 수리 단가 (0116)');
  v := public.sneaker_repair_v2(pg_temp.fx('v4_rare')::bigint, 50, null, 1);
  perform pg_temp.ok(v ->> 'code' = 'QUOTE_CHANGED' and (v ->> 'cost')::numeric = round(50 * v_unit, 4),
    '새 앱 — 확인한 값과 다르면 고치지 않고 새 값을 돌려준다 (0116)');
  v := public.sneaker_repair_v2(pg_temp.fx('v4_rare')::bigint, 50, 'b4000000-0000-0000-00aa-000000000001', round(50 * v_unit, 4));
  perform pg_temp.ok((v ->> 'ok')::boolean and (v ->> 'units')::int = 50 and not (v ->> 'free')::boolean
                     and (select balance from public.my_economy()) = v_bal - round(50 * v_unit, 4),
    '가진 만큼 수리 — 고칠 양만큼만 값을 낸다 (0116)');
  v := public.sneaker_repair_v2(pg_temp.fx('v4_rare')::bigint, 50, 'b4000000-0000-0000-00aa-000000000001', round(50 * v_unit, 4));
  perform pg_temp.ok((v ->> 'replay')::boolean and (select balance from public.my_economy()) = v_bal - round(50 * v_unit, 4),
    '같은 요청 번호는 한 번만 (0116)');
end $$;

-- 러닝 — 운 · 효율 · 하루 상한 배수 · 에너지는 가진 신발 가운데 가장 높은 레벨 · 상자
reset role;
update public.economy_settings set value = '[1.2, 1.2, 1.2]' where key = 'reward_luck';
update public.economy_settings set value = '[1.4, 1.4, 1.4]' where key = 'wear_luck';
update public.market_sneakers set dur_now = dur_max where owner_id = 'b4000000-0000-0000-0000-000000000001';
update public.market_sneakers set equipped = (id = pg_temp.fx('v4_rare')::bigint) where owner_id = 'b4000000-0000-0000-0000-000000000001';
do $$ begin
  perform pg_temp.ok(economy.earn_cap_factor('b4000000-0000-0000-0000-000000000001') = 1.5,
    '하루 적립 상한은 가진 신발 가운데 가장 센 효율(210 ÷ 140 = 1.5배)을 따른다 (0116)');
end $$;
set role authenticated;
call pg_temp.login('b4000000-0000-0000-0000-000000000001');
do $$
declare r record; v_start timestamptz := now() - interval '3 hours'; v_dur int;
  v_box int := (select coalesce(sum(granted), 0) from public.draw_grants where kind = 'FREE');
begin
  select durability_now into v_dur from public.my_sneakers() where id = pg_temp.fx('v4_rare')::bigint;
  select * into r from public.record_session(v_start, v_start + interval '1201 seconds', 2200, 1201,
    pg_temp.track(v_start, 1200, 0.00001), 0, 1, '', false, pg_temp.fx('v4_rare')::bigint);
  perform pg_temp.ok(r.verdict = 'CLEAN' and r.points_awarded = round(2200 * 0.0118 * 2.1 * 1.2, 4),
    format('적립 = 걸음 × 0.0118 × 효율 지수(210) × 운(1.2) = %s (0116)', r.points_awarded));
  perform pg_temp.ok((select reward_luck = 1.2 and wear_luck = 1.4 from public.walk_sessions where id = r.session_id)
                     and (select durability_now from public.my_sneakers() where id = pg_temp.fx('v4_rare')::bigint) = v_dur - 140,
    '20분 = 100 닳을 것이 운 1.4 로 140 — 두 운은 러닝 기록에 남는다 (0116)');
  perform pg_temp.ok((select coalesce(sum(granted), 0) from public.draw_grants where kind = 'FREE') = v_box + 1,
    '오늘 적립 걸음 2,000 — 러닝 상자 하나 (0116)');
end $$;
reset role;
update public.economy_settings set value = '[0.7, 1.0, 1.3]' where key = 'reward_luck';
update public.economy_settings set value = '[0.667, 0.889, 1.444]' where key = 'wear_luck';
update public.market_sneakers set dur_now = dur_max where id = pg_temp.fx('v4_rare')::bigint;
set role authenticated;
call pg_temp.login('b4000000-0000-0000-0000-000000000001');
do $$
declare r record; v_start timestamptz := now() - interval '2 hours'; v jsonb;
begin
  select * into r from public.record_session(v_start, v_start + interval '1201 seconds', 2200, 1201,
    pg_temp.track(v_start, 1200, 0.00001), 0, 1, '', false, pg_temp.fx('v4_rare')::bigint);
  v := public.box_status();
  perform pg_temp.ok((v -> 'run_boxes' -> 0 ->> 'got')::boolean and (v -> 'run_boxes' -> 1 ->> 'got')::boolean
                     and (v ->> 'steps_today')::int >= 4000 and (v ->> 'free_left')::int >= 2,
    '오늘 적립 걸음 4,000 — 러닝 상자 둘 다, 상자 현황에 보인다 (0116)');
  perform pg_temp.ok((select energy_max from public.my_economy()) = 10, '에너지 최대치 — 가진 신발이 모두 Lv1 이면 10 (0116)');
end $$;

-- 레벨 — 5레벨마다 내구도 가득 · 상급 상자(계정마다 그 레벨 처음 한 번) · 에너지는 가장 높은 레벨
reset role;
update public.market_sneakers set dur_now = 3 where id = pg_temp.fx('v4_rare')::bigint;
update public.market_sneakers set level = 5 where id = pg_temp.fx('v4_rare')::bigint;
do $$ begin
  perform pg_temp.ok((select dur_now = dur_max from public.market_sneakers where id = pg_temp.fx('v4_rare')::bigint),
    '5레벨에 닿으면 그 신발 내구도 가득 (0116)');
  perform pg_temp.ok((select granted from public.draw_grants where user_id = 'b4000000-0000-0000-0000-000000000001' and kind = 'GIFT') = 1
                     and exists (select 1 from economy.box_awards where user_id = 'b4000000-0000-0000-0000-000000000001' and source = 'LEVEL:5'),
    '처음 5레벨 — 상급 상자 하나 (0116)');
  update public.market_sneakers set level = 5 where id = pg_temp.fx('v4_starter')::bigint;
  perform pg_temp.ok((select granted from public.draw_grants where user_id = 'b4000000-0000-0000-0000-000000000001' and kind = 'GIFT') = 1,
    '다른 신발이 5레벨이 되어도 계정마다 한 번 (0116)');
  update public.market_sneakers set level = 11 where id = pg_temp.fx('v4_rare')::bigint;
  perform pg_temp.ok((select granted from public.draw_grants where user_id = 'b4000000-0000-0000-0000-000000000001' and kind = 'GIFT') = 2
                     and economy.energy_max('b4000000-0000-0000-0000-000000000001') = 30,
    '한 번에 10레벨을 넘어도 그 레벨 상자 · 에너지는 가장 높은 레벨(Lv11 — 30칸) (0116)');
end $$;
do $$
declare m public.market_sneakers; t public.market_sneakers;
begin
  insert into public.market_sneakers (owner_id, rarity, variant, level, durability, origin, efficiency_bps, comfort_bps, dur_base, durability_pts)
  values ('b4000000-0000-0000-0000-000000000001', 'RARE', 0, 1, 40, 'FREE_DRAW', 11000, 3333, 210, 40) returning * into m;
  select * into t from public.market_sneakers where id = pg_temp.fx('v4_rare')::bigint;
  perform pg_temp.ok(economy.forge_material_block('b4000000-0000-0000-0000-000000000001', m, t) = 'WORN',
    '내구도 50% 아래 신발은 강화 재료가 되지 않는다 — 새 신발이 공짜 수리가 되지 않게 (0116)');
  update public.market_sneakers set dur_now = dur_max where id = m.id returning * into m;
  perform pg_temp.ok(economy.forge_material_block('b4000000-0000-0000-0000-000000000001', m, t) is null, '— 고치면 된다 (0116)');
end $$;

-- 7일 연속 목표 · 주간 걸음 → 상급 상자
update public.profiles set daily_goal = 1000 where id = 'b4000000-0000-0000-0000-000000000002';
-- (0118 — 그 날의 목표 줄을 예전 1,000 으로)
insert into economy.goal_days (user_id, day, goal)
select 'b4000000-0000-0000-0000-000000000002', economy.game_day(now()) - d, 1000 from generate_series(0, 8) d
on conflict (user_id, day) do update set goal = excluded.goal;
insert into public.walk_sessions (user_id, started_at, ended_at, duration_sec, steps, verified_steps, backed_steps, gps_backed,
                                  rewarded_steps, verdict)
select 'b4000000-0000-0000-0000-000000000002', economy.game_day_start(economy.game_day(now()) - d) + interval '1 hour',
       economy.game_day_start(economy.game_day(now()) - d) + interval '1 hour 10 minutes', 600, 1200, 1200, 1200, true, 1200, 'CLEAN'
  from generate_series(0, 6) d;
do $$
declare d int; v_today date := economy.game_day(now());
begin
  perform set_config('request.jwt.claim.sub', 'b4000000-0000-0000-0000-000000000002', false);
  for d in reverse 6 .. 1 loop
    perform public.goal_claim_day(v_today - d);
  end loop;
  perform pg_temp.ok(not exists (select 1 from economy.box_awards where user_id = 'b4000000-0000-0000-0000-000000000002' and source like 'STREAK:%'),
    '6일 연속까지는 상급 상자가 없다 (0116)');
  perform public.goal_claim_day(v_today);
  perform pg_temp.ok((select count(*) from economy.box_awards where user_id = 'b4000000-0000-0000-0000-000000000002' and source like 'STREAK:%') = 1,
    '7일 연속 목표 — 상급 상자 하나 (0116)');
  -- 주간 — 이번 주 적립 걸음이 25,000 을 넘으면(러닝을 올릴 때 센다)
  perform pg_temp.ok(economy.box_grant('b4000000-0000-0000-0000-000000000002', 'WEEK:test', 'GIFT')
                     and not economy.box_grant('b4000000-0000-0000-0000-000000000002', 'WEEK:test', 'GIFT'),
    '상자는 같은 까닭으로 두 번 주지 않는다 (0116)');
  perform set_config('request.jwt.claim.sub', '', false);
end $$;

-- 상자 사기 — 일반 40(하루 3) · 상급 600(한 주 2)
reset role;
insert into public.sup_ledger (user_id, kind, amount, description) values ('b4000000-0000-0000-0000-000000000002', 'EARN_EVENT', 2000, '4판 검사');
set role authenticated;
call pg_temp.login('b4000000-0000-0000-0000-000000000002');
do $$
declare v jsonb; v_bal numeric := (select balance from public.my_economy());
begin
  v := public.box_buy('NORMAL', 'b4000000-0000-0000-00bb-000000000001');
  perform pg_temp.ok((v ->> 'ok')::boolean and (v ->> 'balance')::numeric = v_bal - 40, '상자 하나 40 SUP (0116)');
  v := public.box_buy('NORMAL', 'b4000000-0000-0000-00bb-000000000001');
  perform pg_temp.ok((v ->> 'replay')::boolean and (select balance from public.my_economy()) = v_bal - 40, '같은 요청 번호는 한 번만 (0116)');
  perform public.box_buy('NORMAL');
  perform public.box_buy('NORMAL');
  perform public.box_buy('PREMIUM');
  perform public.box_buy('PREMIUM');
  v := public.box_status();
  perform pg_temp.ok((v ->> 'normal_bought')::int = 3 and (v ->> 'premium_bought')::int = 2
                     and (select balance from public.my_economy()) = v_bal - 120 - 1200,
    '일반 셋 · 상급 둘 — 값만큼 잔고가 준다 (0116)');
end $$;
call pg_temp.must_fail($q$ select public.box_buy('NORMAL') $q$, '일반 상자는 하루 3개까지 (0116)');
call pg_temp.must_fail($q$ select public.box_buy('PREMIUM') $q$, '상급 상자는 한 주 2개까지 (0116)');

-- 앱 판 · 운영자 — 받는 사람의 앱 판 · 바로 적용 · 경제 현황 · 경제 설정
do $$ begin perform public.app_client_report(27, '1.19.0'); end $$;
reset role;
insert into fix (k, v) select 'key116', economy.ops_key_new('경제 4판 검사');
insert into fix (k, v) select 's116', public.ops_login(pg_temp.fx('key116'))->>'session';
update public.market_sneakers set dur_now = 0 where owner_id in ('b4000000-0000-0000-0000-000000000001', 'b4000000-0000-0000-0000-000000000002');
do $$
declare v jsonb; v_s text := pg_temp.fx('s116');
begin
  v := public.ops_audience_preview(v_s, 'EMAILS', array['v4a@test.com', 'v4b@test.com', 'nobody@test.com']);
  perform pg_temp.ok((v ->> 'users')::int = 2 and (v ->> 'new_app')::int = 1 and (v ->> 'old_app')::int = 1
                     and v -> 'missing' = '["nobody@test.com"]'::jsonb,
    '지급 전에 받는 사람의 앱 판 — 새 판 1 · 예전 판 1 (0116)');
  v := public.ops_apply_now(v_s, gen_random_uuid(), 'DURABILITY_FULL', '4판 검사', array['v4a@test.com', 'v4b@test.com']);
  perform pg_temp.ok((v ->> 'ok')::boolean and (v ->> 'users')::int = 2
                     and not exists (select 1 from public.market_sneakers where owner_id in ('b4000000-0000-0000-0000-000000000001',
                                       'b4000000-0000-0000-0000-000000000002') and status = 'OWNED' and dur_now < dur_max),
    '바로 적용 — 아이템 없이 서버가 내구도를 채운다(예전 판에도 보인다) (0116)');
  v := public.ops_apply_now(v_s, gen_random_uuid(), 'DURABILITY_FULL', '4판 검사', null, 'ALL');
  perform pg_temp.ok(v ->> 'code' = 'confirm_required', '전체에 바로 적용은 키를 한 번 더 (0116)');
  v := public.ops_economy_status(v_s);
  perform pg_temp.ok((v ->> 'ok')::boolean and v ? 'runs_7d' and v ? 'money_7d' and (v -> 'versions' ->> 'new_app')::int >= 1,
    '경제 현황 — 지난 7일 러닝 · 돈 · 앱 판 (0116)');
  v := public.ops_economy_settings(v_s);
  perform pg_temp.ok(jsonb_array_length(v -> 'settings') = 50, '경제 설정 — 바꿀 수 있는 값 쉰 (0116 열아홉 + 0118 열하나 + 0119 다섯 + 0120 여섯 + 0121 넷 + 0140 다섯)');
  v := public.ops_economy_set(v_s, 'box_price', '45'::jsonb);
  perform pg_temp.ok(v ->> 'code' = 'confirm_required', '설정은 언제나 키를 한 번 더 (0116)');
  v := public.ops_economy_set(v_s, 'box_price', '"사십"'::jsonb, pg_temp.fx('key116'));
  perform pg_temp.ok(v ->> 'code' = 'value', '종류가 틀린 값은 받지 않는다 (0116)');
  v := public.ops_economy_set(v_s, 'reward_luck', '[1.3, 1.0, 0.7]'::jsonb, pg_temp.fx('key116'));
  perform pg_temp.ok(v ->> 'code' = 'value', '운은 작은 것부터 (0116)');
  v := public.ops_economy_set(v_s, 'daily_earn_cap_x', '1'::jsonb, pg_temp.fx('key116'));
  perform pg_temp.ok(v ->> 'code' = 'key', '목록에 없는 설정은 바꿀 수 없다 (0116)');
  v := public.ops_economy_set(v_s, 'box_price', '45'::jsonb, pg_temp.fx('key116'));
  perform pg_temp.ok((v ->> 'ok')::boolean and economy.setting_num('box_price') = 45
                     and exists (select 1 from public.admin_audit where action = 'ops_economy_set' and target = 'box_price'),
    '키를 한 번 더 넣으면 바뀌고 기록이 남는다 (0116)');
end $$;
update public.economy_settings set value = '40' where key = 'box_price';

-- ════════════════════════════════════════════════════════════════════
--  함께 뛰기 고침(0117) — docs/점검-2026-11-18-함께뛰기.md · tools/together_sim
-- ════════════════════════════════════════════════════════════════════
\echo '── 함께 뛰기 고침(0117) ──────────────────────────────────────────'
create or replace function pg_temp.u117(n int) returns uuid language sql immutable as $$
  select ('b5000000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid $$;
create or replace function pg_temp.c117(n int) returns uuid language sql immutable as $$
  select ('b5c00000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid $$;
create or replace function pg_temp.mk117(n int) returns void language plpgsql as $$
begin
  insert into auth.users (id, email) values (pg_temp.u117(n), 'u117_' || n || '@test.invalid') on conflict do nothing;
  perform set_config('request.jwt.claim.sub', pg_temp.u117(n)::text, false);
  perform public.economy_bootstrap();
  update public.profiles set display_name = '러너' || n, created_at = now() - interval '40 days' where id = pg_temp.u117(n);
  update public.market_sneakers
     set level = 1, efficiency_bps = 4000, comfort_bps = 0, pts_eff = 0, pts_comfort = 0, pts_dur = 0, dur_base = 150, dur_now = 150
   where owner_id = pg_temp.u117(n) and equipped;
end $$;
-- 시계를 돌릴 수 없어 그 방의 기록을 뒤로 옮긴다
create or replace function pg_temp.age117(p_party bigint, p interval) returns void language plpgsql as $$
declare v_crew uuid := (select crew_id from public.parties where id = p_party);
begin
  update public.parties set starts_at = starts_at - p, created_at = created_at - p, plan_at = plan_at - p where id = p_party;
  update public.party_members set joined_at = joined_at - p, last_seen = last_seen - p, pinged_at = pinged_at - p where party_id = p_party;
  update public.party_runs set starts_at = starts_at - p, last_ping = last_ping - p where party_id = p_party;
  update economy.crew_runs set started_at = started_at - p, last_beat_at = last_beat_at - p, ended_at = ended_at - p where party_id = p_party;
  update economy.crew_day_pools set settled_at = settled_at - p, exhausted_at = exhausted_at - p, low_at = low_at - p where crew_id = v_crew;
  update economy.crew_pool_empty set from_at = from_at - p, to_at = to_at - p where crew_id = v_crew;
end $$;
create or replace function pg_temp.room117(p_crew uuid, p_users int[]) returns bigint language plpgsql as $$
declare v bigint; n int;
begin
  perform set_config('request.jwt.claim.sub', pg_temp.u117(p_users[1])::text, false);
  v := public.party_create_v2(p_crew, '고침 검사', null, null, null, gen_random_uuid(), 'TOGETHER', null, null, null, null, null);
  foreach n in array p_users loop
    perform set_config('request.jwt.claim.sub', pg_temp.u117(n)::text, false);
    perform public.party_join(v);
    perform public.party_ready(v, true);
  end loop;
  return v;
end $$;

select pg_temp.mk117(n) from generate_series(1, 13) n;
insert into public.crews (id, owner_id, name) values
  (pg_temp.c117(1), pg_temp.u117(1), '고침 크루 하나'), (pg_temp.c117(2), pg_temp.u117(4), '고침 크루 둘'),
  (pg_temp.c117(3), pg_temp.u117(6), '고침 크루 셋'), (pg_temp.c117(4), pg_temp.u117(12), '고침 크루 넷');
insert into public.crew_members (crew_id, user_id, role)
select c, u, r from (values
  (pg_temp.c117(1), pg_temp.u117(1), 'OWNER'), (pg_temp.c117(1), pg_temp.u117(2), 'MEMBER'), (pg_temp.c117(1), pg_temp.u117(3), 'MEMBER'),
  (pg_temp.c117(2), pg_temp.u117(4), 'OWNER'), (pg_temp.c117(2), pg_temp.u117(5), 'MEMBER'),
  (pg_temp.c117(3), pg_temp.u117(6), 'OWNER'), (pg_temp.c117(3), pg_temp.u117(7), 'MEMBER'), (pg_temp.c117(3), pg_temp.u117(8), 'MEMBER'),
  (pg_temp.c117(4), pg_temp.u117(12), 'OWNER'), (pg_temp.c117(4), pg_temp.u117(13), 'MEMBER')) x(c, u, r)
on conflict do nothing;
insert into public.push_tokens (token, user_id, platform, locale)
select 'fcm-token-117-' || lpad(n::text, 12, 'x'), pg_temp.u117(n), 'android', 'ko' from generate_series(1, 13) n on conflict do nothing;

-- ① 출발 푸시 · 빠진 사람 · 알림 없이 달린 크루 러닝은 정산 때 체력을 쓴다
do $$
declare v_p bigint; v_at timestamptz; r record; a public.walk_sessions; b public.walk_sessions; d economy.crew_day_pools; c economy.crew_runs;
begin
  v_p := pg_temp.room117(pg_temp.c117(1), array[1, 2, 3]);
  -- 3 은 준비한 뒤 폰을 잠갔다(20초 동안 대기실을 묻지 않았다)
  update public.party_members set last_seen = now() - interval '20 seconds' where party_id = v_p and user_id = pg_temp.u117(3);
  perform set_config('request.jwt.claim.sub', pg_temp.u117(1)::text, false);
  perform public.party_start_rev(v_p, 0);
  perform pg_temp.ok((select count(*) from public.push_outbox where kind = 'PARTY_STARTED' and user_id = pg_temp.u117(2)
                        and link = 'room/' || pg_temp.c117(1) || '/' || v_p) = 1
                     and not exists (select 1 from public.push_outbox where kind = 'PARTY_STARTED' and user_id = pg_temp.u117(1))
                     and (select count(*) from public.push_outbox where kind = 'PARTY_MISSED' and user_id = pg_temp.u117(3)) = 1,
    '출발하면 함께 출발한 사람에게 PARTY_STARTED(진행자 빼고) · 준비했지만 대기실을 보지 않아 빠진 사람에게 PARTY_MISSED (0117)');
  perform set_config('request.jwt.claim.sub', pg_temp.u117(3)::text, false);
  begin
    perform public.party_state(v_p);
    perform pg_temp.ok(false, '빠진 사람의 대기실 묻기는 거절돼야 한다');
  exception when others then
    perform pg_temp.ok(sqlerrm = 'room_started' and sqlstate = '23514',
      '출발에서 빠진 사람에게는 "내보냈어요"가 아니라 room_started — ' || sqlerrm || ' (0117)');
  end;
  -- 둘 다 연결 없이 60분(상태 알림 0번). 체력 300 = 혼자 60분
  perform pg_temp.age117(v_p, interval '60 minutes 6 seconds');
  select started_at into v_at from economy.crew_runs where party_id = v_p and user_id = pg_temp.u117(1);
  perform set_config('request.jwt.claim.sub', pg_temp.u117(1)::text, false);
  select * into r from public.record_session(v_at, v_at + interval '3600 seconds', 6000, 3600, pg_temp.track(v_at, 3600, 0.000012477), 0, 1, '', false);
  select * into a from public.walk_sessions where id = r.session_id;
  select * into d from economy.crew_day_pools where crew_id = pg_temp.c117(1);
  select * into c from economy.crew_runs where party_id = v_p and user_id = pg_temp.u117(1);
  perform pg_temp.ok(a.energy_pool = 'CREW' and a.rewarded_steps = 6000 and round(d.consumed, 2) = 300 and round(c.consumed, 2) = 300,
    format('알림 없이 달린 60분 — 정산 때 공용 체력 300 을 쓰고(%s) 체력이 넉넉하면 다 적립(%s걸음) (0117)', round(d.consumed, 2), a.rewarded_steps));
  perform set_config('request.jwt.claim.sub', pg_temp.u117(2)::text, false);
  select * into r from public.record_session(v_at, v_at + interval '3600 seconds', 6000, 3600, pg_temp.track(v_at, 3600, 0.000012477), 0, 1, '', false);
  select * into b from public.walk_sessions where id = r.session_id;
  perform pg_temp.ok(b.energy_pool = 'CREW' and b.rewarded_steps = 0 and b.points_awarded = 0 and b.verdict_reason like '%크루 체력을 다 썼습니다%'
                     and exists (select 1 from economy.crew_pool_empty where crew_id = pg_temp.c117(1)),
    format('체력이 남지 않았으면 알림 없이 달린 시간은 적립하지 않는다 — %s걸음 · 0 인 구간을 연다 (0117)', b.rewarded_steps));
end $$;

-- ② 0/0 으로 출발하면 earning_state = POOL_EMPTY · 혼자 남아 서버가 끝내면 끝난 시각과 적립이 끝나는 시각
do $$
declare v_p bigint; v jsonb;
begin
  update public.market_sneakers set equipped = false, status = 'BURNED' where owner_id in (pg_temp.u117(4), pg_temp.u117(5));
  v_p := pg_temp.room117(pg_temp.c117(2), array[4, 5]);
  perform set_config('request.jwt.claim.sub', pg_temp.u117(4)::text, false);
  perform public.party_start_rev(v_p, 0);
  perform pg_temp.age117(v_p, interval '10 seconds');
  v := public.crew_run_beat(v_p, 'RUNNING');
  perform pg_temp.ok(v ->> 'earning_state' = 'POOL_EMPTY' and (v -> 'pool' ->> 'total')::numeric = 0 and v ? 'reward_until',
    '신발 없이 0/0 으로 출발한 크루 러닝은 적립이 없는 상태(POOL_EMPTY)로 보인다 — ' || (v ->> 'earning_state') || ' (0117)');
  perform set_config('request.jwt.claim.sub', pg_temp.u117(5)::text, false);
  perform public.crew_run_beat(v_p, 'ENDED');
  perform set_config('request.jwt.claim.sub', pg_temp.u117(4)::text, false);
  v := public.crew_run_beat(v_p, 'RUNNING');
  perform pg_temp.ok(v ->> 'terminal_reason' = 'LAST_PARTICIPANT_END' and v ->> 'ended_at' is not null
                     and (v ->> 'reward_until')::timestamptz = (v ->> 'ended_at')::timestamptz + interval '60 seconds',
    '혼자 남아 서버가 끝냈으면 끝난 시각과 적립이 끝나는 시각(+60초)을 알린다 — 앱이 그때까지 알리고 기록한다 (0117)');
end $$;

-- ③ 카운트다운 중 나가기는 오늘 크루 러닝을 돌려준다 · 달리는 중 해산 거절 · 계정을 지우면 진행자를 넘긴다 · 방을 닫지 않는다
do $$
declare v_p bigint; d economy.crew_day_pools;
begin
  v_p := pg_temp.room117(pg_temp.c117(3), array[6, 7, 8]);
  perform set_config('request.jwt.claim.sub', pg_temp.u117(6)::text, false);
  perform public.party_start_rev(v_p, 0);
  perform set_config('request.jwt.claim.sub', pg_temp.u117(8)::text, false);
  perform public.party_leave(v_p);
  select * into d from economy.crew_day_pools where crew_id = pg_temp.c117(3);
  perform pg_temp.ok(not exists (select 1 from economy.crew_runs where user_id = pg_temp.u117(8))
                     and not exists (select 1 from public.party_runs where party_id = v_p and user_id = pg_temp.u117(8))
                     and d.capacity = 300 and d.contributors = 2,
    format('카운트다운 중 나간 사람은 오늘 크루 러닝 · 출발 명단 · 기여에서 빠진다(체력 %s · 기여 %s명) (0117)', d.capacity, d.contributors));
  perform pg_temp.ok(public.party_create_v2(pg_temp.c117(3), '다시', null, null, null, gen_random_uuid(), 'TOGETHER', null, null, null, null, null) is not null,
    '돌려받은 사람은 오늘 다시 크루 러닝 대기실을 연다 (0117)');
  perform set_config('request.jwt.claim.sub', pg_temp.u117(6)::text, false);
  begin
    perform public.crew_dissolve(pg_temp.c117(3));
    perform pg_temp.ok(false, '달리는 중 해산은 거절돼야 한다');
  exception when others then
    perform pg_temp.ok(sqlerrm = 'crew_running' and sqlstate = '23514', '크루 러닝이 달리는 중이면 해산을 거절한다 — ' || sqlerrm || ' (0117)');
  end;
  perform public.account_delete();
  perform pg_temp.ok((select host_id from public.parties where id = v_p) = pg_temp.u117(7)
                     and exists (select 1 from public.party_runs where party_id = v_p and user_id = pg_temp.u117(7)),
    '진행자가 계정을 지우면 방이 지워지지 않고 진행자가 넘어간다 — 같이 뛰던 사람은 크루 러닝 그대로 (0117)');
  perform pg_temp.age117(v_p, interval '15 minutes');
  perform pg_temp.ok(not economy.party_stale((select p from public.parties p where p.id = v_p)),
    '크루 러닝이 끝나지 않은 방은 모두 15분 끊겨도 닫지 않는다 (0117)');
  perform set_config('request.jwt.claim.sub', pg_temp.u117(7)::text, false);
  perform public.party_live(v_p, 2.5);
  perform pg_temp.ok((select km from public.party_members where party_id = v_p and user_id = pg_temp.u117(7)) = 2.5,
    '출발 시각이 지난 카운트다운 방에서도 거리를 나눈다 (0117)');
end $$;

-- ④ 내보낸 · 닫힌 대기실의 까닭 · 경로 없는 크루 러닝은 경로 없는 러닝 상한을 함께 쓴다 · 과속 벌칙은 고른 신발에
do $$
declare v_p bigint; v_q bigint; v_shoe bigint; v_at timestamptz; r record; w public.walk_sessions; c economy.crew_runs; v json;
begin
  perform set_config('request.jwt.claim.sub', pg_temp.u117(12)::text, false);
  v_p := public.party_create_v2(pg_temp.c117(4), '내보내기', null, null, null, gen_random_uuid(), 'TOGETHER', null, null, null, null, null);
  perform set_config('request.jwt.claim.sub', pg_temp.u117(13)::text, false);
  perform public.party_join(v_p);
  perform set_config('request.jwt.claim.sub', pg_temp.u117(12)::text, false);
  perform public.party_kick(v_p, pg_temp.u117(13));
  perform set_config('request.jwt.claim.sub', pg_temp.u117(13)::text, false);
  begin
    perform public.party_state(v_p);
    perform pg_temp.ok(false, '내보낸 사람의 대기실 묻기는 거절돼야 한다');
  exception when others then
    perform pg_temp.ok(sqlerrm = '진행자가 내보낸 방입니다', '내보낸 사람에게는 내보냈다고 — ' || sqlerrm || ' (0117)');
  end;
  perform set_config('request.jwt.claim.sub', pg_temp.u117(12)::text, false);
  perform public.party_leave(v_p);
  begin
    perform public.party_state(v_p);
    perform pg_temp.ok(false, '닫힌 대기실 묻기는 거절돼야 한다');
  exception when others then
    perform pg_temp.ok(sqlerrm = 'room_closed', '닫힌 대기실은 room_closed — ' || sqlerrm || ' (0117)');
  end;
  -- 13 은 신지 않은 둘째 신발을 골라 출발한다
  v_shoe := economy.draw_create(pg_temp.u117(13), 'PAID_DRAW');
  update public.market_sneakers set equipped = false, level = 1, efficiency_bps = 4000, comfort_bps = 0, dur_base = 150, dur_now = 150,
         pts_eff = 0, pts_comfort = 0, pts_dur = 0 where id = v_shoe;
  v_q := pg_temp.room117(pg_temp.c117(4), array[12, 13]);
  perform set_config('request.jwt.claim.sub', pg_temp.u117(13)::text, false);
  perform public.party_pick_shoe(v_q, v_shoe);
  perform public.party_ready(v_q, true);
  perform set_config('request.jwt.claim.sub', pg_temp.u117(12)::text, false);
  perform public.party_start_rev(v_q, 0);
  perform pg_temp.age117(v_q, interval '30 minutes 6 seconds');
  select started_at into v_at from economy.crew_runs where party_id = v_q and user_id = pg_temp.u117(12);
  select * into r from public.record_session(v_at, v_at + interval '1800 seconds', 7000, 1800, '', 0, 1, '', false);
  select * into w from public.walk_sessions where id = r.session_id;
  select * into c from economy.crew_runs where user_id = pg_temp.u117(12) and party_id = v_q;
  perform pg_temp.ok(w.energy_pool = 'CREW' and w.points_awarded = economy.setting_num('no_gps_daily_cap')
                     and w.verdict_reason like '%경로 없는 러닝의 하루 상한%'
                     and c.total_sup = w.points_awarded and c.base_sup + c.headcount_sup + c.level_sup = c.total_sup,
    format('경로 없는 크루 러닝도 경로 없는 러닝의 하루 상한(%s SUP)을 함께 쓴다 · 세 몫의 합이 원장과 같다 (0117)', w.points_awarded));
  perform set_config('request.jwt.claim.sub', pg_temp.u117(13)::text, false);
  v := public.report_overspeed_stop(v_at, v_at + interval '5 minutes',
         (select id from public.market_sneakers where owner_id = pg_temp.u117(13) and equipped));
  perform pg_temp.ok((v ->> 'sneaker_id')::bigint = v_shoe,
    '크루 러닝 중 과속 벌칙은 앱이 알린 신은 신발이 아니라 크루에서 고른 신발에 (0117)');
end $$;

-- ⑤ 번개러닝 — 정원은 글의 정원 · 보너스는 글 하나에 한 번 · 모이는 시각 60분 뒤에는 대기실을 열지 않는다
do $$
declare v_post bigint; v_p bigint; v_q bigint; v_at timestamptz; r record; a public.walk_sessions; b public.walk_sessions; n int;
begin
  perform set_config('request.jwt.claim.sub', pg_temp.u117(9)::text, false);
  v_post := public.post_create('FLASH', null, '고침 번개', '', '', 3, now() + interval '20 minutes', 3, null, null, gen_random_uuid(), 'REMOTE');
  perform set_config('request.jwt.claim.sub', pg_temp.u117(10)::text, false);
  perform public.join_flash(v_post);
  foreach n in array array[9, 10] loop
    perform set_config('request.jwt.claim.sub', pg_temp.u117(n)::text, false);
    v_p := public.party_open(null, v_post);
    perform public.party_ready(v_p, true);
  end loop;
  perform pg_temp.ok(economy.party_capacity(v_p) = 3, '번개 대기실의 정원은 글의 정원(3) — 예전엔 언제나 20 (0117)');
  perform set_config('request.jwt.claim.sub', pg_temp.u117(9)::text, false);
  perform public.party_start(v_p);
  perform pg_temp.age117(v_p, interval '10 minutes 4 seconds');
  select starts_at into v_at from public.party_runs where party_id = v_p and user_id = pg_temp.u117(9);
  select * into r from public.record_session(v_at, v_at + interval '600 seconds', 1500, 600, pg_temp.track(v_at, 600, 0.000012477), 0, 1, '', false);
  select * into a from public.walk_sessions where id = r.session_id;
  perform public.party_finish(v_p);
  -- 같은 글로 방을 다시 연다
  foreach n in array array[9, 10] loop
    perform set_config('request.jwt.claim.sub', pg_temp.u117(n)::text, false);
    v_q := public.party_open(null, v_post);
    perform public.party_ready(v_q, true);
  end loop;
  perform set_config('request.jwt.claim.sub', pg_temp.u117(9)::text, false);
  perform public.party_start(v_q);
  perform pg_temp.age117(v_q, interval '4 seconds');
  select starts_at into v_at from public.party_runs where party_id = v_q and user_id = pg_temp.u117(9);
  update public.parties set starts_at = v_at - interval '9 minutes 56 seconds' where id = v_q;
  update public.party_runs set starts_at = v_at - interval '9 minutes 56 seconds' where party_id = v_q;
  -- 첫 러닝 바로 뒤가 아니라 다른 시각에 — 시각이 겹치지 않게
  update public.walk_sessions set started_at = started_at - interval '1 hour', ended_at = ended_at - interval '1 hour' where id = a.id;
  v_at := v_at - interval '9 minutes 56 seconds';
  select * into r from public.record_session(v_at, v_at + interval '600 seconds', 1500, 600, pg_temp.track(v_at, 600, 0.000013), 0, 1, '', false);
  select * into b from public.walk_sessions where id = r.session_id;
  perform pg_temp.ok(a.party_size = 2 and a.party_id = v_p and b.party_id is null and b.party_size = 1,
    format('번개 보너스는 글 하나에 한 번 — 같은 글로 다시 연 방은 보너스 없음(첫 러닝 %s명 · 둘째 %s명) (0117)', a.party_size, b.party_size));
  update public.posts set meet_at = now() - interval '61 minutes' where id = v_post;
  perform set_config('request.jwt.claim.sub', pg_temp.u117(10)::text, false);
  perform public.party_finish(v_q);
  perform set_config('request.jwt.claim.sub', pg_temp.u117(9)::text, false);
  perform public.party_finish(v_q);
  begin
    perform public.party_open(null, v_post);
    perform pg_temp.ok(false, '지난 번개 대기실 열기는 거절돼야 한다');
  exception when others then
    perform pg_temp.ok(sqlerrm = 'flash_lobby_closed' and sqlstate = '23514',
      '모이는 시각이 60분 넘게 지난 번개는 대기실을 열지 않는다 — ' || sqlerrm || ' (0117)');
  end;
end $$;
select set_config('request.jwt.claim.sub', '', false);

-- ════════════════════════════════════════════════════════════════════
--  강화 경험치 · 오늘의 보상(0118) — docs/forge-xp-daily-spec-2026-11-19.md
-- ════════════════════════════════════════════════════════════════════
\echo '── 강화 경험치 · 오늘의 보상(0118) ──────────────────────────────'
create or replace function pg_temp.u118(n int) returns uuid language sql immutable as $$
  select ('b6000000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid $$;
create or replace function pg_temp.mk118(n int, p_dur int default 1500) returns void language plpgsql as $$
begin
  insert into auth.users (id, email) values (pg_temp.u118(n), 'u118_' || n || '@test.invalid') on conflict do nothing;
  perform set_config('request.jwt.claim.sub', pg_temp.u118(n)::text, false);
  perform public.economy_bootstrap();
  update public.profiles set created_at = now() - interval '40 days' where id = pg_temp.u118(n);
  update public.market_sneakers
     set level = 1, efficiency_bps = 4000, comfort_bps = 0, pts_eff = 0, pts_comfort = 0, pts_dur = 0, dur_base = p_dur, dur_now = p_dur
   where owner_id = pg_temp.u118(n) and equipped;
end $$;
-- 가운데 스펙(q) · 가득 찬 신발 하나
create or replace function pg_temp.shoe118(n int, p_rarity text, p_level int default 1, p_q numeric default 0.5) returns bigint language plpgsql as $$
declare v bigint := economy.draw_create(pg_temp.u118(n), 'PAID_DRAW', p_rarity);
begin
  update public.market_sneakers
     set rarity = p_rarity, model_id = (select min(m.id) from public.sneaker_models m where m.rarity = p_rarity),
         level = p_level, pts_eff = 0, pts_comfort = 0, pts_dur = 0, forge_xp = 0,
         efficiency_bps = economy.stat_efficiency(p_rarity, p_q), comfort_bps = economy.stat_comfort(p_rarity, p_q),
         dur_base = economy.stat_durability(p_rarity, p_q)
   where id = v;
  update public.market_sneakers set dur_now = dur_max where id = v;
  return v;
end $$;
create or replace function pg_temp.mat118(p_target bigint, p_id bigint) returns jsonb language sql as $$
  select x from jsonb_array_elements(public.forge_xp_materials(p_target) -> 'items') x where (x ->> 'id')::bigint = p_id $$;

select pg_temp.mk118(n) from generate_series(1, 6) n;
select pg_temp.mk118(7, 150);

-- 통의 크기 · 재료 값 (spec 2.2 · 2.3)
do $$
declare v_t bigint; v_a bigint; v_b bigint; v_c bigint; v_d bigint; v_e bigint; v_f bigint; m jsonb; s public.market_sneakers;
begin
  perform pg_temp.ok(economy.forge_need('COMMON', 1) = 2880 and economy.forge_need('RARE', 1) = 2880 and economy.forge_need('RARE', 5) = 3260
                     and economy.forge_need('RARE', 10) = 3903 and economy.forge_need('RARE', 19) = 6054
                     and economy.forge_need('EPIC', 1) = 8928 and economy.forge_need('EPIC', 19) = 18767
                     and economy.forge_need('LEGENDARY', 1) = 27677 and economy.forge_need('LEGENDARY', 15) = 46733,
    '통의 크기 — 일반 · 레어 2,880 · 에픽 8,928 · 레전더리 27,677 … 레벨마다 굽이 (0118)');
  perform pg_temp.ok(economy.forge_need('RARE', 20) is null and economy.forge_need('FINISH', 30) is null,
    '만렙에는 통이 없다 (0118)');
  perform set_config('request.jwt.claim.sub', pg_temp.u118(1)::text, false);
  v_t := pg_temp.shoe118(1, 'RARE');
  v_a := pg_temp.shoe118(1, 'COMMON');
  v_b := pg_temp.shoe118(1, 'COMMON', 1, 0.8);
  v_c := pg_temp.shoe118(1, 'COMMON');
  update public.market_sneakers set dur_now = dur_max / 2 where id = v_c;
  v_d := pg_temp.shoe118(1, 'COMMON', 5);
  v_e := pg_temp.shoe118(1, 'RARE');
  update public.market_sneakers set dur_now = 0 where id = v_e;
  v_f := pg_temp.shoe118(1, 'COMMON');
  update public.market_sneakers set dur_now = 0 where id = v_f;
  insert into fix (k, v) values ('x118_t', v_t), ('x118_a', v_a), ('x118_b', v_b), ('x118_c', v_c), ('x118_d', v_d), ('x118_e', v_e), ('x118_f', v_f);
  m := pg_temp.mat118(v_t, v_a);
  perform pg_temp.ok((m ->> 'own')::int = 1000 and (m ->> 'inherit')::int = 0 and (m ->> 'pct')::numeric = 34.7 and (m ->> 'stars')::int = 2
                     and m ->> 'block' is null,
    format('가운데 일반 가득 = 1켤레값 1,000 → 레어 Lv1 통의 34.7%% (%s) (0118)', m));
  m := pg_temp.mat118(v_t, v_b);
  perform pg_temp.ok((m ->> 'own')::int = round(1000 * (0.7 + 0.6 * (m ->> 'q')::numeric)) and (m ->> 'own')::int between 1170 and 1190
                     and (m ->> 'stars')::int = 3 and m -> 'precious' ? 'STARS3',
    format('★★★(q 0.80) 일반은 1,180 · 아까운 재료 (%s) (0118)', m));
  select * into s from public.market_sneakers where id = v_c;
  m := pg_temp.mat118(v_t, v_c);
  perform pg_temp.ok((m ->> 'repair_part')::int = round((s.dur_max - s.dur_now) * economy.repair_unit_of(s) / 24 * 1000)
                     and (m ->> 'own')::int = 1000 - (m ->> 'repair_part')::int and (m ->> 'own')::int between 400 and 550,
    format('닳은 재료는 가득 수리비(SUP ÷ 24 × 1,000)만큼 덜 — 절반 닳은 일반 %s (0118)', m ->> 'own'));
  m := pg_temp.mat118(v_t, v_d);
  perform pg_temp.ok((m ->> 'inherit')::int = 6030 and (m ->> 'inherit')::int = round(0.5 * economy.forge_cum_need('COMMON', 5)) and (m ->> 'own')::int = 1000
                     and m -> 'precious' ? 'LEVELED',
    format('강화한 재료는 그 레벨까지 통의 합의 50%%를 물려준다 — Lv5 일반 %s (0118)', m));
  m := pg_temp.mat118(v_t, v_e);
  perform pg_temp.ok((m ->> 'own')::int between 900 and 1000 and m ->> 'block' is null,
    format('다 닳은 레어도 수리비만큼 덜고 남는 값이 있다 (%s) (0118)', m ->> 'own'));
  m := pg_temp.mat118(v_t, v_f);
  perform pg_temp.ok((m ->> 'own')::int = 0 and m ->> 'block' = 'NO_VALUE',
    format('다 닳은 일반은 값이 0 — NO_VALUE (%s) (0118)', m));
  m := pg_temp.mat118(v_t, (select id from public.market_sneakers where owner_id = pg_temp.u118(1) and equipped));
  perform pg_temp.ok(m ->> 'block' = 'EQUIPPED', '신은 신발은 재료가 아니다 (0118)');
  perform pg_temp.ok(economy.forge_xp_value((select x from public.market_sneakers x where x.id = v_a))
                     = economy.forge_xp_value((select x from public.market_sneakers x where x.id = v_a)),
    '(값은 대상과 상관없다)');
end $$;

-- 견적 · 넣기 · 요청 번호 · 대성공 · 레벨 상자
do $$
declare v_t bigint := pg_temp.fx('x118_t')::bigint; v_a bigint := pg_temp.fx('x118_a')::bigint; v_c bigint := pg_temp.fx('x118_c')::bigint;
  v_d bigint := pg_temp.fx('x118_d')::bigint; v_f bigint := pg_temp.fx('x118_f')::bigint;
  q jsonb; r jsonb; r2 jsonb; v_key uuid := gen_random_uuid(); s public.market_sneakers; v_jobs int;
begin
  perform set_config('request.jwt.claim.sub', pg_temp.u118(1)::text, false);
  perform pg_temp.ok(public.forge_xp_quote(v_t, '{}') ->> 'error' = 'MATERIALS_INVALID'
                     and public.forge_xp_quote(v_t, array[v_a, v_a]) ->> 'error' = 'MATERIALS_INVALID'
                     and public.forge_xp_quote(v_t, (select array_agg(g) from generate_series(1, 11) g)::bigint[]) ->> 'error' = 'MATERIALS_INVALID',
    '재료는 1 ~ 10켤레 · 겹치지 않게 (0118)');
  perform pg_temp.ok(public.forge_xp_quote(v_t, array[v_f]) ->> 'error' = 'NO_VALUE'
                     and public.forge_xp_quote(v_t, array[v_t]) -> 'unavailable' -> 0 ->> 'block' = 'TARGET',
    '값이 0 인 재료 · 대상 자신은 넣을 수 없다 (0118)');
  q := public.forge_xp_quote(v_t, array[v_a, v_c]);
  perform pg_temp.ok((q ->> 'gain')::int = 1000 + (pg_temp.mat118(v_t, v_c) ->> 'own')::int and q -> 'after' ->> 'level' = '1'
                     and (q -> 'after' ->> 'pct')::numeric = floor((q ->> 'gain')::numeric * 1000 / 2880) / 10,
    format('견적 = 대성공 없이 받는 최소 · %% 는 소수 한 자리 버림 (%s) (0118)', q -> 'after'));
  update public.economy_settings set value = '0' where key = 'forge_xp_crit_chance';
  q := public.forge_xp_quote(v_t, array[v_a, v_d]);
  perform pg_temp.ok(q -> 'after' ->> 'level' = '3' and (q -> 'after' ->> 'levels')::int = 2
                     and (q -> 'energy' ->> 'before')::numeric > (q -> 'energy' ->> 'after')::numeric,
    format('여러 레벨이 한 번에 오른다 · 가장 높은 레벨 신발을 태우면 하루 에너지가 준다(%s → %s) (0118)',
           q -> 'energy' ->> 'before', q -> 'energy' ->> 'after'));
  r := public.forge_xp_add(v_key, v_t, array[v_a, v_d], 'wrong');
  perform pg_temp.ok(r ->> 'error' = 'QUOTE_CHANGED' and r -> 'quote' ->> 'quote_version' = q ->> 'quote_version'
                     and (select status from public.market_sneakers where id = v_a) = 'OWNED',
    '견적 서명이 다르면 넣지 않고 새 견적을 돌려준다 (0118)');
  r := public.forge_xp_add(v_key, v_t, array[v_d, v_a], q ->> 'quote_version');
  select * into s from public.market_sneakers where id = v_t;
  perform pg_temp.ok((r ->> 'ok')::boolean and (r ->> 'levels')::int = 2 and s.level = 3 and s.forge_xp = (r ->> 'xp_after')::int
                     and (r ->> 'gain')::int = (q ->> 'gain')::int and (r ->> 'crits')::int = 0
                     and (select bool_and(status = 'BURNED' and owner_id is null) from public.market_sneakers where id in (v_a, v_d)),
    format('넣기 — 실패 없음 · 재료는 태우고 통에 남은 점수는 다음 레벨로 (Lv%s · %s점) (0118)', s.level, s.forge_xp));
  r2 := public.forge_xp_add(v_key, v_t, array[v_a, v_d], q ->> 'quote_version');
  perform pg_temp.ok(r2 = r and public.forge_xp_result(v_key) = r,
    '같은 요청 번호는 같은 결과(다시 태우지 않는다) (0118)');
  perform pg_temp.ok(public.forge_xp_add(v_key, v_t, array[v_c], 'x') ->> 'error' = 'KEY_REUSED',
    '같은 요청 번호로 다른 재료는 거절 (0118)');
  perform pg_temp.ok((select (x ->> 'xp')::int = s.forge_xp and (x ->> 'need')::int = economy.forge_need('RARE', 3)
                        from jsonb_array_elements(public.my_shoe_xp()) x where (x ->> 'id')::bigint = v_t)
                     and public.my_forge_successes() >= 2,
    '내 신발마다 통 · 강화 성공은 오른 레벨 수로 센다 (0118)');
  select count(*) into v_jobs from public.chain_jobs where user_id = pg_temp.u118(1) and kind = 'SHOE_FORGE';
  perform pg_temp.ok(v_jobs = 1, format('레벨이 오른 경험치 넣기만 체인 기록 (%s) (0118)', v_jobs));
  -- 대성공 100%: 제 값만 두 배
  update public.economy_settings set value = '1' where key = 'forge_xp_crit_chance';
  q := public.forge_xp_quote(v_t, array[v_c]);
  r := public.forge_xp_add(gen_random_uuid(), v_t, array[v_c], q ->> 'quote_version');
  perform pg_temp.ok((r ->> 'crits')::int = 1 and (r ->> 'gain')::int = 2 * (q ->> 'gain')::int,
    format('대성공은 그 재료 제 값 × 2 (%s → %s) (0118)', q ->> 'gain', r ->> 'gain'));
  select count(*) into v_jobs from public.chain_jobs where user_id = pg_temp.u118(1) and kind = 'SHOE_FORGE';
  update public.economy_settings set value = '0' where key = 'forge_xp_crit_chance';
  q := public.forge_xp_quote(v_t, array[pg_temp.fx('x118_b')::bigint]);
  r := public.forge_xp_add(gen_random_uuid(), v_t, array[pg_temp.fx('x118_b')::bigint], q ->> 'quote_version');
  perform pg_temp.ok((r ->> 'levels')::int = 0
                     and (select count(*) from public.chain_jobs where user_id = pg_temp.u118(1) and kind = 'SHOE_FORGE') = v_jobs,
    '레벨이 오르지 않은 넣기는 통에만 쌓이고 체인 기록이 없다 (0118)');
  update public.economy_settings set value = '0.10' where key = 'forge_xp_crit_chance';
end $$;

-- 5레벨 · 만렙 · 예전 길
do $$
declare v_t bigint; v_m bigint[]; q jsonb; r jsonb; s public.market_sneakers; v_old jsonb; i int;
begin
  perform set_config('request.jwt.claim.sub', pg_temp.u118(2)::text, false);
  v_t := pg_temp.shoe118(2, 'COMMON', 4);
  update public.market_sneakers set dur_now = 10 where id = v_t;
  v_m := array[pg_temp.shoe118(2, 'COMMON'), pg_temp.shoe118(2, 'COMMON'), pg_temp.shoe118(2, 'COMMON'), pg_temp.shoe118(2, 'COMMON')];
  update public.economy_settings set value = '0' where key = 'forge_xp_crit_chance';
  q := public.forge_xp_quote(v_t, v_m);
  r := public.forge_xp_add(gen_random_uuid(), v_t, v_m, q ->> 'quote_version');
  select * into s from public.market_sneakers where id = v_t;
  perform pg_temp.ok(s.level = 5 and s.dur_now = s.dur_max and r -> 'level_boxes' = '[5]'::jsonb
                     and exists (select 1 from economy.box_awards a where a.user_id = pg_temp.u118(2) and a.source = 'LEVEL:5'),
    format('5레벨에 닿으면 내구도 가득 · 레벨 상자(%s) (0118)', r -> 'level_boxes'));
  -- 만렙 바로 앞: 넘치는 점수는 버린다
  update public.market_sneakers set level = 19, forge_xp = 0 where id = v_t;
  v_m := array[pg_temp.shoe118(2, 'EPIC')];
  q := public.forge_xp_quote(v_t, v_m);
  perform pg_temp.ok((q ->> 'overflow_possible')::boolean and (q -> 'after' ->> 'overflow')::int > 0,
    '만렙을 넘칠 견적은 미리 알린다 (0118)');
  r := public.forge_xp_add(gen_random_uuid(), v_t, v_m, q ->> 'quote_version');
  select * into s from public.market_sneakers where id = v_t;
  perform pg_temp.ok(s.level = 20 and s.forge_xp = 0 and (r ->> 'overflow')::int > 0,
    format('만렙에 닿으면 통은 0 · 넘친 %s점은 버린다 (0118)', r ->> 'overflow'));
  perform pg_temp.ok(public.forge_xp_materials(v_t) ->> 'error' = 'MAX_LEVEL', '만렙 신발에는 넣을 수 없다 (0118)');
  update public.economy_settings set value = '0.10' where key = 'forge_xp_crit_chance';
  -- 예전 길(예전 앱): 재료는 내구도 가득만 · 만렙이 되면 통을 비운다
  perform pg_temp.ok(economy.setting_num('forge_material_min_durability') = 100,
    '예전 강화의 재료는 내구도 가득만(설정 50 → 100) (0118)');
  update public.market_sneakers set level = 19, forge_xp = 1234 where id = v_t;
  update public.market_sneakers set level = 20 where id = v_t;
  perform pg_temp.ok((select forge_xp from public.market_sneakers where id = v_t) = 0,
    '어떤 길로든 만렙이 되면 통을 비운다 (0118)');
end $$;

-- 대기실 · 크루 러닝 · 예전 앱 함수 그대로
do $$
declare v_t bigint; v_m bigint; v_p bigint; v jsonb;
begin
  perform set_config('request.jwt.claim.sub', pg_temp.u118(3)::text, false);
  v_t := pg_temp.shoe118(3, 'RARE');
  v_m := pg_temp.shoe118(3, 'COMMON');
  insert into public.crews (id, owner_id, name) values ('b6c00000-0000-0000-0000-000000000001', pg_temp.u118(3), '경험치 크루');
  insert into public.crew_members (crew_id, user_id, role) values ('b6c00000-0000-0000-0000-000000000001', pg_temp.u118(3), 'OWNER')
  on conflict do nothing;
  v_p := public.party_create_v2('b6c00000-0000-0000-0000-000000000001', '경험치 방', null, null, null, gen_random_uuid(), 'TOGETHER', null, null, null, null, null);
  perform public.party_join(v_p);
  update public.party_members set sneaker_id = v_m where party_id = v_p and user_id = pg_temp.u118(3);
  perform pg_temp.ok(pg_temp.mat118(v_t, v_m) ->> 'block' = 'IN_ROOM'
                     and public.forge_xp_quote(v_t, array[v_m]) -> 'unavailable' -> 0 ->> 'block' = 'IN_ROOM',
    '대기실에서 고른 신발은 재료가 아니다 — IN_ROOM (0118)');
  perform public.party_leave(v_p);
  insert into economy.crew_runs (user_id, day, crew_id, party_id, started_at, state, sneaker_id)
  values (pg_temp.u118(3), economy.game_day(now()), 'b6c00000-0000-0000-0000-000000000001', v_p, now(), 'RUNNING', v_m);
  perform pg_temp.ok(public.forge_xp_materials(v_t) ->> 'error' = 'RUNNING',
    '크루 러닝 중이면 강화하지 않는다 — RUNNING (0118)');
  delete from economy.crew_runs where user_id = pg_temp.u118(3);
  v := public.forge_materials(v_t);
  perform pg_temp.ok(v is not null, '예전 강화 함수도 그대로 부를 수 있다 (0118)');
end $$;

-- 보상 걸음 · 그 날의 목표 · 목표 보너스 · 상자
do $$
declare r record; v_at timestamptz := now() - interval '5 hours'; b jsonb; s public.walk_sessions; v_bal numeric;
begin
  perform set_config('request.jwt.claim.sub', pg_temp.u118(4)::text, false);
  perform pg_temp.ok((select daily_goal from public.profiles where id = pg_temp.u118(4)) = 6000,
    '새 계정의 하루 목표는 6,000 (0118)');
  perform pg_temp.ok(public.profile_set_daily_goal(3000) = 4000 and public.profile_set_daily_goal(25000) = 20000
                     and public.profile_set_daily_goal(6250) = 6500 and public.profile_set_daily_goal(8000) = 8000,
    '목표는 4,000 ~ 20,000 · 500 단위로 맞춘다 (0118)');
  b := public.box_status();
  perform pg_temp.ok((b ->> 'goal')::int = 8000 and b ->> 'goal_next' is null and b ->> 'rule' = 'REWARD_STEPS'
                     and (b ->> 'goal_bonus')::numeric = 20 and (b ->> 'streak')::int = 1 and jsonb_array_length(b -> 'ticks') = 3,
    format('보상 걸음이 0 인 날은 오늘 목표를 바로 바꾼다 · 막대 눈금 (%s) (0118)', b -> 'ticks'));
  -- 경로 없는 러닝 — 적립은 그대로(상한 안), 보상 걸음은 0
  select * into r from public.record_session(v_at, v_at + interval '1800 seconds', 5000, 1800, '', 0, 1, '', false);
  select * into s from public.walk_sessions where id = r.session_id;
  perform pg_temp.ok(s.reward_steps = 0 and r.verdict_reason like '%경로가 확인되지 않아 보상 걸음에 들지 않았습니다%'
                     and not exists (select 1 from economy.box_awards a where a.user_id = pg_temp.u118(4) and a.source like 'RUN%'),
    format('경로 없는 러닝은 보상 걸음 0 · 러닝 상자 없음 · 까닭 (%s) (0118)', r.verdict_reason));
  v_at := now() - interval '4 hours';
  select * into r from public.record_session(v_at, v_at + interval '1800 seconds', 4500, 1800, pg_temp.track(v_at, 1800, 0.000025), 0, 1, '', false);
  select * into s from public.walk_sessions where id = r.session_id;
  b := public.box_status();
  perform pg_temp.ok(s.reward_steps = 4500 and (b ->> 'reward_steps_today')::int = 4500 and (b ->> 'steps_today')::int = 4500
                     and (select count(*) from economy.box_awards a where a.user_id = pg_temp.u118(4) and a.source like 'RUN%')
                         = (select count(*) from jsonb_array_elements(coalesce(economy.setting('run_box_steps'), '[]'::jsonb)) t where (t #>> '{}')::int <= 4500)
                     and (public.event_progress('daily_goal'))::int = 4500,
    format('경로로 확인된 걸음이 보상 걸음 — 상자 · 오늘 걸음 · 이벤트가 같은 숫자 (%s) (0118)', b ->> 'reward_steps_today'));
  -- 걸은 뒤 목표를 낮추면 오늘은 그대로 · 내일부터
  perform public.profile_set_daily_goal(4000);
  b := public.box_status();
  perform pg_temp.ok((b ->> 'goal')::int = 8000 and (b ->> 'goal_next')::int = 4000 and b ->> 'goal_paid' is null,
    '걸은 뒤 바꾼 목표는 다음 날부터 — 오늘 목표는 그대로 (0118)');
  v_bal := economy.balance_of(pg_temp.u118(4));
  v_at := now() - interval '3 hours';
  select * into r from public.record_session(v_at, v_at + interval '1800 seconds', 4000, 1800, pg_temp.track(v_at, 1800, 0.000023), 0, 1, '', false);
  b := public.box_status();
  perform pg_temp.ok((b ->> 'goal_paid')::numeric = 20
                     and exists (select 1 from public.sup_ledger l where l.user_id = pg_temp.u118(4) and l.ref = 'goal:' || economy.game_day(now()) and l.amount = 20)
                     and b -> 'recent' @> '[{"kind": "GOAL"}]'::jsonb and (b -> 'ticks' -> 2 ->> 'got')::boolean,
    format('목표를 채우면 러닝을 기록할 때 서버가 바로 보너스 (%s SUP) (0118)', b ->> 'goal_paid'));
  begin
    perform public.goal_claim();
    perform pg_temp.ok(false, '이미 받은 목표 보너스는 거절돼야 한다');
  exception when others then
    perform pg_temp.ok(sqlstate = '23505', '예전 앱의 받기는 이미 받았다고 답한다(23505) (0118)');
  end;
end $$;

-- 내구도가 짧은 신발 · 크루 러닝 몫
do $$
declare r record; v_at timestamptz := now() - interval '5 hours'; s public.walk_sessions;
begin
  perform set_config('request.jwt.claim.sub', pg_temp.u118(7)::text, false);
  -- 내구도 150 = 30분. 1시간 달리면 보상 걸음은 절반
  select * into r from public.record_session(v_at, v_at + interval '3600 seconds', 8000, 3600, pg_temp.track(v_at, 3600, 0.000015), 0, 1, '', false);
  select * into s from public.walk_sessions where id = r.session_id;
  perform pg_temp.ok(s.reward_steps = 4000 and s.backed_steps = 8000,
    format('보상 걸음은 신발 내구도가 남아 있던 동안만 (%s / %s) (0118)', s.reward_steps, s.backed_steps));
  perform pg_temp.ok(economy.reward_steps_on(pg_temp.u118(7), economy.game_day(v_at)) = 4000, '(하루 합)');
end $$;

-- 늦게 올린 어제 러닝 · 다 닳은 신발 · 에너지를 다 쓴 뒤 · 되돌리기 스위치
do $$
declare r record; v_y date := economy.game_day(now()) - 1; v_at timestamptz; s public.walk_sessions;
begin
  perform set_config('request.jwt.claim.sub', pg_temp.u118(5)::text, false);
  -- 오늘 목표를 4,000 으로 — 지난 7일은 바꾸기 전 목표(새 계정 6,000)로 굳는다
  perform public.profile_set_daily_goal(4000);
  v_at := economy.game_day_start(v_y) + interval '10 hours';
  select * into r from public.record_session(v_at, v_at + interval '2700 seconds', 6200, 2700, pg_temp.track(v_at, 2700, 0.000025), 0, 1, '', false);
  perform pg_temp.ok(exists (select 1 from public.sup_ledger l where l.user_id = pg_temp.u118(5) and l.ref = 'goal:' || v_y and l.amount = 15)
                     and exists (select 1 from economy.goal_days g where g.user_id = pg_temp.u118(5) and g.day = v_y and g.goal = 6000),
    '늦게 올린 러닝은 그 날의 목표(6,000)로 — 어제 보너스 15 SUP (0118)');
  -- 다 닳은 신발: 보상 걸음 0
  update public.market_sneakers set dur_now = 0 where owner_id = pg_temp.u118(5) and equipped;
  v_at := now() - interval '5 hours';
  select * into r from public.record_session(v_at, v_at + interval '1800 seconds', 4200, 1800, pg_temp.track(v_at, 1800, 0.000024), 0, 1, '', false);
  select * into s from public.walk_sessions where id = r.session_id;
  perform pg_temp.ok(s.reward_steps = 0 and s.backed_steps = 4200, '다 닳은 신발로 달린 걸음은 보상 걸음이 0 (0118)');
  -- 에너지를 다 쓴 뒤의 걸음도 센다
  update public.market_sneakers set dur_now = dur_max where owner_id = pg_temp.u118(5) and equipped;
  insert into public.energy_days (user_id, day, used) values (pg_temp.u118(5), economy.game_day(now()), 1000)
  on conflict (user_id, day) do update set used = 1000;
  v_at := now() - interval '4 hours';
  select * into r from public.record_session(v_at, v_at + interval '1800 seconds', 4200, 1800, pg_temp.track(v_at, 1800, 0.000026), 0, 1, '', false);
  select * into s from public.walk_sessions where id = r.session_id;
  perform pg_temp.ok(s.reward_steps = 4200 and s.rewarded_steps = 0 and r.points_awarded = 0,
    format('에너지를 다 쓴 뒤의 걸음도 보상 걸음 — 적립은 0 (%s · %s) (0118)', s.reward_steps, s.rewarded_steps));
  -- 되돌리기: 'OLD' 면 상자는 적립 걸음으로(이 사람 오늘 적립 걸음 0)
  update public.economy_settings set value = '"OLD"' where key = 'reward_steps_rule';
  perform pg_temp.ok((public.box_status() ->> 'steps_today')::int = 0 and public.box_status() ->> 'rule' = 'OLD',
    '되돌리기 스위치(reward_steps_rule = OLD) — 상자는 예전처럼 적립 걸음 (0118)');
  update public.economy_settings set value = '"REWARD"' where key = 'reward_steps_rule';
  perform pg_temp.ok((public.box_status() ->> 'steps_today')::int = 4200, '(스위치를 되돌리면 보상 걸음)');
end $$;

-- 리뷰 고침: 목표를 낮춘 뒤 올린 지난 러닝 · 재료 16켤레 넘게
do $$
declare r record; v_y date := economy.game_day(now()) - 1; v_at timestamptz; q jsonb; v_t bigint; v_m bigint[] := '{}'; i int;
begin
  perform set_config('request.jwt.claim.sub', pg_temp.u118(6)::text, false);
  update public.profiles set daily_goal = 20000 where id = pg_temp.u118(6);
  -- 어제 목표 20,000 으로 연결 없이 5,000보 → 오늘 아침 목표를 4,000 으로 → 어제 러닝을 올린다
  perform public.profile_set_daily_goal(4000);
  v_at := economy.game_day_start(v_y) + interval '9 hours';
  select * into r from public.record_session(v_at, v_at + interval '1800 seconds', 5000, 1800, pg_temp.track(v_at, 1800, 0.000027), 0, 1, '', false);
  perform pg_temp.ok((select goal from economy.goal_days where user_id = pg_temp.u118(6) and day = v_y) = 20000
                     and not exists (select 1 from public.sup_ledger l where l.user_id = pg_temp.u118(6) and l.ref = 'goal:' || v_y)
                     and (public.box_status() ->> 'goal')::int = 4000,
    '목표를 낮추면 지난 7일은 예전 목표로 굳는다 — 늦게 올린 어제 러닝은 어제 목표(20,000)로 (0118)');
  -- 운영자가 최대 켤레를 20 으로 올려도 18켤레 넣기가 멈추지 않는다(대성공 굴림 바이트)
  update public.economy_settings set value = '20' where key = 'forge_xp_max_materials';
  update public.economy_settings set value = '1' where key = 'forge_xp_crit_chance';
  v_t := pg_temp.shoe118(6, 'EPIC');
  for i in 1 .. 18 loop v_m := v_m || pg_temp.shoe118(6, 'COMMON'); end loop;
  q := public.forge_xp_quote(v_t, v_m);
  r := null;
  perform pg_temp.ok((public.forge_xp_add(gen_random_uuid(), v_t, v_m, q ->> 'quote_version') ->> 'crits')::int = 18,
    '재료 18켤레 — 켤레마다 대성공을 굴린다 (0118)');
  update public.economy_settings set value = '10' where key = 'forge_xp_max_materials';
  update public.economy_settings set value = '0.10' where key = 'forge_xp_crit_chance';
end $$;

-- 올리기 전에 다른 폰에서 태운 신발로 달린 러닝 — 그 신발 값으로 셈한다 · 규칙 바뀜 알림
do $$
declare r record; v_at timestamptz := now() - interval '6 hours'; v_worn bigint; v_t bigint; q jsonb; s public.walk_sessions; v_eq public.market_sneakers;
begin
  perform set_config('request.jwt.claim.sub', pg_temp.u118(6)::text, false);
  update public.economy_settings set value = '0' where key = 'forge_xp_crit_chance';
  -- 내구도 150(30분) 남은 레어로 1시간 달리고, 올리기 전에 그 신발을 재료로 태웠다(다른 폰). 지금 신은 신발은 가득
  v_worn := pg_temp.shoe118(6, 'RARE');
  update public.market_sneakers set dur_now = 150 where id = v_worn;
  v_t := pg_temp.shoe118(6, 'RARE');
  q := public.forge_xp_quote(v_t, array[v_worn]);
  perform public.forge_xp_add(gen_random_uuid(), v_t, array[v_worn], q ->> 'quote_version');
  select * into v_eq from public.market_sneakers where owner_id = pg_temp.u118(6) and equipped;
  select * into r from public.record_session(v_at, v_at + interval '3600 seconds', 8000, 3600, pg_temp.track(v_at, 3600, 0.000016),
                                             0, 1, '', false, v_worn);
  select * into s from public.walk_sessions where id = r.session_id;
  perform pg_temp.ok(s.sneaker_id = v_worn and s.reward_steps = 4000 and s.rewarded_steps <= 4000
                     and (select dur_now from public.market_sneakers where id = v_eq.id) = v_eq.dur_now
                     and (select status from public.market_sneakers where id = v_worn) = 'BURNED',
    format('태운 신발로 달린 러닝은 그 신발 값으로 — 내구도 몫만(%s / 8000) · 지금 신은 신발은 닳지 않는다 (0118)', s.reward_steps));
  update public.economy_settings set value = '0.10' where key = 'forge_xp_crit_chance';
end $$;
do $$
declare v int; v2 int;
begin
  insert into public.push_tokens (token, user_id, platform, locale)
  select 'fcm-token-118-' || lpad(n::text, 12, 'x'), pg_temp.u118(n), 'android', 'ko' from generate_series(1, 3) n on conflict do nothing;
  v := economy.notice_send('REWARD_RULES');
  v2 := economy.notice_send('REWARD_RULES');
  perform pg_temp.ok(v >= 3 and v2 = 0
                     and (select args ->> 'goal' from public.push_outbox where user_id = pg_temp.u118(1) and kind = 'REWARD_RULES') ~ '^[0-9,]+$'
                     and (select link from public.push_outbox where user_id = pg_temp.u118(1) and kind = 'REWARD_RULES') = 'run',
    format('규칙 바뀜 알림(REWARD_RULES)은 받을 폰이 있는 사람마다 한 번 — %s명 (0118)', v));
end $$;

-- 권한 — 서버 안의 셈은 앱이 부르지 못한다 · 목표 표는 볼 수 없다
set role authenticated;
select set_config('request.jwt.claim.sub', 'b6000000-0000-0000-0000-000000000005', false);
do $$ begin
  begin
    perform economy.goal_settle('b6000000-0000-0000-0000-000000000005', current_date);
    perform pg_temp.ok(false, '앱은 목표 정산을 부를 수 없어야 한다');
  exception when insufficient_privilege then
    perform pg_temp.ok(true, '앱은 목표 정산 · 강화 셈을 직접 부를 수 없다 (0118)');
  end;
  begin
    perform 1 from economy.goal_days limit 1;
    perform pg_temp.ok(false, '앱은 목표 표를 볼 수 없어야 한다');
  exception when insufficient_privilege then
    perform pg_temp.ok(true, '앱은 그 날의 목표 표를 볼 수 없다 (0118)');
  end;
end $$;
reset role;
select set_config('request.jwt.claim.sub', '', false);

-- ════════════════════════════════════════════════════════════════════
--  경제의 뿌리(0119) — docs/economy-roots-2026-11-21.md · docs/economy-roots-contract-2026-11-21.md
-- ════════════════════════════════════════════════════════════════════
\echo '── 경제의 뿌리(0119) ────────────────────────────────────────────'
reset role;
select set_config('request.jwt.claim.sub', '', false);

-- 여섯을 예전 값으로 둔 동안(위의 모든 검사)은 0118 과 같은 셈이다 — 굽이 · 에너지 · 수리비가 예전 값인지 먼저 본다
do $$
declare v bigint; s public.market_sneakers; v_old numeric;
begin
  perform pg_temp.ok(economy.forge_need('RARE', 19) = 6054 and economy.forge_base_permille(10) = 700 and economy.energy_max_for_level(5) = 18,
    '예전 값(CLASSIC · 레벨마다 에너지 2)으로 두면 통 · 예전 성공률 · 에너지가 0118 그대로다 (0119)');
  perform set_config('request.jwt.claim.sub', pg_temp.u118(1)::text, false);
  v := pg_temp.shoe118(1, 'COMMON', 20);
  update public.market_sneakers set pts_eff = 20, pts_dur = 30 where id = v;
  select * into s from public.market_sneakers where id = v;
  v_old := round(0.45 * 110 * economy.points_per_step() / 5 * (10000 + (economy.shoe_effective(s)).efficiency_bps) / 10000.0, 8);
  perform pg_temp.ok(economy.repair_unit_of(s) = v_old and economy.wear_mult(s) = 1 and economy.energy_mult(s) = 1,
    '예전 값으로 두면 수리 단가 · 닳는 속도 · 에너지 소모가 포인트와 상관없이 0118 그대로다 (0119)');
  insert into fix (k, v) values ('x119_old_unit', v_old::text), ('x119_shoe', v::text);
end $$;

-- 0119 값으로 켠다. 운은 가운데로 고정한다(숫자를 식으로 맞대어 보려고)
update public.economy_settings set value = v.value
  from (values ('worn_rate', '0.30'::jsonb), ('eff_wear_exp', '1'::jsonb), ('eff_energy_exp', '1'::jsonb), ('dur_repair_exp', '1'::jsonb),
               ('energy_per_level', '0'::jsonb), ('forge_xp_curve', '"LINEAR"'::jsonb),
               ('reward_luck', '[1, 1, 1]'::jsonb), ('wear_luck', '[1, 1, 1]'::jsonb), ('free_repair_hours', '0'::jsonb)) v(key, value)
 where public.economy_settings.key = v.key;

create or replace function pg_temp.u119(n int) returns uuid language sql immutable as $$
  select ('b7000000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid $$;
-- 첫 신발을 일반 Lv20(포인트 50) · 효율 +40% · 착화감 0 · 내구도 p_dur 로, 포인트를 [효율 · 착화감 · 내구도]로 나눠 신긴다
create or replace function pg_temp.mk119(n int, p_dur int default 1500, p_pe int default 0, p_pc int default 0, p_pd int default 0)
returns bigint language plpgsql as $$
declare v bigint;
begin
  insert into auth.users (id, email) values (pg_temp.u119(n), 'u119_' || n || '@test.invalid') on conflict do nothing;
  perform set_config('request.jwt.claim.sub', pg_temp.u119(n)::text, false);
  perform public.economy_bootstrap();
  update public.profiles set created_at = now() - interval '40 days' where id = pg_temp.u119(n);
  select id into v from public.market_sneakers where owner_id = pg_temp.u119(n) and equipped;
  update public.market_sneakers
     set level = 20, efficiency_bps = 4000, comfort_bps = 0, dur_base = p_dur, pts_eff = p_pe, pts_comfort = p_pc, pts_dur = p_pd
   where id = v;
  -- 레벨이 5의 배수를 지나면 다시 나누기가 생긴다(0119) — 검사는 없는 데서 시작한다
  update public.market_sneakers set dur_now = dur_max, pts_respec = false where id = v;
  return v;
end $$;

-- 규칙 묶음 · 통의 굽이 · 에너지 · 운영자 손잡이
do $$
declare j jsonb := public.shoe_rules_v4();
begin
  perform pg_temp.ok((j -> 'stats' ->> 'worn_rate')::numeric = 0.30 and (j -> 'stats' ->> 'eff_wear_exp')::numeric = 1
                     and (j -> 'stats' ->> 'eff_energy_exp')::numeric = 1 and (j -> 'stats' ->> 'dur_repair_exp')::numeric = 1
                     and (j -> 'stats' ->> 'wear_per_minute')::int = 5 and (j -> 'stats' ->> 'energy_base')::numeric = 10
                     and (j -> 'stats' ->> 'energy_per_level')::numeric = 0 and (j -> 'stats' ->> 'steps_per_energy')::int = 600
                     and (j -> 'stats' ->> 'respec_every')::int = 5
                     and j -> 'forge' ->> 'curve' = 'LINEAR' and (j -> 'forge' ->> 'level_growth')::numeric = 0.30,
    format('규칙 묶음에 능력치 규칙 · 통의 굽이가 있다 (%s) (0119)', j -> 'stats'));
  perform pg_temp.ok(economy.forge_need('COMMON', 1) = 2880 and economy.forge_need('RARE', 2) = 3744 and economy.forge_need('RARE', 10) = 10656
                     and economy.forge_need('RARE', 19) = 18432 and economy.forge_need('EPIC', 1) = 8928 and economy.forge_need('EPIC', 25) = 73210
                     and economy.forge_need('RARE', 20) is null,
    '통은 레벨마다 Lv1 통의 30%씩 커진다 — 레어 2,880 → Lv10 10,656 → Lv19 18,432 (0119)');
  -- 레어 만렙까지 통의 합 = 일반 203켤레값(예전 확률 강화의 평균 약 200) · 0118 굽이는 79
  perform pg_temp.ok(economy.forge_cum_need('RARE', 20) = 202464 and economy.forge_cum_need('EPIC', 26) = 1026720,
    format('레어 만렙까지 통의 합 %s점(일반 약 202켤레) · 에픽 %s점 (0119)', economy.forge_cum_need('RARE', 20), economy.forge_cum_need('EPIC', 26)));
  perform pg_temp.ok(economy.forge_base_permille(1) = 952 and economy.forge_base_permille(10) = 192 and economy.forge_base_permille(19) = 73
                     and economy.forge_base_permille(29) >= 0
                     -- 일반 Lv10: 같은 등급 Lv1 재료 3켤레(보너스 90) → 3 ÷ 0.282 = 10.6켤레 ≥ 통 10.656켤레값의 99%
                     and 3000.0 / ((economy.forge_base_permille(10) + 3 * economy.forge_bonus_permille('COMMON', 'COMMON', 1)) / 1000.0)
                         >= economy.forge_need('COMMON', 10) * 0.99
                     and 3000.0 / ((economy.forge_base_permille(19) + 3 * economy.forge_bonus_permille('RARE', 'COMMON', 1)) / 1000.0)
                         >= economy.forge_need('RARE', 19),
    '예전 앱의 확률 강화도 같은 굽이 — 재료 3켤레의 평균 비용이 통보다 싸지 않다(Lv10 기본 19.2%) (0119)');
  perform pg_temp.ok(economy.energy_max_for_level(1) = 10 and economy.energy_max_for_level(20) = 10 and economy.energy_max_for_level(30) = 10,
    '하루 에너지는 레벨과 상관없이 10 (0119)');
  update public.economy_settings set value = '0.5' where key = 'energy_per_level';
  perform pg_temp.ok(economy.energy_max_for_level(5) = 12 and economy.energy_max_for_level(20) = 19.5, '레벨마다 에너지는 설정으로 바꾼다 (0119)');
  update public.economy_settings set value = '0' where key = 'energy_per_level';
  -- 운영자 페이지의 범위 끝에서도 예전 앱의 기본 확률이 0 에서 멈추지 않는다(멈추면 재료 보너스만 남아 예전 앱이 다시 싸진다)
  update public.economy_settings set value = to_jsonb((economy.ops_setting_rule('forge_xp_need')).hi) where key = 'forge_xp_need';
  update public.economy_settings set value = to_jsonb((economy.ops_setting_rule('forge_xp_level_growth')).hi) where key = 'forge_xp_level_growth';
  perform pg_temp.ok(economy.forge_base_permille(29) > 0 and (economy.ops_setting_rule('worn_rate')).hi = 0.45,
    format('손잡이를 끝까지 돌려도 예전 앱 강화의 기본 확률이 남는다(Lv29 %s‰) · 닳은 뒤 적립은 45%% 까지 (0119)', economy.forge_base_permille(29)));
  update public.economy_settings set value = '2.88' where key = 'forge_xp_need';
  update public.economy_settings set value = '0.30' where key = 'forge_xp_level_growth';
  update public.economy_settings set value = '"classic"' where key = 'forge_xp_curve';
  perform pg_temp.ok(economy.forge_need('RARE', 19) = 6054, '굽이 이름은 대소문자를 가리지 않는다 (0119)');
  update public.economy_settings set value = '"LINEAR"' where key = 'forge_xp_curve';
  perform pg_temp.ok((economy.ops_setting_rule('worn_rate')).kind = 'num' and (economy.ops_setting_rule('eff_wear_exp')).hi = 1
                     and (economy.ops_setting_rule('energy_per_level')).hi = 5 and (economy.ops_setting_rule('forge_xp_level_growth')).label is not null
                     and (economy.ops_setting_rule('forge_xp_curve')).kind is null and (economy.ops_setting_rule('dur_repair_exp')).kind is null,
    '운영자 페이지에서 바꾸는 값은 다섯 — 굽이 · 수리 세기는 SQL 창에서만 (0119)');
end $$;

-- 능력치: 효율 포인트는 닳음 · 에너지를 올리고, 가득 수리비는 포인트와 상관없다
do $$
declare v bigint := pg_temp.fx('x119_shoe')::bigint; s public.market_sneakers; v_full numeric; v_e numeric; v_d numeric; v_m numeric;
begin
  -- 일반(포인트 1 = 1%) · 효율 20 · 내구도 30 → u = 1.2 · v = 1.3
  select * into s from public.market_sneakers where id = v;
  perform pg_temp.ok(economy.eff_point_mult(s) = 1.2 and economy.dur_point_mult(s) = 1.3 and economy.wear_mult(s) = 1.2 and economy.energy_mult(s) = 1.2,
    '효율 포인트 20(일반)은 닳는 속도 · 에너지 소모 × 1.2 (0119)');
  perform pg_temp.ok(abs(economy.repair_unit_of(s) - pg_temp.fx('x119_old_unit')::numeric / 1.2 / 1.3) < 0.0000001,
    '내구도 1점 수리비 = 예전 값 ÷ 효율 배수 ÷ 내구도 배수 (0119)');
  v_m := s.dur_max * economy.repair_unit_of(s);
  update public.market_sneakers set pts_eff = 0, pts_dur = 0 where id = v;
  select * into s from public.market_sneakers where id = v;
  v_full := s.dur_max * economy.repair_unit_of(s);
  update public.market_sneakers set pts_eff = 50 where id = v;
  select * into s from public.market_sneakers where id = v;
  v_e := s.dur_max * economy.repair_unit_of(s);
  update public.market_sneakers set pts_eff = 0, pts_dur = 50 where id = v;
  select * into s from public.market_sneakers where id = v;
  v_d := s.dur_max * economy.repair_unit_of(s);
  -- 내구도는 정수라 반 점까지 어긋난다(0.5% 안)
  perform pg_temp.ok(abs(v_e - v_full) < 0.01 and abs(v_d - v_full) < v_full * 0.005 and abs(v_m - v_full) < v_full * 0.005 and s.dur_max = round(s.dur_base * 1.5),
    format('가득 수리비는 포인트를 어디에 넣든 같다 — 없음 %s · 효율 50 %s · 내구도 50 %s · 섞음 %s (0119)',
           round(v_full, 2), round(v_e, 2), round(v_d, 2), round(v_m, 2)));
  update public.economy_settings set value = '0.5' where key = 'eff_wear_exp';
  update public.market_sneakers set pts_eff = 44, pts_dur = 0 where id = v;
  select * into s from public.market_sneakers where id = v;
  perform pg_temp.ok(economy.wear_mult(s) = 1.2 and economy.energy_mult(s) = 1.44, '세기 0.5 면 닳는 속도는 배수의 제곱근만큼 (0119)');
  update public.economy_settings set value = '1' where key = 'eff_wear_exp';
end $$;

-- 닳은 구간: 내구도 150 = 30분. 40분 달리면 30분 몫은 다, 나머지는 30% — 걸음은 다 센다.
-- 러닝은 모두 어제(게임 날) 안에 둔다 — 하루 에너지를 같은 날로 셈하려고
do $$
declare r record; v_d0 timestamptz := economy.game_day_start(economy.game_day(now()) - 1); v_at timestamptz;
  s public.walk_sessions; v bigint; v_pps numeric := economy.points_per_step();
begin
  v := pg_temp.mk119(1, 150);
  v_at := v_d0 + interval '9 hours';
  select * into r from public.record_session(v_at, v_at + interval '2400 seconds', 5000, 2400, pg_temp.track(v_at, 2400, 0.000025), 0, 1, '', false);
  select * into s from public.walk_sessions where id = r.session_id;
  perform pg_temp.ok(r.verdict <> 'VOID' and s.rewarded_steps = 5000 and s.reward_steps = 5000
                     and r.points_awarded = round((3750 + 1250 * 0.30) * v_pps * 1.4, 4)
                     and r.verdict_reason like '%신발이 다 닳은 뒤의 걸음은 일부만 적립했습니다%'
                     and r.verdict_reason not like '%적립하지 않습니다%'
                     and s.energy_used = round(5000 / 600.0, 4)
                     and (select dur_now from public.market_sneakers where id = v) = 0,
    format('수명 30분 신발로 40분: 3,750보는 다 · 1,250보는 30%% → %s SUP · 보상 걸음 5,000 · 에너지는 그대로 (%s) (0119)', r.points_awarded, r.verdict_reason));
  -- 같은 날 0% 신발로 20분 더: 남은 에너지 1.6667 → 1,000보까지(닳은 구간의 걸음도 에너지는 그대로 쓴다), 그 걸음은 30%
  v_at := v_d0 + interval '11 hours';
  select * into r from public.record_session(v_at, v_at + interval '1200 seconds', 2400, 1200, pg_temp.track(v_at, 1200, 0.000025), 0, 1, '', false);
  select * into s from public.walk_sessions where id = r.session_id;
  perform pg_temp.ok(s.rewarded_steps = 1000 and r.points_awarded = round(1000 * 0.30 * v_pps * 1.4, 4) and s.reward_steps = 2400
                     and r.verdict_reason like '%에너지를 다 썼습니다%' and r.verdict_reason like '%일부만 적립했습니다%',
    format('닳은 구간의 걸음도 에너지를 그대로 쓴다 — 남은 에너지로 1,000보 · 30%% (%s SUP · %s) (0119)', r.points_awarded, r.verdict_reason));
  -- 0% 신발로 출발해도 달린다 — 모든 걸음이 30%, 걸음은 다 센다
  v := pg_temp.mk119(8, 150);
  update public.market_sneakers set dur_now = 0 where id = v;
  v_at := v_d0 + interval '9 hours';
  select * into r from public.record_session(v_at, v_at + interval '1200 seconds', 2400, 1200, pg_temp.track(v_at, 1200, 0.000025), 0, 1, '', false);
  select * into s from public.walk_sessions where id = r.session_id;
  perform pg_temp.ok(r.verdict <> 'VOID' and r.points_awarded = round(2400 * 0.30 * v_pps * 1.4, 4) and s.reward_steps = 2400
                     and s.energy_used = 4 and r.verdict_reason not like '%적립이 없습니다%',
    format('내구도 0%% 신발로 달려도 30%%는 받고 걸음은 다 센다 — %s SUP (0119)', r.points_awarded));
  -- 닳은 뒤 적립을 끄면(0) 0118 처럼: 0% 신발은 적립 · 보상 걸음이 없다
  update public.economy_settings set value = '0' where key = 'worn_rate';
  v_at := v_d0 + interval '13 hours';
  select * into r from public.record_session(v_at, v_at + interval '1200 seconds', 2400, 1200, pg_temp.track(v_at, 1200, 0.000024), 0, 1, '', false);
  select * into s from public.walk_sessions where id = r.session_id;
  perform pg_temp.ok(r.points_awarded = 0 and s.reward_steps = 0 and r.verdict_reason like '%내구도가 다 닳은 뒤의 걸음은 적립하지 않습니다%',
    format('worn_rate 0 이면 예전처럼 닳은 뒤 걸음은 적립 · 보상 걸음이 없다 (%s) (0119)', r.verdict_reason));
  update public.economy_settings set value = '0.30' where key = 'worn_rate';
end $$;

-- 효율 포인트: 같은 시간에 더 벌고, 그만큼 빨리 닳고 에너지를 더 쓴다
do $$
declare r record; v_d0 timestamptz := economy.game_day_start(economy.game_day(now()) - 1); v_at timestamptz := v_d0 + interval '9 hours';
  s public.walk_sessions; v bigint; v_pps numeric := economy.points_per_step();
begin
  -- 효율 50(u = 1.5) · 내구도 1,500: 20분 1,200보 → 닳음 100 × 1.5 = 150 · 에너지 2 × 1.5 = 3 · 적립 × 1.5
  v := pg_temp.mk119(2, 1500, 50);
  select * into r from public.record_session(v_at, v_at + interval '1200 seconds', 1200, 1200, pg_temp.track(v_at, 1200, 0.00001), 0, 1, '', false);
  select * into s from public.walk_sessions where id = r.session_id;
  perform pg_temp.ok(r.points_awarded = round(1200 * v_pps * 2.1, 4) and s.energy_used = 3
                     and (select dur_now from public.market_sneakers where id = v) = 1500 - 150 and r.verdict_reason not like '%닳은%',
    format('효율 포인트 50(× 1.5): 20분에 %s SUP · 에너지 3 · 내구도 −150 (0119)', r.points_awarded));
  -- 같은 신발 · 내구도 150 이면 수명은 30분이 아니라 20분 — 30분 달리면 3분의 2 만 가득 구간
  update public.market_sneakers set dur_now = 150 where id = v;
  v_at := v_d0 + interval '11 hours';
  select * into r from public.record_session(v_at, v_at + interval '1800 seconds', 2400, 1800, pg_temp.track(v_at, 1800, 0.00001), 0, 1, '', false);
  select * into s from public.walk_sessions where id = r.session_id;
  perform pg_temp.ok(r.points_awarded = round((1600 + 800 * 0.30) * v_pps * 2.1, 4) and s.reward_steps = 2400
                     and s.energy_used = 6 and r.verdict_reason like '%일부만 적립했습니다%'
                     and (select dur_now from public.market_sneakers where id = v) = 0,
    format('효율 포인트를 넣은 신발은 수명이 짧다 — 내구도 150 이 20분 (%s SUP · %s) (0119)', r.points_awarded, r.verdict_reason));
  -- 에너지가 먼저 끝나면: 남은 에너지 10 − 3 − 6 = 1 → 1 ÷ (1.5 ÷ 600) = 400보까지
  update public.market_sneakers set dur_now = dur_max where id = v;
  v_at := v_d0 + interval '13 hours';
  select * into r from public.record_session(v_at, v_at + interval '1200 seconds', 2400, 1200, pg_temp.track(v_at, 1200, 0.000024), 0, 1, '', false);
  select * into s from public.walk_sessions where id = r.session_id;
  perform pg_temp.ok(s.rewarded_steps between 399 and 400 and r.points_awarded = round(s.rewarded_steps * v_pps * 2.1, 4)
                     and r.verdict_reason like '%에너지를 다 썼습니다%' and s.reward_steps = 2400
                     and (select dur_now from public.market_sneakers where id = v) = 1500 - 25,
    format('에너지가 끝나면 거기까지 — 받은 몫만큼만 닳고 보상 걸음은 다 센다 (%s보 · %s) (0119)', s.rewarded_steps, r.verdict_reason));
end $$;

-- 내구도 포인트 · 착화감 포인트
do $$
declare r record; v_at timestamptz := economy.game_day_start(economy.game_day(now()) - 1) + interval '9 hours';
  s public.walk_sessions; v bigint; v_pps numeric := economy.points_per_step(); m public.market_sneakers;
begin
  -- 내구도 50(× 1.5): 150 → 225 = 45분. 40분을 달려도 닳은 구간이 없다
  v := pg_temp.mk119(3, 150, 0, 0, 50);
  select * into m from public.market_sneakers where id = v;
  select * into r from public.record_session(v_at, v_at + interval '2400 seconds', 5000, 2400, pg_temp.track(v_at, 2400, 0.000025), 0, 1, '', false);
  perform pg_temp.ok(m.dur_max = 225 and r.points_awarded = round(5000 * v_pps * 1.4, 4) and r.verdict_reason not like '%닳은%'
                     and (select dur_now from public.market_sneakers where id = v) = 25,
    format('내구도 포인트 50: 같은 신발이 45분 — 40분을 다 받는다 (%s SUP) (0119)', r.points_awarded));
  -- 착화감 50(일반 · 뽑은 값 0): 에너지 소모 ÷ 1.5 → 하루에 9,000보까지
  v := pg_temp.mk119(4, 1500, 0, 50, 0);
  select * into r from public.record_session(v_at, v_at + interval '3600 seconds', 9600, 3600, pg_temp.track(v_at, 3600, 0.000025), 0, 1, '', false);
  select * into s from public.walk_sessions where id = r.session_id;
  perform pg_temp.ok(s.rewarded_steps between 8990 and 9001 and r.verdict_reason like '%에너지를 다 썼습니다%',
    format('착화감 포인트 50: 에너지 10 으로 약 9,000보(없으면 6,000보) — %s보 (0119)', s.rewarded_steps));
end $$;

-- 포인트 미리보기 · 추천 · 다시 나누기
do $$
declare j jsonb; v bigint; v_at timestamptz; i int; n int;
begin
  -- 기록이 없는 사람: 30분 달리기로 본다 · 수명 안이라 효율이 가장 값지다
  v := pg_temp.mk119(5, 1500);
  j := public.sneaker_points_preview(v);
  perform pg_temp.ok((j ->> 'ok')::boolean and j -> 'basis' ->> 'source' = 'DEFAULT' and (j ->> 'total')::int = 50 and (j ->> 'free')::int = 50
                     and (j -> 'per_point' ->> 'efficiency')::numeric > (j -> 'per_point' ->> 'durability')::numeric
                     and (j -> 'per_point' ->> 'durability')::numeric > 0
                     and (j -> 'recommend' ->> 'efficiency')::int + (j -> 'recommend' ->> 'comfort')::int + (j -> 'recommend' ->> 'durability')::int = 50
                     and (j -> 'now' ->> 'life_min')::numeric = 300 and j ->> 'recommend_all' is null,
    format('미리보기 — 기록이 없으면 30분 달리기 기준 · 포인트마다 하루 약 +N SUP (%s · 추천 %s) (0119)', j -> 'per_point', j -> 'recommend'));
  -- 60분씩 달리는 사람 · 수명 30분 신발: 효율만 넣는 것보다 내구도를 섞는 쪽이 남는다
  v := pg_temp.mk119(6, 150);
  for i in 1 .. 4 loop
    v_at := now() - make_interval(days => i + 1);
    insert into public.walk_sessions (user_id, started_at, ended_at, duration_sec, steps, verified_steps, verdict, gps_backed, energy_pool)
    values (pg_temp.u119(6), v_at, v_at + interval '3600 seconds', 3600, 9000, 9000, 'CLEAN', true, 'PERSONAL');
  end loop;
  j := public.sneaker_points_preview(v);
  perform pg_temp.ok(j -> 'basis' ->> 'source' = 'MINE' and (j -> 'basis' ->> 'runs')::int = 4 and (j -> 'basis' ->> 'avg_min')::numeric = 60
                     and (j -> 'now' ->> 'worn_runs')::int = 4
                     and (j -> 'per_point' ->> 'durability')::numeric > (j -> 'per_point' ->> 'efficiency')::numeric
                     and (j -> 'recommend' ->> 'durability')::int > (j -> 'recommend' ->> 'efficiency')::int
                     and (j -> 'recommend' ->> 'efficiency')::int + (j -> 'recommend' ->> 'comfort')::int + (j -> 'recommend' ->> 'durability')::int = 50
                     and (j -> 'recommend' ->> 'day_net')::numeric > (j -> 'now' ->> 'day_net')::numeric
                     and (j -> 'life_min_per_point' ->> 'efficiency')::numeric < 0 and (j -> 'life_min_per_point' ->> 'durability')::numeric > 0,
    format('오래 달리는 사람에게는 효율보다 내구도가 값지다 — 1포인트 %s · 추천 %s (0119)', j -> 'per_point', j -> 'recommend'));
  -- 효율에 다 넣은 신발 + 다시 나누기: 처음부터 나눈 추천이 지금보다 많이 남는다
  update public.market_sneakers set pts_eff = 50, pts_respec = true where id = v;
  j := public.sneaker_points_preview(v);
  perform pg_temp.ok((j ->> 'respec')::boolean and (j ->> 'free')::int = 0
                     and (j -> 'recommend_all' ->> 'efficiency')::int + (j -> 'recommend_all' ->> 'comfort')::int + (j -> 'recommend_all' ->> 'durability')::int = 50
                     and (j -> 'recommend_all' ->> 'durability')::int > 0
                     and (j -> 'recommend_all' ->> 'day_net')::numeric > (j -> 'now' ->> 'day_net')::numeric,
    format('다시 나눌 수 있으면 처음부터 나눈 추천을 준다 — 지금 %s → 추천 %s (0119)', j -> 'now' ->> 'day_net', j -> 'recommend_all'));
  -- 추천대로 다시 나눈다(낮추는 것은 다시 나누기를 쓴다)
  n := public.sneaker_points_set(v, (j -> 'recommend_all' ->> 'efficiency')::int, (j -> 'recommend_all' ->> 'comfort')::int,
                                 (j -> 'recommend_all' ->> 'durability')::int);
  perform pg_temp.ok(n = 0 and not (select pts_respec from public.market_sneakers where id = v), '추천대로 다시 나누면 다시 나누기를 쓴 것이다 (0119)');
  -- 남의 신발 · 예전 신발
  perform set_config('request.jwt.claim.sub', pg_temp.u119(5)::text, false);
  perform pg_temp.ok(public.sneaker_points_preview(v) ->> 'code' = 'NO_POINTS', '남의 신발은 미리보기를 주지 않는다 (0119)');
end $$;

-- 큰 숫자: 피니시 Lv30 · 내구도 3,774 · 효율 포인트 124(닳는 속도 × 3.2) · 5시간 47,900보 — 걸음 × 내구도 × 12 가 int 를 넘어도 기록된다
do $$
declare r record; v bigint; v_at timestamptz := economy.game_day_start(economy.game_day(now()) - 1) + interval '6 hours'; s public.walk_sessions;
begin
  v := pg_temp.mk119(9, 890);
  update public.market_sneakers set rarity = 'FINISH', level = 30, pts_eff = 124, pts_dur = 180 where id = v;
  update public.market_sneakers set dur_now = dur_max, pts_respec = false where id = v;
  select * into r from public.record_session(v_at, v_at + interval '18000 seconds', 47900, 18000, pg_temp.track(v_at, 18000, 0.000025), 0, 1, '', false);
  select * into s from public.walk_sessions where id = r.session_id;
  perform pg_temp.ok(r.verdict <> 'VOID' and s.reward_steps > 0 and (select dur_max from public.market_sneakers where id = v) = 3774,
    format('아주 큰 신발 · 아주 긴 러닝도 기록된다(큰 수는 numeric 으로) — 보상 걸음 %s · %s (0119)', s.reward_steps, r.verdict_reason));
end $$;

-- 다시 나누기로 내구도 포인트를 바꿔도 남은 내구도는 같은 비율 — 뺐다 넣어 공짜로 채우지 못한다
do $$
declare v bigint; n int; m public.market_sneakers;
begin
  v := pg_temp.mk119(10, 200, 0, 0, 50);                       -- 일반 Lv20 · 내구도 포인트 50 → 최대 300
  update public.market_sneakers set dur_now = 0, pts_respec = true where id = v;
  n := public.sneaker_points_set(v, 0, 0, 0);                  -- 다시 나누기로 모두 뺀다
  n := public.sneaker_points_set(v, 0, 0, 50);                 -- 다시 넣는다
  select * into m from public.market_sneakers where id = v;
  perform pg_temp.ok(m.dur_max = 300 and m.dur_now = 0 and not m.pts_respec,
    format('다 닳은 신발의 내구도 포인트를 뺐다 넣어도 0 그대로다(예전엔 늘어난 100 이 공짜로 찼다) — %s/%s (0119)', m.dur_now, m.dur_max));
  update public.market_sneakers set dur_now = 150, pts_respec = true where id = v;   -- 절반 남음
  n := public.sneaker_points_set(v, 50, 0, 0);                 -- 내구도 → 효율로 옮긴다: 최대 200 · 남은 것도 절반
  select * into m from public.market_sneakers where id = v;
  perform pg_temp.ok(m.dur_max = 200 and m.dur_now = 100,
    format('내구도 포인트를 빼도 남은 비율은 그대로(절반 → 절반) — %s/%s (0119)', m.dur_now, m.dur_max));
  v := pg_temp.mk119(11, 200);                                 -- 가득 찬 신발에 넣으면 가득
  n := public.sneaker_points_set(v, 0, 0, 30);
  select * into m from public.market_sneakers where id = v;
  perform pg_temp.ok(m.dur_max = 260 and m.dur_now = 260, '가득 찬 신발에 내구도 포인트를 넣으면 가득 그대로 (0119)');
end $$;

-- 5레벨마다 다시 나누기 한 번
do $$
declare v bigint;
begin
  v := pg_temp.mk119(7, 1500);
  update public.market_sneakers set level = 4, pts_eff = 0, pts_comfort = 0, pts_dur = 0, pts_respec = false where id = v;
  update public.market_sneakers set level = 5 where id = v;
  perform pg_temp.ok((select pts_respec from public.market_sneakers where id = v), '5레벨에 닿으면 다시 나누기 한 번 (0119)');
  update public.market_sneakers set pts_respec = false where id = v;
  update public.market_sneakers set level = 6 where id = v;
  perform pg_temp.ok(not (select pts_respec from public.market_sneakers where id = v), '6레벨에서는 생기지 않는다 (0119)');
  update public.market_sneakers set level = 11 where id = v;
  perform pg_temp.ok((select pts_respec from public.market_sneakers where id = v), '한 번에 여러 레벨을 올라 10을 지나도 생긴다 (0119)');
end $$;

-- 권한 — 앱은 미리보기만 부른다
insert into fix (k, v) select 'x119_mine', id::text from public.market_sneakers where owner_id = 'b7000000-0000-0000-0000-000000000005' and equipped;
set role authenticated;
select set_config('request.jwt.claim.sub', 'b7000000-0000-0000-0000-000000000005', false);
do $$
declare j jsonb;
begin
  j := public.sneaker_points_preview(pg_temp.fx('x119_mine')::bigint);
  perform pg_temp.ok((j ->> 'ok')::boolean, '앱은 내 신발의 포인트 미리보기를 읽는다 (0119)');
  begin
    perform economy.worn_rate();
    perform pg_temp.ok(false, '앱은 서버 안의 셈을 부를 수 없어야 한다');
  exception when insufficient_privilege then
    perform pg_temp.ok(true, '앱은 능력치 셈을 직접 부를 수 없다 (0119)');
  end;
end $$;
reset role;
select set_config('request.jwt.claim.sub', '', false);

-- ════════════════════════════════════════════════════════════════════
--  함께 달리기 보너스 · 강제 업데이트(0120) — 크루 · 번개의 장면 검사는 tools/together_sim/16-together-fix.sql(CI)
-- ════════════════════════════════════════════════════════════════════
\echo '── 함께 달리기 보너스 · 강제 업데이트(0120) ─────────────────────'
reset role;
select set_config('request.jwt.claim.sub', '', false);
update public.economy_settings set value = v.value
  from (values ('crew_bonus_rule', '"ACTIVE"'::jsonb), ('party_bonus_rule', '"ACTIVE"'::jsonb), ('daily_max_rule', '"HOUR"'::jsonb)) v(key, value)
 where public.economy_settings.key = v.key;
do $$
declare j jsonb := public.shoe_rules_v4();
begin
  perform pg_temp.ok(j -> 'together' ->> 'rule' = 'ACTIVE' and j -> 'together' ->> 'flash_rule' = 'ACTIVE' and (j -> 'together' ->> 'blend_share')::numeric = 0.2 and (j -> 'together' ->> 'min_minutes')::int = 10 and (j -> 'together' ->> 'min_steps')::int = 1500
                     and (j -> 'together' ->> 'goal_share')::numeric = 0.5 and j -> 'daily_max' ->> 'rule' = 'HOUR'
                     and (j -> 'daily_max' ->> 'hour_steps')::int = 9900 and (j -> 'daily_max' ->> 'hour_mult')::numeric = 4,
    format('규칙 묶음에 함께 달린 사람의 문턱 · 하루 최대가 있다 (%s · %s) (0120)', j -> 'together', j -> 'daily_max'));
  perform pg_temp.ok(economy.daily_max_of(null, 4000, 1) = round(4 * 9900 * economy.points_per_step() * 1.4, 4)
                     and economy.daily_max_of(null, 4000, 2) = 2 * economy.daily_max_of(null, 4000, 1),
    format('하루 최대 = 1시간 값 × 4 × 적립 배수 — 가운데 일반 %s SUP (0120)', economy.daily_max_of(null, 4000, 1)));
  perform pg_temp.ok((economy.ops_setting_rule('app_min_version_code')).hi = 999 and (economy.ops_setting_rule('together_goal_share')).kind = 'num',
    '운영자 손잡이에 판 · 목표 몫이 있다 (0120)');
end $$;

-- 강제 업데이트: 정한 판보다 낮은 앱(머리글 없음 = 예전 앱)은 426 update_required, 계정 삭제 · 로그인 안 한 요청은 지나간다
update public.economy_settings set value = '"OPEN"' where key = 'access_mode';
update public.economy_settings set value = '30' where key = 'app_min_version_code';
call pg_temp.as_app('a7900000-0000-0000-0000-000000000001', '/rpc/economy_bootstrap');
select set_config('request.headers', '{}', false);
do $$ begin
  begin
    perform public.access_gate();
    perform pg_temp.ok(false, '머리글 없는 예전 앱은 막혀야 한다');
  exception when others then
    perform pg_temp.ok(sqlstate = 'PT426' and sqlerrm = 'update_required', format('머리글이 없는 예전 앱은 426 update_required (%s %s) (0120)', sqlstate, sqlerrm));
  end;
end $$;
select set_config('request.headers', '{"x-stepup-version": "29"}', false);
call pg_temp.must_fail($q$ select public.access_gate() $q$, '정한 판(30)보다 낮은 판(29)은 막힌다 (0120)');
select set_config('request.headers', '{"x-stepup-version": "30"}', false);
do $$ begin perform public.access_gate(); perform pg_temp.ok(true, '정한 판 이상은 지나간다 (0120)'); end $$;
select set_config('request.headers', '{"x-stepup-version": "23030"}', false);
do $$ begin perform public.access_gate(); perform pg_temp.ok(true, '시험 판 번호(DB 판 × 1000 + 스토어 번호)도 스토어 번호로 본다 (0120)'); end $$;
select set_config('request.headers', '{}', false);
call pg_temp.as_app('a7900000-0000-0000-0000-000000000001', '/rpc/account_delete');
do $$ begin perform public.access_gate(); perform pg_temp.ok(true, '예전 앱도 계정 삭제는 지나간다 (0120)'); end $$;
select set_config('request.jwt.claim.sub', '', false);
select set_config('request.jwt.claims', '{"role":"anon"}', false);
select set_config('request.path', '/rpc/waitlist_register', false);
do $$ begin perform public.access_gate(); perform pg_temp.ok(true, '로그인 안 한 요청(홈페이지)은 판을 보지 않는다 (0120)'); end $$;
update public.economy_settings set value = '0' where key = 'app_min_version_code';
call pg_temp.as_app('a7900000-0000-0000-0000-000000000001', '/rpc/economy_bootstrap');
do $$ begin perform public.access_gate(); perform pg_temp.ok(true, '판을 0 으로 두면 막지 않는다 (0120)'); end $$;
select set_config('request.jwt.claim.sub', '', false);
select set_config('request.jwt.claims', '', false);
select set_config('request.path', '', false);
select set_config('request.headers', '', false);

-- ════════════════════════════════════════════════════════════════════
--  러너 레벨(0121) — 걸음으로 오르는 계정 레벨 · 하루 에너지 · 레벨 상자 · 배지
-- ════════════════════════════════════════════════════════════════════
\echo '── 러너 레벨(0121) ─────────────────────'
reset role;
select set_config('request.jwt.claim.sub', '', false);
select set_config('request.jwt.claims', '', false);
update public.economy_settings set value = '"ON"' where key = 'runner_level_rule';
-- 이 절은 0121 의 셈(에너지 상한 16.5 = 60분)을 본다 — 0122 가 상한을 10 으로 내렸다(아래 0122 절이 다시 본다)
update public.economy_settings set value = '16.5' where key = 'runner_energy_cap';
create or replace function pg_temp.u121(n int) returns uuid language sql immutable as $$
  select ('a1210000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid
$$;
-- 그 사람의 러닝 하나 — 한국 날짜 [p_day] 의 [p_hour] 시, 보상 걸음 [p_steps], 판정 [p_verdict]
create or replace function pg_temp.run121(p_user uuid, p_day date, p_hour int, p_steps int, p_verdict text default 'CLEAN') returns void
language sql as $$
  insert into public.walk_sessions (user_id, started_at, ended_at, duration_sec, steps, verified_steps, reward_steps, verdict, gps_backed, energy_pool)
  values (p_user, economy.game_day_start(p_day) + make_interval(hours => p_hour), economy.game_day_start(p_day) + make_interval(hours => p_hour, mins => 30),
          1800, p_steps, p_steps, p_steps, p_verdict, true, 'PERSONAL')
$$;
create or replace function pg_temp.boxes121(p_user uuid, p_like text) returns int language sql as $$
  select count(*)::int from economy.box_awards where user_id = p_user and source like p_like
$$;
do $$ declare n int; begin
  for n in 1 .. 4 loop
    insert into auth.users (id, email) values (pg_temp.u121(n), 'u121_' || n || '@test.invalid') on conflict do nothing;
  end loop;
end $$;

do $$
declare
  j jsonb;
  d date := economy.game_day(now());
begin
  -- 새 계정 · 러닝 없음: Lv1 · 하루 에너지 5.5(20분)
  perform pg_temp.ok(economy.energy_max(pg_temp.u121(1)) = 5.5, format('새 계정은 러너 Lv1 하루 에너지 5.5 = 20분 (%s) (0121)', economy.energy_max(pg_temp.u121(1))));
  perform set_config('request.jwt.claim.sub', pg_temp.u121(1)::text, false);
  j := public.runner_me();
  perform pg_temp.ok((j ->> 'enabled')::boolean and (j ->> 'level')::int = 1 and (j ->> 'energy_minutes')::int = 20 and (j ->> 'next_energy_minutes')::int = 22
                     and (j ->> 'to_next')::int = 10000 and not (j ->> 'legacy_floor')::boolean and (j -> 'boxes' ->> 'free')::int = 0
                     and (j ->> 'energy_cap_level')::int = 21 and (j -> 'rewards' ->> 'energy_minutes_per_level')::int = 2,
    format('runner_me — 새 계정 Lv1 · 20분 · 다음 22분 · 1만 걸음 남음 (%s) (0121)', j));
  perform set_config('request.jwt.claim.sub', '', false);

  -- 하루 48,000 까지 · 과속으로 멈춘 러닝(0122 — 예전엔 FLAGGED 모두) · VOID 는 빼고 · 다른 날은 더한다 → 48,000 + 12,000 = 60,000 → Lv7
  perform pg_temp.run121(pg_temp.u121(1), d - 3, 2, 30000);
  perform pg_temp.run121(pg_temp.u121(1), d - 3, 5, 30000);
  perform pg_temp.run121(pg_temp.u121(1), d - 2, 2, 12000);
  insert into public.run_penalties (user_id, run_started_at, stopped_at, banned_until)
  values (pg_temp.u121(1), economy.game_day_start(d - 2) + interval '5 hours', economy.game_day_start(d - 2) + interval '5 hours 20 minutes',
          economy.game_day_start(d - 2) + interval '5 hours 30 minutes');
  perform pg_temp.run121(pg_temp.u121(1), d - 2, 5, 20000, 'FLAGGED');
  perform pg_temp.run121(pg_temp.u121(1), d - 2, 8, 20000, 'VOID');
  perform pg_temp.ok(economy.runner_steps_of(pg_temp.u121(1)) = 60000
                     and (select level from economy.runner_levels where user_id = pg_temp.u121(1)) = 7,
    format('러너 걸음 = 하루 48,000 까지 · 과속 · 무효는 빼고 — %s걸음 · Lv%s (0121 · 0122)', economy.runner_steps_of(pg_temp.u121(1)),
           (select level from economy.runner_levels where user_id = pg_temp.u121(1))));
  perform pg_temp.ok(economy.energy_max(pg_temp.u121(1)) = 8.8, format('Lv7 하루 에너지 5.5 + 0.55 × 6 = 8.8 (%s) (0121)', economy.energy_max(pg_temp.u121(1))));
  perform pg_temp.ok(pg_temp.boxes121(pg_temp.u121(1), 'RUNNER:%') = 6 and pg_temp.boxes121(pg_temp.u121(1), 'RUNNER5:%') = 1,
    format('Lv2 ~ 7 보통 상자 6 · Lv5 상급 1 (%s · %s) (0121)', pg_temp.boxes121(pg_temp.u121(1), 'RUNNER:%'), pg_temp.boxes121(pg_temp.u121(1), 'RUNNER5:%')));
  -- 레벨이 그대로면 상자는 다시 나오지 않는다
  perform pg_temp.run121(pg_temp.u121(1), d - 1, 2, 3000);
  perform economy.runner_refresh(pg_temp.u121(1));
  perform pg_temp.ok(pg_temp.boxes121(pg_temp.u121(1), 'RUNNER:%') = 6, '같은 레벨의 상자는 한 번만 (0121)');
  -- Lv10 → 배지 10 · 상급 둘째
  perform pg_temp.run121(pg_temp.u121(1), d - 1, 5, 27000);
  perform set_config('request.jwt.claim.sub', pg_temp.u121(1)::text, false);
  j := public.runner_me();
  perform pg_temp.ok((j ->> 'level')::int = 10 and (j ->> 'badge')::int = 10 and (j -> 'boxes' ->> 'free')::int = 9 and (j -> 'boxes' ->> 'gift')::int = 2
                     and (j ->> 'energy_minutes')::int = 38 and (j ->> 'level_from')::int = 90000 and (j ->> 'next_at')::int = 100000,
    format('Lv10 — 배지 10 · 보통 9 · 상급 2 · 38분 (%s) (0121)', j));
  perform pg_temp.ok((select count(*) from public.runner_badges(array[pg_temp.u121(1), pg_temp.u121(2)])) = 1
                     and (select badge from public.runner_badges(array[pg_temp.u121(1)])) = 10,
    '배지는 Lv10 이 넘은 사람만 (0121)');
  perform set_config('request.jwt.claim.sub', '', false);
  perform pg_temp.ok((select count(*) from public.runner_badges(array[pg_temp.u121(1)])) = 0, '로그인하지 않으면 배지를 돌려주지 않는다 (0121)');

  -- 0121 전에 있던 계정: 예전 하루 에너지(10)보다 줄지 않는다 · 레벨은 걸음대로
  update economy.runner_levels set legacy_energy = 10 where user_id = pg_temp.u121(2);
  insert into economy.runner_levels (user_id, legacy_energy) values (pg_temp.u121(2), 10) on conflict (user_id) do update set legacy_energy = 10;
  perform pg_temp.ok(economy.energy_max(pg_temp.u121(2)) = 10, format('예전 계정은 Lv1 이어도 하루 에너지 10 (%s) (0121)', economy.energy_max(pg_temp.u121(2))));
  perform set_config('request.jwt.claim.sub', pg_temp.u121(2)::text, false);
  j := public.runner_me();
  perform pg_temp.ok((j ->> 'level')::int = 1 and (j ->> 'legacy_floor')::boolean and (j ->> 'energy_minutes')::int = 36 and (j ->> 'level_energy_minutes')::int = 20,
    format('runner_me — 예전 보장이면 legacy_floor · 36분 · 레벨 몫 20분 (%s) (0121)', j));
  perform set_config('request.jwt.claim.sub', '', false);

  -- 규칙을 끄면 예전 에너지(가진 신발 가운데 가장 높은 레벨) · 상자는 멈추고 걸음은 센다 → 다시 켜면 못 받은 레벨의 상자를 준다
  update public.economy_settings set value = '"OFF"' where key = 'runner_level_rule';
  perform pg_temp.ok(economy.energy_max(pg_temp.u121(3)) = economy.energy_max_for_level(1), '규칙을 끄면 하루 에너지는 예전 셈 (0121)');
  perform pg_temp.run121(pg_temp.u121(3), d - 2, 2, 25000);
  perform pg_temp.ok((select level from economy.runner_levels where user_id = pg_temp.u121(3)) = 3 and pg_temp.boxes121(pg_temp.u121(3), 'RUNNER%') = 0,
    '끈 동안에도 걸음 · 레벨은 세고 상자는 주지 않는다 (0121)');
  update public.economy_settings set value = '"ON"' where key = 'runner_level_rule';
  perform economy.runner_refresh(pg_temp.u121(3));
  perform pg_temp.ok(pg_temp.boxes121(pg_temp.u121(3), 'RUNNER:%') = 2, '다시 켜면 그동안 닿은 레벨의 상자를 준다(지난 걸음으로 채운 레벨처럼) (0121)');

  -- 만렙: 이레 × 48,000 = 336,000 → Lv30 · 에너지 가장 많이 16.5(60분) · 다음 없음 · 보통 29 · 상급 6
  for i in 1 .. 7 loop perform pg_temp.run121(pg_temp.u121(4), d - 10 + i, 3, 48000); end loop;
  perform set_config('request.jwt.claim.sub', pg_temp.u121(4)::text, false);
  j := public.runner_me();
  perform pg_temp.ok((j ->> 'level')::int = 30 and j -> 'next_at' = 'null'::jsonb and (j ->> 'energy_minutes')::int = 60 and (j ->> 'energy_max')::numeric = 16.5
                     and (j ->> 'badge')::int = 30 and (j -> 'boxes' ->> 'free')::int = 29 and (j -> 'boxes' ->> 'gift')::int = 6,
    format('만렙 Lv30 — 60분 · 배지 30 · 보통 29 · 상급 6 (%s) (0121)', j));
  perform set_config('request.jwt.claim.sub', '', false);
  perform pg_temp.ok((economy.ops_setting_rule('runner_level_steps')).hi = 100000 and (economy.ops_setting_rule('runner_energy_cap')).kind = 'num',
    '운영자 손잡이에 러너 레벨 넷 (0121)');
end $$;
call pg_temp.must_fail($q$ select public.runner_me() $q$, '로그인하지 않으면 runner_me 는 거절 (0121)');

-- ════════════════════════════════════════════════════════════════════
--  경제 점검 고침(0122) — 함께 뛰기 쪽(묶인 체력 · 8 : 2 무게 · 번개 · 규칙 뒤집기)은 장면 tools/together_sim/18-audit-fixes.sql
-- ════════════════════════════════════════════════════════════════════
\echo '── 경제 점검 고침(0122) ─────────────────────'
reset role;
select set_config('request.jwt.claim.sub', '', false);
select set_config('request.jwt.claims', '', false);
update public.economy_settings set value = '"ON"' where key = 'runner_level_rule';
update public.economy_settings set value = '10' where key = 'runner_energy_cap';
create or replace function pg_temp.u122(n int) returns uuid language sql immutable as $$
  select ('a1220000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid
$$;
do $$ declare n int; begin
  for n in 1 .. 6 loop
    insert into auth.users (id, email) values (pg_temp.u122(n), 'u122_' || n || '@test.invalid') on conflict do nothing;
  end loop;
end $$;

do $$
declare
  j jsonb;
  d date := economy.game_day(now());
  i int;
  v_id bigint;
  v_run int;
begin
  -- A. 인플레이션: 하루 에너지 상한 10(0121 전 모두의 값) — 새 계정 5.5(20분) · Lv9 9.9 · Lv10 부터 · 만렙도 10(36분)
  perform pg_temp.ok(economy.energy_max(pg_temp.u122(1)) = 5.5, format('새 계정은 그대로 5.5 = 20분 (%s) (0122)', economy.energy_max(pg_temp.u122(1))));
  perform pg_temp.run121(pg_temp.u122(2), d - 3, 2, 48000);
  perform pg_temp.run121(pg_temp.u122(2), d - 2, 2, 32000);
  perform pg_temp.ok(economy.energy_max(pg_temp.u122(2)) = 9.9, format('Lv9 하루 에너지 9.9 (%s) (0122)', economy.energy_max(pg_temp.u122(2))));
  for i in 1 .. 7 loop perform pg_temp.run121(pg_temp.u122(1), d - 10 + i, 3, 48000); end loop;
  perform set_config('request.jwt.claim.sub', pg_temp.u122(1)::text, false);
  j := public.runner_me();
  perform pg_temp.ok((j ->> 'level')::int = 30 and (j ->> 'energy_max')::numeric = 10 and (j ->> 'energy_minutes')::int = 36
                     and (j ->> 'energy_cap_level')::int = 10 and (j -> 'boxes' ->> 'free')::int = 29 and (j -> 'boxes' ->> 'gift')::int = 6,
    format('만렙도 하루 에너지 10(36분) · 늘어나는 것은 Lv10 까지 · 상자 · 배지는 그대로 (%s) (0122)', j));
  -- 12. 러너 레벨 상자는 "새로 받은 보상"의 러닝 상자가 아니다
  j := public.box_status();
  perform pg_temp.ok((select count(*) from jsonb_array_elements(j -> 'recent') r where r ->> 'kind' = 'RUN_BOX')
                     = (select count(*) from economy.box_awards a where a.user_id = pg_temp.u122(1) and a.source like 'RUN%' and a.source not like 'RUNNER%'
                          and a.granted_at > now() - interval '3 days'),
    '러너 레벨 상자(RUNNER:)는 box_status recent 의 RUN_BOX 에 섞이지 않는다 (0122)');
  perform set_config('request.jwt.claim.sub', '', false);
  -- 6. 강화 견적의 하루 에너지 = 러너 레벨 에너지(재료가 모두 "가장 높은 레벨 신발"로 찍히던 것)
  perform pg_temp.ok((economy.forge_account_after(pg_temp.u122(1), null, 1, '{}'::bigint[])).energy = economy.energy_max(pg_temp.u122(1)),
    '러너 레벨이 켜져 있으면 강화 견적의 하루 에너지는 energy_max 그대로 (0122)');

  -- 3. 상한 · 자름으로 FLAGGED 가 된 러닝도 러너 걸음에 든다(과속으로 멈춘 러닝 · VOID 만 뺀다)
  perform pg_temp.run121(pg_temp.u122(3), d - 2, 2, 15000, 'FLAGGED');
  perform pg_temp.ok(economy.runner_steps_of(pg_temp.u122(3)) = 15000 and (select level from economy.runner_levels where user_id = pg_temp.u122(3)) = 2,
    format('FLAGGED(상한 · 자름) 러닝의 보상 걸음도 센다 — %s걸음 (0122)', economy.runner_steps_of(pg_temp.u122(3))));

  -- 9. runner_level_steps 는 10,000 아래로 못 낮춘다(낮추면 지난 걸음으로 상자가 나가 되돌릴 수 없다)
  perform pg_temp.ok((economy.ops_setting_rule('runner_level_steps')).lo = 10000, '운영자 손잡이 runner_level_steps 는 10,000 부터 (0122)');

  -- 10. 코스 완주 · 도전 보상도 하루 받은 SUP(하루 최대의 몫)에 든다
  perform economy.ledger_apply(pg_temp.u122(4), 'EARN_COURSE', 12, '검사: 코스', 'course:' || d);
  insert into public.sup_ledger (user_id, kind, amount, description) values (pg_temp.u122(4), 'EARN_EVENT', 250, '검사: 도전');
  perform pg_temp.ok(economy.day_earned(pg_temp.u122(4), d) = 262, format('코스 12 + 도전 250 이 하루 받은 SUP 에 든다 (%s) (0122)', economy.day_earned(pg_temp.u122(4), d)));

  -- 4. 하루 최대 SUP 에 막혀 목표 보너스가 0 이어도 채운 날 · 연속은 남는다
  update public.economy_settings set value = '"HOUR"' where key = 'daily_max_rule';
  perform pg_temp.run121(pg_temp.u122(5), d - 1, 2, 8000);
  update public.walk_sessions set points_awarded = 100000 where user_id = pg_temp.u122(5);
  v_run := coalesce(economy.goal_settle(pg_temp.u122(5), d - 1), -1);
  perform pg_temp.ok(v_run = 0
                     and (select met_at is not null from economy.goal_days where user_id = pg_temp.u122(5) and day = d - 1)
                     and not exists (select 1 from public.sup_ledger l where l.user_id = pg_temp.u122(5) and l.ref = 'goal:' || (d - 1))
                     and economy.goal_streak_before(pg_temp.u122(5), d, 60) = 1,
    format('하루 최대에 막혀 목표 보너스 0 — 채운 날은 남고 다음 날 연속 1 (%s) (0122)', economy.goal_streak_before(pg_temp.u122(5), d, 60)));
  -- 받은 것이 없으면(하루 최대에 막혀 0) 다시 불러도 0 — 원장 · 채운 날은 하나. 남은 몫이 생기면 그때 한 번 주고, 그 뒤로는 끝
  perform pg_temp.ok(economy.goal_settle(pg_temp.u122(5), d - 1) = 0
                     and not exists (select 1 from public.sup_ledger l where l.user_id = pg_temp.u122(5) and l.ref = 'goal:' || (d - 1))
                     and (select count(*) from economy.goal_days where user_id = pg_temp.u122(5) and day = d - 1) = 1,
    '하루 최대에 막힌 날은 다시 불러도 0 — 원장 없음 · 채운 날 하나 (0122)');
  update public.walk_sessions set points_awarded = 0 where user_id = pg_temp.u122(5);
  v_run := coalesce(economy.goal_settle(pg_temp.u122(5), d - 1), -1);
  perform pg_temp.ok(v_run > 0 and (select count(*) from public.sup_ledger l where l.user_id = pg_temp.u122(5) and l.ref = 'goal:' || (d - 1)) = 1,
    format('남은 몫이 생기면 목표 보너스를 그때 준다 (%s) (0122)', v_run));
  perform pg_temp.ok(economy.goal_settle(pg_temp.u122(5), d - 1) is null, '받은 날은 한 번만 정산한다 (0122)');

  -- 11. 가입 선물: 러닝 상자가 먼저 와도 무료 뽑기 10개
  perform economy.box_grant(pg_temp.u122(6), 'RUN2000:' || d, 'FREE', d);
  perform set_config('request.jwt.claim.sub', pg_temp.u122(6)::text, false);
  perform public.economy_bootstrap();
  perform public.economy_bootstrap();
  perform set_config('request.jwt.claim.sub', '', false);
  perform pg_temp.ok((select granted from public.draw_grants where user_id = pg_temp.u122(6) and kind = 'FREE') = 11,
    format('러닝 상자 1 + 가입 선물 10 — 두 번 불러도 한 번 (%s) (0122)', (select granted from public.draw_grants where user_id = pg_temp.u122(6) and kind = 'FREE')));

  -- 1. 폰에서 올린 신발(IMPORT)은 레벨이 올라도 레벨 상자가 없다
  select id into v_id from public.market_sneakers where owner_id = pg_temp.u122(6) and origin = 'STARTER';
  insert into public.market_sneakers (owner_id, faction, rarity, variant, level, luck, comfort, durability)
  values (pg_temp.u122(6), 'NONE', 'COMMON', 0, 1, 1, 1, 100) returning id into v_id;
  update public.market_sneakers set level = 30 where id = v_id;
  perform pg_temp.ok(not exists (select 1 from economy.box_awards a where a.user_id = pg_temp.u122(6) and a.source like 'LEVEL:%'),
    'IMPORT 신발은 레벨이 올라도 레벨 상자를 주지 않는다 (0122)');
end $$;

-- ════════════════════════════════════════════════════════════════════
--  꼼수 · 보안(0123) — 러닝 쪽(태운 신발 · 사본 경로 · 가입 전 · 과속 · 움직인 시간 · 이벤트 시간 몫 · 크루 아이템)은 장면 tools/together_sim/19-cheat-fixes.sql
-- ════════════════════════════════════════════════════════════════════
\echo '── 꼼수 · 보안(0123) ─────────────────────'
reset role;
select set_config('request.jwt.claim.sub', '', false);
select set_config('request.jwt.claims', '', false);
select set_config('request.headers', '', false);
update public.economy_settings set value = '24' where key = 'together_min_account_hours';
update public.economy_settings set value = 'true' where key = 'signup_run_guard';

-- 매일 숫자 문(0124) — 키가 없거나 틀리면 거절, 맞으면 보고서 · 키 만들기는 SQL 창에서만
reset role;
select set_config('stats.key', economy.stats_key_new('test'), false);
do $$
declare v text; v_err text;
begin
  perform pg_temp.ok(not has_function_privilege('anon', 'economy.stats_key_new(text)', 'execute')
                     and not has_function_privilege('authenticated', 'economy.daily_stats_report(text)', 'execute'),
    '매일 숫자: 키 만들기 · 보고서 셈은 앱 역할이 부르지 못한다 (0124)');
  perform set_config('request.headers', '{"x-stats-key": "wrong"}', true);
  begin v := public.daily_stats(); exception when others then v_err := sqlstate; end;
  perform pg_temp.ok(v_err = '42501', '매일 숫자: 틀린 키는 거절 (0124)');
  perform set_config('request.headers', json_build_object('x-stats-key', current_setting('stats.key'))::text, true);
  v := public.daily_stats();
  perform pg_temp.ok(v like '## %이용자 · 활동%' and v like '%**러닝**%' and v like '%**SUP**%', '매일 숫자: 맞는 키는 어제 보고서 (0124)');
  perform pg_temp.ok((select last_used_at is not null from economy.stats_keys where label = 'test'), '매일 숫자: 쓴 시각을 남긴다 (0124)');
end $$;
select set_config('request.headers', '', false);

-- 매일 숫자를 iOS · 안드로이드로(0149) — 앱 판 보고가 머리글로 플랫폼을 적고, 새 문은 플랫폼마다 나눈 JSON
set role authenticated;
call pg_temp.login('11111111-1111-1111-1111-111111111111');
select set_config('request.headers', '{"x-stepup-platform":"ios"}', false);
select public.app_client_report(33, '1.23.1');
call pg_temp.login('22222222-2222-2222-2222-222222222222');
select set_config('request.headers', '{}', false);
select public.app_client_report(33, '1.23.1');
reset role;
select set_config('request.headers', '', false);
do $$
declare v jsonb; v_err text; v_users int;
begin
  perform pg_temp.ok((select platform from public.app_clients where user_id = '11111111-1111-1111-1111-111111111111') = 'ios'
                     and (select platform from public.app_clients where user_id = '22222222-2222-2222-2222-222222222222') = 'android',
    '매일 숫자: 앱 판 보고가 머리글로 플랫폼을 적는다 (0149)');
  perform pg_temp.ok(economy.user_platform('11111111-1111-1111-1111-111111111111') = 'ios'
                     and economy.user_platform('33333333-3333-3333-3333-333333333333') in ('android', 'ios'),
    '매일 숫자: 사람의 플랫폼은 마지막으로 판을 알린 앱 (0149)');
  perform pg_temp.ok(not has_function_privilege('authenticated', 'economy.daily_stats_data(text)', 'execute')
                     and not has_function_privilege('authenticated', 'economy.user_platform(uuid)', 'execute'),
    '매일 숫자: 플랫폼 셈은 앱 역할이 부르지 못한다 (0149)');
  perform set_config('request.headers', '{"x-stats-key": "wrong"}', true);
  begin v := public.daily_stats_v2(); exception when others then v_err := sqlstate; end;
  perform pg_temp.ok(v_err = '42501', '매일 숫자: 플랫폼 문도 틀린 키는 거절 (0149)');
  perform set_config('request.headers', json_build_object('x-stats-key', current_setting('stats.key'))::text, true);
  v := public.daily_stats_v2();
  select count(*) into v_users from auth.users u
   where coalesce(u.email, '') not ilike '%@sim.test' and coalesce(u.email, '') not ilike '%@example.com'
     and not (lower(coalesce(u.email, '')) = any (string_to_array(lower(replace(coalesce(economy.setting('stats_exclude_emails') #>> '{}', ''), ' ', '')), ',')));
  perform pg_temp.ok(v ? 'android' and v ? 'ios' and v ? 'system' and v ->> 'day' = to_char(economy.game_day(now()) - 1, 'YYYY-MM-DD')
                     and (v -> 'android' ->> 'users_total')::int + (v -> 'ios' ->> 'users_total')::int = v_users
                     and jsonb_typeof(v -> 'ios' -> 'versions') = 'array'
                     and jsonb_array_length(v -> 'android' -> 'series') = 30
                     and v -> 'android' -> 'series' -> 29 ->> 'd' = v ->> 'day'
                     and (v -> 'android' -> 'series' -> 29 ->> 'dau')::int = (v -> 'android' ->> 'dau')::int,
    '매일 숫자: 맞는 키는 어제 숫자를 플랫폼마다 (0149)');
end $$;
select set_config('request.headers', '', false);

-- 시험 계정 채우기(0125) — 등급마다 한 켤레 · 아이템 · SUP · 들어가는 문, 다시 불러도 늘지 않는다 · 앱 역할은 못 부른다
reset role;
insert into auth.users (id, email) values ('d1250000-0000-0000-0000-000000000001', 'qa-seed@stepup.test') on conflict do nothing;
do $$
declare v_u uuid := 'd1250000-0000-0000-0000-000000000001'; v_n1 int; v_n2 int; v_msg text;
begin
  v_msg := economy.test_account_seed('QA-Seed@stepup.test');
  select count(*) into v_n1 from public.market_sneakers where owner_id = v_u;
  perform pg_temp.ok((select count(distinct rarity) from public.market_sneakers where owner_id = v_u and origin = 'PAID_DRAW') = 6
                     and (select count(*) from public.market_sneakers where owner_id = v_u and equipped) = 1
                     and not exists (select 1 from public.market_sneakers where owner_id = v_u and dur_now < dur_max),
    '시험 계정: 등급 여섯 모두 한 켤레 · 하나를 신음 · 내구도 가득 (0125)');
  perform pg_temp.ok((select count(*) from public.user_items where user_id = v_u and qty >= 10) = (select count(*) from economy.item_kinds)
                     and economy.balance_of(v_u) >= 50000
                     and (select source from economy.access_grants where user_id = v_u) = 'ADMIN',
    '시험 계정: 아이템 종류마다 10 · SUP 50,000 · 접속 문 열림 (0125)');
  perform economy.test_account_seed('qa-seed@stepup.test');
  select count(*) into v_n2 from public.market_sneakers where owner_id = v_u;
  perform pg_temp.ok(v_n1 = v_n2 and economy.balance_of(v_u) = 50000
                     and (economy.setting('stats_exclude_emails') #>> '{}') like '%qa-seed@stepup.test%',
    '시험 계정: 다시 불러도 신발 · SUP 가 늘지 않고 매일 숫자에서 빠진다 (0125)');
  perform pg_temp.ok(not has_function_privilege('authenticated', 'economy.test_account_seed(text)', 'execute')
                     and not has_function_privilege('anon', 'economy.test_account_seed(text)', 'execute'),
    '시험 계정: 앱 역할은 채우기를 부르지 못한다 (0125)');
end $$;
-- 0133 — 시험 계정은 채운 거래가 끝나면 5판(채운 신발까지 포인트를 한 번 되돌림)
do $$
declare v_u uuid := 'd1250000-0000-0000-0000-000000000001';
begin
  perform pg_temp.ok(economy.stat_v5_for(v_u) and not economy.stat_v5_on()
                     and not economy.stat_v5_for('d1260000-0000-0000-0000-000000000001')
                     and not exists (select 1 from public.market_sneakers where owner_id = v_u and origin not in ('IMPORT', 'MINT') and not pts_respec),
    '시험 계정은 능력치 5판 · 채운 신발도 다시 나눌 수 있다 — 전체 스위치는 꺼진 채 · 다른 계정은 그대로 (0133)');
end $$;

-- 이메일 계정 문(0126) — 이메일 로그인은 시험 계정 목록에 있을 때만, 구글 로그인은 그대로
reset role;
insert into auth.users (id, email) values ('d1260000-0000-0000-0000-000000000001', 'stranger@stepup.test') on conflict do nothing;
select set_config('request.path', '/rest/v1/rpc/my_economy', false);
select set_config('request.jwt.claim.sub', 'd1260000-0000-0000-0000-000000000001', false);
select set_config('request.jwt.claims', '{"role": "authenticated", "app_metadata": {"provider": "email"}}', false);
call pg_temp.must_fail($q$ select public.access_gate() $q$, '이메일 계정: 시험 계정 목록에 없으면 막힌다 (0126)');
select set_config('request.jwt.claim.sub', 'd1250000-0000-0000-0000-000000000001', false);
do $$ begin perform public.access_gate(); perform pg_temp.ok(true, '이메일 계정: 시험 계정(0125 채우기)은 지나간다 (0126)'); end $$;
-- 워커(어테스터 · 코칭)는 이메일로 로그인한다 — 막히면 체인 기록 · 코칭이 멈춘다
reset role;
insert into public.economy_settings (key, value) values ('coaching_worker_user_id', '"d1260000-0000-0000-0000-0000000000cc"')
on conflict (key) do update set value = excluded.value;
select set_config('request.jwt.claim.sub', 'd1260000-0000-0000-0000-0000000000cc', false);
select set_config('request.path', '/rest/v1/rpc/coaching_worker_claim', false);
do $$ begin perform public.access_gate(); perform pg_temp.ok(true, '이메일 계정: 워커 계정은 지나간다 (0126)'); end $$;
insert into public.economy_settings (key, value) values ('coaching_worker_user_id', 'null') on conflict (key) do update set value = excluded.value;
-- 익명 로그인은 구글이 아니다 — 막힌다
select set_config('request.jwt.claim.sub', 'd1260000-0000-0000-0000-000000000001', false);
select set_config('request.path', '/rest/v1/rpc/my_economy', false);
select set_config('request.jwt.claims', '{"role": "authenticated", "is_anonymous": true, "app_metadata": {"provider": "anonymous"}}', false);
call pg_temp.must_fail($q$ select public.access_gate() $q$, '익명 로그인은 막힌다 (0126)');
-- 구글 로그인은 그대로(문이 열려 있으면)
select set_config('request.jwt.claims', '{"role": "authenticated", "app_metadata": {"provider": "google"}}', false);
do $$ begin
  if economy.access_mode() = 'OPEN' then perform public.access_gate(); end if;
  perform pg_temp.ok(true, '구글 로그인은 이 줄에 걸리지 않는다 (0126)');
end $$;
-- 이메일로 시작해 구글을 붙인 계정은 들어온다(providers 배열)
select set_config('request.path', '/rest/v1/rpc/my_economy', false);
select set_config('request.jwt.claims', '{"role": "authenticated", "app_metadata": {"provider": "email", "providers": ["email", "google"]}}', false);
do $$ begin
  if economy.access_mode() = 'OPEN' then perform public.access_gate(); end if;
  perform pg_temp.ok(true, '구글을 붙인 이메일 계정은 이 줄에 걸리지 않는다 (0126)');
end $$;
-- 가입 훅(대시보드에서 켜면) — 구글은 받고, 그 밖은 허용 목록의 이메일만
reset role;
update public.economy_settings set value = '"qa@stepup.test"' where key = 'signup_email_allowlist';
do $$ begin
  perform pg_temp.ok(public.hook_before_user_created('{"user": {"email": "a@b.com", "app_metadata": {"provider": "google"}}}') = '{}'::jsonb
                     and public.hook_before_user_created('{"user": {"email": "x@b.com", "app_metadata": {"provider": "email"}}}') ? 'error'
                     and public.hook_before_user_created('{"user": {"email": "QA@stepup.test", "app_metadata": {"provider": "email"}}}') = '{}'::jsonb
                     and public.hook_before_user_created('{"user": {"is_anonymous": true, "app_metadata": {"provider": "anonymous"}}}') ? 'error',
    '가입 훅: 구글 · 허용 목록만 가입 (0126)');
  perform pg_temp.ok(not has_function_privilege('anon', 'public.hook_before_user_created(jsonb)', 'execute')
                     and not has_function_privilege('authenticated', 'public.hook_before_user_created(jsonb)', 'execute'),
    '가입 훅: 앱 역할은 부르지 못한다 (0126)');
end $$;
update public.economy_settings set value = '""' where key = 'signup_email_allowlist';
select set_config('request.path', '/rest/v1/rpc/account_delete', false);
select set_config('request.jwt.claims', '{"role": "authenticated", "app_metadata": {"provider": "email"}}', false);
do $$ begin perform public.access_gate(); perform pg_temp.ok(true, '이메일 계정: 계정 삭제는 지나간다 (0126)'); end $$;
select set_config('request.path', '', false);
select set_config('request.jwt.claims', '', false);
select set_config('request.jwt.claim.sub', '', false);

-- 보안 점검 고침(0127)
reset role;
insert into auth.users (id, email, raw_user_meta_data, raw_app_meta_data) values
  ('d1270000-0000-0000-0000-000000000001', 'g127@stepup.test', '{"full_name": "아주아주아주아주아주아주긴구글이름입니다"}', '{"provider": "google"}'),
  ('d1270000-0000-0000-0000-000000000002', 'e127@stepup.test', '{"full_name": "StepUp 운영팀"}', '{"provider": "email"}')
on conflict do nothing;
do $$
declare v_err text;
begin
  perform pg_temp.ok((select display_name from public.profiles where id = 'd1270000-0000-0000-0000-000000000001') = left('아주아주아주아주아주아주긴구글이름입니다', 16)
                     and (select display_name from public.profiles where id = 'd1270000-0000-0000-0000-000000000002') = '러너',
    '새 계정 이름: 구글 이름은 16자까지, 이메일 가입이 적어 보낸 이름은 쓰지 않는다 (0127)');
  perform pg_temp.ok(not has_function_privilege('anon', 'public.leaderboard(text, int, text)', 'execute')
                     and has_function_privilege('authenticated', 'public.leaderboard(text, int, text)', 'execute'),
    '순위표는 로그인한 사람만 (0127)');
  perform pg_temp.ok(not has_function_privilege('anon', 'public.walkingday_invite_link(text, text, text, boolean)', 'execute')
                     and not has_function_privilege('anon', 'public.walkingday_proof_submit(text, int, int, text, boolean, text, text)', 'execute')
                     and has_function_privilege('anon', 'public.walkingday_winners()', 'execute'),
    '끝난 워킹데이: 받는 문은 닫고 결과는 그대로 (0127)');
  perform pg_temp.ok(economy.waitlist_client_of('2001:db8:1:2:aaaa::1') = economy.waitlist_client_of('2001:db8:1:2:bbbb::9')
                     and economy.waitlist_client_of('2001:db8:1:2::1') <> economy.waitlist_client_of('2001:db8:1:3::1')
                     and economy.waitlist_client_of('203.0.113.9') <> economy.waitlist_client_of('203.0.113.10')
                     and economy.waitlist_client_of('::ffff:198.51.100.7') = economy.waitlist_client_of('198.51.100.7')
                     and economy.waitlist_client_of('::ffff:198.51.100.7') <> economy.waitlist_client_of('::ffff:198.51.100.8'),
    '같은 곳 횟수: IPv6 는 /64 로 묶는다 · IPv4 는 그대로 (0127)');
  perform pg_temp.ok(round(economy.near_m(37.5, 127.0, 37.5027, 127.0)) between 295 and 305, '거리 셈 300m (0127)');
  update public.economy_settings set value = '3' where key = 'territory_min_members';
  perform set_config('request.jwt.claim.sub', 'd1270000-0000-0000-0000-000000000001', true);  -- 크루 밖의 사람
  perform pg_temp.ok(not exists (select 1 from public.territory_view(37.49, 128.99, 37.53, 129.01)
                                  where (select count(*) from public.crew_members m where m.crew_id = territory_view.crew_id) < 3),
    '크루 영역: 셋보다 적은 크루는 남에게 안 보인다(내 크루는 보인다) (0127)');
  perform set_config('request.jwt.claim.sub', 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb', true);  -- 그 크루의 사람
  perform pg_temp.ok(exists (select 1 from public.territory_view(37.49, 128.99, 37.53, 129.01) where mine),
    '크루 영역: 내 크루는 작아도 보인다 (0127)');
  perform pg_temp.ok(not exists (select 1 from information_schema.table_privileges where table_schema = 'public'
                                  and grantee in ('anon', 'authenticated') and privilege_type = 'TRUNCATE'),
    '앱 역할에 TRUNCATE 없음 (0127)');
end $$;
set role authenticated;
call pg_temp.login('d1270000-0000-0000-0000-000000000001');
call pg_temp.must_fail($q$ select public.market_import(1, 'NONE', 'FINISH', 0, 30, 9.9, 9.9, 100) $q$, 'market_import: 예전 앱에 없던 등급은 거절 (0127)');
do $$
declare v bigint;
begin
  v := public.market_import(2, 'NONE', 'RARE', 0, 30, 1, 1, 100);
  perform pg_temp.ok((select level from public.market_sneakers where id = v) <= 20, 'market_import: 레벨은 20 까지 (0127)');
end $$;
reset role;

-- 카탈로그 검사 — 새 표 · 함수가 문을 넓히면 여기서 걸린다(2차 점검 I). 목록을 늘릴 때는 까닭을 함께 적는다
do $$
declare r record; v_bad text := '';
  -- 앱 역할이 바로 쓸 수 있는 표 · 명령(권한 + 그 명령의 정책). 신고 · 좋아요 · 차단만 — 나머지는 RPC 로만
  v_write_ok text[] := array['content_reports:INSERT', 'course_likes:DELETE', 'course_likes:INSERT', 'post_likes:DELETE', 'post_likes:INSERT',
    'user_blocks:DELETE', 'user_blocks:INSERT', 'user_blocks:UPDATE'];
  -- economy 의 SECURITY DEFINER 가운데 앱 역할이 부를 수 있어도 되는 것(값만 돌려주는 셈)
  v_secdef_ok text[] := array['earn_cap_factor', 'energy_max_for_level', 'forge_base_permille', 'free_repair_next',
    'free_repair_ready', 'points_per_step', 'repair_cost_per_unit', 'repair_unit_of'];
  v_definer_views_ok text[] := array['running_sources_public'];
begin
  for r in select c.relname from pg_class c join pg_namespace n on n.oid = c.relnamespace
            where n.nspname = 'public' and c.relkind in ('r', 'p') and not c.relrowsecurity loop
    v_bad := v_bad || ' RLS 없음:' || r.relname;
  end loop;
  for r in select n.nspname, p.proname from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname in ('public', 'economy', 'coaching') and p.prosecdef
              and not exists (select 1 from unnest(coalesce(p.proconfig, '{}')) c where c like 'search_path=%') loop
    v_bad := v_bad || ' search_path 없음:' || r.nspname || '.' || r.proname;
  end loop;
  for r in
    with cmds(cmd, polcmd) as (values ('INSERT', 'a'), ('UPDATE', 'w'), ('DELETE', 'd')),
    w as (
      select c.relname || ':' || k.cmd as k
        from pg_class c join pg_namespace n on n.oid = c.relnamespace cross join cmds k cross join (values ('anon'), ('authenticated')) ro(role)
       where n.nspname = 'public' and c.relkind in ('r', 'p')
         and (has_table_privilege(ro.role, c.oid, k.cmd) or (k.cmd <> 'DELETE' and has_any_column_privilege(ro.role, c.oid, k.cmd)))
         and (not c.relrowsecurity or exists (
               select 1 from pg_policy pl where pl.polrelid = c.oid and pl.polcmd in (k.polcmd, '*')
                  and (pl.polroles = '{0}' or (select oid from pg_roles where rolname = ro.role) = any (pl.polroles)))))
    select distinct k from w where k <> all (v_write_ok) loop
    v_bad := v_bad || ' 바로 쓰기:' || r.k;
  end loop;
  for r in select n.nspname from pg_namespace n where n.nspname in ('economy', 'coaching')
              and (has_schema_privilege('anon', n.oid, 'USAGE') or has_schema_privilege('authenticated', n.oid, 'USAGE')) loop
    v_bad := v_bad || ' 스키마 열림:' || r.nspname;
  end loop;
  for r in select n.nspname, p.proname from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname in ('economy', 'coaching') and p.prosecdef and p.prorettype <> 'trigger'::regtype
              and has_function_privilege('authenticated', p.oid, 'EXECUTE') and p.proname <> all (v_secdef_ok) loop
    v_bad := v_bad || ' 부를 수 있음:' || r.nspname || '.' || r.proname;
  end loop;
  for r in select c.relname from pg_class c join pg_namespace n on n.oid = c.relnamespace
            where n.nspname = 'public' and c.relkind in ('v', 'm')
              and not coalesce('security_invoker=true' = any (c.reloptions), false)
              and (has_table_privilege('anon', c.oid, 'SELECT') or has_table_privilege('authenticated', c.oid, 'SELECT'))
              and c.relname <> all (v_definer_views_ok) loop
    v_bad := v_bad || ' 만든 사람 권한 뷰:' || r.relname;
  end loop;
  perform pg_temp.ok(v_bad = '', format('카탈로그 — RLS · search_path · 바로 쓰기 · 스키마 · 내부 함수 · 뷰가 목록 밖으로 넓어지지 않았다 [%s] (0123)', v_bad));
end $$;

do $$
declare v_t text; v_route text; v_start timestamptz := now() - interval '1 hour'; v_lat0 double precision;
begin
  perform pg_temp.ok(not has_function_privilege('authenticated', 'public.admin_economy_set(text, jsonb)', 'execute'),
    'admin_economy_set 은 앱 역할이 부를 수 없다(범위 없이 아무 설정 — 운영자는 ops_economy_set) (0123)');
  perform pg_temp.ok(not exists (select 1 from pg_policy where polname in ('post_likes_select_all', 'flash_participants_select_all')),
    '좋아요 · 번개 참석자는 보이는 글의 것만 (0123)');
  -- 이야기 지도는 앞뒤 300m 를 자른다
  select string_agg(format('%s,%s,%s', (37.5 + i * 0.0001)::numeric(12, 6), 127.0, (extract(epoch from v_start) * 1000)::bigint + i * 1000), ';' order by i)
    into v_t from generate_series(0, 200) i;
  v_route := public.story_route(v_t);
  v_lat0 := split_part(split_part(v_route, ';', 1), ',', 1)::double precision;
  perform pg_temp.ok(v_route <> '' and economy.haversine_m(37.5, 127.0, v_lat0, 127.0) >= 290,
    format('이야기 지도의 첫 점은 출발에서 300m 떨어져 있다(%sm) (0123)', round(economy.haversine_m(37.5, 127.0, v_lat0, 127.0)::numeric)));
  -- IP 해시에 비밀 소금
  perform pg_temp.ok(economy.waitlist_client_of('203.0.113.9') <> encode(sha256(convert_to('stepup-waitlist:203.0.113.9', 'UTF8')), 'hex')
                     and economy.waitlist_client_of('203.0.113.9') = economy.waitlist_client_of('203.0.113.9'),
    'IP 해시는 비밀 소금을 친다(고정 문구로는 IPv4 전부를 맞대어 볼 수 있었다) (0123)');
end $$;

-- 보상 이벤트: 2.995 는 3.00 으로 저장된다 — 키를 한 번 더(예전엔 3 아래라 지나갔다) · 하루 넘게 뒤에 시작하는 것도
set role anon;
select set_config('request.headers', '{"cf-connecting-ip": "192.0.2.123"}', false);
do $$
declare v_s text := public.ops_login(pg_temp.fx('key114'))->>'session'; r jsonb; r2 jsonb;
begin
  r := public.ops_event_start(v_s, gen_random_uuid(), '반올림 검사', 2.995, 2);
  r2 := public.ops_event_start(v_s, gen_random_uuid(), '먼 이벤트', 1.5, 2, now() + interval '3 days');
  perform pg_temp.ok(r->>'code' = 'confirm_required' and r2->>'code' = 'confirm_required',
    format('×2.995(저장 3.00) · 사흘 뒤 시작하는 이벤트는 키를 한 번 더 (%s · %s) (0123)', r->>'code', r2->>'code'));
end $$;
reset role;
select set_config('request.headers', '', false);

-- 홈 목표 줄: 하루 최대에 막혀 보너스 없이 채운 날은 goal_paid 0 (예전엔 null — "확인 중"에 머물렀다)
do $$
declare v_u uuid := 'a1230000-0000-0000-0000-000000000001'; j jsonb;
begin
  insert into auth.users (id, email) values (v_u, 'u123_1@test.invalid') on conflict do nothing;
  insert into economy.goal_days (user_id, day, goal, met_at) values (v_u, economy.game_day(now()), 6000, now())
  on conflict (user_id, day) do update set met_at = now();
  perform set_config('request.jwt.claim.sub', v_u::text, false);
  j := public.box_status();
  perform set_config('request.jwt.claim.sub', '', false);
  perform pg_temp.ok((j ->> 'goal_paid')::numeric = 0, format('채운 날 · 보너스 없음은 goal_paid 0 (%s) (0123)', j ->> 'goal_paid'));
end $$;

-- 하루 걸음 상자(0128) — 그날 하루 걸음이 기준을 넘으면 일반 상자 하나, 하루 한 번 · 새 계정은 24시간 뒤 · 끄면 없음
do $$
declare v_u uuid := 'a1280000-0000-0000-0000-000000000001'; v_n uuid := 'a1280000-0000-0000-0000-000000000002';
  v_epoch bigint := economy.game_day(now()) - date '1970-01-01'; j jsonb; j2 jsonb; v_free0 int; v_free1 int;
begin
  insert into auth.users (id, email) values (v_u, 'u128_1@test.invalid'), (v_n, 'u128_2@test.invalid') on conflict do nothing;
  insert into public.profiles (id) values (v_u), (v_n) on conflict do nothing;
  update public.profiles set created_at = now() - interval '3 days' where id = v_u;
  update public.profiles set created_at = now() - interval '1 hour' where id = v_n;
  insert into public.daily_steps (user_id, epoch_day, steps, goal, updated_at) values (v_u, v_epoch, 5000, 6000, now()), (v_n, v_epoch, 9000, 6000, now())
  on conflict (user_id, epoch_day) do update set steps = excluded.steps;
  perform set_config('request.jwt.claim.sub', v_u::text, false);
  j := public.step_box_claim();
  perform pg_temp.ok((j ->> 'got')::boolean = false and (j ->> 'need')::int = 6000, format('걸음 상자: 기준 아래면 없음 (%s) (0128)', j));
  update public.daily_steps set steps = 6500 where user_id = v_u and epoch_day = v_epoch;
  v_free0 := coalesce((select granted from public.draw_grants where user_id = v_u and kind = 'FREE'), 0);
  j := public.step_box_claim();
  j2 := public.step_box_claim();
  v_free1 := coalesce((select granted from public.draw_grants where user_id = v_u and kind = 'FREE'), 0);
  perform pg_temp.ok((j ->> 'new')::boolean and not (j2 ->> 'new')::boolean and (j2 ->> 'got')::boolean and v_free1 = v_free0 + 1,
    format('걸음 상자: 기준을 넘으면 상자 하나 · 두 번 불러도 하나 (%s → %s) (0128)', v_free0, v_free1));
  perform set_config('request.jwt.claim.sub', v_n::text, false);
  j := public.step_box_claim();
  perform pg_temp.ok(not (j ->> 'got')::boolean and (j ->> 'account_new')::boolean, format('걸음 상자: 가입 24시간 전에는 없음 (%s) (0128)', j));
  update public.economy_settings set value = '"OFF"' where key = 'step_box_rule';
  j := public.step_box_claim();
  perform pg_temp.ok(j = '{"on": false}'::jsonb, '걸음 상자: 끄면 없음 (0128)');
  update public.economy_settings set value = '"ON"' where key = 'step_box_rule';
  perform set_config('request.jwt.claim.sub', '', false);
  perform pg_temp.ok(not has_function_privilege('anon', 'public.step_box_claim()', 'execute'), '걸음 상자: 로그인 안 한 사람은 부를 수 없다 (0128)');
end $$;

-- 스댕이 키우기 = 출석(0129) — 하루 밥 한 번 · 목표를 채우면 간식 · 단계 보상 한 번씩 · 다 키우면 배지와 새 시즌 · 새 계정은 24시간 뒤 보상
do $$
declare v_u uuid := 'a1290000-0000-0000-0000-000000000001'; v_n uuid := 'a1290000-0000-0000-0000-000000000002';
  v_day date := economy.game_day(now()); j jsonb; v_free0 int; v_gift0 int; v_drink0 int;
begin
  insert into auth.users (id, email) values (v_u, 'u129_1@test.invalid'), (v_n, 'u129_2@test.invalid') on conflict do nothing;
  insert into public.profiles (id) values (v_u), (v_n) on conflict do nothing;
  update public.profiles set created_at = now() - interval '3 days' where id = v_u;
  update public.profiles set created_at = now() - interval '1 hour' where id = v_n;
  delete from economy.goal_days where user_id in (v_u, v_n) and day = v_day;
  perform set_config('request.jwt.claim.sub', v_u::text, false);
  j := public.pup_me();
  perform pg_temp.ok((j ->> 'stage')::int = 0 and not (j ->> 'fed_today')::boolean and (j ->> 'next_at')::int = 1,
    format('스댕이: 처음엔 알 · 오늘 밥 안 줌 (%s) (0129)', j));
  j := public.pup_feed();
  perform pg_temp.ok(j ->> 'fed' = 'MEAL' and (j ->> 'points')::int = 1 and (j ->> 'stage')::int = 1 and (j ->> 'fed_today')::boolean,
    format('스댕이: 첫 밥 — 성장 1 · 단계 1 (%s) (0129)', j));
  j := public.pup_feed();
  perform pg_temp.ok(j -> 'fed' = 'null'::jsonb and j ->> 'reason' = 'goal' and (j ->> 'points')::int = 1,
    format('스댕이: 같은 날 두 번째는 목표 전이면 없음 (%s) (0129)', j));
  insert into economy.goal_days (user_id, day, goal, met_at) values (v_u, v_day, 6000, now())
  on conflict (user_id, day) do update set met_at = now();
  perform pg_temp.ok((public.pup_me() ->> 'snack_ready')::boolean, '스댕이: 목표를 채우면 간식 준비 (0129)');
  j := public.pup_feed();
  perform pg_temp.ok(j ->> 'fed' = 'SNACK' and (j ->> 'points')::int = 2 and not (j ->> 'snack_ready')::boolean,
    format('스댕이: 간식 — 성장 2 (%s) (0129)', j));
  j := public.pup_feed();
  perform pg_temp.ok(j -> 'fed' = 'null'::jsonb and j ->> 'reason' = 'done', format('스댕이: 밥 · 간식 뒤엔 내일 (%s) (0129)', j));
  -- 다음 날 밥 → 단계 2 · 에너지 드링크
  v_drink0 := coalesce((select qty from public.user_items where user_id = v_u and kind = 'ENERGY_DRINK'), 0);
  update economy.pup_state set last_meal = v_day - 1, last_snack = v_day - 1 where user_id = v_u;
  j := public.pup_feed();
  perform pg_temp.ok((j ->> 'stage')::int = 2 and jsonb_array_length(j -> 'new_rewards') = 1
      and coalesce((select qty from public.user_items where user_id = v_u and kind = 'ENERGY_DRINK'), 0) = v_drink0 + 1,
    format('스댕이: 단계 2 에 에너지 드링크 하나 (%s) (0129)', j));
  -- 하루 더 → 단계 3 · 일반 상자
  v_free0 := coalesce((select granted from public.draw_grants where user_id = v_u and kind = 'FREE'), 0);
  update economy.pup_state set points = 6, last_meal = v_day - 1, last_snack = v_day - 1 where user_id = v_u;
  j := public.pup_feed();
  perform pg_temp.ok((j ->> 'stage')::int = 3
      and coalesce((select granted from public.draw_grants where user_id = v_u and kind = 'FREE'), 0) = v_free0 + 1,
    format('스댕이: 단계 3 에 일반 상자 하나 (%s) (0129)', j));
  -- 마지막 날 → 다 키움 · 배지 · 남은 단계 보상(상급 상자 포함) 한 번씩
  v_gift0 := coalesce((select granted from public.draw_grants where user_id = v_u and kind = 'GIFT'), 0);
  update economy.pup_state set points = 29, last_meal = v_day - 1, last_snack = v_day - 1 where user_id = v_u;
  j := public.pup_feed();
  perform pg_temp.ok((j ->> 'grown')::boolean and (j ->> 'completed')::boolean and (j ->> 'seasons_done')::int = 1 and (j ->> 'stage')::int = 7
      and coalesce((select granted from public.draw_grants where user_id = v_u and kind = 'GIFT'), 0) = v_gift0 + 1
      and (select count(*) from economy.pup_rewards where user_id = v_u and season = 1) = 6,
    format('스댕이: 다 키우면 배지 · 상급 상자 · 단계 보상 여섯 (%s) (0129)', j));
  j := public.pup_feed();
  perform pg_temp.ok(j -> 'fed' = 'null'::jsonb and j ->> 'reason' = 'grown', format('스댕이: 다 자란 날엔 간식 없음 (%s) (0129)', j));
  -- 다음 날 → 새 시즌
  update economy.pup_state set last_meal = v_day - 1, last_snack = v_day - 1 where user_id = v_u;
  j := public.pup_feed();
  perform pg_temp.ok((j ->> 'season')::int = 2 and (j ->> 'points')::int = 1 and (j ->> 'seasons_done')::int = 1
      and not exists (select 1 from jsonb_array_elements(j -> 'rewards') r where (r ->> 'got')::boolean),
    format('스댕이: 다음 날 새 시즌 — 처음부터 · 배지는 남음 (%s) (0129)', j));
  -- 새 계정 — 자라지만 보상은 24시간 뒤, 그때 밀린 단계 보상을 한 번에
  perform set_config('request.jwt.claim.sub', v_n::text, false);
  update economy.pup_state set points = 0 where user_id = v_n;
  insert into economy.pup_state (user_id, points, last_meal) values (v_n, 2, v_day - 1) on conflict (user_id) do update set points = 2, last_meal = v_day - 1;
  j := public.pup_feed();
  perform pg_temp.ok((j ->> 'stage')::int = 2 and jsonb_array_length(j -> 'new_rewards') = 0 and (j ->> 'account_new')::boolean,
    format('스댕이: 새 계정은 단계에 닿아도 보상 없음 (%s) (0129)', j));
  update public.profiles set created_at = now() - interval '2 days' where id = v_n;
  j := public.pup_feed();
  perform pg_temp.ok(jsonb_array_length(j -> 'new_rewards') = 1 and (select count(*) from economy.pup_rewards where user_id = v_n) = 1
      and (j -> 'rewards' -> 1 ->> 'got')::boolean,
    format('스댕이: 24시간 뒤 밀린 단계 보상 (%s) (0129)', j));
  update public.economy_settings set value = '"OFF"' where key = 'pup_rule';
  perform pg_temp.ok(public.pup_feed() = '{"on": false}'::jsonb and public.pup_me() = '{"on": false}'::jsonb, '스댕이: 끄면 없음 (0129)');
  update public.economy_settings set value = '"ON"' where key = 'pup_rule';
  perform set_config('request.jwt.claim.sub', '', false);
  perform pg_temp.ok(not has_function_privilege('anon', 'public.pup_feed()', 'execute')
      and not has_function_privilege('authenticated', 'economy.pup_grant_due(uuid, int, int)', 'execute'),
    '스댕이: 로그인 안 한 사람 · 앱이 내부 함수를 부를 수 없다 (0129)');
end $$;

-- ════════════════════════════════════════════════════════════════════
--  능력치 대격변 · 행운(0130) — docs/stat-overhaul-v5-build-2026-11-29.md. 꺼 둔 채로는 지금 셈 그대로 · 켜면 5판
-- ════════════════════════════════════════════════════════════════════
\echo '── 능력치 대격변 · 행운(0130) ──────────────────────────────────'
do $$
declare v_u uuid := 'a1300000-0000-0000-0000-000000000001'; v bigint; m public.market_sneakers; e record; r record; j jsonb;
  v_d0 timestamptz := economy.game_day_start(economy.game_day(now()) - 1); v_at timestamptz; v_tau numeric; v_eff numeric;
  v_pts int; w public.walk_sessions; v_bal numeric; v_lam0 numeric;
begin
  perform pg_temp.ok(not economy.stat_v5_on(), '대격변은 꺼 둔 채로 올라간다 (0130)');
  perform pg_temp.ok(not exists (select 1 from public.market_sneakers where luck_base is null or comfort_v5 is null),
    '모든 신발에 행운 · 5판 착화감이 들어 있다 (0130)');
  perform pg_temp.ok(not exists (select 1 from public.market_sneakers x, lateral economy.v5_luck_range(x.rarity) g
                                  where x.luck_base not between g.lo and g.hi),
    '행운은 등급 범위 안 — 일반 0 ~ 8 · 피니시 20 ~ 40 (0130)');
  -- 꺼져 있으면 4판 셈 그대로
  insert into auth.users (id, email) values (v_u, 'u130_1@test.invalid') on conflict do nothing;
  perform set_config('request.jwt.claim.sub', v_u::text, false);
  perform public.economy_bootstrap();
  update public.profiles set created_at = now() - interval '40 days' where id = v_u;
  select id into v from public.market_sneakers where owner_id = v_u and equipped;
  update public.market_sneakers set rarity = 'RARE', level = 20, efficiency_bps = 4000, pts_eff = 10, pts_comfort = 0, pts_dur = 0, pts_respec = false where id = v;
  update public.market_sneakers set dur_now = dur_max where id = v;
  select * into m from public.market_sneakers where id = v;
  e := economy.shoe_effective(m);
  perform pg_temp.ok(e.efficiency_bps = round(14000 * (1 + economy.point_rate_of('RARE') * 10 / 10000.0)) - 10000 and economy.wear_mult(m) > 1,
    format('꺼져 있으면 효율 포인트는 4판 그대로 — 효율 %s bps · 닳음 × %s (0130)', e.efficiency_bps, economy.wear_mult(m)));
  begin
    perform public.sneaker_points_set_v5(v, 10, 0, 0, 1, null);
    perform pg_temp.ok(false, '꺼져 있으면 행운 포인트를 나눌 수 없다 (0130)');
  exception when sqlstate '22023' then
    perform pg_temp.ok(true, '꺼져 있으면 행운 포인트를 나눌 수 없다 (0130)');
  end;

  -- 켜기
  perform set_config('request.jwt.claim.sub', '', false);
  j := economy.stat_v5_switch();
  perform pg_temp.ok(economy.stat_v5_on() and economy.fx('runner_energy_cap', 0) = 16.5 and (j ->> 'shoes_reset')::int > 0
      and not exists (select 1 from public.market_sneakers where origin not in ('IMPORT', 'MINT') and (pts_eff + pts_comfort + pts_dur + pts_luck > 0 or not pts_respec))
      and not exists (select 1 from public.market_sneakers where dur_max <> economy.dur_max_of(dur_base, rarity, pts_dur)),
    format('켜면 5판 · 하루 에너지 상한 16.5 · 모든 신발 포인트 되돌림(다시 나누기) · 최대 내구도 5판 식 (%s) (0130)', j));
  perform set_config('request.jwt.claim.sub', v_u::text, false);
  select * into m from public.market_sneakers where id = v;
  v_tau := 0.2 * economy.points_total_of('DRAW', 'RARE', economy.max_level('RARE'));
  perform pg_temp.ok(economy.v5_curve(0, 'RARE') = 0 and abs(economy.v5_curve(round(v_tau)::int, 'RARE') - (1 - exp(-round(v_tau) / v_tau))) < 0.000001,
    format('굽이 — 0 이면 0 · τ(%s) 포인트면 1 − 1/e (0130)', round(v_tau, 1)));
  e := economy.shoe_effective(m);
  perform pg_temp.ok(e.efficiency_bps = round(14000 * 0.864) - 10000 and economy.wear_mult(m) = 1 and economy.energy_mult(m) = 1,
    format('5판: 포인트 0 효율 = 뽑은 효율 × K(레어 0.864) → %s bps · 효율이 닳음 · 에너지를 올리지 않는다 (0130)', e.efficiency_bps));
  -- 포인트 넷 — 행운도
  v_pts := economy.points_total_of(m.origin, m.rarity, m.level);
  v_lam0 := economy.v5_lambda(m);
  perform public.sneaker_points_set_v5(v, v_pts / 4, v_pts / 4, v_pts / 4, v_pts / 4, null);
  select * into m from public.market_sneakers where id = v;
  e := economy.shoe_effective(m);
  v_eff := 1.4 * 0.864 * (1 + 0.217 * (1 - exp(-(v_pts / 4) / v_tau)));
  perform pg_temp.ok(m.pts_luck = v_pts / 4 and abs((10000 + e.efficiency_bps) / 10000.0 - v_eff) < 0.0002
      and economy.v5_lambda(m) > v_lam0 and economy.v5_comfort(m) > m.comfort_v5
      and m.dur_max = round(m.dur_base * (1 + 0.217 * economy.v5_curve(v_pts / 4, 'RARE'))) and e.points_free = v_pts - 4 * (v_pts / 4),
    format('포인트 넷 — 효율 × %s · 행운 %s → %s · 착화감 %s → %s · 최대 내구도 %s (0130)', round(v_eff, 4), round(v_lam0 * 100, 1),
           round(economy.v5_lambda(m) * 100, 1), m.comfort_v5, round(economy.v5_comfort(m), 4), m.dur_max));
  -- 같은 신발로 포인트만 바꿔도 가득 수리비는 같다
  declare v_full1 numeric; v_full2 numeric;
  begin
    v_full1 := m.dur_max * economy.repair_unit_of(m);
    update public.market_sneakers set pts_eff = v_pts, pts_comfort = 0, pts_dur = 0, pts_luck = 0, dur_max = economy.dur_max_of(dur_base, rarity, 0),
           dur_now = economy.dur_max_of(dur_base, rarity, 0) where id = v;
    select * into m from public.market_sneakers where id = v;
    v_full2 := m.dur_max * economy.repair_unit_of(m);
    perform pg_temp.ok(abs(v_full1 - v_full2) < v_full1 * 0.005,
      format('5판도 가득 수리비는 포인트를 어디에 넣든 같다 — %s · %s (0130)', round(v_full1, 2), round(v_full2, 2)));
    update public.market_sneakers set pts_eff = v_pts / 4, pts_comfort = v_pts / 4, pts_dur = v_pts / 4, pts_luck = v_pts / 4 where id = v;
    update public.market_sneakers set dur_now = dur_max where id = v;
    select * into m from public.market_sneakers where id = v;
  end;

  -- 러닝: 착화감은 더한 줄 하나 · 결과는 run_luck · 같은 러닝을 다시 올려도 두 번 주지 않는다
  v_at := v_d0 + interval '9 hours';
  v_bal := economy.balance_of(v_u);
  select * into r from public.record_session(v_at, v_at + interval '1800 seconds', 4500, 1800, pg_temp.track(v_at, 1800, 0.000025), 0, 1, '', false);
  select * into w from public.walk_sessions where id = r.session_id;
  j := public.run_luck((select w2.started_at from public.walk_sessions w2 where w2.id = r.session_id));
  perform pg_temp.ok(r.verdict = 'CLEAN' and (j ->> 'comfort')::numeric > 0 and (j ->> 'extra')::numeric >= (j ->> 'comfort')::numeric
      and abs(r.balance - v_bal - w.points_awarded) < 0.0001 and r.points_awarded = w.points_awarded and j ? 'luck'
      and exists (select 1 from public.sup_ledger l where l.user_id = v_u and l.ref = 'v5:' || r.session_id),
    format('5판 러닝 — %s SUP(착화감 · 행운 %s) · 잔고가 맞는다 (%s) (0130)', r.points_awarded, j ->> 'extra', j));
  select * into r from public.record_session(v_at, v_at + interval '1800 seconds', 4500, 1800, pg_temp.track(v_at, 1800, 0.000025), 0, 1, '', false);
  perform pg_temp.ok((select count(*) from public.sup_ledger l where l.user_id = v_u and l.ref = 'v5:' || w.id) = 1
      and (select count(*) from economy.v5_sessions x where x.user_id = v_u) = 1,
    '같은 러닝을 다시 올려도 5판 몫은 한 번 (0130)');
  perform pg_temp.ok((select coalesce(x.carry, 0) >= 0 and x.find_seq >= 0 from economy.luck_state x where x.user_id = v_u),
    '줍기 상태가 남는다 (0130)');

  -- 손상된 신발 — 적립 0, 100% 로 채우면 풀린다
  update public.market_sneakers set damaged_at = now() where id = v;
  delete from public.energy_days where user_id = v_u;
  v_at := v_d0 + interval '12 hours';
  select * into r from public.record_session(v_at, v_at + interval '900 seconds', 2200, 900, pg_temp.track(v_at, 900, 0.000025), 0, 1, '', false);
  perform pg_temp.ok(r.points_awarded = 0 and r.verdict_reason like '%손상된 신발%' and (public.run_luck((select w2.started_at from public.walk_sessions w2 where w2.id = r.session_id)) ->> 'damaged_shoe')::boolean
      and (public.run_luck((select w2.started_at from public.walk_sessions w2 where w2.id = r.session_id)) ->> 'extra')::numeric < 0,
    format('손상된 신발로 달리면 적립 0 (%s · %s) (0130)', r.points_awarded, r.verdict_reason));
  update public.market_sneakers set dur_now = dur_max where id = v;
  perform pg_temp.ok((select damaged_at is null from public.market_sneakers where id = v), '100% 로 채우면 손상이 풀린다 (0130)');

  -- 0% 로 출발 — 손상 굴림은 레벨이 높을수록 · 행운이 높을수록 낮다
  j := public.luck_odds(v);
  perform pg_temp.ok((j ->> 'damage_mult')::numeric < 1 and (j ->> 'find')::numeric > (j ->> 'reward')::numeric
      and abs((j -> 'tiers' ->> 0)::numeric + (j -> 'tiers' ->> 1)::numeric + (j -> 'tiers' ->> 2)::numeric - 1) < 0.0001,
    format('확률 고지 — 출발 · 줍기 · 보상 · 등급 비율 합 1 (%s) (0130)', j));
  j := public.my_sneakers_v5();
  perform pg_temp.ok(j ->> 'rule' = 'V5' and jsonb_array_length(j -> 'shoes') >= 1 and (j -> 'shoes' -> 0) ? 'luck'
      and (j -> 'shoes' -> 0) ? 'comfort_pct' and (j -> 'shoes' -> 0) ? 'efficiency_mult',
    '앱은 my_sneakers_v5 로 행운 · 착화감 · 배수를 읽는다 (0130)');

  -- 예전 앱(셋)은 행운을 그대로 두고 나눈다
  update public.market_sneakers set pts_respec = true where id = v;
  perform public.sneaker_points_set(v, 0, 0, 0, null);
  perform pg_temp.ok((select pts_luck = v_pts / 4 and pts_eff = 0 from public.market_sneakers where id = v), '예전 앱의 포인트 나누기는 행운을 건드리지 않는다 (0130)');

  -- 권한
  perform set_config('request.jwt.claim.sub', '', false);
  perform pg_temp.ok(not has_function_privilege('authenticated', 'economy.stat_v5_switch()', 'execute')
      and not has_function_privilege('authenticated', 'economy.v5_after_session(bigint, jsonb)', 'execute')
      and not has_function_privilege('authenticated', 'economy.record_session_v4(timestamptz, timestamptz, int, int, text, int, int, text, boolean, bigint)', 'execute')
      and has_function_privilege('authenticated', 'public.record_session(timestamptz, timestamptz, int, int, text, int, int, text, boolean, bigint)', 'execute')
      and not has_function_privilege('anon', 'public.my_sneakers_v5()', 'execute'),
    '앱은 켜기 · 내부 셈 · 본문을 부를 수 없다 (0130)');

  -- 끄기 — 4판으로 · 행운 포인트 되돌림
  j := economy.stat_v5_off();
  perform pg_temp.ok(not economy.stat_v5_on() and economy.fx('runner_energy_cap', 0) = 10
      and not exists (select 1 from public.market_sneakers where pts_luck > 0 or damaged_at is not null)
      and not exists (select 1 from public.market_sneakers where dur_max <> economy.dur_max_of(dur_base, rarity, pts_dur)),
    format('끄면 4판 · 에너지 상한 10 · 행운 포인트 되돌림 (%s) (0130)', j));
end $$;

-- ════════════════════════════════════════════════════════════════════
--  대격변 마저(0131) — 시험 계정에만 켜기 · 성장 · ①~⑤ · 줍기 경험치 · 경험치 병 · 확률 · 크루 미리보기
-- ════════════════════════════════════════════════════════════════════
\echo '── 대격변 마저(0131) ──────────────────────────────────────────'
do $$
declare v_u uuid := 'a1310000-0000-0000-0000-000000000001'; v_o uuid := 'a1310000-0000-0000-0000-000000000002';
  v bigint; v2 bigint; m public.market_sneakers; r record; j jsonb; w public.walk_sessions;
  v_d0 timestamptz := economy.game_day_start(economy.game_day(now()) - 1); v_at timestamptz; v_xp0 bigint; v_lv0 int; v_need bigint;
begin
  insert into auth.users (id, email) values (v_u, 'u131_1@test.invalid'), (v_o, 'u131_2@test.invalid') on conflict do nothing;
  perform set_config('request.jwt.claim.sub', v_o::text, false);
  perform public.economy_bootstrap();
  perform set_config('request.jwt.claim.sub', v_u::text, false);
  perform public.economy_bootstrap();
  update public.profiles set created_at = now() - interval '40 days' where id in (v_u, v_o);
  select id into v from public.market_sneakers where owner_id = v_u and equipped;
  update public.market_sneakers set rarity = 'EPIC', level = 5, efficiency_bps = economy.stat_efficiency('EPIC', 0.5), pts_eff = 0, pts_comfort = 0,
         pts_dur = 0, pts_respec = false, forge_xp = 0 where id = v;
  update public.market_sneakers set dur_now = dur_max where id = v;

  -- 시험 계정 하나만
  perform set_config('request.jwt.claim.sub', '', false);
  perform pg_temp.ok(not economy.stat_v5_on(), '전체 스위치는 꺼져 있다 (0131)');
  j := economy.stat_v5_tester('u131_1@test.invalid', true);
  perform pg_temp.ok((j ->> 'v5')::boolean and economy.stat_v5_for(v_u) and not economy.stat_v5_for(v_o) and not economy.stat_v5_on()
      and economy.energy_max(v_u) >= economy.energy_max(v_o),
    format('시험 계정만 5판 — 다른 사람 · 전체는 그대로 (%s) (0131)', j));
  perform set_config('request.jwt.claim.sub', v_u::text, false);
  perform pg_temp.ok(public.my_sneakers_v5() ->> 'rule' = 'V5', '시험 계정의 앱은 V5 를 읽는다 (0131)');
  perform set_config('request.jwt.claim.sub', v_o::text, false);
  perform pg_temp.ok(public.my_sneakers_v5() ->> 'rule' = 'V4', '다른 사람의 앱은 V4 그대로 (0131)');
  select * into m from public.market_sneakers where owner_id = v_o and equipped;
  perform pg_temp.ok(economy.wear_mult(m) >= 1 and (economy.shoe_effective(m)).efficiency_bps = round((10000 + m.efficiency_bps) * (1 + economy.point_rate_of(m.rarity) * m.pts_eff / 10000.0)) - 10000,
    '다른 사람의 신발 셈은 4판 그대로 (0131)');

  -- ② 강화 대성공 — 견적의 배수가 등급 값(에픽 × 3)
  perform set_config('request.jwt.claim.sub', v_u::text, false);
  perform pg_temp.ok(economy.v5_crit_mult(v_u, v) = 3 and economy.v5_crit_chance(v_u, v) >= 0.10 and economy.v5_crit_mult(v_o, v) = economy.fx('forge_xp_crit_mult', 2),
    format('강화 대성공 — 시험 계정 에픽 × %s · 확률 %s (0131)', economy.v5_crit_mult(v_u, v), round(economy.v5_crit_chance(v_u, v), 3)));
  perform pg_temp.ok(position('v5_crit_mult' in pg_get_functiondef('public.forge_xp_add(uuid, bigint, bigint[], text)'::regprocedure)) > 0
      and position('v5_crit_mult' in pg_get_functiondef('economy.forge_xp_quote_for(uuid, bigint, bigint[])'::regprocedure)) > 0,
    '강화 넣기 · 견적이 같은 대성공 값을 쓴다 (0131)');

  -- 성장 — 달린 만큼 경험치
  select level, forge_xp into v_lv0, v_xp0 from public.market_sneakers where id = v;
  v_at := v_d0 + interval '8 hours';
  select * into r from public.record_session(v_at, v_at + interval '1800 seconds', 4000, 1800, pg_temp.track(v_at, 1800, 0.000025), 0, 1, '', false);
  select * into w from public.walk_sessions where id = r.session_id;
  j := public.run_luck(w.started_at);
  select * into m from public.market_sneakers where id = v;
  perform pg_temp.ok(r.verdict = 'CLEAN' and (j ->> 'xp_run')::bigint >= floor(w.rewarded_steps * 0.166 * 3.1) * 0.99
      and (m.level > v_lv0 or m.forge_xp > v_xp0),
    format('성장 — 적립 걸음 %s × 0.166 × 3.1 = 경험치 %s(① × %s) · Lv%s → Lv%s (0131)', w.rewarded_steps, j ->> 'xp_run', j ->> 'xp_mult', v_lv0, m.level));

  -- ③ 보너스 포인트 — 레벨이 오를 때(확률을 끝까지 올려 본다)
  update public.economy_settings set value = '1' where key = 'v5_bonus_point_chance';
  update public.market_sneakers set luck_at_level = 1 where id = v;
  select * into m from public.market_sneakers where id = v;
  update public.market_sneakers set level = m.level + 1 where id = v;
  perform pg_temp.ok((select pts_bonus = m.pts_bonus + 1 and luck_at_level is not null from public.market_sneakers where id = v)
      and (economy.shoe_effective((select x from public.market_sneakers x where x.id = v))).points_total
          = economy.points_total_of('DRAW', 'EPIC', m.level + 1) + m.pts_bonus + 1,
    '③ 보너스 포인트 — 에픽은 + 1 · 받은 포인트 합에 든다 (0131)');
  update public.economy_settings set value = '0.30' where key = 'v5_bonus_point_chance';

  -- ④ 잠재 각성 — 레드라인 5레벨
  update public.economy_settings set value = '1' where key = 'v5_awaken_chance';
  update public.market_sneakers set rarity = 'REDLINE', level = 4, pts_eff = 0, pts_comfort = 0, pts_dur = 0, pts_luck = 0, pts_bonus = 0,
         efficiency_bps = economy.stat_efficiency('REDLINE', 0), dur_base = economy.stat_durability('REDLINE', 0.9),
         comfort_v5 = (economy.v5_comfort_range('REDLINE')).hi where id = v;
  update public.market_sneakers set dur_now = dur_max, luck_at_level = 1 where id = v;
  update public.market_sneakers set level = 5 where id = v;
  perform pg_temp.ok(exists (select 1 from economy.v5_awakenings a where a.sneaker_id = v and a.level = 5 and a.stat = 'EFFICIENCY')
      and (select efficiency_bps from public.market_sneakers where id = v) > economy.stat_efficiency('REDLINE', 0),
    '④ 잠재 각성 — 가장 낮은 효율이 범위의 10% 오른다 · 기록이 남는다 (0131)');
  update public.economy_settings set value = '0.40' where key = 'v5_awaken_chance';

  -- ⑤ 한계 돌파 — 피니시 만렙 뒤 달린 경험치
  update public.economy_settings set value = '[1, 0]' where key = 'v5_limit_chance';
  update public.market_sneakers set rarity = 'FINISH', level = economy.max_level('FINISH'), pts_bonus = 0, limit_count = 0, forge_xp = 0 where id = v;
  update public.market_sneakers set dur_now = dur_max, limit_xp = economy.forge_need('FINISH', economy.max_level('FINISH') - 1) - 1 where id = v;
  delete from public.energy_days where user_id = v_u;
  select pts_bonus into v_lv0 from public.market_sneakers where id = v;
  v_at := v_d0 + interval '13 hours';
  select * into r from public.record_session(v_at, v_at + interval '900 seconds', 2000, 900, pg_temp.track(v_at, 900, 0.000025), 0, 1, '', false);
  j := public.run_luck((select started_at from public.walk_sessions where id = r.session_id));
  perform pg_temp.ok((j ->> 'limit_points')::int = 1 and (select limit_count = 1 and pts_bonus = v_lv0 + 1 from public.market_sneakers where id = v),
    format('⑤ 한계 돌파 — 만렙 뒤 달린 경험치가 통 하나를 채우면 포인트 + 1 (%s) (0131)', j));
  update public.economy_settings set value = '[0.5, 0.5]' where key = 'v5_limit_chance';

  -- 경험치 병 — 만렙 신발이 주운 경험치를 다른 신발에
  insert into economy.xp_bottles (user_id, xp) values (v_u, 5000) on conflict (user_id) do update set xp = 5000;
  v2 := pg_temp.shoe(v_u, 'RARE', 1);
  j := public.xp_bottle_pour(v2);
  perform pg_temp.ok((j ->> 'ok')::boolean and (j ->> 'poured')::bigint > 0
      and (select level > 1 or forge_xp > 0 from public.market_sneakers where id = v2)
      and (select xp from economy.xp_bottles where user_id = v_u) = (j ->> 'left')::bigint,
    format('경험치 병 붓기 (%s) (0131)', j));
  perform pg_temp.ok(public.xp_bottle_pour(v) ->> 'code' in ('max_level', 'empty'), '만렙 신발에는 붓지 않는다 (0131)');

  -- 확률 표 · 크루 미리보기
  j := public.luck_odds(v);
  perform pg_temp.ok(jsonb_array_length(j -> 'effects') = 5 and j -> 'loot' -> 'L' ? 'XP3100',
    format('확률 표 — 피니시 효과 다섯 · 줍기는 경험치 (%s) (0131)', j -> 'effects'));
  perform pg_temp.ok(public.crew_luck_preview(-1) ->> 'on' = 'false', '크루 미리보기 — 내 방이 아니면 없음 (0131)');

  -- 되돌리기 · 권한
  perform set_config('request.jwt.claim.sub', '', false);
  j := economy.stat_v5_tester('u131_1@test.invalid', false);
  perform pg_temp.ok(not (j ->> 'v5')::boolean and not economy.stat_v5_for(v_u)
      and not exists (select 1 from public.market_sneakers where owner_id = v_u and (pts_luck > 0 or dur_max <> economy.dur_max_for(owner_id, dur_base, rarity, pts_dur))),
    '시험 계정 되돌리기 — 4판 · 행운 포인트 0 · 최대 내구도 4판 식 (0131)');
  perform pg_temp.ok(not has_function_privilege('authenticated', 'economy.stat_v5_tester(text, boolean)', 'execute')
      and not has_function_privilege('authenticated', 'economy.v5_reset_shoes(uuid)', 'execute')
      and has_function_privilege('authenticated', 'public.xp_bottle_pour(bigint)', 'execute')
      and not has_function_privilege('anon', 'public.crew_luck_preview(bigint)', 'execute'),
    '앱은 시험 계정 켜기 · 내부 셈을 부를 수 없다 (0131)');
end $$;

-- ════════════════════════════════════════════════════════════════════
--  함께 뛰기 리디자인(0132) — 번개 바로 열기 · 대기실 거리 · 준비 마감 · 저절로 출발 (+ 같은 날 점검 고침)
-- ════════════════════════════════════════════════════════════════════
\echo '── 함께 뛰기 리디자인(0132) ───────────────────────────────────'
reset role;
-- 새 앱(스토어 번호 32)의 머리글 — 준비 마감 · 저절로 출발은 새 앱의 물음에서만 돈다
select set_config('request.headers', '{"x-stepup-version": "32"}', false);
do $$
declare v_a uuid := 'a1320000-0000-0000-0000-000000000001'; v_b uuid := 'a1320000-0000-0000-0000-000000000002';
  v_c uuid := 'a1320000-0000-0000-0000-000000000003'; v_d uuid := 'a1320000-0000-0000-0000-000000000004';
  v_req uuid := 'a1320000-0000-0000-0000-0000000000aa'; j json; j2 json; v_post bigint; v_party bigint; v_st json;
  v_post2 bigint; v_party2 bigint; v_post3 bigint; v_party3 bigint; v_room bigint; v_err text;
begin
  insert into auth.users (id, email) values (v_a, 'u132_1@test.invalid'), (v_b, 'u132_2@test.invalid'),
    (v_c, 'u132_3@test.invalid'), (v_d, 'u132_4@test.invalid') on conflict do nothing;
  perform set_config('request.jwt.claim.sub', v_d::text, false);
  perform public.economy_bootstrap();
  perform set_config('request.jwt.claim.sub', v_c::text, false);
  perform public.economy_bootstrap();
  perform set_config('request.jwt.claim.sub', v_b::text, false);
  perform public.economy_bootstrap();
  perform set_config('request.jwt.claim.sub', v_a::text, false);
  perform public.economy_bootstrap();
  update public.profiles set created_at = now() - interval '40 days' where id in (v_a, v_b, v_c, v_d);
  update public.profiles set display_name = '소라' where id = v_a;

  j := public.flash_open_quick(v_req);
  v_post := (j ->> 'post_id')::bigint; v_party := (j ->> 'party_id')::bigint;
  j2 := public.flash_open_quick(v_req);
  perform pg_temp.ok(v_post is not null and v_party is not null and (j2 ->> 'party_id')::bigint = v_party and (j2 ->> 'post_id')::bigint = v_post,
    format('번개 바로 열기 — 같은 요청이면 같은 방 (%s) (0132)', j));
  perform pg_temp.ok((select run_mode = 'REMOTE' and title = '소라님의 번개러닝' and capacity = 10 and meet_at > now() + interval '9 minutes'
                        from public.posts where id = v_post)
      and (select auto_start from public.parties where id = v_party),
    '번개 바로 열기 — 랜선 · 제목 없이 부르면 예전 제목 · 정원 10 · 출발은 10분 뒤 · 저절로 출발하는 방 (0132)');

  v_st := public.party_state(v_party);
  perform pg_temp.ok((v_st ->> 'auto_start')::boolean and (v_st -> 'members' -> 0 ->> 'ready_by') is not null
      and (v_st -> 'members' -> 0 ->> 'goal_km') is null and not (v_st ->> 'need_two')::boolean,
    format('대기실 — 저절로 출발 · 준비 마감이 보인다 (%s) (0132)', v_st -> 'members'));
  perform public.party_goal_set(v_party, 5);
  perform pg_temp.ok((public.party_state(v_party) -> 'members' -> 0 ->> 'goal_km')::int = 5, '내 거리 5km (0132)');
  call pg_temp.must_fail(format('select public.party_goal_set(%s, 4)', v_party), '거리는 3, 5, 7, 10km 만 (0132)');

  -- 대기실에서 보낸 위치는 적지 않는다(13 — 대기실에서 남의 자리는 보이지 않는다)
  perform public.party_ping(v_party, 37.55, 126.98);
  perform pg_temp.ok((select lat is null and lng is null and pinged_at is null and last_seen > now() - interval '5 seconds'
                        from public.party_members where party_id = v_party and user_id = v_a),
    '대기실의 위치 보내기는 소식만 남기고 자리는 적지 않는다 (0132 — 13)');

  -- 다른 사람이 들어오고 3분 동안 준비하지 않으면 빠진다
  insert into public.flash_participants (post_id, user_id) values (v_post, v_b) on conflict do nothing;
  perform set_config('request.jwt.claim.sub', v_b::text, false);
  perform pg_temp.ok(public.party_open(null, v_post) = v_party, '참가자는 같은 대기실로 (0132)');
  perform pg_temp.ok((select app_version = 32 from public.party_members where party_id = v_party and user_id = v_b),
    '들어온 사람의 앱 판을 적는다 (0132)');
  -- 준비를 풀면 마감을 다시 잰다(5 · a — 풀자마자 빠지지 않는다)
  perform public.party_ready(v_party, true);
  update public.party_members set ready_clock = now() - interval '4 minutes', joined_at = now() - interval '4 minutes'
   where party_id = v_party and user_id = v_b;
  perform public.party_ready(v_party, false);
  perform set_config('request.jwt.claim.sub', v_a::text, false);
  perform public.party_ready(v_party, true);
  v_st := public.party_state(v_party);
  perform pg_temp.ok(json_array_length(v_st -> 'members') = 2
      and (select ready_clock > now() - interval '5 seconds' from public.party_members where party_id = v_party and user_id = v_b),
    '준비를 풀면 준비 마감을 다시 잰다 — 3분 넘게 있었어도 바로 빠지지 않는다 (0132 — 5)');
  update public.party_members set ready_clock = now() - interval '4 minutes' where party_id = v_party and user_id = v_b;
  v_st := public.party_state(v_party);
  perform pg_temp.ok(json_array_length(v_st -> 'members') = 1
      and exists (select 1 from economy.party_ready_drops where party_id = v_party and user_id = v_b),
    '준비 완료를 3분 안에 누르지 않으면 빠진다 · 준비한 사람은 남는다 (0132)');
  perform set_config('request.jwt.claim.sub', v_b::text, false);
  begin
    perform public.party_state(v_party);
    raise exception 'FAIL  빠진 사람에게 까닭을 알려야 한다 (0132)';
  exception when others then
    perform pg_temp.ok(sqlerrm = 'ready_timeout', format('빠진 사람은 ready_timeout (%s) (0132)', sqlerrm));
  end;
  j2 := json_build_object('party', public.party_open(null, v_post));
  perform pg_temp.ok((j2 ->> 'party')::bigint = v_party
      and not exists (select 1 from economy.party_ready_drops where party_id = v_party and user_id = v_b),
    format('다시 들어오면 빠진 기록이 지워진다 (%s, %s, %s) (0132)', j2, v_party,
           (select count(*) from economy.party_ready_drops where party_id = v_party and user_id = v_b)));
  -- 들어가 있는데 다시 열면(앱을 다시 켬) 준비 마감을 다시 잰다
  update public.party_members set ready_clock = now() - interval '2 minutes' where party_id = v_party and user_id = v_b;
  perform public.party_open(null, v_post);
  perform pg_temp.ok((select ready_clock > now() - interval '5 seconds' from public.party_members where party_id = v_party and user_id = v_b),
    '다시 들어오면 준비 마감을 다시 잰다 (0132)');

  -- 예전 앱(머리글 없음)으로 들어온 사람은 마감으로 빼지 않고, 예전 앱의 물음은 저절로 출발을 일으키지 않는다(b)
  insert into public.flash_participants (post_id, user_id) values (v_post, v_d) on conflict do nothing;
  perform set_config('request.headers', '', false);
  perform set_config('request.jwt.claim.sub', v_d::text, false);
  perform public.party_open(null, v_post);
  update public.party_members set ready_clock = now() - interval '10 minutes' where party_id = v_party and user_id = v_d;
  update public.parties set plan_at = now() - interval '1 second' where id = v_party;
  perform set_config('request.jwt.claim.sub', v_b::text, false);
  perform public.party_ready(v_party, true);
  perform set_config('request.jwt.claim.sub', v_d::text, false);
  v_st := public.party_state(v_party);
  perform pg_temp.ok(v_st ->> 'status' = 'LOBBY' and json_array_length(v_st -> 'members') = 3
      and (select bool_and((x ->> 'ready_by') is null) from json_array_elements(v_st -> 'members') x where x ->> 'user_id' = v_d::text),
    format('예전 앱의 물음은 출발 · 마감을 일으키지 않고, 예전 앱으로 들어온 사람에게는 마감이 없다 (%s) (0132 — b)', v_st ->> 'status'));
  perform set_config('request.headers', '{"x-stepup-version": "32"}', false);
  perform set_config('request.jwt.claim.sub', v_b::text, false);
  perform public.party_goal_set(v_party, 10);

  -- 출발 시각이 되면 누가 묻든 저절로 출발한다(진행자가 누르지 않는다)
  update public.party_members set last_seen = now() where party_id = v_party;
  v_st := public.party_state(v_party);
  perform pg_temp.ok(v_st ->> 'status' = 'COUNTDOWN' and (v_st ->> 'starts_at') is not null
      and (select count(*) from public.party_runs where party_id = v_party) = 2
      and (select bool_or((x ->> 'is_me')::boolean and x ->> 'user_id' = v_b::text) from json_array_elements(v_st -> 'members') x)
      and (select plan_at < now() from public.parties where id = v_party),
    format('출발 시각 — 저절로 출발 · 물은 사람은 그대로 나 (%s) (0132)', v_st ->> 'status'));
  perform pg_temp.ok(auth.uid() = v_b, '저절로 출발한 뒤 로그인한 사람이 바뀌지 않는다 (0132)');
  -- 출발한 뒤 위치는 적는다(달리는 중 위치 · 곁 판정은 그대로)
  perform public.party_ping(v_party, 37.55, 126.98);
  perform pg_temp.ok((select lat is not null and pinged_at is not null from public.party_members where party_id = v_party and user_id = v_b),
    '출발한 뒤 보낸 위치는 적는다 (0132 — 13)');

  -- 이미 출발한 바로 연 번개에는 새 대기실을 열지 않는다(19)
  insert into public.flash_participants (post_id, user_id) values (v_post, v_c) on conflict do nothing;
  perform set_config('request.jwt.claim.sub', v_c::text, false);
  begin
    perform public.party_open(null, v_post);
    v_err := 'opened';
  exception when others then
    v_err := sqlerrm;
  end;
  perform pg_temp.ok(v_err = 'room_started' and not exists (select 1 from public.parties where flash_post_id = v_post and id <> v_party),
    format('출발한 바로 연 번개에 들어가면 room_started — 새 대기실을 열지 않는다 (%s) (0132 — 19)', v_err));

  -- 스위치를 끄면 예전처럼
  perform set_config('request.jwt.claim.sub', v_b::text, false);
  update public.economy_settings set value = '0' where key = 'auto_room_on';
  perform pg_temp.ok(not (public.party_state(v_party) ->> 'auto_start')::boolean, '끄면 저절로 출발하지 않는다 (0132)');
  update public.economy_settings set value = '1' where key = 'auto_room_on';

  -- 혼자 남은 사람이 제 물음으로 빠진다 — 예외가 아니라 표시로 돌려받아 뺌 · 닫힘이 남는다(되돌려지지 않는다) (1)
  perform set_config('request.jwt.claim.sub', v_c::text, false);
  j := public.flash_open_quick('a1320000-0000-0000-0000-0000000000bb', '  오늘   같이 달려요 ');
  v_post2 := (j ->> 'post_id')::bigint; v_party2 := (j ->> 'party_id')::bigint;
  perform pg_temp.ok((select title from public.posts where id = v_post2) = '오늘 같이 달려요',
    '번개 바로 열기 — 앱이 고른 기본 제목으로 (0132 — 12)');
  update public.party_members set ready_clock = now() - interval '4 minutes' where party_id = v_party2;
  v_st := public.party_state(v_party2);
  perform pg_temp.ok(v_st ->> 'gone' = 'ready_timeout'
      and not exists (select 1 from public.party_members where party_id = v_party2)
      and exists (select 1 from economy.party_ready_drops where party_id = v_party2 and user_id = v_c)
      and (select status from public.parties where id = v_party2) = 'FINISHED',
    format('혼자인 사람이 제 물음으로 빠지면 표시(gone)를 돌려받고 뺌 · 닫힘은 남는다 (%s) (0132 — 1)', v_st));
  begin
    perform public.party_state(v_party2);
    v_err := 'ok';
  exception when others then
    v_err := sqlerrm;
  end;
  perform pg_temp.ok(v_err = 'ready_timeout', format('다음 물음부터는 ready_timeout (%s) (0132 — 1)', v_err));

  -- 준비하지 않은 사람의 물음이 출발을 일으켜도 출발은 남는다 — 그 사람은 표시(gone = room_started)
  perform set_config('request.jwt.claim.sub', v_d::text, false);
  j := public.flash_open_quick('a1320000-0000-0000-0000-0000000000cd', '같이 달려요');
  v_post3 := (j ->> 'post_id')::bigint; v_party3 := (j ->> 'party_id')::bigint;
  insert into public.flash_participants (post_id, user_id) values (v_post3, v_c) on conflict do nothing;
  perform set_config('request.jwt.claim.sub', v_c::text, false);
  perform public.party_open(null, v_post3);
  perform public.party_ready(v_party3, true);
  update public.parties set plan_at = now() - interval '1 second' where id = v_party3;
  perform set_config('request.jwt.claim.sub', v_d::text, false);
  v_st := public.party_state(v_party3);
  perform pg_temp.ok(v_st ->> 'gone' = 'room_started'
      and (select status from public.parties where id = v_party3) = 'COUNTDOWN'
      and exists (select 1 from public.party_runs where party_id = v_party3 and user_id = v_c),
    format('나를 빼고 출발했으면 표시(gone = room_started) — 출발은 남는다 (%s) (0132 — 1)', v_st));

  -- 예전 앱의 원격 번개(글쓰기 · party_open)는 저절로 출발하지 않는다(11 · b)
  perform set_config('request.jwt.claim.sub', v_a::text, false);
  v_post2 := public.post_create('FLASH', null, '예전 앱 원격 번개', '', '', 5, now() + interval '3 hours', 6, null, null, null, 'REMOTE');
  v_room := public.party_open(null, v_post2);
  v_st := public.party_state(v_room);
  perform pg_temp.ok(not (v_st ->> 'auto_start')::boolean and (v_st -> 'members' -> 0 ->> 'ready_by') is null
      and not (select auto_start from public.parties where id = v_room),
    '글쓰기로 연 원격 번개는 예전처럼 — 저절로 출발 · 준비 마감 없음 (0132 — 11)');
  perform public.party_leave(v_room);

  perform pg_temp.ok(not has_function_privilege('anon', 'public.flash_open_quick(uuid, text)', 'execute')
      and has_function_privilege('authenticated', 'public.flash_open_quick(uuid, text)', 'execute')
      and has_function_privilege('authenticated', 'public.party_goal_set(bigint, integer)', 'execute')
      and not has_function_privilege('authenticated', 'economy.party_auto_tick(bigint)', 'execute')
      and not has_function_privilege('authenticated', 'economy.party_far(public.parties)', 'execute'),
    '권한 — 앱은 바로 열기 · 거리만, 출발 셈은 서버 안 (0132)');
end $$;

-- 크루 방 — 만나서 방은 다른 방에 들어가도 남는다 · 진행자를 넘기지 않는다 · 출발 날로 "오늘 이미 함" · 랜선 방의 need_two
do $$
declare v_a uuid := 'a1320000-0000-0000-0000-000000000001'; v_b uuid := 'a1320000-0000-0000-0000-000000000002';
  v_c uuid := 'a1320000-0000-0000-0000-000000000003'; v_crew uuid := 'a1320000-0000-0000-0000-0000000000cc';
  v_far bigint; v_near bigint; v_room bigint; v_old bigint; v_err text; v_st json; v_plan timestamptz;
begin
  insert into public.crews (id, owner_id, name) values (v_crew, v_a, '함께 크루') on conflict do nothing;
  insert into public.crew_members (crew_id, user_id, role) values (v_crew, v_a, 'OWNER'), (v_crew, v_b, 'MEMBER'), (v_crew, v_c, 'MEMBER')
  on conflict do nothing;

  -- 오늘 크루 러닝을 한 사람도 며칠 뒤 만나서 방은 연다 — 오늘 출발하는 방만 막는다(7)
  insert into economy.crew_runs (user_id, day, crew_id, party_id, started_at) values (v_c, economy.game_day(now()), v_crew, 0, now() - interval '3 hours');
  perform set_config('request.jwt.claim.sub', v_c::text, false);
  v_old := public.party_create_v2(v_crew, '토요일 아침', null, null, null, gen_random_uuid(), 'TOGETHER', '시청', null, null,
                                  now() + interval '3 days', 10);
  perform pg_temp.ok(v_old is not null, '오늘 달렸어도 며칠 뒤 만나서 방은 열린다 (0132 — 7)');
  begin
    perform public.party_create_v2(v_crew, '지금 랜선', null, null, null, gen_random_uuid(), 'REMOTE', null, null, null,
                                   now() + interval '10 minutes', 20, true);
    v_err := 'opened';
  exception when others then
    v_err := sqlerrm;
  end;
  perform pg_temp.ok(v_err = 'crew_run_done_today', format('오늘 출발하는 방은 오늘 이미 했으면 막는다 (%s) (0132 — 7)', v_err));
  perform public.party_leave(v_old);

  -- 며칠 뒤 만나서 방에 있는 사람이 다른 방을 열어도 그 방에 남는다 — 곧 출발하는 방에서만 나온다(2)
  perform set_config('request.jwt.claim.sub', v_b::text, false);
  v_far := public.party_create_v2(v_crew, '모레 만나서', null, null, null, gen_random_uuid(), 'TOGETHER', '망원', null, null,
                                  now() + interval '2 days', 10);
  v_near := public.party_create_v2(v_crew, '곧 만나서', null, null, null, gen_random_uuid(), 'TOGETHER', '합정', null, null,
                                   now() + interval '10 minutes', 10);
  v_room := public.party_create_v2(v_crew, '랜선', null, null, null, gen_random_uuid(), 'REMOTE', null, null, null,
                                   now() + interval '10 minutes', 20, true);
  perform pg_temp.ok(exists (select 1 from public.party_members where party_id = v_far and user_id = v_b)
      and (select status from public.parties where id = v_far) = 'LOBBY'
      and (select status from public.parties where id = v_near) = 'FINISHED'
      and (select auto_start from public.parties where id = v_room),
    '모이는 때가 먼 만나서 방은 다른 방을 열어도 남는다 · 곧 출발하는 방에서는 나온다 (0132 — 2)');

  -- 며칠 뒤 만나서 방은 진행자가 안 보고 있어도 넘기지 않는다 — 모이는 때(30분 전)부터 넘긴다(4)
  perform set_config('request.jwt.claim.sub', v_a::text, false);
  perform public.party_join(v_far);
  update public.party_members set last_seen = now() - interval '1 hour' where party_id = v_far and user_id = v_b;
  perform public.party_state(v_far);
  perform pg_temp.ok((select host_id from public.parties where id = v_far) = v_b,
    '며칠 뒤 만나서 방 — 진행자가 안 보고 있어도 넘기지 않는다 (0132 — 4)');
  update public.parties set plan_at = now() + interval '10 minutes' where id = v_far;
  perform public.party_state(v_far);
  perform pg_temp.ok((select host_id from public.parties where id = v_far) = v_a,
    '모이는 때에 들어서면 안 보는 진행자를 넘긴다 (0132 — 4)');
  perform public.party_leave(v_far);

  -- 랜선 방 — 진행자가 코스를 바꿔 준비가 풀린 사람은 마감을 다시 잰다(a)
  perform public.party_join(v_room);
  perform public.party_ready(v_room, true);
  update public.party_members set ready_clock = now() - interval '4 minutes' where party_id = v_room and user_id = v_a;
  perform set_config('request.jwt.claim.sub', v_b::text, false);
  perform public.party_set_course(v_room, '한강 5km', 5.0, '37.5,126.9;37.51,126.91');
  perform public.party_ready(v_room, true);
  v_st := public.party_state(v_room);
  perform pg_temp.ok(json_array_length(v_st -> 'members') = 2
      and (select not ready and ready_clock > now() - interval '5 seconds' from public.party_members where party_id = v_room and user_id = v_a),
    '코스를 바꿔 준비가 풀린 사람은 준비 마감을 다시 잰다 (0132 — a)');

  -- 출발 시각이 지났는데 함께 출발할 크루원이 하나뿐 — 출발 시각을 미루지 않고 need_two(6)
  update public.parties set plan_at = now() - interval '5 seconds' where id = v_room returning plan_at into v_plan;
  v_st := public.party_state(v_room);
  perform pg_temp.ok(v_st ->> 'status' = 'LOBBY' and (v_st ->> 'need_two')::boolean
      and (select plan_at from public.parties where id = v_room) = v_plan,
    format('준비한 크루원이 하나면 기다린다 — 출발 시각 그대로 · need_two (%s) (0132 — 6)', v_st ->> 'need_two'));
  perform set_config('request.jwt.claim.sub', v_a::text, false);
  perform public.party_ready(v_room, true);
  update public.party_members set last_seen = now() where party_id = v_room;
  v_st := public.party_state(v_room);
  perform pg_temp.ok(v_st ->> 'status' = 'COUNTDOWN' and not (v_st ->> 'need_two')::boolean,
    format('둘째가 준비하면 바로 출발 (%s) (0132 — 6)', v_st ->> 'status'));

  -- 예전 앱(1.17.1)의 party_create_v2 랜선 방은 예전처럼 진행자가 출발을 누른다(b)
  perform set_config('request.jwt.claim.sub', v_c::text, false);
  v_old := public.party_create_v2(v_crew, '예전 앱 랜선', null, null, null, gen_random_uuid(), 'REMOTE', null, null, null,
                                  now() + interval '2 days', 8);
  perform pg_temp.ok(not (select auto_start from public.parties where id = v_old)
      and not (public.party_state(v_old) ->> 'auto_start')::boolean,
    '예전 앱이 연 랜선 크루 방은 저절로 출발하지 않는다 (0132 — b)');
  perform public.party_leave(v_old);
end $$;
select set_config('request.headers', '', false);

\echo '── 베타 초대 코드 일주일에 하나 · 새 코드면 앞 코드 끝(0134) ─────────────'
reset role;
call pg_temp.login(null);
select set_config('request.jwt.claims', '', false);
update public.economy_settings set value = '1' where key = 'access_user_weekly_codes';
update public.economy_settings set value = '1' where key = 'access_user_daily_codes';
update public.economy_settings set value = '7' where key = 'access_user_code_days';
update public.economy_settings set value = '"WEEKLY_ONE"' where key = 'access_code_rule';
update public.economy_settings set value = '"CLOSED_BETA"' where key = 'access_mode';
update public.economy_settings set value = '["CODE"]' where key = 'access_issue_sources';
insert into auth.users (id, email) values ('a1340000-0000-0000-0000-000000000001', 'weekly134@test') on conflict do nothing;
insert into economy.access_grants (user_id, source) values ('a1340000-0000-0000-0000-000000000001', 'CODE') on conflict do nothing;
call pg_temp.as_app('a1340000-0000-0000-0000-000000000001', '/rpc/access_code_issue_v2');
do $$
declare v jsonb; v2 jsonb; c1 text; r text;
begin
  v := public.access_code_issue_v2();
  c1 := economy.access_norm(v ->> 'code');
  perform pg_temp.ok(v ->> 'code' is not null and (v ->> 'expires_at')::timestamptz between now() + interval '6 days 23 hours' and now() + interval '7 days 1 hour',
    format('코드 하나 — 7일 기한(%s)(0134)', v));
  begin
    perform public.access_code_issue_v2();
    r := 'made';
  exception when sqlstate '23514' then
    get stacked diagnostics r = pg_exception_hint;
  end;
  perform pg_temp.ok(r in ('weekly_limit', 'daily_limit'), format('같은 주에 둘째는 거절(%s)(0134)', r));
  -- 8일 뒤 — 한 자리가 열리고, 새 코드를 만들면 앞의 안 쓴 코드는 끝난다
  update economy.access_codes set created_at = created_at - interval '8 days', expires_at = expires_at + interval '30 days' where code = c1;
  v2 := public.access_code_issue_v2();
  perform pg_temp.ok(v2 ->> 'code' is not null
      and (select revoked_at is not null from economy.access_codes where code = c1)
      and (select count(*) from economy.access_codes where created_by = 'a1340000-0000-0000-0000-000000000001' and revoked_at is null) = 1,
    '새 코드를 만들면 앞 코드는 끝 — 살아 있는 코드는 늘 하나(0134)');
  -- 기한이 이미 지난 코드는 "기한 지남" 그대로 — 닫힘(revoked)으로 바꾸지 않는다
  c1 := economy.access_norm(v2 ->> 'code');
  update economy.access_codes set created_at = created_at - interval '8 days', expires_at = now() - interval '1 hour'
   where code = c1;
  perform public.access_code_issue_v2();
  perform pg_temp.ok((select revoked_at is null from economy.access_codes where code = c1),
    '기한이 지난 앞 코드는 닫지 않는다(0134)');
end $$;
call pg_temp.login(null);
do $$ begin
  perform pg_temp.ok(not has_function_privilege('authenticated', 'economy.access_weekly_one_0134()', 'execute'),
    '한 번 바꾸기 함수는 앱이 부르지 못한다(0134)');
end $$;
update public.economy_settings set value = '"OPEN"' where key = 'access_mode';

\echo '── 라이트(0135) — 계정 · 하루 최대 · 레벨 · 무효 · 한 번만 · 남의 줄 · 라이트 번개 ─────────────'
reset role;
call pg_temp.login(null);
select set_config('request.jwt.claims', '', false);
insert into auth.users (id, email, created_at) values
  ('e1350000-0000-0000-0000-000000000001', 'lite1@test', now() - interval '30 days'),
  ('e1350000-0000-0000-0000-000000000002', 'lite2@test', now() - interval '30 days'),
  ('e1350000-0000-0000-0000-000000000003', 'pro3@test', now() - interval '30 days')
on conflict do nothing;
update public.profiles set created_at = now() - interval '30 days'
 where id in ('e1350000-0000-0000-0000-000000000001', 'e1350000-0000-0000-0000-000000000002', 'e1350000-0000-0000-0000-000000000003');

-- n 일 전(한국 날짜) 그 시각
create or replace function pg_temp.lite_at(p_days int, p_hm text) returns timestamptz
language sql as $$
  select (((now() at time zone 'Asia/Seoul')::date - p_days) + p_hm::time) at time zone 'Asia/Seoul'
$$;
-- 러닝 하나 올리기 — 시작 · 달린 분 · 걸음 · 거리(m) · 더할 칸
create or replace function pg_temp.lrun(p_client text, p_start timestamptz, p_min int, p_steps int, p_dist numeric,
                                        p_extra jsonb default '{}') returns jsonb
language sql as $$
  select public.lite_record_run(jsonb_build_object(
    'client_id', p_client, 'started_at', p_start, 'ended_at', p_start + make_interval(mins => p_min),
    'active_sec', p_min * 60, 'steps', p_steps, 'distance_m', p_dist) || p_extra)::jsonb
$$;

do $$ begin
  perform pg_temp.ok(economy.lite_cap(1) = 60 and economy.lite_cap(20) = 160 and economy.lite_cap(2) = 65
      and economy.lite_cap(10) = 107 and economy.lite_cap(11) = 113 and economy.lite_cap(19) = 155,
    format('하루 최대 — Lv1 60 · Lv2 65 · Lv10 107 · Lv11 113 · Lv19 155 · Lv20 160 (반올림) (%s, %s, %s) (0135)',
      economy.lite_cap(2), economy.lite_cap(10), economy.lite_cap(11)));
  perform pg_temp.ok(not has_function_privilege('anon', 'public.lite_join()', 'execute')
      and has_function_privilege('authenticated', 'public.lite_record_run(jsonb)', 'execute')
      and has_function_privilege('authenticated', 'public.lite_flash_open(uuid, integer, text)', 'execute')
      and not has_function_privilege('authenticated', 'economy.lite_ensure(uuid)', 'execute')
      and not has_function_privilege('authenticated', 'economy.lite_cap(integer)', 'execute'),
    '권한 — 앱은 lite_* 만, 셈 · 계정 만들기는 서버 안 (0135)');
end $$;

set role authenticated;
call pg_temp.login('e1350000-0000-0000-0000-000000000001');
do $$
declare v jsonb; v2 jsonb;
begin
  v := public.lite_me()::jsonb;
  perform pg_temp.ok(not (v ->> 'joined')::boolean and (v ->> 'points')::int = 0 and v -> 'shoe' = 'null'::jsonb,
    format('라이트 전 — joined false · 0 · 신발 없음 (%s) (0135)', v));
  v := public.lite_join()::jsonb;
  v2 := public.lite_join()::jsonb;
  perform pg_temp.ok((v ->> 'joined')::boolean and v = v2
      and (select count(*) from public.lite_accounts) = 1 and (select count(*) from public.lite_shoes) = 1
      and v #>> '{shoe,model}' = 'BASIC' and (v #>> '{shoe,level}')::int = 1 and (v #>> '{shoe,max_level}')::int = 20
      and (v #>> '{shoe,steps_per_level}')::int = 20000 and (v #>> '{shoe,cap}')::int = 60 and (v ->> 'today_cap')::int = 60,
    format('lite_join — 두 번 불러도 계정 · 기본 신발 하나, Lv1 · 하루 60 (%s) (0135)', v));
end $$;

-- 한 날에 둘 — 50P 뒤 남은 10P 만
do $$
declare a jsonb; b jsonb; a2 jsonb; v jsonb;
begin
  a := pg_temp.lrun('lite-a', pg_temp.lite_at(3, '09:00'), 30, 1500, 5000);
  perform pg_temp.ok(a ->> 'verdict' = 'OK' and (a ->> 'points')::int = 50 and (a ->> 'today_points')::int = 50
      and (a ->> 'today_cap')::int = 60 and not (a ->> 'level_up')::boolean and (a ->> 'level')::int = 1 and a ->> 'reason' = '',
    format('러닝 — 1,500보 ÷ 30 = 50P (%s) (0135)', a));
  b := pg_temp.lrun('lite-b', pg_temp.lite_at(3, '10:00'), 30, 3000, 5000);
  perform pg_temp.ok(b ->> 'verdict' = 'OK' and (b ->> 'points')::int = 10 and (b ->> 'today_points')::int = 60,
    format('같은 날 둘째 — 100P 셈이어도 하루 최대 60 에서 남은 10P 만 (%s) (0135)', b));
  a2 := pg_temp.lrun('lite-a', pg_temp.lite_at(3, '09:00'), 30, 1500, 5000);
  perform pg_temp.ok(a2 = a and (select count(*) from public.lite_runs) = 2,
    '같은 client_id 를 다시 보내면 같은 답 · 줄은 그대로 (0135)');
  v := public.lite_me()::jsonb;
  perform pg_temp.ok((v ->> 'points')::int = 60 and (v ->> 'runs')::int = 2 and (v ->> 'total_m')::int = 10000
      and (v ->> 'today_points')::int = 0,
    format('lite_me — 포인트 60 · 러닝 2 · 10km, 오늘은 0 (%s) (0135)', v));
end $$;

-- 레벨업 — 2만 보마다, 그 러닝의 하루 최대는 올릴 때 레벨
do $$
declare c jsonb; v jsonb;
begin
  c := pg_temp.lrun('lite-c', pg_temp.lite_at(2, '07:00'), 120, 19000, 15000);
  perform pg_temp.ok(c ->> 'verdict' = 'OK' and (c ->> 'points')::int = 60 and (c ->> 'level_up')::boolean
      and (c ->> 'level')::int = 2 and (c ->> 'today_cap')::int = 65,
    format('23,500보 — Lv2 로, 이 러닝은 Lv1 하루 최대 60P · 다음은 65 (%s) (0135)', c));
  v := public.lite_me()::jsonb;
  perform pg_temp.ok((v #>> '{shoe,level}')::int = 2 and (v #>> '{shoe,steps_in_level}')::int = 3500 and (v #>> '{shoe,cap}')::int = 65,
    format('신발 — Lv2 · 이번 레벨 3,500보 (%s) (0135)', v -> 'shoe'));
end $$;
reset role;
update public.lite_shoes set level = 19, steps_in_level = 19000 where user_id = 'e1350000-0000-0000-0000-000000000001';
set role authenticated;
do $$
declare d jsonb; e jsonb; v jsonb;
begin
  d := pg_temp.lrun('lite-d', pg_temp.lite_at(1, '07:00'), 30, 5000, 5000);
  perform pg_temp.ok((d ->> 'level')::int = 20 and (d ->> 'level_up')::boolean and (d ->> 'points')::int = 155 and (d ->> 'today_cap')::int = 160,
    format('Lv19 → 20 — 이 러닝은 Lv19 하루 최대 155P (%s) (0135)', d));
  e := pg_temp.lrun('lite-e', pg_temp.lite_at(1, '08:00'), 120, 25000, 15000);
  v := public.lite_me()::jsonb;
  perform pg_temp.ok((e ->> 'level')::int = 20 and not (e ->> 'level_up')::boolean and (e ->> 'points')::int = 5
      and (v #>> '{shoe,level}')::int = 20 and (v #>> '{shoe,steps_in_level}')::int = 0,
    format('Lv20 에서 멈춘다 — 레벨업 없음 · 남은 5P (%s · %s) (0135)', e, v -> 'shoe'));
end $$;

-- 무효 — 0P · 신발 안 자람 · 원장 없음, 까닭은 한 문장
do $$
declare r jsonb; v_shoe_before bigint; v_pts_before bigint; v_reasons text := '';
begin
  select total_steps into v_shoe_before from public.lite_shoes;
  select points into v_pts_before from public.lite_accounts;
  r := pg_temp.lrun('lite-v-speed', pg_temp.lite_at(4, '09:00'), 10, 1000, 5000);
  perform pg_temp.ok(r ->> 'verdict' = 'VOID' and (r ->> 'points')::int = 0, format('평균 시속 30km — 무효 (%s) (0135)', r));
  v_reasons := v_reasons || (r ->> 'reason');
  r := pg_temp.lrun('lite-v-steps', pg_temp.lite_at(4, '10:00'), 10, 3000, 1500);
  perform pg_temp.ok(r ->> 'verdict' = 'VOID', format('1초 5보 — 무효 (%s) (0135)', r));
  v_reasons := v_reasons || (r ->> 'reason');
  r := pg_temp.lrun('lite-v-overlap', pg_temp.lite_at(3, '09:10'), 30, 1500, 5000);
  perform pg_temp.ok(r ->> 'verdict' = 'VOID' and r ->> 'reason' like '%같은 시간%', format('겹치는 러닝 — 무효 (%s) (0135)', r));
  v_reasons := v_reasons || (r ->> 'reason');
  r := pg_temp.lrun('lite-v-future', now() + interval '1 hour', 30, 1500, 5000);
  perform pg_temp.ok(r ->> 'verdict' = 'VOID', format('앞날의 러닝 — 무효 (%s) (0135)', r));
  v_reasons := v_reasons || (r ->> 'reason');
  r := pg_temp.lrun('lite-v-signup', now() - interval '60 days', 30, 1500, 5000);
  perform pg_temp.ok(r ->> 'verdict' = 'VOID' and r ->> 'reason' like '%가입%', format('가입 전 러닝 — 무효 (%s) (0135)', r));
  v_reasons := v_reasons || (r ->> 'reason');
  r := pg_temp.lrun('lite-v-long', pg_temp.lite_at(6, '01:00'), 400, 1500, 5000);
  perform pg_temp.ok(r ->> 'verdict' = 'VOID', format('6시간 넘는 러닝 — 무효 (%s) (0135)', r));
  r := public.lite_record_run(jsonb_build_object('client_id', 'lite-v-active', 'started_at', pg_temp.lite_at(4, '11:00'),
         'ended_at', pg_temp.lite_at(4, '11:10'), 'active_sec', 900, 'steps', 100, 'distance_m', 100))::jsonb;
  perform pg_temp.ok(r ->> 'verdict' = 'VOID', format('달린 시간 > 러닝 시간 — 무효 (%s) (0135)', r));
  r := pg_temp.lrun('lite-v-route', pg_temp.lite_at(4, '12:00'), 10, 1000, 1000,
         jsonb_build_object('route', pg_temp.track(pg_temp.lite_at(4, '12:00'), 60, 0.00009)));
  perform pg_temp.ok(r ->> 'verdict' = 'VOID', format('경로에 시속 36km 구간 1분 — 무효 (%s) (0135)', r));
  r := pg_temp.lrun('lite-ok-route', pg_temp.lite_at(4, '13:00'), 10, 1000, 1000,
         jsonb_build_object('route', pg_temp.track(pg_temp.lite_at(4, '13:00'), 300, 0.00003)));
  perform pg_temp.ok(r ->> 'verdict' = 'OK' and (r ->> 'points')::int = 33, format('사람 속도 경로 — 33P (%s) (0135)', r));
  perform pg_temp.ok(position('·' in v_reasons) = 0, '무효 까닭에 가운뎃점 없음 (0135)');
  perform pg_temp.ok((select total_steps from public.lite_shoes) = v_shoe_before + 1000
      and (select points from public.lite_accounts) = v_pts_before + 33,
    '무효 러닝은 신발도 포인트도 늘리지 않는다 (0135)');
end $$;
call pg_temp.must_fail($q$ select public.lite_record_run('{"client_id": "x", "started_at": "어제"}') $q$, '모양이 틀린 러닝은 거절 (0135)');
call pg_temp.must_fail($q$ select public.lite_record_run(jsonb_build_object('client_id', 'neg', 'started_at', now() - interval '1 hour',
  'ended_at', now(), 'active_sec', 60, 'steps', -5, 'distance_m', 0)) $q$, '음수 걸음은 거절 (0135)');

-- 목록 · 상세
do $$
declare l jsonb; d jsonb; v_id uuid;
begin
  l := public.lite_runs()::jsonb;
  perform pg_temp.ok(jsonb_array_length(l) = (select count(*) from public.lite_runs)
      and (l -> 0 ->> 'started_at')::timestamptz >= (l -> 1 ->> 'started_at')::timestamptz
      and l -> 0 ? 'flash' and l -> 0 ? 'verdict' and not (l -> 0 ? 'route'),
    format('lite_runs — 모두 · 최근 것부터 (%s개) (0135)', jsonb_array_length(l)));
  perform pg_temp.ok(jsonb_array_length(public.lite_runs(2)::jsonb) = 2
      and jsonb_array_length(public.lite_runs(30, pg_temp.lite_at(3, '09:30'))::jsonb)
          = (select count(*) from public.lite_runs where started_at < pg_temp.lite_at(3, '09:30')),
    'lite_runs — 개수 · 이전 것 (0135)');
  select id into v_id from public.lite_runs where client_id = 'lite-v-speed';
  d := public.lite_run(v_id)::jsonb;
  perform pg_temp.ok(d ->> 'verdict' = 'VOID' and d ->> 'reason' <> '' and d ? 'route', format('lite_run — 까닭 · 경로 (%s) (0135)', d));
  perform set_config('stepup.lite_run_id', v_id::text, false);
end $$;

-- 남의 줄
call pg_temp.login('e1350000-0000-0000-0000-000000000002');
do $$ begin
  perform pg_temp.ok((select count(*) from public.lite_runs) = 0 and (select count(*) from public.lite_accounts) = 0
      and (select count(*) from public.lite_shoes) = 0,
    'RLS — 남의 라이트 계정 · 신발 · 러닝은 보이지 않는다 (0135)');
end $$;
call pg_temp.must_fail($q$ select public.lite_run(current_setting('stepup.lite_run_id')::uuid) $q$, '남의 러닝 상세는 거절 (0135)');
call pg_temp.must_fail($q$ insert into public.lite_runs (user_id, client_id, started_at, ended_at, day, active_sec, steps, distance_m, verdict)
  values (auth.uid(), 'direct', now(), now(), current_date, 0, 0, 0, 'OK') $q$, '앱 역할은 라이트 러닝을 바로 쓰지 못한다 (0135)');
call pg_temp.must_fail($q$ update public.lite_accounts set points = 1000000 $q$, '앱 역할은 포인트를 바로 고치지 못한다 (0135)');
call pg_temp.must_fail($q$ select * from economy.lite_points $q$, '원장은 앱 역할이 읽지 못한다 (0135)');

-- 라이트 번개 — 라이트끼리, 프로 목록에는 없다
call pg_temp.login('e1350000-0000-0000-0000-000000000003');
do $$
declare v_pro bigint;
begin
  v_pro := public.post_create('FLASH', null, '프로 번개', '', '', 0, now() + interval '20 minutes', 10, null, null, null, 'REMOTE');
  perform set_config('stepup.pro_flash', v_pro::text, false);
end $$;
call pg_temp.login('e1350000-0000-0000-0000-000000000001');
do $$
declare o jsonb; o2 jsonb; l jsonb; r jsonb; v_pro bigint := current_setting('stepup.pro_flash')::bigint;
begin
  o := public.lite_flash_open('e1350000-0000-0000-0000-0000000000f1', 5)::jsonb;
  o2 := public.lite_flash_open('e1350000-0000-0000-0000-0000000000f1', 5)::jsonb;
  perform pg_temp.ok(o = o2 and (o ->> 'party_id') is not null, format('lite_flash_open — 같은 요청이면 같은 글 · 방 (%s) (0135)', o));
  perform set_config('stepup.lite_flash', o ->> 'post_id', false);
  perform set_config('stepup.lite_party', o ->> 'party_id', false);
  l := public.lite_flash_list()::jsonb;
  perform pg_temp.ok(exists (select 1 from jsonb_array_elements(l) e where (e ->> 'id')::bigint = (o ->> 'post_id')::bigint
                               and (e ->> 'mine')::boolean and (e ->> 'joined')::boolean and e ->> 'edition' = 'LITE'
                               and (e ->> 'party_id')::bigint = (o ->> 'party_id')::bigint and e ->> 'category' = 'FLASH'
                               and e ? 'meet_at' and e ? 'joined_count' and e ->> 'run_mode' = 'REMOTE')
      and not exists (select 1 from jsonb_array_elements(l) e where (e ->> 'id')::bigint = v_pro),
    format('lite_flash_list — 라이트 번개만, post_feed 와 같은 칸 (%s) (0135)', l));
  perform pg_temp.ok(not exists (select 1 from public.post_feed where id = (o ->> 'post_id')::bigint)
      and exists (select 1 from public.post_feed where id = v_pro)
      and not exists (select 1 from public.flash_roster where post_id = (o ->> 'post_id')::bigint),
    '프로 피드 · 명단에는 라이트 번개가 없다(연 사람에게도) (0135)');
  r := pg_temp.lrun('lite-flash', pg_temp.lite_at(5, '09:00'), 20, 2000, 3000, jsonb_build_object('flash_post_id', (o ->> 'post_id')::bigint));
  perform pg_temp.ok(r ->> 'verdict' = 'OK' and (select flash_post_id from public.lite_runs where client_id = 'lite-flash') = (o ->> 'post_id')::bigint,
    format('라이트 번개 러닝은 lite_record_run 으로 — 글이 붙는다 (%s) (0135)', r));
  r := pg_temp.lrun('lite-proflash', pg_temp.lite_at(5, '10:00'), 20, 2000, 3000, jsonb_build_object('flash_post_id', v_pro));
  perform pg_temp.ok((select flash_post_id from public.lite_runs where client_id = 'lite-proflash') is null,
    '프로 번개 글은 라이트 러닝에 붙지 않는다 (0135)');
end $$;
call pg_temp.login('e1350000-0000-0000-0000-000000000003');
do $$ begin
  perform pg_temp.ok(not exists (select 1 from public.post_feed where id = current_setting('stepup.lite_flash')::bigint),
    '프로 사람의 피드에도 라이트 번개는 없다 (0135)');
end $$;
call pg_temp.must_fail($q$ select public.join_flash(current_setting('stepup.lite_flash')::bigint) $q$, '라이트 계정 없는 사람은 라이트 번개에 들어가지 못한다 (0135)');
call pg_temp.login('e1350000-0000-0000-0000-000000000002');
do $$
declare v_n int;
begin
  perform public.lite_join();
  v_n := public.join_flash(current_setting('stepup.lite_flash')::bigint);
  perform pg_temp.ok(v_n = 2
      and exists (select 1 from jsonb_array_elements(public.lite_flash_list()::jsonb) e
                   where (e ->> 'id')::bigint = current_setting('stepup.lite_flash')::bigint and (e ->> 'joined')::boolean
                     and (e ->> 'joined_count')::int = 2 and not (e ->> 'mine')::boolean),
    '라이트 계정이 있으면 라이트 번개에 든다 (0135)');
  perform pg_temp.ok(public.party_open(null, current_setting('stepup.lite_flash')::bigint) is not null,
    '라이트 번개 대기실은 예전 party_open 그대로 (0135)');
end $$;

-- 점검 고침 — 라이트 번개 방은 체인 기록을 남기지 않고, 프로 러닝을 그 방에 묶지 않는다(프로 방은 그대로)
reset role;
call pg_temp.login(null);
select set_config('request.jwt.claims', '', false);
do $$
declare
  v_lite bigint := current_setting('stepup.lite_party')::bigint;
  v_pro bigint;
  v_at timestamptz := now();
  v_for1 bigint; v_for2 bigint; v_for3 bigint;
begin
  update public.economy_settings set value = 'true' where key in ('chain_jobs_enabled', 'chain_activity_enabled');
  update public.economy_settings set value = value || '{"PARTY_START": 50, "FLASH_RUN": 50}' where key = 'chain_activity_daily';
  insert into public.party_runs (party_id, user_id, starts_at) values
    (v_lite, 'e1350000-0000-0000-0000-000000000001', v_at), (v_lite, 'e1350000-0000-0000-0000-000000000002', v_at);
  update public.parties set status = 'COUNTDOWN', starts_at = v_at where id = v_lite;
  perform pg_temp.ok(not exists (select 1 from public.chain_jobs
                                  where (kind = 'PARTY_START' and ref = 'party_start:' || v_lite)
                                     or (kind = 'FLASH_RUN' and args ->> 'party_id' = v_lite::text)),
    '라이트 번개 방은 출발 · 출석 체인 기록을 남기지 않는다 (0135)');
  insert into public.parties (flash_post_id, host_id, status, starts_at)
  values (current_setting('stepup.pro_flash')::bigint, 'e1350000-0000-0000-0000-000000000003', 'LOBBY', v_at) returning id into v_pro;
  insert into public.party_runs (party_id, user_id, starts_at) values
    (v_pro, 'e1350000-0000-0000-0000-000000000003', v_at), (v_pro, 'e1350000-0000-0000-0000-000000000002', v_at);
  update public.parties set status = 'COUNTDOWN' where id = v_pro;
  perform pg_temp.ok(exists (select 1 from public.chain_jobs where kind = 'PARTY_START' and ref = 'party_start:' || v_pro)
      and (select count(*) from public.chain_jobs where kind = 'FLASH_RUN' and args ->> 'party_id' = v_pro::text) = 2,
    '프로 번개 방은 그대로 출발 · 출석을 기록한다 (0135)');
  select f.party_id into v_for1 from economy.party_for('e1350000-0000-0000-0000-000000000001', v_at + interval '20 seconds', v_at + interval '30 minutes') f;
  select f.party_id into v_for2 from economy.party_for('e1350000-0000-0000-0000-000000000002', v_at + interval '20 seconds', v_at + interval '30 minutes') f;
  select f.party_id into v_for3 from economy.party_for('e1350000-0000-0000-0000-000000000003', v_at + interval '20 seconds', null::timestamptz) f;
  perform pg_temp.ok(v_for1 is null and v_for2 = v_pro and v_for3 = v_pro,
    format('party_for — 라이트 번개 방은 건너뛰고(같은 때 두 방이면 프로 방) 프로 방은 그대로 (%s · %s · %s) (0135)', v_for1, v_for2, v_for3));
  perform pg_temp.ok(not has_function_privilege('authenticated', 'economy.party_is_lite(bigint)', 'execute')
      and not has_function_privilege('authenticated', 'economy.party_for(uuid, timestamptz, timestamptz)', 'execute'),
    '방 판정 · party_for 는 앱이 부르지 못한다 (0135)');
end $$;

-- 라이트 계정만 지우기 — 이 사람의 라이트 줄만, 프로 기록 · 로그인 · 남의 라이트 줄은 그대로. 다시 들어오면 새 계정
do $$
declare v_pro_run bigint;
begin
  v_pro_run := pg_temp.run('e1350000-0000-0000-0000-000000000002', -1, 3000);
  perform set_config('stepup.lite_pro_run', v_pro_run::text, false);
  perform pg_temp.ok(not has_function_privilege('anon', 'public.lite_account_delete()', 'execute')
      and has_function_privilege('authenticated', 'public.lite_account_delete()', 'execute'),
    '라이트 계정 지우기 — 로그인한 사람만 (0135)');
end $$;
set role authenticated;
call pg_temp.login('e1350000-0000-0000-0000-000000000002');
do $$
declare r jsonb; d jsonb; v jsonb;
begin
  r := pg_temp.lrun('lite2-a', pg_temp.lite_at(2, '09:00'), 30, 1500, 5000);
  perform pg_temp.ok(r ->> 'verdict' = 'OK' and (r ->> 'points')::int = 50, format('지우기 전 — 라이트 러닝 50P (%s) (0135)', r));
  d := public.lite_account_delete()::jsonb;
  perform pg_temp.ok((d ->> 'ok')::boolean and (d ->> 'runs')::int = 1, format('lite_account_delete — 러닝 1 (%s) (0135)', d));
  v := public.lite_me()::jsonb;
  perform pg_temp.ok(not (v ->> 'joined')::boolean and (v ->> 'points')::int = 0 and jsonb_array_length(public.lite_runs()::jsonb) = 0,
    format('지운 뒤 — 라이트 계정 없음 · 기록 없음 (%s) (0135)', v));
  v := public.lite_join()::jsonb;
  perform pg_temp.ok((v ->> 'joined')::boolean and (v ->> 'points')::int = 0 and (v ->> 'runs')::int = 0
      and (v #>> '{shoe,level}')::int = 1 and (v #>> '{shoe,steps_in_level}')::int = 0,
    format('다시 들어오면 새 라이트 계정 · 기본 신발 Lv1 (%s) (0135)', v));
end $$;
reset role;
call pg_temp.login(null);
do $$ begin
  perform pg_temp.ok(not exists (select 1 from public.lite_runs where user_id = 'e1350000-0000-0000-0000-000000000002')
      and not exists (select 1 from economy.lite_points where user_id = 'e1350000-0000-0000-0000-000000000002')
      and (select count(*) from public.lite_shoes where user_id = 'e1350000-0000-0000-0000-000000000002') = 1,
    '지운 사람의 라이트 러닝 · 원장은 없고 새 기본 신발 하나만 (0135)');
  perform pg_temp.ok(exists (select 1 from auth.users where id = 'e1350000-0000-0000-0000-000000000002')
      and exists (select 1 from public.profiles where id = 'e1350000-0000-0000-0000-000000000002')
      and exists (select 1 from public.walk_sessions where id = current_setting('stepup.lite_pro_run')::bigint)
      and exists (select 1 from public.flash_participants where user_id = 'e1350000-0000-0000-0000-000000000002')
      and exists (select 1 from public.chain_jobs where user_id = 'e1350000-0000-0000-0000-000000000002' and kind = 'FLASH_RUN'),
    '프로 계정 · 프로 러닝 · 번개 참가 · 체인 기록은 그대로 (0135)');
  perform pg_temp.ok(exists (select 1 from public.lite_accounts where user_id = 'e1350000-0000-0000-0000-000000000001')
      and exists (select 1 from public.lite_runs where user_id = 'e1350000-0000-0000-0000-000000000001')
      and exists (select 1 from economy.lite_points where user_id = 'e1350000-0000-0000-0000-000000000001'),
    '남의 라이트 계정 · 러닝 · 원장은 그대로 (0135)');
end $$;
call pg_temp.login('e1350000-0000-0000-0000-000000000002');

-- 스위치를 끄면 거절
reset role;
update public.economy_settings set value = 'false' where key = 'lite_enabled';
set role authenticated;
do $$
declare v_state text;
begin
  begin
    perform public.lite_me();
    v_state := 'ok';
  exception when others then
    get stacked diagnostics v_state = returned_sqlstate;
  end;
  perform pg_temp.ok(v_state = '42501', format('lite_enabled false — 42501 로 거절 (%s) (0135)', v_state));
end $$;
reset role;
update public.economy_settings set value = 'true' where key = 'lite_enabled';

-- 계정을 지우면 라이트 줄도 함께
call pg_temp.login(null);
delete from auth.users where id = 'e1350000-0000-0000-0000-000000000001';
do $$ begin
  perform pg_temp.ok(not exists (select 1 from public.lite_accounts where user_id = 'e1350000-0000-0000-0000-000000000001')
      and not exists (select 1 from public.lite_runs where user_id = 'e1350000-0000-0000-0000-000000000001')
      and not exists (select 1 from public.lite_shoes where user_id = 'e1350000-0000-0000-0000-000000000001')
      and not exists (select 1 from economy.lite_points where user_id = 'e1350000-0000-0000-0000-000000000001'),
    '계정을 지우면 라이트 계정 · 신발 · 러닝 · 원장도 지워진다 (0135)');
end $$;

-- ════════════════════════════════════════════════════════════════════
--  함께 달리기 보너스 2판(0136) — 번개 인원 · 크루 랜선 / 만나서 표 · 곁 판정 · 랜선 레벨 30% · 번개 3분 뒤 출발 · 되돌리기
-- ════════════════════════════════════════════════════════════════════
\echo '── 함께 달리기 보너스 2판(0136) ─────────────────────'
reset role;
select set_config('request.jwt.claim.sub', '', false);
select set_config('request.jwt.claims', '', false);
select set_config('request.headers', '', false);
update public.economy_settings set value = v.value
  from (values ('together_bonus_rule', '"V2"'::jsonb), ('flash_early_start_sec', '180'::jsonb),
               ('crew_bonus_rule', '"ACTIVE"'::jsonb), ('party_bonus_rule', '"ACTIVE"'::jsonb), ('daily_max_rule', '"CAP"'::jsonb),
               ('runner_level_rule', '"OFF"'::jsonb), ('together_min_account_hours', '0'::jsonb), ('signup_run_guard', 'false'::jsonb),
               ('reward_luck', '[1,1,1]'::jsonb), ('wear_luck', '[1,1,1]'::jsonb)) v(key, value)
 where public.economy_settings.key = v.key;
delete from economy.reward_events;

-- 도우미 — tools/together_sim/helpers.sql 의 t.* 와 같다(가짜 사용자 · 크루 · 시계 옮기기 · 박동 · 러닝 올리기)
create or replace function pg_temp.u136(n int) returns uuid language sql immutable as $$
  select ('a1360000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid $$;
create or replace function pg_temp.c136(n int) returns uuid language sql immutable as $$
  select ('a136cccc-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid $$;
create or replace function pg_temp.mk136(n int) returns uuid language plpgsql as $$
declare v uuid := pg_temp.u136(n);
begin
  insert into auth.users (id, email) values (v, 'u136_' || n || '@test.invalid') on conflict do nothing;
  perform set_config('request.jwt.claim.sub', v::text, false);
  perform public.economy_bootstrap();
  update public.profiles set display_name = '러너' || n, created_at = now() - interval '40 days' where id = v;
  update public.market_sneakers
     set level = 1, efficiency_bps = 4000, comfort_bps = 0, pts_eff = 0, pts_comfort = 0, pts_dur = 0, dur_base = 150, dur_now = 150
   where owner_id = v and equipped;
  return v;
end $$;
create or replace function pg_temp.crew136(k int, owner int, members int[], p_level int) returns uuid language plpgsql as $$
declare v uuid := pg_temp.c136(k); m int;
begin
  insert into public.crews (id, owner_id, name) values (v, pg_temp.u136(owner), '검사 크루 136-' || k);
  insert into public.crew_members (crew_id, user_id, role) values (v, pg_temp.u136(owner), 'OWNER') on conflict do nothing;
  foreach m in array members loop
    insert into public.crew_members (crew_id, user_id, role) values (v, pg_temp.u136(m), 'MEMBER') on conflict do nothing;
  end loop;
  update public.crews set level = p_level where id = v;
  return v;
end $$;
create or replace function pg_temp.age136(p interval) returns void language plpgsql as $$
begin
  update public.parties set starts_at = starts_at - p, created_at = created_at - p, plan_at = plan_at - p;
  update public.party_members set joined_at = joined_at - p, last_seen = last_seen - p, pinged_at = pinged_at - p;
  update public.party_runs set starts_at = starts_at - p, last_ping = last_ping - p;
  update public.party_near set first_at = first_at - p, last_at = last_at - p;
  update economy.crew_runs set started_at = started_at - p, last_beat_at = last_beat_at - p, ended_at = ended_at - p, created_at = created_at - p;
  update economy.crew_day_pools set settled_at = settled_at - p, exhausted_at = exhausted_at - p, low_at = low_at - p, created_at = created_at - p;
  update economy.crew_pool_empty set from_at = from_at - p, to_at = to_at - p;
  update public.walk_sessions set started_at = started_at - p, ended_at = ended_at - p;
end $$;
create or replace function pg_temp.beat136(p_party bigint, p_users int[], p_secs int) returns void language plpgsql as $$
declare i int; m int; v jsonb;
begin
  for i in 1 .. p_secs / 25 loop
    perform pg_temp.age136(interval '25 seconds');
    foreach m in array p_users loop
      perform set_config('request.jwt.claim.sub', pg_temp.u136(m)::text, false);
      v := public.crew_run_beat(p_party, 'RUNNING');
    end loop;
  end loop;
end $$;
create or replace function pg_temp.rec136(n int, p_start timestamptz, p_secs int, p_steps int) returns public.walk_sessions language plpgsql as $$
declare r record; s public.walk_sessions;
begin
  perform set_config('request.jwt.claim.sub', pg_temp.u136(n)::text, false);
  select * into r from public.record_session(p_start, p_start + make_interval(secs => p_secs), p_steps, p_secs,
    pg_temp.track(p_start, p_secs, 0.000023706), 0, 1, '', false, null);
  select * into s from public.walk_sessions where id = r.session_id;
  return s;
end $$;

-- 1. 표 — 번개 · 크루 랜선 · 만나서 · 레벨(사용자 결정 2026-12-02 그대로)
do $$
declare n int; l int;
  v_remote numeric[] := array[0, 0.02, 0.04, 0.06, 0.08, 0.10, 0.1125, 0.125, 0.1375, 0.15, 0.16, 0.17, 0.18, 0.19, 0.20, 0.22, 0.24, 0.26, 0.28, 0.30, 0.30];
  v_meet numeric[] := array[0, 0.06, 0.12, 0.18, 0.24, 0.30, 0.3375, 0.375, 0.4125, 0.45, 0.48, 0.51, 0.54, 0.57, 0.60, 0.64, 0.68, 0.72, 0.76, 0.80, 0.80];
  v_flash numeric[] := array[0, 0.02, 0.03, 0.04, 0.05, 0.08, 0.08, 0.08, 0.08, 0.08];
  v_lvl numeric[] := array[0, 0.01, 0.02, 0.03, 0.04, 0.05, 0.06, 0.07, 0.08, 0.09, 0.10, 0.11, 0.12, 0.13, 0.15, 0.17, 0.19, 0.21, 0.23, 0.25];
  v_bad text := '';
  j jsonb;
begin
  for n in 1 .. 21 loop
    if economy.crew_headcount_bonus_v2(n, false) <> v_remote[n] then v_bad := v_bad || format(' 랜선%s=%s', n, economy.crew_headcount_bonus_v2(n, false)); end if;
    if economy.crew_headcount_bonus_v2(n, true) <> v_meet[n] then v_bad := v_bad || format(' 만나서%s=%s', n, economy.crew_headcount_bonus_v2(n, true)); end if;
    if economy.crew_headcount_bonus(n) <> v_remote[n] then v_bad := v_bad || format(' crew_headcount_bonus%s=%s', n, economy.crew_headcount_bonus(n)); end if;
  end loop;
  for n in 1 .. 10 loop
    if economy.party_multiplier(n) <> 1 + v_flash[n] then v_bad := v_bad || format(' 번개%s=%s', n, economy.party_multiplier(n)); end if;
  end loop;
  for l in 1 .. 20 loop
    if economy.crew_level_reward(l) <> v_lvl[l] then v_bad := v_bad || format(' 레벨%s=%s', l, economy.crew_level_reward(l)); end if;
    if economy.crew_level_stamina(l) <> 0.01 * l then v_bad := v_bad || format(' 체력%s=%s', l, economy.crew_level_stamina(l)); end if;
  end loop;
  perform pg_temp.ok(v_bad = '' and economy.party_multiplier(20) = 1.08 and economy.party_multiplier(1) = 1,
    format('표 — 번개 2 · 3 · 4 · 5 · 6명 이상 8%% · 크루 랜선 2 ~ 30%% · 만나서 6 ~ 80%% · 레벨 SUP Lv20 25%% · 체력 레벨 × 1%% [%s] (0136)', v_bad));
  j := economy.crew_run_rules();
  perform pg_temp.ok(j ->> 'bonus_rule' = 'V2' and (j -> 'headcount' -> 1 ->> 'bonus')::numeric = 0.02
      and (j -> 'headcount_in_person' -> 1 ->> 'bonus')::numeric = 0.06 and (j ->> 'level_remote_share')::numeric = 0.3
      and (j -> 'flash_headcount' -> 5 ->> 'bonus')::numeric = 0.08 and (j ->> 'flash_early_start_sec')::int = 180
      and (j -> 'levels' -> 19 ->> 'reward')::numeric = 0.25,
    format('앱이 읽는 규칙 표 — 랜선 · 만나서 · 랜선 레벨 몫 · 번개 표 · 3분 (%s) (0136)', j - 'levels' - 'headcount' - 'headcount_in_person'));
end $$;

-- 2. 되돌리기 — 'OLD' 면 0003 · 0070 의 값 그대로
update public.economy_settings set value = '"OLD"' where key = 'together_bonus_rule';
do $$ begin
  perform pg_temp.ok(economy.party_multiplier(2) = 1.1 and economy.party_multiplier(9) = 1.5 and economy.crew_headcount_bonus(2) = 0.05
      and economy.crew_headcount_bonus(6) = 0.50 and economy.crew_headcount_bonus(20) = 1.50 and economy.crew_level_stamina(20) = 1.14
      and economy.crew_level_stamina(1) = 0 and economy.crew_level_reward(20) = 0.19 and economy.crew_run_rules() ->> 'bonus_rule' = 'OLD'
      and economy.crew_run_rules() -> 'headcount_in_person' = 'null'::jsonb,
    '되돌리기(together_bonus_rule OLD) — 번개 +10%/명 · 크루 5% ~ 150% · 체력 6%/Lv · 레벨 1%/Lv 그대로 (0136)');
end $$;
update public.economy_settings set value = '"V2"' where key = 'together_bonus_rule';

-- 3. 크루 랜선 Lv20 · 셋이 15분 — 인원 4% · 레벨 25% 의 30% = 7.5%, 공용 체력은 (1 + 20%)
do $$
declare p bigint; v jsonb; v_start timestamptz; n int; c economy.crew_runs; w public.walk_sessions;
begin
  for n in 1 .. 3 loop perform pg_temp.mk136(n); end loop;
  perform pg_temp.crew136(1, 1, array[2, 3], 20);
  perform set_config('request.jwt.claim.sub', pg_temp.u136(1)::text, false);
  p := public.party_create_v2(pg_temp.c136(1), '랜선', null, null, null, gen_random_uuid(), 'REMOTE', null, null, null, null, null);
  perform public.party_ready(p, true);
  for n in 2 .. 3 loop
    perform set_config('request.jwt.claim.sub', pg_temp.u136(n)::text, false);
    perform public.party_join(p); perform public.party_ready(p, true);
  end loop;
  perform set_config('request.jwt.claim.sub', pg_temp.u136(1)::text, false);
  perform public.party_start_rev(p, 0);
  select * into c from economy.crew_runs where user_id = pg_temp.u136(1) and party_id = p;
  perform pg_temp.ok(c.level_full = 0.25 and c.level_paid = 0.075 and c.level_pct = 0.075 and c.contribution = round(c.shoe_dur_max * 1.2, 4),
    format('랜선 방 출발 — 레벨 전부 %s · 올릴 때 %s · 체력 기여 %s × 1.2 = %s (0136)', c.level_full, c.level_paid, c.shoe_dur_max, c.contribution));
  perform pg_temp.age136(interval '6 seconds');
  perform pg_temp.beat136(p, array[1, 2, 3], 900);
  select started_at into v_start from economy.crew_runs where user_id = pg_temp.u136(1) and party_id = p;
  for n in 1 .. 3 loop
    perform set_config('request.jwt.claim.sub', pg_temp.u136(n)::text, false);
    v := public.crew_run_beat(p, 'ENDED');
    w := pg_temp.rec136(n, v_start, 900, 2475);
  end loop;
  select * into c from economy.crew_runs where user_id = pg_temp.u136(1) and party_id = p;
  select * into w from public.walk_sessions where id = c.session_id;
  perform pg_temp.ok(c.bonus_count = 3 and c.bonus_pct = 0.04 and c.level_pct = 0.075 and c.in_person is null
      and abs(c.headcount_sup - round(c.base_sup * 0.04, 4)) < 0.001 and abs(c.level_sup - round(c.base_sup * 0.075, 4)) < 0.001
      and abs(c.total_sup - w.points_awarded) < 0.0001,
    format('랜선 셋 — 인원 %s명 +%s · 레벨 +%s · 기본 %s · 인원 %s · 레벨 %s (0136)', c.bonus_count, c.bonus_pct, c.level_pct, c.base_sup, c.headcount_sup, c.level_sup));
  perform pg_temp.ok((select sum(amount) from public.sup_ledger l where l.user_id = pg_temp.u136(1) and (l.session_id = c.session_id or l.ref like 'together:' || c.session_id || ':%'))
                     = w.points_awarded, '원장 = 러닝 적립 (0136)');
end $$;

-- 4. 크루 만나서 Lv20 · 셋이 15분 — 둘(4 · 5)은 출발 무렵과 2분 뒤 곁에, 하나(6)는 11km 밖.
--    곁에 있던 둘은 만나서 표(2명 6%)가 랜선 표(3명 4%)보다 커서 6% · 레벨 25% 전부, 곁에 없던 하나는 랜선 표 4% · 레벨 7.5%
do $$
declare p bigint; v jsonb; v_start timestamptz; n int; c economy.crew_runs; c6 economy.crew_runs; w public.walk_sessions;
begin
  for n in 4 .. 6 loop perform pg_temp.mk136(n); end loop;
  perform pg_temp.crew136(2, 4, array[5, 6], 20);
  perform set_config('request.jwt.claim.sub', pg_temp.u136(4)::text, false);
  p := public.party_create_v2(pg_temp.c136(2), '만나서', null, null, null, gen_random_uuid(), 'TOGETHER', null, null, null, null, null);
  perform public.party_ready(p, true);
  for n in 5 .. 6 loop
    perform set_config('request.jwt.claim.sub', pg_temp.u136(n)::text, false);
    perform public.party_join(p); perform public.party_ready(p, true);
  end loop;
  perform set_config('request.jwt.claim.sub', pg_temp.u136(4)::text, false);
  perform public.party_start_rev(p, 0);
  select * into c from economy.crew_runs where user_id = pg_temp.u136(4) and party_id = p;
  perform pg_temp.ok(c.level_full = 0.25 and c.level_paid = 0.075,
    format('만나서 방도 올릴 때는 레벨 30%% 먼저 — 곁 판정은 올린 뒤 (%s · %s) (0136)', c.level_full, c.level_paid));
  perform pg_temp.age136(interval '6 seconds');
  -- 출발 무렵 위치(4 · 5 같은 곳, 6 은 11km 북쪽)
  for n in 4 .. 6 loop
    perform set_config('request.jwt.claim.sub', pg_temp.u136(n)::text, false);
    perform public.party_ping(p, case when n = 6 then 37.6 else 37.5 end, 127.0);
  end loop;
  perform pg_temp.beat136(p, array[4, 5, 6], 125);
  -- 2분 뒤에도 곁
  for n in 4 .. 6 loop
    perform set_config('request.jwt.claim.sub', pg_temp.u136(n)::text, false);
    perform public.party_ping(p, case when n = 6 then 37.6 else 37.5 end, 127.0);
  end loop;
  perform pg_temp.beat136(p, array[4, 5, 6], 775);
  select started_at into v_start from economy.crew_runs where user_id = pg_temp.u136(4) and party_id = p;
  for n in 4 .. 6 loop
    perform set_config('request.jwt.claim.sub', pg_temp.u136(n)::text, false);
    v := public.crew_run_beat(p, 'ENDED');
    w := pg_temp.rec136(n, v_start, 900, 2475);
  end loop;
  select * into c from economy.crew_runs where user_id = pg_temp.u136(4) and party_id = p;
  select * into c6 from economy.crew_runs where user_id = pg_temp.u136(6) and party_id = p;
  perform pg_temp.ok(c.in_person and c.in_person_n = 2 and c.bonus_count = 3 and c.bonus_pct = 0.06 and c.level_pct = 0.25
      and abs(c.headcount_sup - round(c.base_sup * 0.06, 4)) < 0.001 and abs(c.level_sup - round(c.base_sup * 0.25, 4)) < 0.001
      and c.level_top > 0,
    format('곁에 있던 둘 — 만나서 2명 +%s · 레벨 +%s 전부(나중에 더한 레벨 %s) · 인원 %s · 레벨 %s / 기본 %s (0136)',
           c.bonus_pct, c.level_pct, c.level_top, c.headcount_sup, c.level_sup, c.base_sup));
  perform pg_temp.ok(not c6.in_person and c6.bonus_pct = 0.04 and c6.level_pct = 0.075
      and abs(c6.level_sup - round(c6.base_sup * 0.075, 4)) < 0.001 and c6.level_top = 0,
    format('곁에 없던 하나 — 랜선 표 3명 +%s · 레벨 +%s (0136)', c6.bonus_pct, c6.level_pct));
  select * into w from public.walk_sessions where id = c.session_id;
  perform pg_temp.ok(abs(c.total_sup - w.points_awarded) < 0.0001
      and (select sum(amount) from public.sup_ledger l where l.user_id = pg_temp.u136(4) and (l.session_id = c.session_id or l.ref like 'together:' || c.session_id || ':%'))
          = w.points_awarded,
    format('만나서 — 원장 = 러닝 적립 = 크루 줄 합계 (%s) (0136)', w.points_awarded));
  -- 다시 정산해도 더 주지 않는다(차이만)
  perform economy.together_settle(p);
  perform pg_temp.ok((select points_awarded from public.walk_sessions where id = c.session_id) = w.points_awarded,
    '다시 정산해도 같은 값 — 차이만 더한다 (0136)');
end $$;

-- 5. 번개 둘이 20분 — 먼저 올린 사람에게 2% 가 더해진다. 혼자 달린 번개는 인원 보너스 없음
do $$
declare post bigint; p bigint; v_start timestamptz; i int; w public.walk_sessions; v_first numeric;
begin
  for i in 11 .. 13 loop perform pg_temp.mk136(i); end loop;
  perform set_config('request.jwt.claim.sub', pg_temp.u136(11)::text, false);
  post := public.post_create('FLASH', null, '번개 136', '', '', 0, now() + interval '30 minutes', 5, null, null, gen_random_uuid(), 'REMOTE');
  perform set_config('request.jwt.claim.sub', pg_temp.u136(12)::text, false);
  perform public.join_flash(post);
  perform set_config('request.jwt.claim.sub', pg_temp.u136(11)::text, false);
  p := public.party_open(null, post); perform public.party_ready(p, true);
  perform set_config('request.jwt.claim.sub', pg_temp.u136(12)::text, false);
  perform public.party_open(null, post); perform public.party_ready(p, true);
  perform set_config('request.jwt.claim.sub', pg_temp.u136(11)::text, false);
  perform public.party_start(p);
  perform pg_temp.age136(interval '4 seconds');
  perform pg_temp.age136(interval '21 minutes');
  select starts_at into v_start from public.party_runs where party_id = p and user_id = pg_temp.u136(11);
  w := pg_temp.rec136(11, v_start, 1190, 3200);
  v_first := w.points_awarded;
  perform pg_temp.ok(w.together_n = 1 and w.together_paid = 0 and w.points_awarded = w.together_base,
    format('번개 — 혼자 먼저 올리면 인원 1 · 보너스 없음 (%s SUP) (0136)', w.points_awarded));
  w := pg_temp.rec136(12, v_start, 1190, 3200);
  select * into w from public.walk_sessions where user_id = pg_temp.u136(11) and party_id = p;
  perform pg_temp.ok(w.together_n = 2 and abs(w.together_paid - round(w.together_base * 0.02, 4)) < 0.0002 and abs(w.points_awarded - v_first * 1.02) < 0.001,
    format('번개 — 둘째가 올리면 첫째에게 +2%% (%s → %s SUP · 더한 것 %s) (0136)', v_first, w.points_awarded, w.together_paid));

  -- 혼자 연 번개 — 혼자 달리면 혼자 러닝과 같다(인원 보너스 없음)
  perform set_config('request.jwt.claim.sub', pg_temp.u136(13)::text, false);
  post := public.post_create('FLASH', null, '혼자 번개', '', '', 0, now() + interval '30 minutes', 5, null, null, gen_random_uuid(), 'REMOTE');
  p := public.party_open(null, post); perform public.party_ready(p, true);
  perform public.party_start(p);
  perform pg_temp.age136(interval '4 seconds');
  perform pg_temp.age136(interval '21 minutes');
  select starts_at into v_start from public.party_runs where party_id = p and user_id = pg_temp.u136(13);
  w := pg_temp.rec136(13, v_start, 1190, 3200);
  perform pg_temp.ok(w.party_id = p and w.together_n = 1 and w.together_paid = 0 and w.points_awarded = w.together_base
      and not exists (select 1 from public.sup_ledger l where l.user_id = pg_temp.u136(13) and l.ref like 'together:%'),
    format('혼자 달린 번개 — 인원 보너스 없음 (%s SUP) (0136)', w.points_awarded));
end $$;

-- 6. 번개 대기실 3분 — 혼자서도 · 모두 준비면 바로 출발. 크루 방은 그대로
select set_config('request.headers', '{"x-stepup-version": "32"}', false);
do $$
declare j json; p bigint; p2 bigint; p3 bigint; post bigint; v_st json; i int;
begin
  for i in 21 .. 26 loop perform pg_temp.mk136(i); end loop;
  -- 혼자: 3분 전에는 준비해도 기다리고, 3분이 지나면 바로 출발
  perform set_config('request.jwt.claim.sub', pg_temp.u136(21)::text, false);
  j := public.flash_open_quick(gen_random_uuid());
  p := (j ->> 'party_id')::bigint;
  perform public.party_ready(p, true);
  v_st := public.party_state(p);
  perform pg_temp.ok(v_st ->> 'status' = 'LOBBY', format('번개 — 연 지 3분 전에는 혼자 준비해도 대기 (%s) (0136)', v_st ->> 'status'));
  update public.parties set created_at = now() - interval '181 seconds' where id = p;
  v_st := public.party_state(p);
  perform pg_temp.ok(v_st ->> 'status' = 'COUNTDOWN' and (select plan_at > now() from public.parties where id = p),
    format('번개 — 3분이 지나면 혼자서도 출발 시각 전에 출발 (%s) (0136)', v_st ->> 'status'));

  -- 둘: 한 사람이 준비하지 않았으면 3분이 지나도 기다리고, 모두 준비하면 바로
  perform set_config('request.jwt.claim.sub', pg_temp.u136(22)::text, false);
  j := public.flash_open_quick(gen_random_uuid());
  p2 := (j ->> 'party_id')::bigint; post := (j ->> 'post_id')::bigint;
  perform public.party_ready(p2, true);
  insert into public.flash_participants (post_id, user_id) values (post, pg_temp.u136(23)) on conflict do nothing;
  perform set_config('request.jwt.claim.sub', pg_temp.u136(23)::text, false);
  perform public.party_open(null, post);
  update public.parties set created_at = now() - interval '4 minutes' where id = p2;
  v_st := public.party_state(p2);
  perform pg_temp.ok(v_st ->> 'status' = 'LOBBY' and json_array_length(v_st -> 'members') = 2,
    format('번개 — 3분이 지나도 준비하지 않은 사람이 있으면 대기 (%s) (0136)', v_st ->> 'status'));
  perform public.party_ready(p2, true);
  v_st := public.party_state(p2);
  perform pg_temp.ok(v_st ->> 'status' = 'COUNTDOWN' and (select count(*) from public.party_runs where party_id = p2) = 2,
    format('번개 — 모두 준비하면 3분이 지난 뒤 바로 둘이 출발 (%s) (0136)', v_st ->> 'status'));

  -- 크루 랜선 방(저절로 출발)은 3분이 지나도 출발 시각을 기다린다 — 준비 2명 이상 규칙도 그대로
  perform pg_temp.crew136(3, 24, array[25], 1);
  perform set_config('request.jwt.claim.sub', pg_temp.u136(24)::text, false);
  p3 := public.party_create_v2(pg_temp.c136(3), '크루 랜선', null, null, null, gen_random_uuid(), 'REMOTE', null, null, null,
                               now() + interval '10 minutes', null, true);
  perform public.party_ready(p3, true);
  perform set_config('request.jwt.claim.sub', pg_temp.u136(25)::text, false);
  perform public.party_join(p3); perform public.party_ready(p3, true);
  update public.parties set created_at = now() - interval '5 minutes' where id = p3;
  v_st := public.party_state(p3);
  perform pg_temp.ok(v_st ->> 'status' = 'LOBBY', format('크루 방은 3분이 지나도 출발 시각까지 대기 (%s) (0136)', v_st ->> 'status'));

  -- 끄기(0)면 예전처럼 출발 시각까지
  update public.economy_settings set value = '0' where key = 'flash_early_start_sec';
  perform set_config('request.jwt.claim.sub', pg_temp.u136(26)::text, false);
  j := public.flash_open_quick(gen_random_uuid());
  p := (j ->> 'party_id')::bigint;
  perform public.party_ready(p, true);
  update public.parties set created_at = now() - interval '5 minutes' where id = p;
  v_st := public.party_state(p);
  perform pg_temp.ok(v_st ->> 'status' = 'LOBBY', format('flash_early_start_sec 0 — 예전처럼 출발 시각까지 (%s) (0136)', v_st ->> 'status'));
  update public.economy_settings set value = '180' where key = 'flash_early_start_sec';
end $$;
select set_config('request.headers', '', false);
select set_config('request.jwt.claim.sub', '', false);

-- ══════════════════════════════════════════════════════════════════
--  0137 지갑 보상은 선물 상급 뽑기(GIFT) · 에픽 확정(Genesis) 없음 (2026-12-02)
-- ══════════════════════════════════════════════════════════════════
\echo '── 지갑 보상은 선물 상급 뽑기(0137) ─────────────────────'
reset role;
select set_config('request.jwt.claims', '', false);
select set_config('request.jwt.claim.sub', '', false);
insert into auth.users (id, email, raw_user_meta_data) values
  ('13700000-0000-0000-0000-000000000001', 'wg1@test', '{"full_name":"Wallet Gift"}'),
  ('13700000-0000-0000-0000-000000000002', 'wg2@test', '{"full_name":"Old Bonus"}');
do $$ begin
  perform pg_temp.ok(exists (select 1 from public.economy_settings where key = 'wallet_draws_gift_0137')
                     and exists (select 1 from public.admin_audit where action = 'wallet_draws_gift'),
    '배포할 때 옮기기를 한 번 했다고 적는다(0137)');
end $$;

-- 첫 연결 — GIFT 10, BONUS · Genesis 없음
set role authenticated;
call pg_temp.login('13700000-0000-0000-0000-000000000001');
select set_config('request.jwt.claims', json_build_object('aal', 'aal2', 'amr', json_build_array(
  json_build_object('method', 'totp', 'timestamp', extract(epoch from now())::bigint)))::text, false);
do $$
declare v_msg text;
begin
  perform public.economy_bootstrap();
  v_msg := public.wallet_link_challenge();
  insert into fix (k, v) values ('nonce_137a', substring(v_msg from '확인 번호: ([0-9a-f]+)'));
end $$;
reset role;
set role stepup_attester;
select set_config('request.jwt.claims',
  (coalesce(nullif(current_setting('request.jwt.claims', true), ''), '{}')::jsonb || '{"role":"stepup_attester"}')::text, false);
do $$ begin
  perform pg_temp.ok(public.attester_wallet_link('13700000-0000-0000-0000-000000000001',
    '0x1370000000000000000000000000000000000001', pg_temp.fx('nonce_137a')), '처음 연결한 지갑(0137)');
end $$;
reset role;
do $$ begin
  perform pg_temp.ok((select granted = 10 and used = 0 and genesis_granted = 0 from public.draw_grants
                       where user_id = '13700000-0000-0000-0000-000000000001' and kind = 'GIFT')
                     and not exists (select 1 from public.draw_grants
                                      where user_id = '13700000-0000-0000-0000-000000000001' and kind in ('BONUS', 'RUN')),
    '첫 연결은 선물 상급 뽑기 10 — BONUS · Genesis 없음(0137)');
end $$;

-- 두 번째 연결(다른 지갑으로 바꿈)은 아무것도 주지 않는다
set role authenticated;
call pg_temp.login('13700000-0000-0000-0000-000000000001');
select set_config('request.jwt.claims', json_build_object('aal', 'aal2', 'amr', json_build_array(
  json_build_object('method', 'totp', 'timestamp', extract(epoch from now())::bigint)))::text, false);
do $$
declare v_msg text;
begin
  v_msg := public.wallet_link_challenge();
  insert into fix (k, v) values ('nonce_137b', substring(v_msg from '확인 번호: ([0-9a-f]+)'));
end $$;
reset role;
set role stepup_attester;
select set_config('request.jwt.claims',
  (coalesce(nullif(current_setting('request.jwt.claims', true), ''), '{}')::jsonb || '{"role":"stepup_attester"}')::text, false);
do $$ begin
  perform pg_temp.ok(not public.attester_wallet_link('13700000-0000-0000-0000-000000000001',
    '0x1370000000000000000000000000000000000002', pg_temp.fx('nonce_137b')), '두 번째 연결은 첫 연결이 아니다(0137)');
end $$;
reset role;
do $$ begin
  perform pg_temp.ok((select granted from public.draw_grants
                       where user_id = '13700000-0000-0000-0000-000000000001' and kind = 'GIFT') = 10,
    '두 번째 연결은 선물을 더 주지 않는다(0137)');
end $$;

-- 연결 뒤 1km 러닝 — GIFT 로
update public.wallet_links set linked_at = now() - interval '1 day'
 where user_id = '13700000-0000-0000-0000-000000000001';
insert into public.walk_sessions (user_id, started_at, ended_at, duration_sec, steps, distance_meters, verdict, gps_credit_m)
values ('13700000-0000-0000-0000-000000000001', now() - interval '3 hours', now() - interval '2 hours', 1200, 2000, 1300, 'CLEAN', 1300);
do $$ begin
  perform pg_temp.ok((select granted from public.draw_grants
                       where user_id = '13700000-0000-0000-0000-000000000001' and kind = 'GIFT') = 11
                     and not exists (select 1 from public.draw_grants
                                      where user_id = '13700000-0000-0000-0000-000000000001' and kind = 'RUN'),
    '연결 뒤 1km 러닝은 선물 상급 뽑기 1(RUN 줄 없음, 0137)');
end $$;

-- 한 번만 옮기기 — 예전 BONUS · RUN 의 안 쓴 몫을 GIFT 로, Genesis 는 쓴 것으로
insert into public.draw_grants (user_id, kind, granted, used, genesis_granted, genesis_used) values
  ('13700000-0000-0000-0000-000000000002', 'BONUS', 10, 3, 1, 0),
  ('13700000-0000-0000-0000-000000000002', 'RUN', 4, 1, 0, 0),
  ('13700000-0000-0000-0000-000000000002', 'GIFT', 2, 1, 0, 0);
do $$ begin
  perform pg_temp.ok(economy.wallet_draws_gift_0137() is null, '표시가 있으면 다시 옮기지 않는다(0137)');
  perform pg_temp.ok((select granted from public.draw_grants
                       where user_id = '13700000-0000-0000-0000-000000000002' and kind = 'GIFT') = 2,
    '표시가 있는 동안은 선물 수 그대로(0137)');
end $$;
delete from public.economy_settings where key = 'wallet_draws_gift_0137';
do $$ begin
  perform pg_temp.ok(economy.wallet_draws_gift_0137() >= 1, '표시가 없으면 한 번 옮긴다(0137)');
  perform pg_temp.ok((select granted = 12 and used = 1 from public.draw_grants
                       where user_id = '13700000-0000-0000-0000-000000000002' and kind = 'GIFT')
                     and (select bool_and(used = granted) from public.draw_grants
                           where user_id = '13700000-0000-0000-0000-000000000002' and kind in ('BONUS', 'RUN'))
                     and (select genesis_used = genesis_granted from public.draw_grants
                           where user_id = '13700000-0000-0000-0000-000000000002' and kind = 'BONUS'),
    '안 쓴 BONUS 7 + RUN 3 → GIFT 에 10 더함 · 옮긴 줄은 다 쓴 것 · Genesis 는 쓴 것(0137)');
  perform pg_temp.ok(economy.wallet_draws_gift_0137() is null
                     and (select granted from public.draw_grants
                           where user_id = '13700000-0000-0000-0000-000000000002' and kind = 'GIFT') = 12,
    '두 번째는 옮기지 않는다(0137)');
  perform pg_temp.ok(not exists (select 1 from public.draw_grants where genesis_used < genesis_granted),
    '남은 Genesis 가 없다(0137)');
end $$;

-- 옮긴 선물은 지갑 없이 쓰고 · 에픽 확정은 없다
set role authenticated;
call pg_temp.login('13700000-0000-0000-0000-000000000002');
do $$
declare r record; v_id bigint; i int;
begin
  perform public.economy_bootstrap();
  select * into r from public.draw_status_v2();
  perform pg_temp.ok(not r.wallet_linked and r.reward_left = 11 and r.gift_left = 0 and r.run_left = 0 and r.genesis_left = 0,
    format('뽑기 현황: 선물 %s · 예전 줄 %s/%s · Genesis %s (0137)', r.reward_left, r.gift_left, r.run_left, r.genesis_left));
  for i in 1..11 loop
    v_id := public.premium_draw();
  end loop;
  perform pg_temp.ok((select count(*) from public.my_sneakers() where origin = 'BONUS_DRAW') = 11
                     and not exists (select 1 from public.my_sneakers()
                                      where origin = 'BONUS_DRAW' and (genesis_no is not null or rarity = 'COMMON')),
    '지갑 없이 선물 11회 — 모두 상급 표 · Genesis 번호 없음(0137)');
  select * into r from public.draw_status_v2();
  perform pg_temp.ok(r.reward_left = 0, '다 쓰면 선물 0(0137)');
end $$;
reset role;
select set_config('request.jwt.claims', '', false);
select set_config('request.jwt.claim.sub', '', false);

-- Apple 로 로그인(0138) — 구글 · Apple 은 문 · 가입 훅을 지나가고, 이메일은 예전처럼 막힌다. 끄면 Apple 도 막힌다
reset role;
insert into auth.users (id, email, raw_user_meta_data, raw_app_meta_data) values
  ('d1380000-0000-0000-0000-000000000001', 'apple138@privaterelay.appleid.com', '{"full_name": "애플 러너"}', '{"provider": "apple", "providers": ["apple"]}'),
  ('d1380000-0000-0000-0000-000000000002', 'noname138@privaterelay.appleid.com', '{}', '{"provider": "apple"}')
on conflict do nothing;
do $$ begin
  perform pg_temp.ok((select display_name from public.profiles where id = 'd1380000-0000-0000-0000-000000000001') = '애플 러너'
                     and (select display_name from public.profiles where id = 'd1380000-0000-0000-0000-000000000002') = '러너',
    'Apple 새 계정 이름은 Apple 이 준 이름, 없으면 러너 (0138)');
  perform pg_temp.ok(public.hook_before_user_created('{"user": {"email": "a@icloud.com", "app_metadata": {"provider": "apple"}}}') = '{}'::jsonb
                     and public.hook_before_user_created('{"user": {"email": "a@b.com", "app_metadata": {"provider": "google"}}}') = '{}'::jsonb
                     and public.hook_before_user_created('{"user": {"email": "x@b.com", "app_metadata": {"provider": "email"}}}') ? 'error',
    '가입 훅: 구글 · Apple 은 가입, 이메일은 막힘 (0138)');
end $$;
select set_config('request.path', '/rest/v1/rpc/my_economy', false);
select set_config('request.jwt.claim.sub', 'd1380000-0000-0000-0000-000000000001', false);
select set_config('request.jwt.claims', '{"role": "authenticated", "app_metadata": {"provider": "apple", "providers": ["apple"]}}', false);
do $$ begin
  if economy.access_mode() = 'OPEN' then perform public.access_gate(); end if;
  perform pg_temp.ok(true, 'Apple 로그인은 이메일 계정 줄에 걸리지 않는다 (0138)');
end $$;
select set_config('request.jwt.claims', '{"role": "authenticated", "app_metadata": {"provider": "apple"}}', false);
do $$ begin
  if economy.access_mode() = 'OPEN' then perform public.access_gate(); end if;
  perform pg_temp.ok(true, 'Apple 로그인(provider 한 값)도 지나간다 (0138)');
end $$;
select set_config('request.jwt.claims', '{"role": "authenticated", "app_metadata": {"provider": "email"}}', false);
call pg_temp.must_fail($q$ select public.access_gate() $q$, '이메일 계정은 그대로 막힌다 (0138)');
update public.economy_settings set value = '"OFF"' where key = 'apple_login';
select set_config('request.jwt.claims', '{"role": "authenticated", "app_metadata": {"provider": "apple", "providers": ["apple"]}}', false);
call pg_temp.must_fail($q$ select public.access_gate() $q$, 'Apple 끄기(apple_login OFF)면 Apple 계정도 막힌다 (0138)');
do $$ begin
  perform pg_temp.ok(public.hook_before_user_created('{"user": {"email": "a@icloud.com", "app_metadata": {"provider": "apple"}}}') ? 'error',
    'Apple 끄기면 가입 훅도 Apple 을 막는다 (0138)');
end $$;
update public.economy_settings set value = '"ON"' where key = 'apple_login';
select set_config('request.path', '', false);
select set_config('request.jwt.claims', '', false);
select set_config('request.jwt.claim.sub', '', false);

-- iOS 앱 서버 몫(0139) — 푸시 플랫폼 · 플랫폼별 최소 판 · 새 앱 판단
reset role;
set role authenticated;
call pg_temp.login('d1380000-0000-0000-0000-000000000001');
select public.push_register('ios-token-0139-aaaaaaaaaaaaaaaaaaaaaaaa', 'ko', 'ios');
select public.push_register('and-token-0139-aaaaaaaaaaaaaaaaaaaaaaaa', 'ko');
reset role;
do $$ begin
  perform pg_temp.ok((select platform from public.push_tokens where token = 'ios-token-0139-aaaaaaaaaaaaaaaaaaaaaaaa') = 'ios'
                     and (select platform from public.push_tokens where token = 'and-token-0139-aaaaaaaaaaaaaaaaaaaaaaaa') = 'android',
    '푸시 토큰: 세 인자 판은 ios, 예전 두 인자 판은 android (0139)');
end $$;
delete from public.push_tokens where token like '%-token-0139-%';
-- 강제 업데이트는 플랫폼마다 — 안드로이드 판을 올려도 iOS 는 막히지 않고, iOS 판을 올리면 iOS 만 막힌다
update public.economy_settings set value = '50' where key = 'app_min_version_code';
select set_config('request.path', '/rest/v1/rpc/my_economy', false);
select set_config('request.jwt.claim.sub', 'd1380000-0000-0000-0000-000000000001', false);
select set_config('request.jwt.claims', '{"role": "authenticated", "app_metadata": {"provider": "apple"}}', false);
select set_config('request.headers', '{"x-stepup-version": "3", "x-stepup-platform": "ios"}', false);
do $$ begin
  if economy.access_mode() = 'OPEN' then perform public.access_gate(); end if;
  perform pg_temp.ok(economy.request_platform() = 'ios' and economy.request_app_version() = 999,
    'iOS 앱은 안드로이드 최소 판에 막히지 않고 새 앱으로 본다 (0139)');
end $$;
update public.economy_settings set value = '5' where key = 'app_min_version_code_ios';
call pg_temp.must_fail($q$ select public.access_gate() $q$, 'iOS 최소 판보다 낮은 iOS 앱은 업데이트 (0139)');
select set_config('request.headers', '{"x-stepup-version": "40"}', false);
call pg_temp.must_fail($q$ select public.access_gate() $q$, '안드로이드는 예전 최소 판 그대로 (0139)');
update public.economy_settings set value = '0' where key in ('app_min_version_code', 'app_min_version_code_ios');
select set_config('request.headers', '', false);
select set_config('request.path', '', false);
select set_config('request.jwt.claims', '', false);
select set_config('request.jwt.claim.sub', '', false);

-- ── 강화 재료 목록은 신발이 많아도 빨리 · 아까운 재료 표시는 예전 그대로 (0150) ──────────────
\echo '── 강화 재료 목록 (0150) ──'
insert into auth.users (id, email) values ('f1500000-0000-0000-0000-000000000001', 'forge150@test') on conflict do nothing;
do $$
declare
  v_u uuid := 'f1500000-0000-0000-0000-000000000001';
  v_t bigint; v_top bigint; v_r jsonb; v_t0 timestamptz;
begin
  insert into public.market_sneakers (owner_id, faction, rarity, variant, level, durability, origin, efficiency_bps, comfort_bps)
  select v_u, 'NONE', (array['COMMON','RARE','EPIC'])[1 + g % 3], 0, 1 + g % 4, 100, 'PAID_DRAW', 300 + g % 400, 700
    from generate_series(1, 300) g;
  select min(id) into v_t from public.market_sneakers where owner_id = v_u;
  -- 효율이 가장 높은 신발 하나 — 그것만 태우면 적립 상한이 내려간다(TOP_EFFICIENCY)
  select max(id) into v_top from public.market_sneakers where owner_id = v_u;
  update public.market_sneakers set efficiency_bps = 9000 where id = v_top;
  perform set_config('request.jwt.claim.sub', v_u::text, false);
  v_t0 := clock_timestamp();
  v_r := public.forge_xp_materials(v_t);
  perform pg_temp.ok(jsonb_array_length(v_r -> 'items') = 299 and clock_timestamp() - v_t0 < interval '5 seconds',
    '강화 재료 목록: 신발 300켤레도 5초 안에 (0150)');
  perform pg_temp.ok(
    (select count(*) from jsonb_array_elements(v_r -> 'items') e where e -> 'precious' @> '["TOP_EFFICIENCY"]') = 1
    and (select (e ->> 'id')::bigint from jsonb_array_elements(v_r -> 'items') e where e -> 'precious' @> '["TOP_EFFICIENCY"]') = v_top,
    '강화 재료 목록: 효율이 가장 높은 한 켤레만 TOP_EFFICIENCY (0150)');
  -- 같은 효율이 둘이면 하나를 태워도 상한이 그대로 — 표시 없음(forge_account_after 와 같다)
  update public.market_sneakers set efficiency_bps = 9000 where id = v_top - 1;
  v_r := public.forge_xp_materials(v_t);
  perform pg_temp.ok(
    (select count(*) from jsonb_array_elements(v_r -> 'items') e where e -> 'precious' @> '["TOP_EFFICIENCY"]') = 0
    and (select count(*) from jsonb_array_elements(v_r -> 'items') e
          where e -> 'precious' @> '["TOP_EFFICIENCY"]'
             <> ((economy.forge_account_after(v_u, v_t, (select level from public.market_sneakers where id = v_t), array[(e ->> 'id')::bigint])).cap
                 < economy.earn_cap_factor(v_u))) = 0,
    '강화 재료 목록: 표시는 재료마다 forge_account_after 로 센 것과 같다 (0150)');
  perform set_config('request.jwt.claim.sub', '', false);
end $$;
delete from public.market_sneakers where owner_id = 'f1500000-0000-0000-0000-000000000001';

\echo ''
\echo '════════════════════════════════════════════════════════════════'
\echo ' 전부 통과했습니다.'
\echo '════════════════════════════════════════════════════════════════'
