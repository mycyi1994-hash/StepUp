-- 0132 — 함께 뛰기 리디자인: 대기실에서 각자 거리 · 준비 마감 · 저절로 출발 · 번개 바로 열기 (2026-12-01)
--
-- 사용자와 정한 것(docs/redesign/together-2026-12-01/README.md):
--   번개러닝은 늘 랜선 — "번개러닝 열기"는 입력 없이 방만 만든다(flash_open_quick — 제목은 앱이 고른 기본 제목).
--   대기실에서 각자 달릴 거리를 고른다(3 · 5 · 7 · 10km — party_goal_set, party_state 의 goal_km).
--   들어온 뒤 3분 안에 준비 완료를 누르지 않으면 방에서 빠진다(ready_by · 다시 물으면 ready_timeout).
--   출발 예정 시각이 되면 서버가 출발시킨다 — 진행자가 누르지 않는다(auto_start).
--   크루 랜선 방도 같다(번개와 같은 대기실). 만나서 방(TOGETHER)은 예전 그대로 진행자가 출발을 누른다.
--   대기실에서 남의 자리는 보내지도 받지도 않는다(사용자 결정 — 오는 사람 위치는 보이지 않는다).
--
-- 같은 날 점검(함께 뛰기 탭 — 배포 전이라 이 파일 안에서 고쳤다):
--   저절로 출발하는 방은 새 길로 연 방만(parties.auto_start — flash_open_quick · party_create_v2(p_auto)). 예전 앱(스토어 1.17.1)이 연
--   랜선 번개 · 랜선 크루 방은 예전 그대로 진행자가 출발을 누르고 마감이 없다.
--   준비 마감 · 저절로 출발은 새 앱(머리글 x-stepup-version 이 room_auto_min_version 이상)이 물을 때만 보고, 마감은 새 앱으로
--   들어온 사람에게만 — 예전 앱은 마감을 몰라 "진행자가 내보냈어요"를 봤다.
--   마감은 들어온 때가 아니라 준비 시계(ready_clock)로 잰다 — 들어올 때 · 다시 들어올 때 · 준비를 풀 때 · 진행자가 코스를 바꿔
--   준비가 풀렸을 때 다시 잰다(준비 취소 · 코스 바꾸기 한 번에 바로 빠지던 것).
--   이 물음으로 방금 빠졌거나 나를 빼고 출발했으면 예외 대신 표시(gone)를 돌려준다 — 예외면 뺌 · 출발까지 되돌려져
--   혼자 남은 사람은 물을 때마다 빠졌다 되돌아갔다.
--   크루 랜선 방에 준비한 크루원이 한 명뿐이면 출발 시각을 미루지 않고 need_two 로 알린다(예전엔 1분씩 끝없이 미뤘다).
--   만나서 방은 모이는 때(출발 30분 전) 전에는 다른 방에 들어가도 빠지지 않고, 진행자가 안 보고 있어도 넘기지 않는다.
--   크루 방을 열 때 "오늘 이미 함"은 출발 날로 본다(며칠 뒤 만나서 방은 열린다).
--   이미 출발한 바로 연 번개에는 새 대기실을 열지 않는다(room_started).
--   대기실에서 보낸 위치는 적지 않는다(party_ping) — 달리는 중 위치만 남고, 출발 뒤에 보낸 것만 보인다.
--
-- 끄기: update public.economy_settings set value = '0' where key = 'auto_room_on';  (예전처럼 진행자가 출발 · 마감 없음)

insert into public.economy_settings (key, value) values
  ('auto_room_on', '1'),
  ('room_ready_sec', '180'),
  ('flash_quick_lead_min', '10'),
  ('flash_quick_capacity', '10'),
  -- 준비 마감 · 저절로 출발을 아는 앱의 스토어 번호(versionCode % 1000) — 이보다 낮은 앱으로 들어온 사람은 마감으로 빼지 않는다
  ('room_auto_min_version', '31'),
  -- 만나서 방이 "모이는 때"에 들어서는 출발 전 분(앱 SITE_LOBBY_MS 와 같다)
  ('room_gather_min', '30')
on conflict (key) do nothing;

alter table public.party_members add column if not exists goal_km smallint;
do $$ begin
  alter table public.party_members add constraint party_members_goal_km_check check (goal_km is null or goal_km in (3, 5, 7, 10));
exception when duplicate_object then null; end $$;
-- 준비 마감을 재기 시작한 때 · 들어올 때 보낸 앱 판(스토어 번호, 모르면 0)
alter table public.party_members add column if not exists ready_clock timestamptz not null default now();
alter table public.party_members add column if not exists app_version int not null default 0;
-- 새 길(번개 바로 열기 · 새 앱의 랜선 크루 방)로 연 방 — 출발 시각에 저절로 출발하고 준비 마감이 있다
alter table public.parties add column if not exists auto_start boolean not null default false;

-- 준비 마감으로 빠진 사람 — 다시 물으면 까닭을 알린다(다시 들어오면 지운다)
create table if not exists economy.party_ready_drops (
  party_id bigint not null references public.parties on delete cascade,
  user_id uuid not null references auth.users on delete cascade,
  dropped_at timestamptz not null default now(),
  primary key (party_id, user_id)
);
alter table economy.party_ready_drops enable row level security;
revoke all on economy.party_ready_drops from public, anon, authenticated;

-- 이 요청을 보낸 앱의 스토어 번호(머리글 x-stepup-version — access_gate 와 같은 읽기). 없거나 못 읽으면 0(예전 앱)
create or replace function economy.request_app_version() returns int
language plpgsql stable set search_path = public, economy as $$
begin
  return coalesce(nullif(left(regexp_replace(coalesce(nullif(current_setting('request.headers', true), '')::json ->> 'x-stepup-version', ''),
                                             '[^0-9]', '', 'g'), 9), '')::bigint % 1000, 0)::int;
exception when others then
  return 0;
end $$;
revoke all on function economy.request_app_version() from public, anon, authenticated;

create or replace function economy.room_auto_min_version() returns int
language sql stable security definer set search_path = public, economy as $$
  select economy.fx('room_auto_min_version', 31)::int
$$;
revoke all on function economy.room_auto_min_version() from public, anon, authenticated;

-- 저절로 출발하는 방인가 — 새 길로 연 랜선(REMOTE) 방
create or replace function economy.party_auto(p public.parties) returns boolean
language sql stable security definer set search_path = public, economy as $$
  select economy.fx('auto_room_on', 1) > 0
     and coalesce(p.auto_start, false)
     and coalesce(p.run_mode, 'TOGETHER') = 'REMOTE'
$$;
revoke all on function economy.party_auto(public.parties) from public, anon, authenticated;

create or replace function economy.party_ready_sec() returns int
language sql stable security definer set search_path = public, economy as $$
  select greatest(economy.fx('room_ready_sec', 180), 30)::int
$$;
revoke all on function economy.party_ready_sec() from public, anon, authenticated;

-- 아직 모이는 때가 아닌 만나서 방 — 출발까지 room_gather_min 분 넘게 남았다. 다른 방에 들어가도 빠지지 않고(참가 중 목록에 남는다),
-- 진행자가 대기실을 안 보고 있어도 넘기지 않는다(며칠 전 방을 진행자가 늘 보고 있지는 않다)
create or replace function economy.party_far(p public.parties) returns boolean
language sql stable security definer set search_path = public, economy as $$
  select p.status = 'LOBBY'
     and coalesce(p.run_mode, 'TOGETHER') = 'TOGETHER'
     and p.plan_at is not null
     and p.plan_at > now() + make_interval(mins => greatest(economy.fx('room_gather_min', 30), 0)::int)
$$;
revoke all on function economy.party_far(public.parties) from public, anon, authenticated;

-- 준비 마감 · 저절로 출발. 새 앱의 party_state 가 물을 때마다 부른다(누구의 물음이든 같은 결과)
create or replace function economy.party_auto_tick(p_party bigint) returns void
language plpgsql security definer set search_path = public, economy as $$
declare
  v_p public.parties;
  v_starter uuid;
  v_sub text;
  v_claims text;
begin
  select * into v_p from public.parties where id = p_party;
  if not found or v_p.status <> 'LOBBY' or not economy.party_auto(v_p) then
    return;
  end if;
  -- 같은 방을 여럿이 동시에 물어도 한 번만
  if not pg_try_advisory_xact_lock(hashtext('party_auto:' || p_party::text)) then
    return;
  end if;
  select * into v_p from public.parties where id = p_party for update;
  if v_p.status <> 'LOBBY' then
    return;
  end if;

  -- 준비 시계가 마감을 넘도록 준비 완료를 누르지 않은 사람은 뺀다 — 마감을 아는 앱으로 들어온 사람만
  with gone as (
    delete from public.party_members m
     where m.party_id = p_party and not m.ready
       and m.app_version >= economy.room_auto_min_version()
       and m.ready_clock < now() - make_interval(secs => economy.party_ready_sec())
    returning m.user_id)
  insert into economy.party_ready_drops (party_id, user_id)
  select p_party, g.user_id from gone g
  on conflict (party_id, user_id) do update set dropped_at = now();

  if not exists (select 1 from public.party_members m where m.party_id = p_party) then
    update public.parties set status = 'FINISHED' where id = p_party;
    return;
  end if;

  if v_p.plan_at is null or v_p.plan_at > now() then
    return;
  end if;

  -- 출발 시각 — 대기실을 보고 있는 준비한 사람 가운데 진행자(없으면 먼저 온 사람)의 이름으로 출발한다
  select m.user_id into v_starter
    from public.party_members m
   where m.party_id = p_party and m.ready and m.last_seen >= now() - interval '15 seconds'
   order by (m.user_id = v_p.host_id) desc, m.joined_at
   limit 1;
  if v_starter is null then
    return;
  end if;
  update public.parties set host_id = v_starter where id = p_party;

  v_sub := current_setting('request.jwt.claim.sub', true);
  v_claims := current_setting('request.jwt.claims', true);
  perform set_config('request.jwt.claim.sub', v_starter::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', v_starter, 'role', 'authenticated')::text, true);
  begin
    perform public.party_start(p_party);
  exception when others then
    -- 크루 러닝은 준비한 크루원 둘이 있어야 출발한다 — 모자라면 출발 시각을 미루지 않고 다음 물음에 다시 본다
    -- (party_state 의 need_two 가 알린다. 예전엔 1분씩 끝없이 미뤄 남은 시간이 01:00 으로 되돌아가기만 했다)
    null;
  end;
  perform set_config('request.jwt.claim.sub', coalesce(v_sub, ''), true);
  perform set_config('request.jwt.claims', coalesce(v_claims, ''), true);
end $$;
revoke all on function economy.party_auto_tick(bigint) from public, anon, authenticated;

-- 대기실에서 내가 달릴 거리
create or replace function public.party_goal_set(p_party bigint, p_km int) returns void
language plpgsql security definer set search_path = public, economy as $$
begin
  perform public.party_assert_member(p_party);
  if p_km is null or p_km not in (3, 5, 7, 10) then
    raise exception 'goal_invalid' using errcode = '22023', detail = '거리는 3, 5, 7, 10km 가운데 하나예요';
  end if;
  update public.party_members m
     set goal_km = p_km, last_seen = now()
    from public.parties p
   where m.party_id = p_party and m.user_id = auth.uid() and p.id = m.party_id and p.status = 'LOBBY';
end $$;
revoke all on function public.party_goal_set(bigint, int) from public, anon;
grant execute on function public.party_goal_set(bigint, int) to authenticated;

-- 번개러닝 바로 열기 — 랜선 번개 글(앱이 고른 기본 제목 · 정원) + 대기실. 같은 요청 번호면 같은 방.
-- 제목은 앱이 그 언어의 기본 제목에서 골라 보낸다(서버가 한국어로 짓지 않는다). 없으면 예전처럼 "○○님의 번개러닝"
drop function if exists public.flash_open_quick(uuid);
create or replace function public.flash_open_quick(p_request uuid, p_title text default null) returns json
language plpgsql security definer set search_path = public, economy as $$
declare
  v_user uuid := auth.uid();
  v_post bigint;
  v_party bigint;
  v_title text := left(nullif(btrim(regexp_replace(coalesce(p_title, ''), '\s+', ' ', 'g')), ''), 60);
begin
  if v_user is null then
    raise exception '로그인이 필요합니다' using errcode = '28000';
  end if;
  if p_request is null then
    raise exception 'request_required' using errcode = '22023';
  end if;
  if v_title is null then
    select coalesce(nullif(btrim(pr.display_name), ''), '러너') || '님의 번개러닝' into v_title
      from public.profiles pr where pr.id = v_user;
  end if;
  v_post := public.post_create('FLASH', null, coalesce(v_title, '번개러닝'), '', '', 0,
                               now() + make_interval(mins => greatest(economy.fx('flash_quick_lead_min', 10), 3)::int),
                               greatest(economy.fx('flash_quick_capacity', 10), 2)::int, null, null, p_request, 'REMOTE');
  v_party := public.party_open(null, v_post);
  -- 바로 연 번개의 대기실 — 출발 시각에 저절로 출발 · 준비 마감(같은 글로 뒤에 여는 방도 이어받는다 — party_open)
  update public.parties set auto_start = true where id = v_party and not auto_start;
  return json_build_object('post_id', v_post, 'party_id', v_party);
end $$;
revoke all on function public.flash_open_quick(uuid, text) from public, anon;
grant execute on function public.flash_open_quick(uuid, text) to authenticated;

-- 들어온 사람 — 이 요청을 보낸 앱의 판을 적고 준비 시계를 잰다
create or replace function economy.party_member_join() returns trigger
language plpgsql security definer set search_path = public, economy as $$
begin
  new.app_version := economy.request_app_version();
  new.ready_clock := now();
  return new;
end $$;
revoke all on function economy.party_member_join() from public, anon, authenticated;
drop trigger if exists party_members_join on public.party_members;
create trigger party_members_join before insert on public.party_members
  for each row execute function economy.party_member_join();

-- 다시 들어온 사람의 "빠졌다" 기록은 지운다
create or replace function economy.party_member_back() returns trigger
language plpgsql security definer set search_path = public, economy as $$
begin
  delete from economy.party_ready_drops d where d.party_id = new.party_id and d.user_id = new.user_id;
  return new;
end $$;
revoke all on function economy.party_member_back() from public, anon, authenticated;
drop trigger if exists party_members_back on public.party_members;
create trigger party_members_back after insert on public.party_members
  for each row execute function economy.party_member_back();

-- 준비 — 0071 그대로 + 준비를 풀면 준비 마감을 다시 잰다(풀자마자 3분 지난 것으로 빠지던 것)
CREATE OR REPLACE FUNCTION public.party_ready(p_party bigint, p_ready boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'economy'
AS $function$
begin
  perform public.party_assert_member(p_party);
  if not exists (select 1 from public.parties where id = p_party and status = 'LOBBY') then
    raise exception '이미 출발한 파티입니다' using errcode = '23514';
  end if;
  if p_ready and exists (select 1 from public.parties where id = p_party and crew_id is not null)
     and exists (select 1 from economy.crew_runs c
                  where c.user_id = auth.uid() and c.day = economy.game_day(now())) then
    raise exception 'crew_run_done_today' using errcode = '23514', detail = '오늘 크루 러닝을 이미 했습니다';
  end if;
  update public.party_members
     set ready = p_ready, last_seen = now(),
         ready_clock = case when ready and not p_ready then now() else ready_clock end
   where party_id = p_party and user_id = auth.uid();
end;
$function$;

-- 진행자 코스 바꾸기 — 0073 그대로 + 준비가 풀린 사람은 준비 마감을 다시 잰다
CREATE OR REPLACE FUNCTION public.party_set_course(p_party bigint, p_course_name text, p_course_km numeric, p_course_track text)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'economy'
AS $function$
declare
  v_course boolean := economy.party_course_given(p_course_name, p_course_km, p_course_track);
  v_name text := case when v_course then btrim(p_course_name) end;
  v_km numeric := case when v_course then round(p_course_km, 3) end;
  v_track text := case when v_course then p_course_track end;
  v_p public.parties;
  v_rev int;
begin
  -- 방 줄을 잠근다(party_start_rev 와 같은 줄) — 판을 본 출발과 엇갈리지 않게
  select * into v_p from public.parties p
   where p.id = p_party and p.host_id = auth.uid() and p.status = 'LOBBY' and p.crew_id is not null
   for update;
  if not found then
    raise exception '대기실에서 진행자만 코스를 바꿀 수 있습니다' using errcode = '42501';
  end if;
  if (v_p.course_name, v_p.course_km, v_p.course_track) is not distinct from (v_name, v_km, v_track) then
    return v_p.course_rev;
  end if;
  update public.parties p
     set course_name = v_name, course_km = v_km, course_track = v_track, course_rev = p.course_rev + 1
   where p.id = p_party
  returning course_rev into v_rev;
  update public.party_members m set ready = false, ready_clock = now()
   where m.party_id = p_party and m.user_id <> auth.uid() and m.ready;
  return v_rev;
end;
$function$;

-- 위치 — 0070 그대로 + 출발 전(대기실)에는 자리를 적지 않는다(사용자 결정 2026-12-01 — 대기실에서 남의 자리는 보이지 않는다).
-- 소식(last_seen)만 남긴다. 달리는 중 위치 · 곁 판정은 그대로
CREATE OR REPLACE FUNCTION public.party_ping(p_party bigint, p_lat double precision, p_lng double precision)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := auth.uid();
  v_near int;
begin
  perform public.party_assert_member(p_party);
  if p_lat is not null and (p_lat not between -90 and 90 or p_lng is null or p_lng not between -180 and 180) then
    raise exception '위치가 올바르지 않습니다' using errcode = '22023';
  end if;
  if exists (select 1 from public.parties p where p.id = p_party and p.status = 'LOBBY') then
    update public.party_members set lat = null, lng = null, last_seen = now()
     where party_id = p_party and user_id = v_me;
    return;
  end if;
  -- 위치 없이 오면(GPS 를 잃었다) 남은 옛 점을 지운다 — 다른 사람에게 지금 위치처럼 보이지 않게
  update public.party_members
     set lat = p_lat, lng = case when p_lat is null then null else p_lng end, last_seen = now(),
         pinged_at = case when p_lat is not null then now() else pinged_at end
   where party_id = p_party and user_id = v_me;
  if p_lat is null then
    return;
  end if;
  -- 위치가 있는 보고만 "뛰는 중"으로 친다(출발한 사람만)
  update public.party_runs
     set last_ping = now()
   where party_id = p_party and user_id = v_me and starts_at <= now();
  if not found then
    return;
  end if;
  select case when p.crew_id is not null then economy.crew_near_m() else 200 end into v_near
    from public.parties p where p.id = p_party;
  -- 30초 안에 위치를 보낸, 같이 출발한 다른 사람이 곁(크루 500m · 번개 200m)에 있으면 적는다
  insert into public.party_near (party_id, user_a, user_b)
  select p_party, least(v_me, o.user_id), greatest(v_me, o.user_id)
    from public.party_members o
    join public.party_runs r
      on r.party_id = o.party_id and r.user_id = o.user_id and r.starts_at <= now()
   where o.party_id = p_party and o.user_id <> v_me
     and o.pinged_at > now() - interval '30 seconds'
     and o.lat is not null and o.lng is not null
     and economy.haversine_m(p_lat, p_lng, o.lat, o.lng) <= v_near
  on conflict (party_id, user_a, user_b) do update set last_at = now();
end;
$function$;

-- 다른 대기실에서 나온다 — 0072 그대로 + 아직 모이는 때가 아닌 만나서 방(party_far)은 두고 나오지 않는다.
-- 며칠 뒤 만나서 방에 참가해 둔 사람이 랜선 방 · 다른 방을 열면 그 방에서 빠지고, 혼자였으면 방이 닫혔다
CREATE OR REPLACE FUNCTION economy.party_leave_other_lobbies(p_user uuid, p_keep bigint)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'economy'
AS $function$
declare
  v_id bigint;
  v_next uuid;
  v_p public.parties;
begin
  for v_id in
    select m.party_id from public.party_members m
     where m.user_id = p_user and m.party_id is distinct from p_keep
     order by m.party_id
  loop
    select * into v_p from public.parties p where p.id = v_id and p.status = 'LOBBY' for update;
    if not found or economy.party_far(v_p) then
      continue;
    end if;
    delete from public.party_members where party_id = v_id and user_id = p_user;
    v_next := economy.party_next_host(v_id);
    if v_next is null then
      update public.parties set status = 'FINISHED' where id = v_id;
    else
      update public.parties set host_id = v_next where id = v_id and host_id = p_user;
    end if;
  end loop;
end;
$function$;
revoke all on function economy.party_leave_other_lobbies(uuid, bigint) from public, anon, authenticated;

-- 새 대기실 — 0074 그대로 + 새 앱이 랜선 방을 열면 저절로 출발하는 방(p_auto) · "오늘 이미 함"은 출발하는 날로.
-- 예전 앱(1.17.1)은 p_auto 없이 부른다 — 그 랜선 방은 예전처럼 진행자가 출발을 누른다
drop function if exists public.party_create_v2(uuid, text, text, numeric, text, uuid, text, text, double precision, double precision, timestamptz, int);
create or replace function public.party_create_v2(
  p_crew uuid, p_name text, p_course_name text, p_course_km numeric, p_course_track text, p_request uuid,
  p_mode text, p_meet_place text, p_meet_lat double precision, p_meet_lng double precision, p_plan_at timestamptz, p_capacity int,
  p_auto boolean default false)
returns bigint
language plpgsql
security definer
set search_path = public, economy
as $$
declare
  v_user uuid := auth.uid();
  v_name text;
  v_course boolean;
  v_mode text := upper(btrim(coalesce(p_mode, 'TOGETHER')));
  v_place text := nullif(btrim(regexp_replace(coalesce(p_meet_place, ''), '\s+', ' ', 'g')), '');
  v_party bigint;
begin
  if v_user is null then
    raise exception '로그인이 필요합니다' using errcode = '28000';
  end if;
  if p_crew is null or not public.party_can_enter(p_crew, null) then
    raise exception '크루원만 대기실을 열 수 있습니다' using errcode = '42501';
  end if;
  perform pg_advisory_xact_lock(hashtext('party_user:' || v_user::text));
  if p_request is not null then
    select id into v_party from public.parties
     where creator_id = v_user and create_key = p_request and status <> 'FINISHED';
    if found then
      return v_party;
    end if;
  end if;
  v_name := economy.party_room_name(p_name);
  v_course := economy.party_course_given(p_course_name, p_course_km, p_course_track);
  if v_mode not in ('TOGETHER', 'REMOTE')
     or (v_mode = 'REMOTE' and (v_place is not null or p_meet_lat is not null))
     or (v_place is not null and char_length(v_place) > 60)
     or ((p_meet_lat is null) <> (p_meet_lng is null))
     or (p_meet_lat is not null and (p_meet_lat not between -90 and 90 or p_meet_lng not between -180 and 180))
     or (p_capacity is not null and p_capacity not between 2 and 20)
     or (p_plan_at is not null and (p_plan_at < now() - interval '10 minutes' or p_plan_at > now() + interval '14 days')) then
    raise exception 'room_options_invalid' using errcode = '22023', detail = '달리는 방식 · 만나는 곳 · 출발 시각 · 정원을 확인하세요';
  end if;
  -- 0132 — 크루 러닝은 하루 한 번이라 출발하는 날(정한 시각, 없으면 지금)에 이미 했는지 본다. 며칠 뒤 만나서 방은 오늘 달렸어도 연다
  if exists (select 1 from economy.crew_runs c where c.user_id = v_user and c.day = economy.game_day(coalesce(p_plan_at, now()))) then
    raise exception 'crew_run_done_today' using errcode = '23514', detail = '오늘 크루 러닝을 이미 했습니다';
  end if;
  perform economy.party_close_stale(p_crew);

  insert into public.parties (crew_id, host_id, creator_id, name, course_name, course_km, course_track, course_rev, create_key,
                              run_mode, meet_place, meet_lat, meet_lng, plan_at, capacity, auto_start)
  values (p_crew, v_user, v_user, v_name,
          case when v_course then btrim(p_course_name) end,
          case when v_course then round(p_course_km, 3) end,
          case when v_course then p_course_track end,
          case when v_course then 1 else 0 end,
          p_request,
          v_mode, v_place, p_meet_lat, p_meet_lng, p_plan_at, p_capacity,
          coalesce(p_auto, false) and v_mode = 'REMOTE')
  on conflict (creator_id, create_key) where create_key is not null and status <> 'FINISHED' do nothing
  returning id into v_party;
  if v_party is null then
    select id into v_party from public.parties
     where creator_id = v_user and create_key = p_request and status <> 'FINISHED';
    return v_party;
  end if;
  perform economy.party_leave_other_lobbies(v_user, v_party);
  insert into public.party_members (party_id, user_id) values (v_party, v_user);
  return v_party;
end;
$$;
revoke all on function public.party_create_v2(uuid, text, text, numeric, text, uuid, text, text, double precision, double precision, timestamptz, int, boolean)
  from public, anon;
grant execute on function public.party_create_v2(uuid, text, text, numeric, text, uuid, text, text, double precision, double precision, timestamptz, int, boolean)
  to authenticated;

-- 들어가기 — 0074 그대로 + 다시 들어오면(이미 들어가 있다) 준비 전이면 준비 마감을 다시 잰다
CREATE OR REPLACE FUNCTION public.party_join(p_party bigint)
 RETURNS bigint
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'economy'
AS $function$
declare
  v_user uuid := auth.uid();
  v_party public.parties;
  v_crew uuid;
begin
  if v_user is null then
    raise exception '로그인이 필요합니다' using errcode = '28000';
  end if;
  perform pg_advisory_xact_lock(hashtext('party_user:' || v_user::text));
  select p.crew_id into v_crew from public.parties p where p.id = p_party;
  if v_crew is not null then
    perform pg_advisory_xact_lock(hashtext(v_crew::text));
  end if;
  select * into v_party from public.parties where id = p_party for update;
  if not found or v_party.crew_id is null then
    raise exception 'room_closed' using errcode = '23514', detail = '대기실이 없습니다';
  end if;
  if not public.party_can_enter(v_party.crew_id, null) then
    raise exception '크루원만 들어갈 수 있습니다' using errcode = '42501';
  end if;
  if exists (select 1 from public.party_members m where m.party_id = p_party and m.user_id = v_user) then
    update public.party_members
       set last_seen = now(), ready_clock = case when ready then ready_clock else now() end
     where party_id = p_party and user_id = v_user;
    return p_party;
  end if;
  if exists (select 1 from public.party_kicks k where k.party_id = p_party and k.user_id = v_user) then
    raise exception '진행자가 내보낸 방입니다' using errcode = '42501';
  end if;
  if v_party.status = 'FINISHED' then
    raise exception 'room_closed' using errcode = '23514', detail = '닫힌 대기실입니다';
  end if;
  if v_party.status <> 'LOBBY' then
    raise exception 'room_started' using errcode = '23514', detail = '이미 출발한 대기실입니다';
  end if;
  if (select count(*) from public.party_members m where m.party_id = p_party) >= economy.party_capacity(p_party) then
    raise exception 'room_full' using errcode = '23514', detail = '대기실이 가득 찼습니다';
  end if;
  perform economy.party_leave_other_lobbies(v_user, p_party);
  insert into public.party_members (party_id, user_id) values (p_party, v_user)
  on conflict (party_id, user_id) do update set last_seen = now();
  return p_party;
end;
$function$;

-- 로비 열기 — 0117 그대로 + 다시 들어오면 준비 마감을 다시 잰다 · 바로 연 번개의 새 방은 저절로 출발을 이어받는다 ·
-- 바로 연 번개가 이미 출발했으면 새 대기실을 열지 않는다(room_started — 출발 시각이 지난 새 방에서 혼자 바로 출발하던 것)
CREATE OR REPLACE FUNCTION public.party_open(p_crew uuid, p_post bigint)
 RETURNS bigint
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'economy'
AS $function$
declare
  v_user uuid := auth.uid();
  v_party bigint;
  v_status text;
  v_auto boolean := false;
begin
  if v_user is null then
    raise exception '로그인이 필요합니다' using errcode = '28000';
  end if;
  if (p_crew is null) = (p_post is null) then
    raise exception '크루 또는 번개 하나를 골라야 합니다' using errcode = '22023';
  end if;
  if not public.party_can_enter(p_crew, p_post) then
    raise exception '크루원이나 번개 참가자만 들어갈 수 있습니다' using errcode = '42501';
  end if;

  -- 아무도 안 보는 방과 오래된 방은 닫는다. 닫는 방에 남은 위치 · 거리는 지운다.
  with closed as (
    update public.parties p set status = 'FINISHED'
     where economy.party_stale(p)
    returning p.id)
  update public.party_members m set lat = null, lng = null, km = null
    from closed
   where m.party_id = closed.id;

  -- 이 크루(번개)의 열린 방. 두 사람이 동시에 열어도 방이 둘 생기지 않게 잠근다.
  perform pg_advisory_xact_lock(hashtext(coalesce(p_crew::text, 'post:' || p_post)));

  -- 이미 들어가 있는 방이 먼저 — 꽉 차 새 방이 열린 뒤에도 앞 방 사람은 제 방으로 돌아간다
  select p.id, p.status into v_party, v_status
    from public.parties p
   where p.status <> 'FINISHED'
     and ((p_crew is not null and p.crew_id = p_crew)
          or (p_post is not null and p.flash_post_id = p_post))
   order by exists (select 1 from public.party_members m where m.party_id = p.id and m.user_id = v_user) desc,
            p.created_at desc, p.id desc
   limit 1;

  -- 이미 출발한 방에 늦게 온 사람은 끼워 넣지 않는다. 대신 새 방을 연다.
  if v_party is not null and v_status <> 'LOBBY' and not exists (
    select 1 from public.party_members m where m.party_id = v_party and m.user_id = v_user
  ) then
    v_party := null;
  end if;

  -- 번개러닝 대기실은 모이는 시각 뒤 60분까지(앱 Post.lobbyOpen 과 같다, 0117) — 지난 글로 방을 다시 열어 보너스를 받지 않게.
  -- 이미 들어가 있는 방(다시 켜진 앱)은 그대로 돌아간다
  if p_post is not null and (v_party is null or not exists (
       select 1 from public.party_members m where m.party_id = v_party and m.user_id = v_user))
     and exists (select 1 from public.posts x where x.id = p_post and x.meet_at is not null
                   and x.meet_at < now() - interval '60 minutes') then
    raise exception 'flash_lobby_closed' using errcode = '23514', detail = '모이는 시각이 한 시간 넘게 지난 번개러닝이에요';
  end if;
  -- 대기실은 정원까지(크루 20명 · 번개는 글의 정원, 20명까지 — 0117) — 꽉 찬 방에 새로 오는 사람은 새 방을 연다
  if v_party is not null and not exists (
    select 1 from public.party_members m where m.party_id = v_party and m.user_id = v_user
  ) and (select count(*) from public.party_members m where m.party_id = v_party) >= economy.party_capacity(v_party) then
    v_party := null;
  end if;

  -- 진행자가 내보낸 방에는 다시 들어가지 않는다
  if v_party is not null and exists (
    select 1 from public.party_kicks k where k.party_id = v_party and k.user_id = v_user
  ) then
    raise exception '진행자가 내보낸 방입니다' using errcode = '42501';
  end if;

  if v_party is null then
    -- 0132 — 바로 연 번개(저절로 출발하는 방)의 새 방은 그 방식을 이어받고, 이미 출발했으면 새로 열지 않는다
    if p_post is not null then
      v_auto := exists (select 1 from public.parties x where x.flash_post_id = p_post and x.auto_start);
      if v_auto and exists (select 1 from public.parties x where x.flash_post_id = p_post and x.auto_start and x.starts_at is not null) then
        raise exception 'room_started' using errcode = '23514', detail = '이미 출발한 번개러닝이에요';
      end if;
    end if;
    insert into public.parties (crew_id, flash_post_id, host_id, auto_start)
    values (p_crew, p_post, v_user, v_auto)
    returning id into v_party;
  end if;

  insert into public.party_members as pm (party_id, user_id)
  values (v_party, v_user)
  on conflict (party_id, user_id) do update
    set last_seen = now(),
        ready_clock = case when pm.ready then pm.ready_clock else now() end;

  return v_party;
end;
$function$;

CREATE OR REPLACE FUNCTION public.party_state(p_party bigint)
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_state json;
  v_ver int := economy.request_app_version();
  v_status text;
begin
  -- 이 방에 없다 — 왜 없는지 가른다(0117). 예전엔 모두 "들어와 있지 않습니다"라 출발에서 빠진 사람이 "진행자가 내보냈어요"를 봤다.
  -- 이 물음은 아직 아무것도 바꾸지 않았다 — 예외로 끝나도 잃는 것이 없다
  if auth.uid() is not null and not exists (
       select 1 from public.party_members m where m.party_id = p_party and m.user_id = auth.uid()) then
    if exists (select 1 from public.party_kicks k where k.party_id = p_party and k.user_id = auth.uid()) then
      raise exception '진행자가 내보낸 방입니다' using errcode = '42501';
    -- 0132 — 준비 완료를 누르지 않아 빠졌다(앱은 "방에서 나왔어요")
    elsif exists (select 1 from economy.party_ready_drops d where d.party_id = p_party and d.user_id = auth.uid()) then
      raise exception 'ready_timeout' using errcode = '23514', detail = '준비 완료를 누르지 않아 방에서 나왔어요';
    elsif exists (select 1 from public.parties p where p.id = p_party and p.status in ('COUNTDOWN', 'RUNNING')) then
      raise exception 'room_started' using errcode = '23514', detail = '이미 출발한 대기실입니다';
    elsif not exists (select 1 from public.parties p where p.id = p_party and p.status <> 'FINISHED') then
      raise exception 'room_closed' using errcode = '23514', detail = '닫힌 대기실입니다';
    end if;
  end if;
  perform public.party_assert_member(p_party);

  -- 0132 — 저절로 출발하는 방(바로 연 번개 · 새 앱의 크루 랜선): 준비 마감이 지난 사람을 빼고, 출발 시각이 되면 출발시킨다.
  -- 새 앱이 물을 때만 — 예전 앱은 마감 · 저절로 출발을 모른다(물음이 출발을 일으켜 그 앱이 빠지면 "출발했어요"를 읽지 못한다)
  if v_ver >= economy.room_auto_min_version() then
    perform economy.party_auto_tick(p_party);
    -- 이 물음으로 방금 빠졌다(마감) · 나를 빼고 출발했다 — 예외로 알리면 뺌 · 출발까지 되돌려진다(혼자 남은 사람은 물을 때마다
    -- 빠졌다 되돌아갔다). 표시를 담아 돌려주고 바꾼 것은 남긴다. 다음 물음부터는 위의 예외다
    if not exists (select 1 from public.party_members m where m.party_id = p_party and m.user_id = auth.uid()) then
      select p.status into v_status from public.parties p where p.id = p_party;
      return json_build_object(
        'id', p_party, 'status', coalesce(v_status, 'FINISHED'), 'server_now', now(), 'members', '[]'::json,
        'gone', case when exists (select 1 from economy.party_ready_drops d where d.party_id = p_party and d.user_id = auth.uid())
                       then 'ready_timeout'
                     when v_status in ('COUNTDOWN', 'RUNNING') then 'room_started'
                     else 'room_closed' end);
    end if;
  end if;
  perform public.party_tick(p_party);

  update public.party_members set last_seen = now(), app_version = v_ver
   where party_id = p_party and user_id = auth.uid();

  -- 진행자가 30초 넘게 대기실을 보지 않으면 넘긴다 — 아직 모이는 때가 아닌 만나서 방은 넘기지 않는다(0132)
  update public.parties p
     set host_id = economy.party_next_host(p.id, interval '30 seconds')
   where p.id = p_party
     and p.status = 'LOBBY'
     and not economy.party_far(p)
     and not exists (
       select 1 from public.party_members h
        where h.party_id = p.id and h.user_id = p.host_id and h.last_seen > now() - interval '30 seconds');

  select json_build_object(
    'id', p.id,
    'status', p.status,
    'host_id', p.host_id,
    'crew_id', p.crew_id,
    'flash_post_id', p.flash_post_id,
    'starts_at', p.starts_at,
    'server_now', now(),
    'name', p.name,
    'created_at', p.created_at,
    'course_name', p.course_name,
    'course_km', p.course_km,
    'course_rev', p.course_rev,
    -- 0074
    'run_mode', p.run_mode,
    'meet_place', p.meet_place,
    'meet_lat', p.meet_lat,
    'meet_lng', p.meet_lng,
    'plan_at', p.plan_at,
    'capacity', economy.party_capacity(p.id),
    -- 0132 — 출발 예정 시각에 서버가 출발시키는 방
    'auto_start', economy.party_auto(p),
    -- 0132 — 출발 시각이 지났는데 함께 출발할 크루원(준비 · 대기실을 보고 있음 · 오늘 아직 안 함)이 둘이 안 된다
    'need_two', coalesce(economy.party_auto(p) and p.crew_id is not null and p.status = 'LOBBY' and p.plan_at <= now()
                and (select count(*) from public.party_members m
                      where m.party_id = p.id and m.ready and m.last_seen >= now() - interval '15 seconds'
                        and not exists (select 1 from economy.crew_runs c where c.user_id = m.user_id and c.day = economy.game_day(now()))
                        and exists (select 1 from public.crew_members cm where cm.crew_id = p.crew_id and cm.user_id = m.user_id)) < 2, false),
    'members', coalesce((
      select json_agg(json_build_object(
        'user_id', m.user_id,
        'name', coalesce(pr.display_name, '러너'),
        'ready', m.ready,
        'is_me', m.user_id = auth.uid(),
        'is_host', m.user_id = p.host_id,
        'share', m.share_location,
        -- 대기실에서 남의 자리는 보내지 않는다(사용자 결정 2026-12-01 — 오는 사람 위치는 보이지 않는다)
        'lat', case when v.visible then m.lat end,
        'lng', case when v.visible then m.lng end,
        'goal_km', m.goal_km,
        -- 준비 마감 — 마감을 아는 앱으로 들어온 사람만(예전 앱으로 들어온 사람은 빼지 않는다)
        'ready_by', case when economy.party_auto(p) and p.status = 'LOBBY' and not m.ready
                              and m.app_version >= economy.room_auto_min_version()
                         then m.ready_clock + make_interval(secs => economy.party_ready_sec()) end,
        'km', case when m.user_id = auth.uid() or (m.share_location and p.status = 'RUNNING') then m.km end,
        'seen_sec', extract(epoch from (now() - m.last_seen))::int,
        'ping_sec', case when v.visible and m.pinged_at is not null
                         then extract(epoch from (now() - m.pinged_at))::int end
      ) order by (m.user_id = p.host_id) desc, m.joined_at)
        from public.party_members m
        left join public.profiles pr on pr.id = m.user_id
        cross join lateral (
          -- 남의 자리는 달리는 중 · 출발 뒤에 보낸 것만(대기실 · 카운트다운 때의 자리는 보이지 않는다)
          select m.user_id = auth.uid()
              or (m.share_location and p.status = 'RUNNING' and m.pinged_at > now() - interval '2 minutes'
                  and m.pinged_at >= p.starts_at)
              as visible
        ) v
       where m.party_id = p.id
    ), '[]'::json)
  ) into v_state
  from public.parties p
  where p.id = p_party;

  return v_state;
end;
$function$;
revoke all on function public.party_state(bigint) from public, anon;
grant execute on function public.party_state(bigint) to authenticated;
