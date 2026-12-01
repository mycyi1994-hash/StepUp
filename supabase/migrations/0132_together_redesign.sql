-- 0132 — 함께 뛰기 리디자인: 대기실에서 각자 거리 · 준비 마감 · 저절로 출발 · 번개 바로 열기 (2026-12-01)
--
-- 사용자와 정한 것(docs/redesign/together-2026-12-01/README.md):
--   번개러닝은 늘 랜선 — "번개러닝 열기"는 입력 없이 방만 만든다(flash_open_quick).
--   대기실에서 각자 달릴 거리를 고른다(3 · 5 · 7 · 10km — party_goal_set, party_state 의 goal_km).
--   들어온 뒤 3분 안에 준비 완료를 누르지 않으면 방에서 빠진다(ready_by · 다시 물으면 ready_timeout).
--   출발 예정 시각이 되면 서버가 출발시킨다 — 진행자가 누르지 않는다(auto_start).
--   크루 랜선 방도 같다(번개와 같은 대기실). 만나서 방(TOGETHER)은 예전 그대로 진행자가 출발을 누른다.
--   저절로 출발하는 랜선 방의 대기실에서는 서로의 대략 자리(약 5km 칸)를 보인다 — 앱이 대기실에서 위치를 보낼 때만.
--
-- 끄기: update public.economy_settings set value = '0' where key = 'auto_room_on';  (예전처럼 진행자가 출발 · 마감 없음)

insert into public.economy_settings (key, value) values
  ('auto_room_on', '1'),
  ('room_ready_sec', '180'),
  ('flash_quick_lead_min', '10'),
  ('flash_quick_capacity', '10')
on conflict (key) do nothing;

alter table public.party_members add column if not exists goal_km smallint;
do $$ begin
  alter table public.party_members add constraint party_members_goal_km_check check (goal_km is null or goal_km in (3, 5, 7, 10));
exception when duplicate_object then null; end $$;

-- 준비 마감으로 빠진 사람 — 다시 물으면 까닭을 알린다(다시 들어오면 지운다)
create table if not exists economy.party_ready_drops (
  party_id bigint not null references public.parties on delete cascade,
  user_id uuid not null references auth.users on delete cascade,
  dropped_at timestamptz not null default now(),
  primary key (party_id, user_id)
);
alter table economy.party_ready_drops enable row level security;
revoke all on economy.party_ready_drops from public, anon, authenticated;

-- 저절로 출발하는 방인가 — 랜선(REMOTE) 번개 · 크루 방
create or replace function economy.party_auto(p public.parties) returns boolean
language sql stable security definer set search_path = public, economy as $$
  select economy.fx('auto_room_on', 1) > 0
     and coalesce(p.run_mode, 'TOGETHER') = 'REMOTE'
     and (p.flash_post_id is not null or p.crew_id is not null)
$$;
revoke all on function economy.party_auto(public.parties) from public, anon, authenticated;

create or replace function economy.party_ready_sec() returns int
language sql stable security definer set search_path = public, economy as $$
  select greatest(economy.fx('room_ready_sec', 180), 30)::int
$$;
revoke all on function economy.party_ready_sec() from public, anon, authenticated;

-- 준비 마감 · 저절로 출발. party_state 가 물을 때마다 부른다(누구의 물음이든 같은 결과)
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

  -- 들어온 뒤 마감까지 준비 완료를 누르지 않은 사람은 뺀다
  with gone as (
    delete from public.party_members m
     where m.party_id = p_party and not m.ready
       and m.joined_at < now() - make_interval(secs => economy.party_ready_sec())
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
    -- 크루 러닝은 준비한 크루원 둘이 있어야 출발한다 — 모자라면 1분 뒤 다시 본다
    update public.parties set plan_at = now() + interval '1 minute' where id = p_party;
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

-- 번개러닝 바로 열기 — 랜선 번개 글(기본 제목 · 정원) + 대기실. 같은 요청 번호면 같은 방
create or replace function public.flash_open_quick(p_request uuid) returns json
language plpgsql security definer set search_path = public, economy as $$
declare
  v_user uuid := auth.uid();
  v_post bigint;
  v_party bigint;
  v_title text;
begin
  if v_user is null then
    raise exception '로그인이 필요합니다' using errcode = '28000';
  end if;
  if p_request is null then
    raise exception 'request_required' using errcode = '22023';
  end if;
  select coalesce(nullif(btrim(pr.display_name), ''), '러너') || '님의 번개러닝' into v_title
    from public.profiles pr where pr.id = v_user;
  v_post := public.post_create('FLASH', null, coalesce(v_title, '번개러닝'), '', '', 0,
                               now() + make_interval(mins => greatest(economy.fx('flash_quick_lead_min', 10), 3)::int),
                               greatest(economy.fx('flash_quick_capacity', 10), 2)::int, null, null, p_request, 'REMOTE');
  v_party := public.party_open(null, v_post);
  return json_build_object('post_id', v_post, 'party_id', v_party);
end $$;
revoke all on function public.flash_open_quick(uuid) from public, anon;
grant execute on function public.flash_open_quick(uuid) to authenticated;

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

CREATE OR REPLACE FUNCTION public.party_state(p_party bigint)
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_state json;
begin
  -- 0132 — 저절로 출발하는 방(번개 · 크루 랜선): 준비 마감이 지난 사람을 빼고, 출발 시각이 되면 출발시킨다
  perform economy.party_auto_tick(p_party);
  -- 이 방에 없다 — 왜 없는지 가른다(0117). 예전엔 모두 "들어와 있지 않습니다"라 출발에서 빠진 사람이 "진행자가 내보냈어요"를 봤다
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
  perform public.party_tick(p_party);

  update public.party_members set last_seen = now()
   where party_id = p_party and user_id = auth.uid();

  update public.parties p
     set host_id = economy.party_next_host(p.id, interval '30 seconds')
   where p.id = p_party
     and p.status = 'LOBBY'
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
    'members', coalesce((
      select json_agg(json_build_object(
        'user_id', m.user_id,
        'name', coalesce(pr.display_name, '러너'),
        'ready', m.ready,
        'is_me', m.user_id = auth.uid(),
        'is_host', m.user_id = p.host_id,
        'share', m.share_location,
        -- 0132 — 저절로 출발하는 랜선 방의 대기실에서는 대략 자리(약 5km 칸)만 — 서로 어디서 달리는지 보이게
        'lat', case when v.visible then m.lat
                    when v.coarse then round(m.lat::numeric / 0.05) * 0.05 end,
        'lng', case when v.visible then m.lng
                    when v.coarse then round(m.lng::numeric / 0.05) * 0.05 end,
        'goal_km', m.goal_km,
        'ready_by', case when economy.party_auto(p) and p.status = 'LOBBY' and not m.ready
                         then m.joined_at + make_interval(secs => economy.party_ready_sec()) end,
        'km', case when m.user_id = auth.uid() or (m.share_location and p.status = 'RUNNING') then m.km end,
        'seen_sec', extract(epoch from (now() - m.last_seen))::int,
        'ping_sec', case when v.visible and m.pinged_at is not null
                         then extract(epoch from (now() - m.pinged_at))::int end
      ) order by (m.user_id = p.host_id) desc, m.joined_at)
        from public.party_members m
        left join public.profiles pr on pr.id = m.user_id
        cross join lateral (
          select m.user_id = auth.uid()
              or (m.share_location and p.status = 'RUNNING' and m.pinged_at > now() - interval '2 minutes')
              as visible,
                 economy.party_auto(p) and p.status = 'LOBBY' and m.lat is not null
              and m.pinged_at > now() - interval '10 minutes' as coarse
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
