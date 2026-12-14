-- 0144 — 이번 주 챌린지 (2026-12-11)
--
-- 시안 「챌린지 · 업적 D안」 — 사용자 "긴급 퀘스트 빼고 다 반영". 매주 월요일 00:00 ~ 일요일 23:59(한국 시각)에 챌린지 넷이 열린다.
--
--   - 혼자 러닝만 센다 — 무효(VOID) · 크루 러닝(crew_id · crew_runs) · 함께 달린 번개(party_id)는 빼고, 라이트 러닝은 이 표에 없다.
--   - 참여 전의 이번 주 기록도 센다. 여러 챌린지에 함께 참여할 수 있고, 참여한 뒤에는 취소하지 않는다.
--   - 달성하면 보상 받기 — 일반 상자 하나(box_grant 'CHALLENGE:<주>:<코드>' FREE)와 배지(받은 줄이 곧 배지). 일요일 23:59 가 지나면 받지 못한다.
--   - 진행은 받을 때마다 다시 센다(앱은 셈하지 않는다). 지난 주는 그 주의 러닝으로 다시 센다.
--   - 끄기: challenge_rule = '"OFF"' — 목록이 비고 참여 · 받기를 거절한다.
--
-- 챌린지 종류(economy.challenge_defs — 배포 없이 값을 바꾼다)
--   WEEK_KM      한 주 거리 합 ≥ goal km
--   STREAK_DAYS  하루 day_km 이상 달린 날이 goal 일 이어짐(그 주 안에서 가장 긴 이음)
--   NIGHT_RUNS   min_km 이상 · 저녁 night_hour 시 뒤에 출발한 러닝 goal 번
--   SINGLE_KM    한 번에 goal km

insert into public.economy_settings (key, value) values
  ('challenge_rule', '"ON"')
on conflict (key) do nothing;

create table if not exists economy.challenge_defs (
  code text primary key,
  kind text not null check (kind in ('WEEK_KM', 'STREAK_DAYS', 'NIGHT_RUNS', 'SINGLE_KM')),
  goal numeric not null check (goal > 0),
  day_km numeric not null default 0,
  min_km numeric not null default 0,
  night_hour int not null default 20 check (night_hour between 0 and 23),
  sort int not null default 0,
  active boolean not null default true
);

insert into economy.challenge_defs (code, kind, goal, day_km, min_km, night_hour, sort) values
  ('WEEK_10KM', 'WEEK_KM', 10, 0, 0, 20, 1),
  ('STREAK_5', 'STREAK_DAYS', 5, 1, 0, 20, 2),
  ('NIGHT_3', 'NIGHT_RUNS', 3, 0, 2, 20, 3),
  ('ONE_5KM', 'SINGLE_KM', 5, 0, 0, 20, 4)
on conflict (code) do nothing;

create table if not exists economy.challenge_entries (
  user_id uuid not null references auth.users (id) on delete cascade,
  week date not null,
  code text not null references economy.challenge_defs (code),
  joined_at timestamptz not null default now(),
  achieved_at timestamptz,
  claimed_at timestamptz,
  primary key (user_id, week, code)
);
create index if not exists challenge_entries_week on economy.challenge_entries (week, code);

-- 그 주의 혼자 러닝 — 출발 시각 · 거리(km) · 한국 날짜 · 한국 시각의 시
create or replace function economy.challenge_runs(p_user uuid, p_week date)
returns table (id bigint, started_at timestamptz, km numeric, day date, hour int)
language sql stable security definer set search_path = public, economy as $$
  select w.id, w.started_at, round((w.distance_meters / 1000.0)::numeric, 2), economy.game_day(w.started_at),
         extract(hour from w.started_at at time zone 'Asia/Seoul')::int
    from public.walk_sessions w
   where w.user_id = p_user
     and w.started_at >= economy.game_day_start(p_week)
     and w.started_at < economy.game_day_start(p_week + 7)
     and w.verdict <> 'VOID'
     and w.crew_id is null
     and w.party_id is null
     and w.energy_pool = 'PERSONAL'
     and not exists (select 1 from economy.crew_runs c where c.session_id = w.id)
$$;
revoke all on function economy.challenge_runs(uuid, date) from public;

-- 한 챌린지의 그 주 진행 — progress(달성에 견주는 값) · current(지금 이어진 날, 연속만) · days(채운 날, 연속만) · achieved
create or replace function economy.challenge_progress(p_user uuid, p_week date, p_code text)
returns jsonb
language plpgsql stable security definer set search_path = public, economy as $$
declare
  d economy.challenge_defs;
  v_progress numeric := 0;
  v_current int := 0;
  v_days date[] := '{}';
  v_run int := 0;
  v_best int := 0;
  v_day date;
  v_today date := economy.game_day(now());
begin
  select * into d from economy.challenge_defs where code = p_code;
  if not found then
    return null;
  end if;
  if d.kind = 'WEEK_KM' then
    select coalesce(sum(r.km), 0) into v_progress from economy.challenge_runs(p_user, p_week) r;
  elsif d.kind = 'SINGLE_KM' then
    select coalesce(max(r.km), 0) into v_progress from economy.challenge_runs(p_user, p_week) r;
  elsif d.kind = 'NIGHT_RUNS' then
    select count(*) into v_progress from economy.challenge_runs(p_user, p_week) r
     where r.hour >= d.night_hour and r.km >= d.min_km;
  else
    select coalesce(array_agg(x.day order by x.day), '{}') into v_days from (
      select r.day from economy.challenge_runs(p_user, p_week) r group by r.day having sum(r.km) >= d.day_km
    ) x;
    for i in 0..6 loop
      v_day := p_week + i;
      if v_day = any (v_days) then
        v_run := v_run + 1;
        v_best := greatest(v_best, v_run);
      else
        v_run := 0;
      end if;
      -- 지금 이어진 날 — 오늘 채웠으면 오늘까지, 아직이면 어제까지
      if v_day = v_today - 1 or (v_day = v_today and v_day = any (v_days)) then
        v_current := v_run;
      end if;
    end loop;
    v_progress := v_best;
  end if;
  return jsonb_build_object(
    'progress', v_progress,
    'current', v_current,
    'days', to_jsonb(v_days),
    'achieved', v_progress >= d.goal);
end $$;
revoke all on function economy.challenge_progress(uuid, date, text) from public;

-- 이번 주 챌린지 — 목록 · 내 진행 · 이번 주 혼자 러닝
create or replace function public.challenge_week()
returns jsonb
language plpgsql security definer set search_path = public, economy as $$
declare
  v_user uuid := auth.uid();
  v_week date := economy.game_week(economy.game_day(now()));
  v_list jsonb := '[]'::jsonb;
  d economy.challenge_defs;
  e economy.challenge_entries;
  p jsonb;
begin
  if v_user is null then
    raise exception '로그인이 필요합니다' using errcode = '28000';
  end if;
  if coalesce(economy.setting('challenge_rule') #>> '{}', 'ON') <> 'ON' then
    return jsonb_build_object('on', false);
  end if;
  for d in select * from economy.challenge_defs where active order by sort, code loop
    p := economy.challenge_progress(v_user, v_week, d.code);
    select * into e from economy.challenge_entries where user_id = v_user and week = v_week and code = d.code;
    if found and e.achieved_at is null and (p ->> 'achieved')::boolean then
      update economy.challenge_entries set achieved_at = now() where user_id = v_user and week = v_week and code = d.code;
      e.achieved_at := now();
    end if;
    v_list := v_list || jsonb_build_object(
      'code', d.code, 'kind', d.kind, 'goal', d.goal, 'day_km', d.day_km, 'min_km', d.min_km, 'night_hour', d.night_hour,
      'joined', e.user_id is not null,
      'claimed', e.claimed_at is not null,
      'progress', p -> 'progress', 'current', p -> 'current', 'days', p -> 'days', 'achieved', p -> 'achieved',
      'people', (select count(*) from economy.challenge_entries x where x.week = v_week and x.code = d.code));
    e := null;
  end loop;
  return jsonb_build_object(
    'on', true,
    'week', v_week,
    'ends_at', economy.game_day_start(v_week + 7),
    'today', economy.game_day(now()),
    'challenges', v_list,
    'runs', (select coalesce(jsonb_agg(jsonb_build_object('id', r.id, 'started_at', r.started_at, 'km', r.km, 'day', r.day)
                                       order by r.started_at desc), '[]'::jsonb)
               from economy.challenge_runs(v_user, v_week) r));
end $$;
revoke all on function public.challenge_week() from public, anon;
grant execute on function public.challenge_week() to authenticated;

-- 참여 — 이번 주에만. 이미 참여했으면 그대로(두 번 눌러도 한 줄)
create or replace function public.challenge_join(p_code text)
returns jsonb
language plpgsql security definer set search_path = public, economy as $$
declare
  v_user uuid := auth.uid();
  v_week date := economy.game_week(economy.game_day(now()));
begin
  if v_user is null then
    raise exception '로그인이 필요합니다' using errcode = '28000';
  end if;
  if coalesce(economy.setting('challenge_rule') #>> '{}', 'ON') <> 'ON' then
    raise exception '지금은 챌린지를 쉬고 있습니다' using errcode = '22023';
  end if;
  if not exists (select 1 from economy.challenge_defs where code = p_code and active) then
    raise exception '없는 챌린지입니다' using errcode = '22023';
  end if;
  insert into economy.challenge_entries (user_id, week, code) values (v_user, v_week, p_code)
  on conflict do nothing;
  return public.challenge_week();
end $$;
revoke all on function public.challenge_join(text) from public, anon;
grant execute on function public.challenge_join(text) to authenticated;

-- 보상 받기 — 참여했고 · 달성했고 · 이번 주(일요일 23:59 전)일 때 한 번. 일반 상자 하나
create or replace function public.challenge_claim(p_code text)
returns jsonb
language plpgsql security definer set search_path = public, economy as $$
declare
  v_user uuid := auth.uid();
  v_week date := economy.game_week(economy.game_day(now()));
  e economy.challenge_entries;
begin
  if v_user is null then
    raise exception '로그인이 필요합니다' using errcode = '28000';
  end if;
  if coalesce(economy.setting('challenge_rule') #>> '{}', 'ON') <> 'ON' then
    raise exception '지금은 챌린지를 쉬고 있습니다' using errcode = '22023';
  end if;
  select * into e from economy.challenge_entries
   where user_id = v_user and week = v_week and code = p_code for update;
  if not found then
    raise exception '참여하지 않은 챌린지입니다' using errcode = '22023';
  end if;
  if e.claimed_at is null then
    if not coalesce((economy.challenge_progress(v_user, v_week, p_code) ->> 'achieved')::boolean, false) then
      raise exception '아직 달성하지 않았습니다' using errcode = '22023';
    end if;
    perform economy.box_grant(v_user, 'CHALLENGE:' || v_week || ':' || p_code, 'FREE', economy.game_day(now()));
    update economy.challenge_entries set claimed_at = now(), achieved_at = coalesce(achieved_at, now())
     where user_id = v_user and week = v_week and code = p_code;
  end if;
  return public.challenge_week();
end $$;
revoke all on function public.challenge_claim(text) from public, anon;
grant execute on function public.challenge_claim(text) to authenticated;

-- 지난 챌린지 — 참여한 지난 주의 줄(최근 주부터, 52주까지). 결과는 그 주의 러닝으로 다시 센다
create or replace function public.challenge_history()
returns jsonb
language plpgsql security definer set search_path = public, economy as $$
declare
  v_user uuid := auth.uid();
  v_week date := economy.game_week(economy.game_day(now()));
begin
  if v_user is null then
    raise exception '로그인이 필요합니다' using errcode = '28000';
  end if;
  return (select coalesce(jsonb_agg(x.j order by x.week desc, x.sort), '[]'::jsonb) from (
    select e.week, d.sort, jsonb_build_object(
             'code', e.code, 'kind', d.kind, 'goal', d.goal, 'week', e.week,
             'progress', p -> 'progress', 'achieved', p -> 'achieved', 'claimed', e.claimed_at is not null) as j
      from economy.challenge_entries e
      join economy.challenge_defs d on d.code = e.code
      cross join lateral (select economy.challenge_progress(v_user, e.week, e.code) as p) q
     where e.user_id = v_user and e.week < v_week and e.week >= v_week - 7 * 52) x);
end $$;
revoke all on function public.challenge_history() from public, anon;
grant execute on function public.challenge_history() to authenticated;
