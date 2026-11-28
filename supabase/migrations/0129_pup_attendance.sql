-- 0129 — 스댕이 키우기 = 출석 이벤트 (2026-11-28)
--
-- 사용자 "스댕이 키우기는 출석체크 이벤트" → 고른 안(모두 추천안):
--   - 출석 = 하루(한국 날짜) 한 번 스댕이에게 밥 주기(성장 1). 그날 목표 걸음을 채웠으면(goal_days.met_at — 보상 걸음, 0118 · 0122)
--     간식도 한 번 더(성장 1 — 빨리 자람).
--   - 성장 30 이면 마지막 단계(7). 단계 문턱은 pup_stage_points(기본 1 · 3 · 7 · 12 · 18 · 24 · 30 — 밥만 주면 30일).
--   - 다 키우면 배지(seasons_done + 1)를 남기고, 다음 날 밥을 주면 새 시즌 — 새 스댕이를 처음부터.
--   - 단계 보상은 상자 · 아이템(SUP 를 바로 주지 않는다 — 0122 A 인플레이션): pup_stage_rewards(기본 2 에너지 드링크 · 3 일반 상자 ·
--     4 내구도 초기화권 · 5 일반 상자 · 6 러닝 부스터 · 7 상급 상자). 상자는 box_grant 'PUP:<시즌>:<단계>'.
--   - 가입하고 pup_min_account_hours(24) 뒤부터 보상(그날 만든 부계정으로 받지 않게 — 0128 걸음 상자와 같은 바닥).
--     그 전에 다다른 단계의 보상은 24시간이 지나 처음 밥을 줄 때 함께 준다(단계마다 한 번 — economy.pup_rewards).
--   - 끄기: pup_rule = '"OFF"'(밥 · 간식 · 보상 모두 없음, 앱은 "곧 열려요").

insert into public.economy_settings (key, value) values
  ('pup_rule', '"ON"'),
  ('pup_stage_points', '[1, 3, 7, 12, 18, 24, 30]'),
  ('pup_stage_rewards', '{"2": "ITEM:ENERGY_DRINK", "3": "BOX:FREE", "4": "ITEM:DURABILITY_RESET", "5": "BOX:FREE", "6": "ITEM:RUN_BOOSTER", "7": "BOX:GIFT"}'),
  ('pup_min_account_hours', '24')
on conflict (key) do nothing;

-- 지금 키우는 스댕이 — 사람마다 한 줄
create table if not exists economy.pup_state (
  user_id uuid primary key references auth.users (id) on delete cascade,
  season int not null default 1 check (season >= 1),
  points int not null default 0 check (points >= 0),
  last_meal date,
  last_snack date,
  seasons_done int not null default 0 check (seasons_done >= 0),
  updated_at timestamptz not null default now()
);
alter table economy.pup_state enable row level security;
comment on table economy.pup_state is '스댕이 키우기(출석) — 시즌 · 성장 · 마지막 밥 · 간식 날 · 다 키운 횟수(배지). 앱은 pup_me · pup_feed 로만 (0129)';

-- 준 밥 · 간식 — 하루 한 번씩(같은 날 두 번 주지 않는다)
create table if not exists economy.pup_feeds (
  user_id uuid not null references auth.users (id) on delete cascade,
  day date not null,
  kind text not null check (kind in ('MEAL', 'SNACK')),
  season int not null,
  fed_at timestamptz not null default now(),
  primary key (user_id, day, kind)
);
alter table economy.pup_feeds enable row level security;

-- 준 단계 보상 — 시즌 · 단계마다 한 번
create table if not exists economy.pup_rewards (
  user_id uuid not null references auth.users (id) on delete cascade,
  season int not null,
  stage int not null check (stage between 1 and 20),
  reward text not null,
  granted_at timestamptz not null default now(),
  primary key (user_id, season, stage)
);
alter table economy.pup_rewards enable row level security;

revoke all on economy.pup_state, economy.pup_feeds, economy.pup_rewards from public, anon, authenticated;

-- 단계 문턱(오름차순, 최소 1) — 설정이 깨졌으면 기본값
create or replace function economy.pup_stage_points() returns int[]
language plpgsql stable security definer set search_path = public, economy as $$
declare
  v_raw jsonb := economy.setting('pup_stage_points');
  v int[];
begin
  if v_raw is not null and jsonb_typeof(v_raw) = 'array' and jsonb_array_length(v_raw) between 2 and 20 then
    select array_agg(greatest(x::int, 1) order by ord) into v
      from jsonb_array_elements_text(v_raw) with ordinality as t(x, ord);
    -- 오름차순이 아니면 쓰지 않는다
    if v is not null and not exists (select 1 from generate_subscripts(v, 1) i where i > 1 and v[i] <= v[i - 1]) then
      return v;
    end if;
  end if;
  return array[1, 3, 7, 12, 18, 24, 30];
end $$;
revoke all on function economy.pup_stage_points() from public;

-- 성장 → 단계(0 = 아직 밥을 받지 않은 알)
create or replace function economy.pup_stage_of(p_points int, p_stages int[]) returns int
language sql immutable as $$
  select count(*)::int from unnest(p_stages) s where s <= p_points
$$;
revoke all on function economy.pup_stage_of(int, int[]) from public;

-- 단계 보상 글('ITEM:ENERGY_DRINK' · 'BOX:FREE' · 'BOX:GIFT') — 없으면 null
create or replace function economy.pup_reward_of(p_stage int) returns text
language sql stable security definer set search_path = public, economy as $$
  select nullif(economy.setting('pup_stage_rewards') ->> p_stage::text, '')
$$;
revoke all on function economy.pup_reward_of(int) from public;

-- 다다른 단계 가운데 아직 주지 않은 보상을 준다(가입 시간이 지났을 때만). 새로 준 것 목록
create or replace function economy.pup_grant_due(p_user uuid, p_season int, p_stage int) returns jsonb
language plpgsql security definer set search_path = public, economy as $$
declare
  v_hours int := greatest(coalesce(economy.setting_num('pup_min_account_hours'), 24), 0)::int;
  v_created timestamptz;
  v_out jsonb := '[]'::jsonb;
  v_reward text;
  s int;
begin
  select p.created_at into v_created from public.profiles p where p.id = p_user;
  if coalesce(v_created, now()) > now() - make_interval(hours => v_hours) then
    return v_out;
  end if;
  for s in 1 .. p_stage loop
    v_reward := economy.pup_reward_of(s);
    continue when v_reward is null;
    insert into economy.pup_rewards (user_id, season, stage, reward) values (p_user, p_season, s, v_reward)
    on conflict do nothing;
    continue when not found;
    if v_reward like 'BOX:%' and substr(v_reward, 5) in ('FREE', 'GIFT') then
      perform economy.box_grant(p_user, 'PUP:' || p_season || ':' || s, substr(v_reward, 5), economy.game_day(now()));
    elsif v_reward like 'ITEM:%' and exists (select 1 from economy.item_kinds k where k.kind = substr(v_reward, 6)) then
      perform economy.item_add(p_user, substr(v_reward, 6), 1);
    end if;
    v_out := v_out || jsonb_build_object('stage', s, 'reward', v_reward);
  end loop;
  return v_out;
end $$;
revoke all on function economy.pup_grant_due(uuid, int, int) from public;

-- 지금 상태(읽기만) — 앱이 화면을 그린다
create or replace function economy.pup_view(p_user uuid) returns jsonb
language plpgsql stable security definer set search_path = public, economy as $$
declare
  v_day date := economy.game_day(now());
  v_stages int[] := economy.pup_stage_points();
  v_last int := v_stages[array_length(v_stages, 1)];
  v_hours int := greatest(coalesce(economy.setting_num('pup_min_account_hours'), 24), 0)::int;
  v economy.pup_state;
  v_created timestamptz;
  v_stage int;
  v_grown boolean;
  v_goal boolean;
  v_rewards jsonb;
  v_next int;
begin
  select * into v from economy.pup_state s where s.user_id = p_user;
  if not found then
    v.season := 1; v.points := 0; v.seasons_done := 0;
  end if;
  -- 어제 다 키웠으면 오늘 첫 밥이 새 시즌이다 — 그때까지는 다 자란 모습
  v_stage := economy.pup_stage_of(v.points, v_stages);
  v_grown := v.points >= v_last;
  v_goal := exists (select 1 from economy.goal_days g where g.user_id = p_user and g.day = v_day and g.met_at is not null);
  select p.created_at into v_created from public.profiles p where p.id = p_user;
  select coalesce(jsonb_agg(jsonb_build_object(
           'stage', i, 'at', v_stages[i], 'reward', economy.pup_reward_of(i),
           'got', exists (select 1 from economy.pup_rewards r where r.user_id = p_user and r.season = v.season and r.stage = i))
         order by i), '[]'::jsonb)
    into v_rewards
    from generate_series(1, array_length(v_stages, 1)) i;
  select min(x) into v_next from unnest(v_stages) x where x > v.points;
  return jsonb_build_object(
    'on', true,
    'day', v_day,
    'season', v.season,
    'points', v.points,
    'stage', v_stage,
    'stages', to_jsonb(v_stages),
    'next_at', v_next,
    'grown', v_grown,
    'fed_today', coalesce(v.last_meal = v_day, false),
    'snack_today', coalesce(v.last_snack = v_day, false),
    'goal_met', v_goal,
    -- 간식은 오늘 밥을 준 뒤 · 목표를 채웠고 · 아직 다 자라지 않았을 때
    'snack_ready', coalesce(v.last_meal = v_day, false) and coalesce(v.last_snack, date '1970-01-01') <> v_day and v_goal and not v_grown,
    'seasons_done', v.seasons_done,
    'rewards', v_rewards,
    'account_new', coalesce(v_created, now()) > now() - make_interval(hours => v_hours));
end $$;
revoke all on function economy.pup_view(uuid) from public;

create or replace function public.pup_me() returns jsonb
language plpgsql stable security definer set search_path = public, economy as $$
declare
  v_user uuid := auth.uid();
begin
  if v_user is null then
    raise exception '로그인이 필요합니다' using errcode = '28000';
  end if;
  if coalesce(economy.setting('pup_rule') #>> '{}', 'ON') <> 'ON' then
    return jsonb_build_object('on', false);
  end if;
  return economy.pup_view(v_user);
end $$;
revoke all on function public.pup_me() from public, anon;
grant execute on function public.pup_me() to authenticated;

-- 밥 주기 — 오늘 밥을 안 줬으면 밥, 줬으면(목표를 채웠을 때) 간식. 둘 다 했으면 아무것도 하지 않고 'fed' null
create or replace function public.pup_feed() returns jsonb
language plpgsql security definer set search_path = public, economy as $$
declare
  v_user uuid := auth.uid();
  v_day date := economy.game_day(now());
  v_stages int[] := economy.pup_stage_points();
  v_last int;
  v economy.pup_state;
  v_kind text;
  v_goal boolean;
  v_before int;
  v_new jsonb;
  v_completed boolean := false;
begin
  if v_user is null then
    raise exception '로그인이 필요합니다' using errcode = '28000';
  end if;
  if coalesce(economy.setting('pup_rule') #>> '{}', 'ON') <> 'ON' then
    return jsonb_build_object('on', false);
  end if;
  v_last := v_stages[array_length(v_stages, 1)];
  insert into economy.pup_state (user_id) values (v_user) on conflict do nothing;
  select * into v from economy.pup_state s where s.user_id = v_user for update;
  v_goal := exists (select 1 from economy.goal_days g where g.user_id = v_user and g.day = v_day and g.met_at is not null);

  if v.last_meal is distinct from v_day then
    v_kind := 'MEAL';
    -- 다 키운 스댕이 다음 첫 밥 — 새 시즌(배지는 다 키운 날 이미 셌다)
    if v.points >= v_last then
      v.season := v.season + 1;
      v.points := 0;
      v.last_snack := null;
    end if;
  elsif coalesce(v.last_snack, date '1970-01-01') <> v_day and v_goal and v.points < v_last then
    v_kind := 'SNACK';
  end if;

  if v_kind is null then
    -- 밀린 단계 보상(가입 24시간이 지난 뒤)을 먼저 주고 상태를 읽는다 — 받은 칸이 바로 "받음"으로
    v_new := economy.pup_grant_due(v_user, v.season, economy.pup_stage_of(v.points, v_stages));
    return economy.pup_view(v_user) || jsonb_build_object('fed', null,
      'reason', case when v.points >= v_last then 'grown' when not v_goal then 'goal' else 'done' end,
      'new_rewards', v_new);
  end if;

  v_before := v.points;
  v.points := least(v.points + 1, v_last);
  if v_before < v_last and v.points >= v_last then
    v.seasons_done := v.seasons_done + 1;
    v_completed := true;
  end if;
  insert into economy.pup_feeds (user_id, day, kind, season) values (v_user, v_day, v_kind, v.season)
  on conflict do nothing;
  update economy.pup_state set
    season = v.season,
    points = v.points,
    last_meal = case when v_kind = 'MEAL' then v_day else last_meal end,
    last_snack = case when v_kind = 'SNACK' then v_day else v.last_snack end,
    seasons_done = v.seasons_done,
    updated_at = now()
  where user_id = v_user;
  v_new := economy.pup_grant_due(v_user, v.season, economy.pup_stage_of(v.points, v_stages));
  return economy.pup_view(v_user) || jsonb_build_object(
    'fed', v_kind,
    'stage_before', economy.pup_stage_of(v_before, v_stages),
    'completed', v_completed,
    'new_rewards', v_new);
end $$;
revoke all on function public.pup_feed() from public, anon;
grant execute on function public.pup_feed() to authenticated;
