-- 0146 긴급 퀘스트 (2026-12-14) — docs/urgent-quest-2026-12-14.md
--
-- 사용자 결정: 하루 한 번 한국 시각 19 ~ 22시 사이에 저절로 열린다 · 함께 뛰기 › 번개러닝 맨 위 · 모집 15 ~ 30분(무작위) ·
-- 참여한 사람은 마감 분 00초에 함께 출발 · 3km 를 1시간 안에(걸어도 된다) · 모두 번개러닝(각자 자리에서) ·
-- 에너지 · 신발 내구도 · SUP 를 쓰지도 주지도 않는다 · 러너 레벨 경험치(보상 걸음) 2배 · 완주하면 프리미엄 상자(아이템 + 경험치).
--
-- 서버가 하는 일
--   - 그날의 퀘스트(economy.urgent_quests)는 그날 처음 부를 때 만든다(cron 이 없다) — 여는 때 · 출발 시각은 그때 굴려 적고
--     여는 때가 오기 전에는 앱에 아무것도 보내지 않는다(미리 알 수 없게).
--   - 푸시(여는 알림 · 출발 알림)는 tick 이 보낸다 — 앱이 퀘스트를 물을 때마다 · 운영자 페이지 · urgent_quest_tick(키, GitHub Actions 5분마다).
--   - 퀘스트 러닝은 따로 올리지 않는다 — 평소 record_session 으로 오르고, 그 껍데기가 참여한 사람의 출발 무렵 러닝이면
--     쓴 에너지 · 닳은 내구도 · SUP 를 되돌리고(energy_pool 'QUEST') 완주를 본다. 기록 본문(record_session_v4)은 그대로다.
--   - 경험치 2배 = 그 러닝의 보상 걸음만큼 러너 걸음을 더 준다(economy.runner_bonus_steps — 하루 48,000 상한 밖).
--   - 프리미엄 상자는 아이템 QUEST_BOX(가방) — 열면 아이템 몇 개 + 러너 걸음(표는 운영자 페이지에서). 옛 앱은 모르는 아이템을 숨긴다.
--
-- 켜기: urgent_quest_rule — OFF(기본) · TEST(시험 계정 · 테스트 APK) · ON(새 앱 urgent_quest_min_version 이상).
-- 서버 검사 supabase/tests/urgent_quest_test.sql.

-- ════════════════════════════════════════════════════════════════════
--  1. 설정
-- ════════════════════════════════════════════════════════════════════
insert into public.economy_settings (key, value) values
  ('urgent_quest_rule', '"OFF"'),
  ('urgent_quest_open_from', '19'),        -- 여는 때: 한국 시각 [from, to) 시 안에서 무작위 분
  ('urgent_quest_open_to', '22'),
  ('urgent_quest_recruit_min', '15'),      -- 모집 시간(분) 무작위
  ('urgent_quest_recruit_max', '30'),
  ('urgent_quest_km', '3'),                -- 완주 거리
  ('urgent_quest_limit_min', '60'),        -- 그 거리를 이 시간 안에(평균 페이스로 본다)
  ('urgent_quest_late_min', '10'),         -- 출발 시각 뒤 이만큼 안에 시작한 러닝까지 퀘스트 러닝(뒤에서 알림을 보고 온 사람)
  ('urgent_quest_xp_mult', '2'),           -- 러너 경험치 배수
  ('urgent_quest_min_version', '34'),      -- ON 일 때 이 스토어 번호 이상의 앱만
  ('quest_box_item_rolls', '2'),           -- 프리미엄 상자 하나에 아이템 몇 번 굴리나
  ('quest_box_xp_min', '3000'),            -- 프리미엄 상자 하나의 러너 걸음(무작위)
  ('quest_box_xp_max', '8000')
on conflict (key) do nothing;

-- ════════════════════════════════════════════════════════════════════
--  2. 표
-- ════════════════════════════════════════════════════════════════════
create table if not exists economy.urgent_quests (
  id bigint generated always as identity primary key,
  day date not null,                       -- 한국 날짜
  auto boolean not null default true,      -- 저절로 만든 그날의 것(운영자가 '지금 열기'로 만든 것은 false)
  open_at timestamptz not null,
  start_at timestamptz not null,           -- 모집 마감 = 함께 출발(늘 00초)
  km numeric(5, 2) not null,
  limit_min int not null,
  late_min int not null,
  pushed_open_at timestamptz,
  pushed_start_at timestamptz,
  cancelled_at timestamptz,
  created_by text,
  created_at timestamptz not null default now(),
  check (start_at > open_at)
);
create unique index if not exists urgent_quests_auto_day on economy.urgent_quests (day) where auto;
create index if not exists urgent_quests_open on economy.urgent_quests (open_at desc);
revoke all on economy.urgent_quests from public, anon, authenticated;

create table if not exists economy.urgent_quest_members (
  quest_id bigint not null references economy.urgent_quests on delete cascade,
  user_id uuid not null references auth.users on delete cascade,
  joined_at timestamptz not null default now(),
  seen_at timestamptz,                     -- 달리는 중 마지막 소식
  km numeric(7, 3) not null default 0,     -- 달리는 중 앱이 알린 거리(순위 보기만)
  session_id bigint references public.walk_sessions on delete set null,
  run_started_at timestamptz,
  done_at timestamptz,                     -- 완주로 본 때(기록한 때)
  finish_at timestamptz,                   -- 완주 거리에 닿았을 무렵(평균 페이스로 셈 — 순위)
  box_given boolean not null default false,
  xp_steps int not null default 0,
  primary key (quest_id, user_id)
);
create index if not exists urgent_quest_members_user on economy.urgent_quest_members (user_id, quest_id desc);
revoke all on economy.urgent_quest_members from public, anon, authenticated;

-- 러너 레벨에 더하는 걸음 — 퀘스트 2배 몫 · 프리미엄 상자 몫(하루 48,000 상한 밖). 출처마다 한 번
create table if not exists economy.runner_bonus_steps (
  user_id uuid not null references auth.users on delete cascade,
  source text not null,
  steps int not null check (steps > 0),
  created_at timestamptz not null default now(),
  primary key (user_id, source)
);
revoke all on economy.runner_bonus_steps from public, anon, authenticated;

-- 프리미엄 상자에서 나오는 아이템 표(무게) — 운영자 페이지에서 바꾼다
create table if not exists economy.quest_box_table (
  kind text primary key references economy.item_kinds,
  weight int not null check (weight >= 0),
  qty int not null default 1 check (qty between 1 and 10)
);
revoke all on economy.quest_box_table from public, anon, authenticated;

create table if not exists economy.quest_box_opens (
  user_id uuid not null references auth.users on delete cascade,
  request_id uuid not null,
  opened_at timestamptz not null default now(),
  result jsonb not null,
  primary key (user_id, request_id)
);
revoke all on economy.quest_box_opens from public, anon, authenticated;

-- 아이템 종류: 프리미엄 상자(가방에 든다 — 여는 것은 quest_box_open, item_use 는 거절한다)
insert into economy.item_kinds (kind, grp, mode, value, sort, enabled)
values ('QUEST_BOX', 'BOX', 'NOW', null, 90, true)
on conflict (kind) do nothing;

insert into economy.quest_box_table (kind, weight, qty) values
  ('RUN_BOOSTER', 30, 1),
  ('ENERGY_DRINK', 25, 1),
  ('DURABILITY_RESET', 20, 1),
  ('REWARD_DOUBLE', 15, 1),
  ('ENERGY_RESET', 10, 1)
on conflict (kind) do nothing;

-- 퀘스트 러닝은 개인 에너지도 크루 체력도 쓰지 않는다 — 혼자 러닝 집계(챌린지 등 'PERSONAL')에서 빠진다
alter table public.walk_sessions drop constraint if exists walk_sessions_energy_pool_check;
alter table public.walk_sessions add constraint walk_sessions_energy_pool_check check (energy_pool in ('PERSONAL', 'CREW', 'QUEST'));

-- 알림: 긴급 퀘스트(기본 켬)
alter table public.notify_prefs add column if not exists urgent_quest boolean not null default true;

-- ════════════════════════════════════════════════════════════════════
--  3. 누구에게 보이나
-- ════════════════════════════════════════════════════════════════════
-- 시험하는 사람 = 시험 계정 · 테스트 APK(debug · qa)를 마지막으로 쓴 계정(앱이 판 이름 끝에 -test 를 붙여 알린다)
create or replace function economy.urgent_quest_tester(p_user uuid) returns boolean
language sql stable security definer set search_path = public, economy as $$
  select exists (select 1 from economy.test_accounts t where t.user_id = p_user)
      or exists (select 1 from public.app_clients c where c.user_id = p_user and c.version_name like '%-test')
$$;
revoke all on function economy.urgent_quest_tester(uuid) from public, anon, authenticated;

create or replace function economy.urgent_quest_rule() returns text
language sql stable security definer set search_path = public, economy as $$
  select coalesce(economy.setting('urgent_quest_rule') #>> '{}', 'OFF')
$$;
revoke all on function economy.urgent_quest_rule() from public, anon, authenticated;

-- 이 사람에게 퀘스트가 열리나 — 앱이 물을 때는 머리글의 판을, 푸시는 마지막으로 알린 판을 본다
create or replace function economy.urgent_quest_for(p_user uuid) returns boolean
language plpgsql stable security definer set search_path = public, economy as $$
declare
  v_rule text := economy.urgent_quest_rule();
  v_ver int;
begin
  if p_user is null or v_rule not in ('TEST', 'ON') then return false; end if;
  if economy.urgent_quest_tester(p_user) then return true; end if;
  if v_rule <> 'ON' then return false; end if;
  v_ver := coalesce(nullif(economy.request_app_version(), 0),
                    (select c.version_code from public.app_clients c where c.user_id = p_user), 0);
  return v_ver >= coalesce(economy.fx('urgent_quest_min_version', 34), 34);
end $$;
revoke all on function economy.urgent_quest_for(uuid) from public, anon, authenticated;

-- ════════════════════════════════════════════════════════════════════
--  4. 그날의 퀘스트 · 지금 퀘스트
-- ════════════════════════════════════════════════════════════════════
create or replace function economy.urgent_quest_make(p_open_at timestamptz, p_recruit_min int, p_auto boolean, p_by text)
returns economy.urgent_quests
language plpgsql security definer set search_path = public, economy as $$
declare
  q economy.urgent_quests;
  v_open timestamptz := date_trunc('minute', p_open_at);
begin
  insert into economy.urgent_quests (day, auto, open_at, start_at, km, limit_min, late_min, created_by)
  values (economy.game_day(v_open), p_auto, v_open,
          v_open + make_interval(mins => greatest(coalesce(p_recruit_min, 15), 1)),
          greatest(coalesce(economy.fx('urgent_quest_km', 3), 3), 0.1),
          greatest(coalesce(economy.fx('urgent_quest_limit_min', 60), 60), 5)::int,
          greatest(coalesce(economy.fx('urgent_quest_late_min', 10), 10), 0)::int,
          p_by)
  returning * into q;
  return q;
end $$;
revoke all on function economy.urgent_quest_make(timestamptz, int, boolean, text) from public, anon, authenticated;

-- 오늘(한국 날짜)의 저절로 여는 퀘스트 — 없으면 굴려 만든다
create or replace function economy.urgent_quest_today() returns economy.urgent_quests
language plpgsql security definer set search_path = public, economy as $$
declare
  q economy.urgent_quests;
  v_day date := economy.game_day(now());
  v_from int := least(greatest(coalesce(economy.fx('urgent_quest_open_from', 19), 19), 0), 23)::int;
  v_to int := least(greatest(coalesce(economy.fx('urgent_quest_open_to', 22), 22), 1), 24)::int;
  v_rmin int := greatest(coalesce(economy.fx('urgent_quest_recruit_min', 15), 15), 1)::int;
  v_rmax int := greatest(coalesce(economy.fx('urgent_quest_recruit_max', 30), 30), 1)::int;
  v_span int;
begin
  select * into q from economy.urgent_quests where day = v_day and auto;
  if found then return q; end if;
  perform pg_advisory_xact_lock(hashtext('urgent_quest_day:' || v_day));
  select * into q from economy.urgent_quests where day = v_day and auto;
  if found then return q; end if;
  if v_to <= v_from then v_to := v_from + 1; end if;
  if v_rmax < v_rmin then v_rmax := v_rmin; end if;
  v_span := (v_to - v_from) * 60;
  q := economy.urgent_quest_make(
         economy.game_day_start(v_day) + make_interval(hours => v_from, mins => floor(random() * v_span)::int),
         v_rmin + floor(random() * (v_rmax - v_rmin + 1))::int, true, null);
  return q;
end $$;
revoke all on function economy.urgent_quest_today() from public, anon, authenticated;

-- 지금 보이는 퀘스트 — 열린 뒤 ~ 마감(출발 + 제한 시간) 뒤 30분까지. 여럿이면 가장 늦게 연 것
create or replace function economy.urgent_quest_current() returns economy.urgent_quests
language plpgsql security definer set search_path = public, economy as $$
declare q economy.urgent_quests;
begin
  perform economy.urgent_quest_today();
  select * into q from economy.urgent_quests u
   where u.cancelled_at is null and u.open_at <= now()
     and now() < u.start_at + make_interval(mins => u.limit_min + 30)
   order by u.open_at desc, u.id desc limit 1;
  return q;
end $$;
revoke all on function economy.urgent_quest_current() from public, anon, authenticated;

-- ════════════════════════════════════════════════════════════════════
--  5. 푸시 — 여는 알림 · 출발 알림(한 번씩)
-- ════════════════════════════════════════════════════════════════════
create or replace function public.push_allowed(p_user uuid, p_kind text)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select coalesce((
    select n.push and case p_kind
      when 'PARTY_OPEN' then n.party_invite
      when 'CREW_FLASH' then n.event_news
      when 'REWARD_EVENT' then n.event_news
      when 'QUEST_OPEN' then n.urgent_quest
      when 'QUEST_START' then n.urgent_quest
      else true
    end
    from public.notify_prefs n where n.user_id = p_user
  ), true)
$$;

create or replace function economy.urgent_quest_tick() returns int
language plpgsql security definer set search_path = public, economy as $$
declare
  q economy.urgent_quests;
  v_user uuid;
  v_n int := 0;
  v_mins int;
begin
  if economy.urgent_quest_rule() not in ('TEST', 'ON') then return 0; end if;
  q := economy.urgent_quest_current();
  if q.id is null then return 0; end if;
  perform pg_advisory_xact_lock(hashtext('urgent_quest_push:' || q.id));
  select * into q from economy.urgent_quests where id = q.id;

  -- 여는 알림 — 모집 마감 1분 전까지만(늦게 깬 tick 이 이미 끝난 모집을 알리지 않게)
  if q.pushed_open_at is null and now() < q.start_at - interval '1 minute' then
    update economy.urgent_quests set pushed_open_at = now() where id = q.id;
    v_mins := greatest(ceil(extract(epoch from (q.start_at - now())) / 60), 1)::int;
    for v_user in select distinct t.user_id from public.push_tokens t loop
      if economy.urgent_quest_for(v_user) then
        perform public.push_enqueue(v_user, 'QUEST_OPEN',
                                    jsonb_build_object('km', trim_scale(q.km), 'min', v_mins), 'quest');
        v_n := v_n + 1;
      end if;
    end loop;
  end if;

  -- 출발 알림 — 참여한 사람 가운데 아직 달리는 소식이 없는 사람에게(늦게 와도 되는 창 안에서만)
  if q.pushed_start_at is null and now() >= q.start_at
     and now() < q.start_at + make_interval(mins => greatest(q.late_min, 1)) then
    update economy.urgent_quests set pushed_start_at = now() where id = q.id;
    for v_user in select m.user_id from economy.urgent_quest_members m
                   where m.quest_id = q.id and m.session_id is null
                     and (m.seen_at is null or m.seen_at < now() - interval '30 seconds') loop
      perform public.push_enqueue(v_user, 'QUEST_START', jsonb_build_object('km', trim_scale(q.km)), 'quest');
      v_n := v_n + 1;
    end loop;
  end if;
  return v_n;
end $$;
revoke all on function economy.urgent_quest_tick() from public, anon, authenticated;

-- 정해 둔 때에 깨우는 문(GitHub Actions — 매일 숫자와 같은 키 x-stats-key). 틀리면 42501
create or replace function public.urgent_quest_tick() returns int
language plpgsql security definer set search_path = public, economy as $$
declare
  v_key text;
  v_id bigint;
begin
  begin
    v_key := nullif(current_setting('request.headers', true), '')::jsonb ->> 'x-stats-key';
  exception when others then v_key := null;
  end;
  select k.id into v_id from economy.stats_keys k
   where k.revoked_at is null and k.key_hash = encode(sha256(convert_to(coalesce(v_key, ''), 'UTF8')), 'hex');
  if v_id is null then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  return economy.urgent_quest_tick();
end $$;
revoke all on function public.urgent_quest_tick() from public;
grant execute on function public.urgent_quest_tick() to anon, authenticated;

-- ════════════════════════════════════════════════════════════════════
--  6. 앱
-- ════════════════════════════════════════════════════════════════════
-- 퀘스트 한 장 — 상태 OPEN(모집) · RUNNING(출발 뒤 제한 시간 안) · ENDED(끝, 30분까지)
create or replace function economy.urgent_quest_card(q economy.urgent_quests, p_user uuid) returns jsonb
language plpgsql stable security definer set search_path = public, economy as $$
declare
  m economy.urgent_quest_members;
  v_joined int;
  v_running int;
  v_done int;
  v_rank int;
  v_runners int;
begin
  select * into m from economy.urgent_quest_members where quest_id = q.id and user_id = p_user;
  select count(*) into v_joined from economy.urgent_quest_members where quest_id = q.id;
  select count(*) filter (where x.done_at is null and (x.seen_at > now() - interval '60 seconds')),
         count(*) filter (where x.done_at is not null)
    into v_running, v_done
    from economy.urgent_quest_members x where x.quest_id = q.id;
  -- 순위: 완주한 사람은 닿은 때 순, 달리는 사람은 그 뒤에 거리 순. 나만 센다
  if m.user_id is not null then
    if m.done_at is not null then
      select 1 + count(*) into v_rank from economy.urgent_quest_members x
       where x.quest_id = q.id and x.done_at is not null and x.finish_at < m.finish_at;
    elsif m.km > 0 then
      select 1 + count(*) into v_rank from economy.urgent_quest_members x
       where x.quest_id = q.id and (x.done_at is not null or x.km > m.km);
    end if;
  end if;
  select count(*) into v_runners from economy.urgent_quest_members x
   where x.quest_id = q.id and (x.done_at is not null or x.km > 0 or x.session_id is not null);
  return jsonb_build_object(
    'id', q.id,
    'state', case when now() < q.start_at then 'OPEN'
                  when now() < q.start_at + make_interval(mins => q.limit_min) then 'RUNNING'
                  else 'ENDED' end,
    'open_at', q.open_at, 'start_at', q.start_at,
    'deadline', q.start_at + make_interval(mins => q.limit_min),
    'late_until', q.start_at + make_interval(mins => q.late_min),
    'km', q.km, 'limit_min', q.limit_min,
    'joined', v_joined, 'running', v_running, 'finished', v_done, 'runners', v_runners,
    'server_now', now(),
    'me', case when m.user_id is null then null else jsonb_build_object(
      'joined_at', m.joined_at, 'km', m.km, 'run_started_at', m.run_started_at,
      'recorded', m.session_id is not null, 'done', m.done_at is not null,
      'rank', v_rank, 'box', m.box_given, 'xp_steps', m.xp_steps) end
  );
end $$;
revoke all on function economy.urgent_quest_card(economy.urgent_quests, uuid) from public, anon, authenticated;

create or replace function public.urgent_quest_now() returns jsonb
language plpgsql security definer set search_path = public, economy as $$
declare
  v_user uuid := auth.uid();
  q economy.urgent_quests;
  v_notify boolean;
begin
  if v_user is null then
    raise exception '로그인이 필요합니다' using errcode = '28000';
  end if;
  if not economy.urgent_quest_for(v_user) then
    return jsonb_build_object('enabled', false);
  end if;
  perform economy.urgent_quest_tick();
  q := economy.urgent_quest_current();
  select n.urgent_quest into v_notify from public.notify_prefs n where n.user_id = v_user;
  return jsonb_build_object('enabled', true, 'notify', coalesce(v_notify, true), 'server_now', now(),
                            'quest', case when q.id is null then null else economy.urgent_quest_card(q, v_user) end);
end $$;
revoke all on function public.urgent_quest_now() from public, anon;
grant execute on function public.urgent_quest_now() to authenticated;

-- 참여 · 취소 — 모집 중에만
create or replace function public.urgent_quest_join(p_quest bigint, p_join boolean default true) returns jsonb
language plpgsql security definer set search_path = public, economy as $$
declare
  v_user uuid := auth.uid();
  q economy.urgent_quests;
begin
  if v_user is null then
    raise exception '로그인이 필요합니다' using errcode = '28000';
  end if;
  if not economy.urgent_quest_for(v_user) then
    raise exception '긴급 퀘스트가 없습니다' using errcode = '22023';
  end if;
  select * into q from economy.urgent_quests where id = p_quest and cancelled_at is null;
  if q.id is null or now() < q.open_at then
    raise exception '긴급 퀘스트가 없습니다' using errcode = '22023';
  end if;
  if now() >= q.start_at then
    raise exception '모집이 끝났습니다' using errcode = '23514';
  end if;
  if p_join then
    insert into economy.urgent_quest_members (quest_id, user_id) values (q.id, v_user)
    on conflict (quest_id, user_id) do nothing;
  else
    delete from economy.urgent_quest_members where quest_id = q.id and user_id = v_user;
  end if;
  return economy.urgent_quest_card(q, v_user);
end $$;
revoke all on function public.urgent_quest_join(bigint, boolean) from public, anon;
grant execute on function public.urgent_quest_join(bigint, boolean) to authenticated;

-- 달리는 중 — 거리를 알리고 순위를 받는다(보기만 — 완주는 러닝을 올릴 때 서버가 본다)
create or replace function public.urgent_quest_ping(p_quest bigint, p_km numeric) returns jsonb
language plpgsql security definer set search_path = public, economy as $$
declare
  v_user uuid := auth.uid();
  q economy.urgent_quests;
begin
  if v_user is null then
    raise exception '로그인이 필요합니다' using errcode = '28000';
  end if;
  select * into q from economy.urgent_quests where id = p_quest;
  if q.id is null then
    raise exception '긴급 퀘스트가 없습니다' using errcode = '22023';
  end if;
  update economy.urgent_quest_members
     set km = least(greatest(coalesce(p_km, 0), km), 100), seen_at = now()
   where quest_id = q.id and user_id = v_user and session_id is null
     and now() >= q.start_at - interval '1 minute'
     and now() < q.start_at + make_interval(mins => q.limit_min + 30);
  return economy.urgent_quest_card(q, v_user);
end $$;
revoke all on function public.urgent_quest_ping(bigint, numeric) from public, anon;
grant execute on function public.urgent_quest_ping(bigint, numeric) to authenticated;

-- 알림 켜기 · 끄기(탭 안 줄 · 설정 › 알림)
create or replace function public.urgent_quest_notify_set(p_on boolean) returns boolean
language plpgsql security definer set search_path = public, economy as $$
declare v_user uuid := auth.uid();
begin
  if v_user is null then
    raise exception '로그인이 필요합니다' using errcode = '28000';
  end if;
  insert into public.notify_prefs (user_id, urgent_quest) values (v_user, coalesce(p_on, true))
  on conflict (user_id) do update set urgent_quest = excluded.urgent_quest, updated_at = now();
  return coalesce(p_on, true);
end $$;
revoke all on function public.urgent_quest_notify_set(boolean) from public, anon;
grant execute on function public.urgent_quest_notify_set(boolean) to authenticated;

-- ════════════════════════════════════════════════════════════════════
--  7. 러너 걸음 — 더한 걸음(퀘스트 · 상자)은 하루 상한 밖
-- ════════════════════════════════════════════════════════════════════
create or replace function economy.runner_steps_of(p_user uuid)
returns bigint language sql stable security definer set search_path = public, economy as $$
  select coalesce((select sum(d.s) from (
    select least(sum(greatest(coalesce(s.reward_steps, s.backed_steps, 0), 0)), economy.max_daily_steps()) as s
      from public.walk_sessions s
     where s.user_id = p_user and s.verdict in ('CLEAN', 'FLAGGED')
       and not exists (select 1 from public.run_penalties x where x.user_id = s.user_id and x.run_started_at = s.started_at)
     group by economy.game_day(s.started_at)) d), 0)::bigint
  + coalesce((select sum(b.steps) from economy.runner_bonus_steps b where b.user_id = p_user), 0)::bigint
$$;

create or replace function economy.runner_bonus_add(p_user uuid, p_source text, p_steps int) returns boolean
language plpgsql security definer set search_path = public, economy as $$
begin
  if p_user is null or coalesce(p_steps, 0) <= 0 then return false; end if;
  insert into economy.runner_bonus_steps (user_id, source, steps) values (p_user, p_source, p_steps)
  on conflict (user_id, source) do nothing;
  if not found then return false; end if;
  perform economy.runner_refresh(p_user);
  return true;
end $$;
revoke all on function economy.runner_bonus_add(uuid, text, int) from public, anon, authenticated;

-- ════════════════════════════════════════════════════════════════════
--  8. 퀘스트 러닝 — record_session 껍데기(0131 본문 + 퀘스트)
-- ════════════════════════════════════════════════════════════════════
-- 이 사람 · 이 출발 시각이면 어느 퀘스트의 러닝인가(참여했고 · 아직 퀘스트 러닝이 없고 · 출발 2분 앞 ~ 늦게 와도 되는 창)
create or replace function economy.urgent_quest_run_of(p_user uuid, p_started_at timestamptz) returns bigint
language sql stable security definer set search_path = public, economy as $$
  select m.quest_id from economy.urgent_quest_members m join economy.urgent_quests q on q.id = m.quest_id
   where m.user_id = p_user and m.session_id is null and q.cancelled_at is null
     and p_started_at >= q.start_at - interval '2 minutes'
     and p_started_at < q.start_at + make_interval(mins => q.late_min)
   order by q.start_at desc limit 1
$$;
revoke all on function economy.urgent_quest_run_of(uuid, timestamptz) from public, anon, authenticated;

-- 기록한 러닝을 퀘스트 러닝으로 — 쓴 에너지 · 닳은 내구도 · SUP 를 되돌리고 완주면 상자 · 경험치 2배
create or replace function economy.urgent_quest_settle(p_quest bigint, p_session bigint, p_snap jsonb) returns void
language plpgsql security definer set search_path = public, economy as $$
declare
  w public.walk_sessions;
  q economy.urgent_quests;
  v_need numeric;
  v_reach_sec numeric;
  v_done boolean;
  v_xp int;
  v_before int;
  v_reason text;
  v_cut text;
begin
  select * into w from public.walk_sessions where id = p_session;
  select * into q from economy.urgent_quests where id = p_quest;
  if w.id is null or q.id is null then return; end if;

  -- 되돌리기 — SUP 원장 한 줄 · 개인 에너지 · 신발(러닝 전 값으로. 과속 신고로 깎인 러닝은 신고 몫만 남긴다)
  delete from public.sup_ledger where session_id = w.id;
  if coalesce(w.energy_used, 0) > 0 and w.energy_pool = 'PERSONAL' then
    update public.energy_days set used = greatest(used - w.energy_used, 0)
     where user_id = w.user_id and day = economy.game_day(w.started_at);
  end if;
  if w.sneaker_id is not null and p_snap ? w.sneaker_id::text
     and not exists (select 1 from public.run_penalties x where x.user_id = w.user_id and x.run_started_at = w.started_at) then
    v_before := (p_snap -> w.sneaker_id::text ->> 'dur')::int;
    update public.market_sneakers set dur_now = greatest(dur_now, least(v_before, dur_max)), updated_at = now()
     where id = w.sneaker_id and status <> 'BURNED';
  end if;
  -- 적립 · 에너지 상한에 관한 까닭은 이 러닝에 맞지 않는다
  v_reason := coalesce(w.verdict_reason, '');
  foreach v_cut in array array['에너지를 다 썼습니다', '하루 최대 SUP 에 걸렸습니다', '하루 적립 금액 상한에 걸렸습니다',
                               '경로 없는 러닝의 하루 상한에 걸렸습니다', '하루에 올릴 수 있는 적립 상한에 걸렸습니다',
                               '신발이 다 닳은 뒤의 걸음은 일부만 적립했습니다', '내구도가 다 닳아 적립이 없습니다',
                               '내구도가 다 닳은 뒤의 걸음은 적립하지 않습니다'] loop
    v_reason := replace(v_reason, v_cut, '');
  end loop;
  v_reason := btrim(regexp_replace(regexp_replace(v_reason, '( · )+', ' · ', 'g'), '^ · | · $', '', 'g'));
  update public.walk_sessions
     set points_awarded = 0, energy_used = 0, energy_pool = 'QUEST', together_base = 0, verdict_reason = v_reason
   where id = w.id;

  -- 완주 — 무효가 아니고 · 거리 ≥ km · 그 거리에 닿는 시간(평균 페이스) ≤ 제한 시간
  v_need := q.km * 1000;
  v_done := w.verdict <> 'VOID' and coalesce(w.distance_meters, 0) >= v_need;
  if v_done then
    v_reach_sec := w.duration_sec * v_need / greatest(w.distance_meters, 1);
    v_done := v_reach_sec <= q.limit_min * 60;
  end if;
  v_xp := case when w.verdict = 'VOID' then 0
               else floor(greatest(coalesce(w.reward_steps, 0), 0)
                          * greatest(coalesce(economy.fx('urgent_quest_xp_mult', 2), 2) - 1, 0))::int end;
  update economy.urgent_quest_members
     set session_id = w.id, run_started_at = w.started_at,
         km = greatest(km, round((coalesce(w.distance_meters, 0) / 1000.0)::numeric, 3)),
         done_at = case when v_done then now() end,
         finish_at = case when v_done then w.started_at + make_interval(secs => v_reach_sec) end,
         box_given = v_done, xp_steps = v_xp
   where quest_id = q.id and user_id = w.user_id;
  if v_done then
    perform economy.item_add(w.user_id, 'QUEST_BOX', 1);
  end if;
  if v_xp > 0 then
    perform economy.runner_bonus_add(w.user_id, 'QUEST:' || q.id, v_xp);
  end if;
end $$;
revoke all on function economy.urgent_quest_settle(bigint, bigint, jsonb) from public, anon, authenticated;

create or replace function public.record_session(
  p_started_at timestamptz,
  p_ended_at timestamptz,
  p_steps int,
  p_duration_sec int,
  p_track text default '',
  p_boost_bps int default 0,
  p_party_size int default 1,
  p_faction text default '',
  p_mock_location boolean default false,
  p_sneaker bigint default null
)
returns table (
  session_id bigint,
  verdict text,
  points_awarded numeric,
  balance numeric,
  verdict_reason text,
  reward_luck numeric
)
language plpgsql
security definer
set search_path = public, economy
as $$
declare
  r record;
  v_snap jsonb;
  v_reason text;
  v_points numeric;
  v5 boolean := economy.stat_v5_for(auth.uid());
  v_quest bigint;
begin
  -- 0146: 긴급 퀘스트 러닝(참여한 사람의 출발 무렵 러닝, 처음 올릴 때만) — 에너지 · 내구도 · SUP 를 되돌린다
  if auth.uid() is not null
     and not exists (select 1 from public.walk_sessions w where w.user_id = auth.uid() and w.started_at = p_started_at) then
    v_quest := economy.urgent_quest_run_of(auth.uid(), p_started_at);
  end if;
  -- 5판(전체 · 시험 계정): 달리기 전 신발 상태(남은 · 최대 내구도 · 손상) — 착화감의 상태 · 손상 · 출발 버프 · 경험치 걸음을 셈한다
  if (v5 or v_quest is not null) and auth.uid() is not null then
    select coalesce(jsonb_object_agg(m.id::text, jsonb_build_object('dur', m.dur_now, 'max', m.dur_max, 'dmg', m.damaged_at is not null)), '{}'::jsonb)
      into v_snap
      from public.market_sneakers m where m.owner_id = auth.uid();
  end if;
  select * into r from economy.record_session_v4(p_started_at, p_ended_at, p_steps, p_duration_sec, p_track, p_boost_bps,
                                                 p_party_size, p_faction, p_mock_location, p_sneaker);
  if v_quest is not null and r.session_id is not null then
    perform economy.urgent_quest_settle(v_quest, r.session_id, coalesce(v_snap, '{}'::jsonb));
    select w.verdict_reason into v_reason from public.walk_sessions w where w.id = r.session_id;
    return query select r.session_id, r.verdict, 0::numeric, economy.balance_of(auth.uid()), coalesce(v_reason, ''), r.reward_luck;
    return;
  end if;
  if v5 and r.session_id is not null then
    perform economy.v5_after_session(r.session_id, coalesce(v_snap, '{}'::jsonb));
    select w.points_awarded, w.verdict_reason into v_points, v_reason from public.walk_sessions w where w.id = r.session_id;
    return query select r.session_id, r.verdict, coalesce(v_points, r.points_awarded), economy.balance_of(auth.uid()),
                        coalesce(v_reason, r.verdict_reason), r.reward_luck;
    return;
  end if;
  return query select r.session_id, r.verdict, r.points_awarded, r.balance, r.verdict_reason, r.reward_luck;
end $$;
revoke all on function public.record_session(timestamptz, timestamptz, int, int, text, int, int, text, boolean, bigint) from public, anon;
grant execute on function public.record_session(timestamptz, timestamptz, int, int, text, int, int, text, boolean, bigint) to authenticated;

-- 이 폰이 기록한 퀘스트 러닝의 결과(완주 시트) — 출발 시각으로
create or replace function public.urgent_quest_result(p_started_at timestamptz) returns jsonb
language plpgsql stable security definer set search_path = public, economy as $$
declare
  v_user uuid := auth.uid();
  m economy.urgent_quest_members;
  q economy.urgent_quests;
  v_rank int;
  v_total int;
begin
  if v_user is null then
    raise exception '로그인이 필요합니다' using errcode = '28000';
  end if;
  select * into m from economy.urgent_quest_members x
   where x.user_id = v_user and x.run_started_at = p_started_at limit 1;
  if m.user_id is null then return jsonb_build_object('quest', false); end if;
  select * into q from economy.urgent_quests where id = m.quest_id;
  if m.done_at is not null then
    select 1 + count(*) into v_rank from economy.urgent_quest_members x
     where x.quest_id = q.id and x.done_at is not null and x.finish_at < m.finish_at;
  end if;
  select count(*) into v_total from economy.urgent_quest_members x where x.quest_id = q.id;
  return jsonb_build_object('quest', true, 'id', q.id, 'km', q.km, 'limit_min', q.limit_min,
                            'done', m.done_at is not null, 'rank', v_rank, 'total', v_total,
                            'box', m.box_given, 'xp_steps', m.xp_steps);
end $$;
revoke all on function public.urgent_quest_result(timestamptz) from public, anon;
grant execute on function public.urgent_quest_result(timestamptz) to authenticated;

-- ════════════════════════════════════════════════════════════════════
--  9. 프리미엄 상자 열기 — 아이템 몇 개 + 러너 걸음. 같은 요청 번호면 처음 결과
-- ════════════════════════════════════════════════════════════════════
create or replace function public.quest_box_open(p_request uuid) returns jsonb
language plpgsql security definer set search_path = public, economy as $$
declare
  v_user uuid := auth.uid();
  v_prev jsonb;
  v_left int;
  v_rolls int := least(greatest(coalesce(economy.fx('quest_box_item_rolls', 2), 2), 0), 10)::int;
  v_xmin int := greatest(coalesce(economy.fx('quest_box_xp_min', 3000), 3000), 0)::int;
  v_xmax int := greatest(coalesce(economy.fx('quest_box_xp_max', 8000), 8000), 0)::int;
  v_total int;
  v_pick int;
  v_row economy.quest_box_table;
  v_items jsonb := '[]'::jsonb;
  v_xp int;
  i int;
  v_result jsonb;
begin
  if v_user is null then
    raise exception '로그인이 필요합니다' using errcode = '28000';
  end if;
  if p_request is null then
    raise exception '요청 번호가 없습니다' using errcode = '22023';
  end if;
  perform pg_advisory_xact_lock(hashtext('ledger:' || v_user::text));
  select o.result into v_prev from economy.quest_box_opens o where o.user_id = v_user and o.request_id = p_request;
  if found then
    return v_prev || jsonb_build_object('replay', true);
  end if;
  update public.user_items set qty = qty - 1, updated_at = now()
   where user_id = v_user and kind = 'QUEST_BOX' and qty >= 1
  returning qty into v_left;
  if not found then
    raise exception '상자가 없습니다' using errcode = '23514';
  end if;

  select coalesce(sum(t.weight), 0) into v_total from economy.quest_box_table t
    join economy.item_kinds k on k.kind = t.kind where k.enabled and t.weight > 0;
  if v_total > 0 then
    for i in 1 .. v_rolls loop
      v_pick := floor(random() * v_total)::int;
      for v_row in select t.* from economy.quest_box_table t join economy.item_kinds k on k.kind = t.kind
                    where k.enabled and t.weight > 0 order by t.weight desc, t.kind loop
        if v_pick < v_row.weight then
          perform economy.item_add(v_user, v_row.kind, v_row.qty);
          v_items := v_items || jsonb_build_object('kind', v_row.kind, 'qty', v_row.qty);
          exit;
        end if;
        v_pick := v_pick - v_row.weight;
      end loop;
    end loop;
  end if;
  if v_xmax < v_xmin then v_xmax := v_xmin; end if;
  v_xp := v_xmin + floor(random() * (v_xmax - v_xmin + 1))::int;
  if v_xp > 0 then
    perform economy.runner_bonus_add(v_user, 'QBOX:' || p_request, v_xp);
  end if;

  v_result := jsonb_build_object('items', v_items, 'xp_steps', v_xp, 'left', v_left, 'replay', false);
  insert into economy.quest_box_opens (user_id, request_id, result) values (v_user, p_request, v_result);
  return v_result;
end $$;
revoke all on function public.quest_box_open(uuid) from public, anon;
grant execute on function public.quest_box_open(uuid) to authenticated;

-- ════════════════════════════════════════════════════════════════════
-- 10. 운영자 페이지 — 긴급 퀘스트 탭
-- ════════════════════════════════════════════════════════════════════
-- 오늘 · 지금 퀘스트 · 설정 · 상자 표
create or replace function public.ops_urgent_quest(p_token text) returns jsonb
language plpgsql security definer set search_path = public, economy as $$
declare
  v_session economy.ops_sessions := economy.ops_session_of(p_token);
  q economy.urgent_quests;
  v_today economy.urgent_quests;
begin
  v_today := economy.urgent_quest_today();
  q := economy.urgent_quest_current();
  return jsonb_build_object(
    'ok', true,
    'now', now(),
    'rule', economy.urgent_quest_rule(),
    'today', jsonb_build_object('id', v_today.id, 'open_at', v_today.open_at, 'start_at', v_today.start_at,
                                'cancelled', v_today.cancelled_at is not null),
    'current', case when q.id is null then null else
      economy.urgent_quest_card(q, null) || jsonb_build_object('auto', q.auto, 'created_by', q.created_by,
                                                               'pushed_open_at', q.pushed_open_at, 'pushed_start_at', q.pushed_start_at) end,
    'settings', (select jsonb_object_agg(s.key, s.value) from public.economy_settings s
                  where s.key like 'urgent_quest_%' or s.key like 'quest_box_%'),
    'box', coalesce((select jsonb_agg(jsonb_build_object('kind', t.kind, 'weight', t.weight, 'qty', t.qty) order by t.weight desc, t.kind)
                       from economy.quest_box_table t), '[]'::jsonb),
    'kinds', coalesce((select jsonb_agg(k.kind order by k.sort, k.kind) from economy.item_kinds k
                        where k.enabled and k.kind <> 'QUEST_BOX'), '[]'::jsonb),
    'history', coalesce((select jsonb_agg(h order by (h ->> 'open_at') desc) from (
        select jsonb_build_object('id', u.id, 'open_at', u.open_at, 'start_at', u.start_at, 'auto', u.auto,
                                  'cancelled', u.cancelled_at is not null,
                                  'joined', (select count(*) from economy.urgent_quest_members m where m.quest_id = u.id),
                                  'finished', (select count(*) from economy.urgent_quest_members m where m.quest_id = u.id and m.done_at is not null)) h
          from economy.urgent_quests u where u.open_at <= now() order by u.open_at desc limit 14) x), '[]'::jsonb)
  );
end $$;
revoke all on function public.ops_urgent_quest(text) from public;
grant execute on function public.ops_urgent_quest(text) to anon, authenticated;

-- 지금 열기(시험 · 행사) — 지금 열고 p_recruit_min 분 뒤 출발. 열린 퀘스트가 있으면 거절
create or replace function public.ops_urgent_quest_fire(p_token text, p_recruit_min int, p_confirm text default null) returns jsonb
language plpgsql security definer set search_path = public, economy as $$
declare
  v_session economy.ops_sessions := economy.ops_session_of(p_token);
  v_refuse jsonb;
  q economy.urgent_quests;
  v_n int;
begin
  v_refuse := economy.ops_confirm(v_session, p_confirm, 'urgent_quest_fire', true);
  if v_refuse is not null then return v_refuse; end if;
  if coalesce(p_recruit_min, 0) not between 1 and 60 then
    return jsonb_build_object('ok', false, 'code', 'bad_value', 'message', '모집 시간은 1 ~ 60분');
  end if;
  if economy.urgent_quest_rule() not in ('TEST', 'ON') then
    return jsonb_build_object('ok', false, 'code', 'off', 'message', '긴급 퀘스트가 꺼져 있습니다(TEST 나 ON 으로)');
  end if;
  perform pg_advisory_xact_lock(hashtext('urgent_quest_fire'));
  if exists (select 1 from economy.urgent_quests u where u.cancelled_at is null and u.open_at <= now()
               and now() < u.start_at + make_interval(mins => u.limit_min)) then
    return jsonb_build_object('ok', false, 'code', 'busy', 'message', '지금 진행 중인 긴급 퀘스트가 있습니다');
  end if;
  -- 다음 분 00초에 열고(분에 맞춘다) 그 뒤 p_recruit_min 분에 출발
  q := economy.urgent_quest_make(date_trunc('minute', now()), p_recruit_min, false, economy.ops_actor(p_token));
  if q.open_at < now() - interval '1 minute' then
    update economy.urgent_quests set open_at = date_trunc('minute', now()) where id = q.id returning * into q;
  end if;
  v_n := economy.urgent_quest_tick();
  insert into public.admin_audit (actor, action, target, detail)
  values (null, 'urgent_quest_fire', q.id::text,
          jsonb_build_object('by', economy.ops_actor(p_token), 'recruit_min', p_recruit_min, 'pushed', v_n));
  return jsonb_build_object('ok', true, 'id', q.id, 'open_at', q.open_at, 'start_at', q.start_at, 'pushed', v_n);
end $$;
revoke all on function public.ops_urgent_quest_fire(text, int, text) from public;
grant execute on function public.ops_urgent_quest_fire(text, int, text) to anon, authenticated;

-- 열린 · 오늘 열릴 퀘스트 거두기
create or replace function public.ops_urgent_quest_cancel(p_token text, p_quest bigint, p_confirm text default null) returns jsonb
language plpgsql security definer set search_path = public, economy as $$
declare
  v_session economy.ops_sessions := economy.ops_session_of(p_token);
  v_refuse jsonb;
begin
  v_refuse := economy.ops_confirm(v_session, p_confirm, 'urgent_quest_cancel', true);
  if v_refuse is not null then return v_refuse; end if;
  update economy.urgent_quests set cancelled_at = now() where id = p_quest and cancelled_at is null;
  if not found then
    return jsonb_build_object('ok', false, 'code', 'not_found', 'message', '거둘 퀘스트가 없습니다');
  end if;
  insert into public.admin_audit (actor, action, target, detail)
  values (null, 'urgent_quest_cancel', p_quest::text, jsonb_build_object('by', economy.ops_actor(p_token)));
  return jsonb_build_object('ok', true);
end $$;
revoke all on function public.ops_urgent_quest_cancel(text, bigint, text) from public;
grant execute on function public.ops_urgent_quest_cancel(text, bigint, text) to anon, authenticated;

-- 설정 하나(긴급 퀘스트 · 프리미엄 상자 것만)
create or replace function public.ops_urgent_quest_set(p_token text, p_setting text, p_value jsonb, p_confirm text default null) returns jsonb
language plpgsql security definer set search_path = public, economy as $$
declare
  v_session economy.ops_sessions := economy.ops_session_of(p_token);
  v_refuse jsonb;
  v_num numeric;
  v_lo numeric;
  v_hi numeric;
begin
  v_refuse := economy.ops_confirm(v_session, p_confirm, 'urgent_quest_set:' || coalesce(p_setting, ''), true);
  if v_refuse is not null then return v_refuse; end if;
  if p_setting = 'urgent_quest_rule' then
    if coalesce(p_value #>> '{}', '') not in ('OFF', 'TEST', 'ON') then
      return jsonb_build_object('ok', false, 'code', 'bad_value', 'message', 'OFF · TEST · ON 가운데 하나');
    end if;
  else
    select lo, hi into v_lo, v_hi from (values
      ('urgent_quest_open_from', 0, 23), ('urgent_quest_open_to', 1, 24),
      ('urgent_quest_recruit_min', 1, 60), ('urgent_quest_recruit_max', 1, 60),
      ('urgent_quest_km', 0.5, 21), ('urgent_quest_limit_min', 10, 240), ('urgent_quest_late_min', 0, 30),
      ('urgent_quest_xp_mult', 1, 5), ('urgent_quest_min_version', 1, 999),
      ('quest_box_item_rolls', 0, 5), ('quest_box_xp_min', 0, 50000), ('quest_box_xp_max', 0, 50000)) v(k, lo, hi)
     where v.k = p_setting;
    if v_lo is null then
      return jsonb_build_object('ok', false, 'code', 'bad_key', 'message', '바꿀 수 없는 설정입니다');
    end if;
    begin
      v_num := (p_value #>> '{}')::numeric;
    exception when others then v_num := null;
    end;
    if v_num is null or v_num < v_lo or v_num > v_hi then
      return jsonb_build_object('ok', false, 'code', 'bad_value', 'message', format('%s ~ %s', v_lo, v_hi));
    end if;
    p_value := to_jsonb(v_num);
  end if;
  insert into public.economy_settings (key, value) values (p_setting, p_value)
  on conflict (key) do update set value = excluded.value, updated_at = now();
  insert into public.admin_audit (actor, action, target, detail)
  values (null, 'urgent_quest_set', p_setting, jsonb_build_object('by', economy.ops_actor(p_token), 'value', p_value));
  return jsonb_build_object('ok', true, 'key', p_setting, 'value', p_value);
end $$;
revoke all on function public.ops_urgent_quest_set(text, text, jsonb, text) from public;
grant execute on function public.ops_urgent_quest_set(text, text, jsonb, text) to anon, authenticated;

-- 프리미엄 상자 표 통째로 — [{kind, weight, qty}]
create or replace function public.ops_quest_box_set(p_token text, p_rows jsonb, p_confirm text default null) returns jsonb
language plpgsql security definer set search_path = public, economy as $$
declare
  v_session economy.ops_sessions := economy.ops_session_of(p_token);
  v_refuse jsonb;
  v_row jsonb;
begin
  v_refuse := economy.ops_confirm(v_session, p_confirm, 'quest_box_set', true);
  if v_refuse is not null then return v_refuse; end if;
  if jsonb_typeof(p_rows) <> 'array' or jsonb_array_length(p_rows) = 0 then
    return jsonb_build_object('ok', false, 'code', 'bad_value', 'message', '한 줄 이상');
  end if;
  for v_row in select * from jsonb_array_elements(p_rows) loop
    if not exists (select 1 from economy.item_kinds k where k.kind = v_row ->> 'kind' and k.kind <> 'QUEST_BOX')
       or coalesce((v_row ->> 'weight')::int, -1) not between 0 and 10000
       or coalesce((v_row ->> 'qty')::int, 0) not between 1 and 10 then
      return jsonb_build_object('ok', false, 'code', 'bad_value', 'message', '아이템 · 무게(0 ~ 10000) · 개수(1 ~ 10)를 보세요');
    end if;
  end loop;
  delete from economy.quest_box_table;
  insert into economy.quest_box_table (kind, weight, qty)
  select r ->> 'kind', (r ->> 'weight')::int, (r ->> 'qty')::int from jsonb_array_elements(p_rows) r
  on conflict (kind) do update set weight = excluded.weight, qty = excluded.qty;
  insert into public.admin_audit (actor, action, target, detail)
  values (null, 'quest_box_set', 'quest_box_table', jsonb_build_object('by', economy.ops_actor(p_token), 'rows', p_rows));
  return jsonb_build_object('ok', true);
end $$;
revoke all on function public.ops_quest_box_set(text, jsonb, text) from public;
grant execute on function public.ops_quest_box_set(text, jsonb, text) to anon, authenticated;
