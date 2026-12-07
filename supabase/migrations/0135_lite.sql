-- 0135 — StepUp 라이트(LITE) 1차: 라이트 계정 · 기본 신발 · 러닝 · 포인트 · 라이트 번개 (2026-12-01)
--
-- 사용자와 정한 것(CLAUDE.md "라이트 / 프로"):
--   지금까지 만든 것이 프로(NFT 신발 · SUP · 뽑기 · 아이템 · 지갑). 라이트는 블록체인 없이 — 같은 구글 로그인(같은 auth 사용자) 아래
--   따로 쓰는 계정이다. 기록 · 포인트 · 신발이 섞이지 않게 라이트 것은 라이트 표에만 적는다(walk_sessions · 원장 · market_sneakers 를 건드리지 않는다).
--   - 포인트(P) — 러닝 걸음 lite_steps_per_point(30)보마다 1P. 하루(한국 날짜, 러닝 시작 기준) 최대는 신은 신발 레벨의 하루 최대
--     round(lite_cap_lv1(60) + (lite_cap_lv20(160) − 60) × (L − 1) / 19).
--   - 신발 — 능력치 없음 · 레벨만(Lv1 ~ lite_max_level 20). 유효 러닝의 걸음이 신은 신발에 쌓이고 lite_steps_per_level(20,000)마다 1레벨.
--     지금은 가입 때 주는 기본 신발(BASIC) 하나뿐.
--   - 러닝 하나의 포인트 = min(floor(걸음 / 30), 그날 남은 하루 최대). 레벨업은 그 러닝 뒤 — 그 러닝의 하루 최대는 올릴 때의 레벨.
--   - 번개러닝은 라이트끼리 — posts.edition 'LITE'. 프로 쪽 목록 · 피드 · 명단(post_feed · flash_roster 는 RLS)은 라이트 글을 보지 않는다.
--     대기실 · 출발(party_*)은 예전 것 그대로. 라이트 번개 러닝은 lite_record_run(flash_post_id)으로만 — 함께 달리기 보너스 · SUP 없음.
-- 끄기: update public.economy_settings set value = 'false' where key = 'lite_enabled';  (라이트 함수가 모두 거절 — 42501 lite_disabled)
-- 계정을 지우면(account_delete) 라이트 표도 auth.users 에서 cascade 로 함께 지워진다. 라이트 계정만 지우기는 lite_account_delete(프로는 그대로).
-- 라이트 번개 방은 프로의 일을 하지 않는다 — 체인 기록(PARTY_START · FLASH_RUN) 없음, 프로 러닝을 그 방에 묶지 않는다(party_for).

insert into public.economy_settings (key, value) values
  ('lite_enabled', 'true'),
  ('lite_steps_per_point', '30'),
  ('lite_cap_lv1', '60'),
  ('lite_cap_lv20', '160'),
  ('lite_steps_per_level', '20000'),
  ('lite_max_level', '20')
on conflict (key) do nothing;

-- ── 표 ─────────────────────────────────────────────────────────────

-- 라이트 계정 — 사람마다 한 줄. 포인트는 원장(economy.lite_points)의 합을 함께 적어 둔다
create table if not exists public.lite_accounts (
  user_id uuid primary key references auth.users (id) on delete cascade,
  points bigint not null default 0 check (points >= 0),
  total_m double precision not null default 0 check (total_m >= 0),
  runs int not null default 0 check (runs >= 0),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.lite_accounts enable row level security;
comment on table public.lite_accounts is '라이트 계정 — 포인트 · 누적 거리 · 유효 러닝 수. 앱은 lite_* 함수로만 쓴다 (0135)';

-- 라이트 신발 — 능력치 없음 · 레벨만. 신은 신발은 사람마다 하나
create table if not exists public.lite_shoes (
  id bigserial primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  model text not null default 'BASIC' check (length(model) between 1 and 40),
  level int not null default 1 check (level >= 1),
  steps_in_level int not null default 0 check (steps_in_level >= 0),
  total_steps bigint not null default 0 check (total_steps >= 0),
  worn boolean not null default false,
  created_at timestamptz not null default now()
);
alter table public.lite_shoes enable row level security;
create unique index if not exists lite_shoes_worn_one on public.lite_shoes (user_id) where worn;
create index if not exists lite_shoes_user on public.lite_shoes (user_id);
comment on table public.lite_shoes is '라이트 신발 — 레벨 · 이번 레벨에서 쌓은 걸음. 신은 신발만 자란다 (0135)';

-- 라이트 러닝 — client_id 로 한 번만(다시 보내면 같은 답 — answer)
create table if not exists public.lite_runs (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  client_id text not null check (length(client_id) between 1 and 64),
  started_at timestamptz not null,
  ended_at timestamptz not null,
  day date not null,
  active_sec int not null check (active_sec >= 0),
  steps int not null check (steps >= 0),
  distance_m double precision not null check (distance_m >= 0),
  route text,
  flash_post_id bigint references public.posts (id) on delete set null,
  shoe_id bigint references public.lite_shoes (id) on delete set null,
  points int not null default 0 check (points >= 0),
  verdict text not null check (verdict in ('OK', 'VOID')),
  reason text not null default '',
  level_before int,
  level_after int,
  answer jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  unique (user_id, client_id)
);
alter table public.lite_runs enable row level security;
create index if not exists lite_runs_user_started on public.lite_runs (user_id, started_at desc);
create index if not exists lite_runs_user_day on public.lite_runs (user_id, day) where verdict = 'OK';
comment on table public.lite_runs is '라이트 러닝 — 프로 walk_sessions 와 따로. 판정 OK | VOID(0P · 신발 안 자람, 까닭 reason) (0135)';

-- 라이트 포인트 원장 — 러닝마다 한 줄(ref 'run:<러닝>'). 앱은 읽지 않는다
create table if not exists economy.lite_points (
  id bigserial primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  delta int not null,
  kind text not null check (kind in ('RUN')),
  ref text not null unique,
  created_at timestamptz not null default now()
);
alter table economy.lite_points enable row level security;
create index if not exists lite_points_user on economy.lite_points (user_id, created_at desc);

-- 앱 역할은 제 줄을 읽기만 — 쓰기는 lite_* 함수로만
revoke all on public.lite_accounts, public.lite_shoes, public.lite_runs from public, anon, authenticated;
revoke all on economy.lite_points from public, anon, authenticated;
revoke all on sequence public.lite_shoes_id_seq from public, anon, authenticated;
grant select on public.lite_accounts, public.lite_shoes, public.lite_runs to authenticated;

drop policy if exists lite_accounts_select_own on public.lite_accounts;
create policy lite_accounts_select_own on public.lite_accounts for select to authenticated
  using ((select auth.uid()) = user_id);
drop policy if exists lite_shoes_select_own on public.lite_shoes;
create policy lite_shoes_select_own on public.lite_shoes for select to authenticated
  using ((select auth.uid()) = user_id);
drop policy if exists lite_runs_select_own on public.lite_runs;
create policy lite_runs_select_own on public.lite_runs for select to authenticated
  using ((select auth.uid()) = user_id);

-- ── 번개러닝: 글의 판 ─────────────────────────────────────────────────

alter table public.posts add column if not exists edition text not null default 'PRO';
do $$ begin
  alter table public.posts add constraint posts_edition_check check (edition in ('PRO', 'LITE'));
exception when duplicate_object then null; end $$;
create index if not exists posts_lite_flash on public.posts (meet_at) where edition = 'LITE' and category = 'FLASH';

-- 프로 쪽 읽기(post_feed · flash_roster · 크루 게시판 — 모두 RLS)는 프로 글만. 라이트 글은 lite_flash_list 로만 본다
drop policy if exists posts_select_visible on public.posts;
create policy posts_select_visible on public.posts for select
  using (edition = 'PRO' and public.is_crew_member(crew_id));

-- 댓글 · 좋아요 · 참가자 정책이 읽는 "볼 수 있는 글"도 프로 글만(라이트 번개에 프로에서 댓글 · 좋아요를 달지 않게)
create or replace function public.can_see_post(p_post bigint)
 returns boolean
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select exists (
    select 1 from public.posts p
     where p.id = p_post and p.edition = 'PRO' and public.is_crew_member(p.crew_id)
  )
$function$;

-- ── 안쪽 함수 ─────────────────────────────────────────────────────────

-- 라이트가 켜져 있는가 — 설정이 없으면 켜짐
create or replace function economy.lite_on() returns boolean
language sql stable security definer set search_path = public, economy as $$
  select coalesce(economy.setting('lite_enabled') #>> '{}', 'true') not in ('false', '0')
$$;
revoke all on function economy.lite_on() from public, anon, authenticated;

-- 로그인 · 스위치 — 라이트 앱 함수의 첫 줄
create or replace function economy.lite_assert() returns uuid
language plpgsql stable security definer set search_path = public, economy as $$
declare v_user uuid := auth.uid();
begin
  if v_user is null then
    raise exception '로그인이 필요합니다' using errcode = '28000';
  end if;
  if not economy.lite_on() then
    raise exception 'lite_disabled' using errcode = '42501', detail = '라이트는 지금 쉬고 있어요';
  end if;
  return v_user;
end $$;
revoke all on function economy.lite_assert() from public, anon, authenticated;

-- 셈 값(설정이 깨졌으면 기본값)
create or replace function economy.lite_steps_per_point() returns int
language sql stable security definer set search_path = public, economy as $$
  select greatest(coalesce(economy.setting_num('lite_steps_per_point'), 30), 1)::int
$$;
revoke all on function economy.lite_steps_per_point() from public, anon, authenticated;

create or replace function economy.lite_steps_per_level() returns int
language sql stable security definer set search_path = public, economy as $$
  select greatest(coalesce(economy.setting_num('lite_steps_per_level'), 20000), 1)::int
$$;
revoke all on function economy.lite_steps_per_level() from public, anon, authenticated;

create or replace function economy.lite_max_level() returns int
language sql stable security definer set search_path = public, economy as $$
  select greatest(coalesce(economy.setting_num('lite_max_level'), 20), 1)::int
$$;
revoke all on function economy.lite_max_level() from public, anon, authenticated;

-- 레벨 L 의 하루 최대 = round(Lv1 값 + (Lv20 값 − Lv1 값) × (L − 1) / 19)
create or replace function economy.lite_cap(p_level int) returns int
language sql stable security definer set search_path = public, economy as $$
  select greatest(round(
           coalesce(economy.setting_num('lite_cap_lv1'), 60)
           + (coalesce(economy.setting_num('lite_cap_lv20'), 160) - coalesce(economy.setting_num('lite_cap_lv1'), 60))
             * (greatest(coalesce(p_level, 1), 1) - 1)::numeric / 19), 0)::int
$$;
revoke all on function economy.lite_cap(int) from public, anon, authenticated;

-- 라이트 계정 + 기본 신발 — 없으면 만든다(여러 번 불러도 하나). 계정 줄을 잠근 채 돌아온다(같은 사람의 올리기가 줄을 선다)
create or replace function economy.lite_ensure(p_user uuid) returns void
language plpgsql security definer set search_path = public, economy as $$
begin
  insert into public.lite_accounts (user_id) values (p_user) on conflict (user_id) do nothing;
  perform 1 from public.lite_accounts a where a.user_id = p_user for update;
  if not exists (select 1 from public.lite_shoes s where s.user_id = p_user) then
    insert into public.lite_shoes (user_id, model, worn) values (p_user, 'BASIC', true);
  elsif not exists (select 1 from public.lite_shoes s where s.user_id = p_user and s.worn) then
    -- 신은 신발이 없다(지금은 생기지 않는 일) — 가장 먼저 받은 신발을 신는다
    update public.lite_shoes set worn = true
     where id = (select s.id from public.lite_shoes s where s.user_id = p_user order by s.id limit 1);
  end if;
end $$;
revoke all on function economy.lite_ensure(uuid) from public, anon, authenticated;

-- 그날(한국 날짜) 받은 포인트
create or replace function economy.lite_day_points(p_user uuid, p_day date) returns int
language sql stable security definer set search_path = public, economy as $$
  select coalesce(sum(r.points), 0)::int from public.lite_runs r
   where r.user_id = p_user and r.day = p_day and r.verdict = 'OK'
$$;
revoke all on function economy.lite_day_points(uuid, date) from public, anon, authenticated;

-- 라이트 내 상태(lite_me 의 모양)
create or replace function economy.lite_view(p_user uuid) returns json
language plpgsql stable security definer set search_path = public, economy as $$
declare
  a public.lite_accounts;
  s public.lite_shoes;
  v_max int := economy.lite_max_level();
begin
  select * into a from public.lite_accounts x where x.user_id = p_user;
  if not found then
    return json_build_object('joined', false, 'points', 0, 'total_m', 0, 'runs', 0,
                             'today_points', 0, 'today_cap', 0, 'shoe', null);
  end if;
  select * into s from public.lite_shoes x where x.user_id = p_user and x.worn;
  return json_build_object(
    'joined', true,
    'points', a.points,
    'total_m', round(a.total_m)::bigint,
    'runs', a.runs,
    'today_points', economy.lite_day_points(p_user, economy.game_day(now())),
    'today_cap', economy.lite_cap(coalesce(s.level, 1)),
    'shoe', case when s.id is null then null else json_build_object(
      'id', s.id,
      'model', s.model,
      'level', least(s.level, v_max),
      'max_level', v_max,
      'steps_in_level', case when s.level >= v_max then 0 else s.steps_in_level end,
      'steps_per_level', economy.lite_steps_per_level(),
      'cap', economy.lite_cap(s.level)) end);
end $$;
revoke all on function economy.lite_view(uuid) from public, anon, authenticated;

-- 러닝 한 줄(lite_runs · lite_run 의 모양)
create or replace function economy.lite_run_json(r public.lite_runs, p_detail boolean) returns jsonb
language sql stable security definer set search_path = public, economy as $$
  select jsonb_build_object(
    'id', r.id,
    'started_at', r.started_at,
    'ended_at', r.ended_at,
    'active_sec', r.active_sec,
    'steps', r.steps,
    'distance_m', round(r.distance_m::numeric, 1),
    'points', r.points,
    'flash', r.flash_post_id is not null,
    'flash_post_id', r.flash_post_id,
    'verdict', r.verdict)
    || case when p_detail then jsonb_build_object('route', coalesce(r.route, ''), 'reason', r.reason,
                                                  'level_before', r.level_before, 'level_after', r.level_after)
            else '{}'::jsonb end
$$;
revoke all on function economy.lite_run_json(public.lite_runs, boolean) from public, anon, authenticated;

-- ── 앱 함수 ─────────────────────────────────────────────────────────

-- 라이트 시작 — 계정 + 기본 신발(BASIC · Lv1 · 신음). 여러 번 불러도 하나
create or replace function public.lite_join() returns json
language plpgsql security definer set search_path = public, economy as $$
declare v_user uuid := economy.lite_assert();
begin
  perform economy.lite_ensure(v_user);
  return economy.lite_view(v_user);
end $$;
revoke all on function public.lite_join() from public, anon;
grant execute on function public.lite_join() to authenticated;

-- 라이트 내 상태 — 읽기만(계정을 만들지 않는다 — 없으면 joined false)
create or replace function public.lite_me() returns json
language plpgsql stable security definer set search_path = public, economy as $$
declare v_user uuid := economy.lite_assert();
begin
  return economy.lite_view(v_user);
end $$;
revoke all on function public.lite_me() from public, anon;
grant execute on function public.lite_me() to authenticated;

-- 라이트 러닝 올리기
--   p = {client_id, started_at, ended_at, active_sec, steps, distance_m, route?, flash_post_id?}
--   → {ok, run_id, points, today_points, today_cap, level, level_up, verdict, reason}
--   today_points · today_cap 은 그 러닝의 날(한국 날짜, 시작 기준) — today_cap 은 올린 뒤 레벨의 하루 최대.
--   모양이 틀린 요청은 22023(기록하지 않는다), 셈이 맞지 않는 러닝은 VOID 로 적는다(0P · 신발 안 자람, reason 한 문장).
--   route 는 프로 record_session 과 같은 글 "위도,경도,밀리초;…"(없으면 비움).
create or replace function public.lite_record_run(p jsonb) returns json
language plpgsql security definer set search_path = public, economy as $$
declare
  v_user uuid := economy.lite_assert();
  v_client text;
  v_start timestamptz;
  v_end timestamptz;
  v_active int;
  v_steps int;
  v_dist double precision;
  v_route text;
  v_flash bigint;
  v_old public.lite_runs;
  v_shoe public.lite_shoes;
  v_signup timestamptz;
  v_dur double precision;
  v_motion record;
  v_sum record;
  v_verdict text := 'OK';
  v_reason text := '';
  v_day date;
  v_used int;
  v_cap int;
  v_points int := 0;
  v_level int;
  v_left int;
  v_max int := economy.lite_max_level();
  v_spl int := economy.lite_steps_per_level();
  v_run_id uuid := gen_random_uuid();
  v_answer jsonb;
begin
  if p is null or jsonb_typeof(p) <> 'object' then
    raise exception 'run_invalid' using errcode = '22023', detail = '러닝 기록을 읽지 못했어요';
  end if;
  begin
    v_client := btrim(p ->> 'client_id');
    v_start := (p ->> 'started_at')::timestamptz;
    v_end := (p ->> 'ended_at')::timestamptz;
    v_active := floor((p ->> 'active_sec')::numeric)::int;
    v_steps := floor((p ->> 'steps')::numeric)::int;
    v_dist := coalesce((p ->> 'distance_m')::double precision, 0);
    v_route := nullif(btrim(coalesce(p ->> 'route', '')), '');
    v_flash := (p ->> 'flash_post_id')::bigint;
  exception when others then
    raise exception 'run_invalid' using errcode = '22023', detail = '러닝 기록을 읽지 못했어요';
  end;
  if v_client is null or length(v_client) not between 1 and 64
     or v_start is null or v_end is null or v_active is null or v_steps is null
     or v_active < 0 or v_steps < 0 or v_dist < 0 or v_dist = 'NaN'::double precision or v_dist = 'Infinity'::double precision then
    raise exception 'run_invalid' using errcode = '22023', detail = '러닝 기록을 읽지 못했어요';
  end if;
  if length(coalesce(v_route, '')) > 2000000 then
    raise exception 'route_too_long' using errcode = '22023', detail = '경로가 너무 길어요';
  end if;

  -- 계정을 만들고(없으면) 잠근다 — 같은 사람의 올리기가 줄을 선다(하루 최대 · 레벨을 두 번 세지 않게)
  perform economy.lite_ensure(v_user);

  -- 같은 러닝을 다시 보냈다 — 그때의 답
  select * into v_old from public.lite_runs r where r.user_id = v_user and r.client_id = v_client;
  if found then
    return v_old.answer::json;
  end if;

  -- 라이트 번개 글만 붙인다(아니면 혼자 러닝으로 적는다)
  if v_flash is not null and not exists (
       select 1 from public.posts x where x.id = v_flash and x.edition = 'LITE' and x.category = 'FLASH') then
    v_flash := null;
  end if;

  select coalesce(pr.created_at, u.created_at) into v_signup
    from auth.users u left join public.profiles pr on pr.id = u.id
   where u.id = v_user;
  v_dur := extract(epoch from v_end - v_start);

  if v_end <= v_start then
    v_verdict := 'VOID'; v_reason := '끝난 시각이 시작한 시각보다 앞서 있어요';
  elsif v_end > now() + interval '2 minutes' then
    v_verdict := 'VOID'; v_reason := '기기 시계가 맞지 않아 기록을 확인하지 못했어요';
  elsif v_dur > 6 * 3600 then
    v_verdict := 'VOID'; v_reason := '6시간이 넘는 러닝은 포인트를 받지 못해요';
  elsif v_signup is not null and v_start < v_signup - interval '10 minutes' then
    v_verdict := 'VOID'; v_reason := '가입하기 전에 시작한 러닝이에요';
  elsif v_active > v_dur + 1 then
    v_verdict := 'VOID'; v_reason := '달린 시간이 러닝 시간보다 길게 적혀 있어요';
  elsif v_steps > v_active * 4 then
    v_verdict := 'VOID'; v_reason := '달린 시간에 비해 걸음이 너무 많아요';
  elsif v_dist > 0 and v_dist / greatest(v_active, 1) * 3.6 > 25 then
    v_verdict := 'VOID'; v_reason := '평균 속도가 사람이 달리는 범위를 넘었어요';
  end if;

  -- 경로가 있으면 프로와 같은 눈으로 본다 — 시속 25km 넘는 구간이 30초 · 150m 넘게 이어졌는가, 경로 시각이 러닝 안인가
  if v_verdict = 'OK' and v_route is not null then
    select * into v_sum from economy.track_summary(v_route);
    select * into v_motion from economy.track_motion(v_route);
    if v_motion.over_sec >= economy.fx('overspeed_min_sec', 30) and v_motion.over_m >= economy.fx('overspeed_min_m', 150) then
      v_verdict := 'VOID'; v_reason := '속도가 너무 빠른 구간이 있었어요';
    elsif v_sum.first_at is not null and (
            v_sum.first_at < (extract(epoch from v_start) * 1000)::bigint - 60000
            or v_sum.last_at > (extract(epoch from v_end) * 1000)::bigint + 60000) then
      v_verdict := 'VOID'; v_reason := '경로의 시각이 러닝 시간과 맞지 않아요';
    end if;
  end if;

  -- 같은 시간에 이미 받은 러닝이 있다
  if v_verdict = 'OK' and exists (
       select 1 from public.lite_runs r
        where r.user_id = v_user and r.verdict = 'OK' and r.started_at < v_end and r.ended_at > v_start) then
    v_verdict := 'VOID'; v_reason := '같은 시간에 올린 다른 러닝이 있어요';
  end if;

  v_day := economy.game_day(v_start);
  select * into v_shoe from public.lite_shoes s where s.user_id = v_user and s.worn for update;
  v_level := least(coalesce(v_shoe.level, 1), v_max);
  v_cap := economy.lite_cap(v_level);
  v_used := economy.lite_day_points(v_user, v_day);

  if v_verdict = 'OK' then
    v_points := least(v_steps / economy.lite_steps_per_point(), greatest(v_cap - v_used, 0));

    -- 신은 신발이 자란다 — 끝 레벨에서 멈춘다
    if v_level < v_max then
      v_left := v_shoe.steps_in_level + v_steps;
      while v_left >= v_spl and v_level < v_max loop
        v_level := v_level + 1;
        v_left := v_left - v_spl;
      end loop;
      if v_level >= v_max then
        v_left := 0;
      end if;
    else
      v_left := 0;
    end if;
    update public.lite_shoes set level = v_level, steps_in_level = v_left, total_steps = total_steps + v_steps
     where id = v_shoe.id;

    update public.lite_accounts
       set points = points + v_points, total_m = total_m + v_dist, runs = runs + 1, updated_at = now()
     where user_id = v_user;
    insert into economy.lite_points (user_id, delta, kind, ref) values (v_user, v_points, 'RUN', 'run:' || v_run_id);
  end if;

  v_answer := jsonb_build_object(
    'ok', true,
    'run_id', v_run_id,
    'points', v_points,
    'today_points', v_used + v_points,
    'today_cap', economy.lite_cap(v_level),
    'level', v_level,
    'level_up', v_level > least(coalesce(v_shoe.level, 1), v_max),
    'verdict', v_verdict,
    'reason', v_reason);

  insert into public.lite_runs (id, user_id, client_id, started_at, ended_at, day, active_sec, steps, distance_m, route,
                                flash_post_id, shoe_id, points, verdict, reason, level_before, level_after, answer)
  values (v_run_id, v_user, v_client, v_start, v_end, v_day, v_active, v_steps, v_dist, v_route,
          v_flash, v_shoe.id, v_points, v_verdict, v_reason, least(coalesce(v_shoe.level, 1), v_max), v_level, v_answer);
  return v_answer::json;
end $$;
revoke all on function public.lite_record_run(jsonb) from public, anon;
grant execute on function public.lite_record_run(jsonb) to authenticated;

-- 라이트 러닝 목록 — 최근 것부터(p_before 보다 앞 것)
create or replace function public.lite_runs(p_limit int default 30, p_before timestamptz default null) returns json
language plpgsql stable security definer set search_path = public, economy as $$
declare v_user uuid := economy.lite_assert();
begin
  return coalesce((
    select json_agg(economy.lite_run_json(r, false) order by r.started_at desc, r.id)
      from (select * from public.lite_runs x
             where x.user_id = v_user and (p_before is null or x.started_at < p_before)
             order by x.started_at desc, x.id
             limit least(greatest(coalesce(p_limit, 30), 1), 100)) r), '[]'::json);
end $$;
revoke all on function public.lite_runs(int, timestamptz) from public, anon;
grant execute on function public.lite_runs(int, timestamptz) to authenticated;

-- 라이트 러닝 하나 — 목록 칸 + route · reason
create or replace function public.lite_run(p_id uuid) returns json
language plpgsql stable security definer set search_path = public, economy as $$
declare
  v_user uuid := economy.lite_assert();
  r public.lite_runs;
begin
  select * into r from public.lite_runs x where x.id = p_id and x.user_id = v_user;
  if not found then
    raise exception 'run_not_found' using errcode = '22023', detail = '러닝 기록을 찾지 못했어요';
  end if;
  return economy.lite_run_json(r, true)::json;
end $$;
revoke all on function public.lite_run(uuid) from public, anon;
grant execute on function public.lite_run(uuid) to authenticated;

-- 라이트 번개 목록 — 앞으로 열릴 번개 + 내가 든(연) 번개는 모이는 시각 뒤 60분까지(대기실이 열려 있는 동안 — 0117).
-- 칸은 프로 post_feed 줄과 같다 + edition · party_id(지금 열린 대기실) · party_status
create or replace function public.lite_flash_list() returns json
language plpgsql stable security definer set search_path = public, economy as $$
declare v_user uuid := economy.lite_assert();
begin
  return coalesce((
    select json_agg(row_to_json(t) order by t.meet_at, t.id)
      from (
        select p.id, p.category, p.crew_id, p.author_id,
               coalesce(pr.display_name, '러너') as author,
               p.title, p.body, p.place, p.lat, p.lng, p.distance_km, p.meet_at, p.capacity, p.created_at,
               (select count(*) from public.post_likes l where l.post_id = p.id) as likes,
               (select count(*) from public.comments c where c.post_id = p.id) as comment_count,
               (select count(*) from public.flash_participants f where f.post_id = p.id) as joined_count,
               false as liked,
               exists (select 1 from public.flash_participants f where f.post_id = p.id and f.user_id = v_user) as joined,
               p.author_id = v_user as mine,
               p.place_address, p.run_started_at, p.run_ended_at, p.run_distance_m, p.run_duration_s, p.run_route,
               p.run_mode,
               p.edition,
               q.id as party_id,
               q.status as party_status
          from public.posts p
          left join public.profiles pr on pr.id = p.author_id
          left join lateral (
            select x.id, x.status from public.parties x
             where x.flash_post_id = p.id and x.status <> 'FINISHED'
             order by x.created_at desc, x.id desc limit 1) q on true
         where p.edition = 'LITE' and p.category = 'FLASH' and p.meet_at is not null
           and (p.meet_at > now()
                or (p.meet_at > now() - interval '60 minutes'
                    and (p.author_id = v_user
                         or exists (select 1 from public.flash_participants f where f.post_id = p.id and f.user_id = v_user))))
           and not public.is_blocked(p.author_id)
           and not public.is_hidden('POST', p.id::text)
         order by p.meet_at, p.id
         limit 50) t), '[]'::json);
end $$;
revoke all on function public.lite_flash_list() from public, anon;
grant execute on function public.lite_flash_list() to authenticated;

-- 라이트 번개 열기 — 프로 flash_open_quick(0132)과 같은 길(랜선 번개 글 + 대기실), 글의 판만 LITE.
--   p_lead_min 출발까지 분(3 ~ 60, 없으면 flash_quick_lead_min) · p_title 없으면 "<이름>님의 번개러닝".
--   같은 요청 번호면 같은 글 · 방 → {post_id, party_id}
create or replace function public.lite_flash_open(p_request uuid, p_lead_min int default null, p_title text default null)
returns json
language plpgsql security definer set search_path = public, economy as $$
declare
  v_user uuid := economy.lite_assert();
  v_post bigint;
  v_party bigint;
  v_title text := nullif(left(btrim(coalesce(p_title, '')), 40), '');
  v_lead int := least(greatest(coalesce(p_lead_min, economy.fx('flash_quick_lead_min', 10)::int), 3), 60);
begin
  if p_request is null then
    raise exception 'request_required' using errcode = '22023';
  end if;
  perform economy.lite_ensure(v_user);
  -- 프로 글에 쓴 요청 번호를 다시 쓰지 않는다
  if exists (select 1 from public.posts x where x.author_id = v_user and x.client_key = p_request and x.edition <> 'LITE') then
    raise exception 'request_used' using errcode = '22023', detail = '다시 시도해 주세요';
  end if;
  if v_title is null then
    select coalesce(nullif(btrim(pr.display_name), ''), '러너') || '님의 번개러닝' into v_title
      from public.profiles pr where pr.id = v_user;
  end if;
  v_post := public.post_create('FLASH', null, coalesce(v_title, '번개러닝'), '', '', 0,
                               now() + make_interval(mins => v_lead),
                               greatest(economy.fx('flash_quick_capacity', 10), 2)::int, null, null, p_request, 'REMOTE');
  update public.posts set edition = 'LITE' where id = v_post and edition <> 'LITE';
  v_party := public.party_open(null, v_post);
  -- 프로 바로 열기(0132)와 같이 — 출발 시각에 저절로 출발 · 준비 마감(같은 글로 뒤에 여는 방도 이어받는다)
  update public.parties set auto_start = true where id = v_party and not auto_start;
  return json_build_object('post_id', v_post, 'party_id', v_party);
end $$;
revoke all on function public.lite_flash_open(uuid, int, text) from public, anon;
grant execute on function public.lite_flash_open(uuid, int, text) to authenticated;

-- 번개 참가 — 0011 본문 그대로 + 라이트 번개는 라이트 계정이 있는 사람만(번개는 라이트끼리)
create or replace function public.join_flash(p_post_id bigint)
 returns integer
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_user uuid := auth.uid();
  v_capacity int;
  v_meet_at timestamptz;
  v_crew uuid;
  v_edition text;
  v_count int;
begin
  if v_user is null then
    raise exception '로그인이 필요합니다' using errcode = '28000';
  end if;

  -- 이 글을 잠근다. 두 사람이 마지막 한 자리를 동시에 노리면, 잠그지 않는 한
  -- 둘 다 "아직 자리 있음"을 보고 둘 다 들어간다. 정원 10명인 모임에 11명이
  -- 나타나는 일은 그렇게 생긴다.
  select p.capacity, p.meet_at, p.crew_id, p.edition
    into v_capacity, v_meet_at, v_crew, v_edition
    from public.posts p
   where p.id = p_post_id and p.category = 'FLASH'
     for update;

  if not found then
    raise exception '번개러닝 글을 찾을 수 없습니다' using errcode = '22023';  -- 4xx 로 가야 앱이 이유를 보여 준다(P0002 는 500)
  end if;
  if not public.is_crew_member(v_crew) then
    raise exception '이 크루의 멤버가 아닙니다' using errcode = '42501';
  end if;
  -- 0135: 라이트 번개는 라이트에서만
  if v_edition = 'LITE' and not exists (select 1 from public.lite_accounts a where a.user_id = v_user) then
    raise exception 'lite_only' using errcode = '42501', detail = '라이트에서 열린 번개러닝이에요';
  end if;
  if v_meet_at is not null and v_meet_at < now() then
    raise exception '이미 지난 모임입니다' using errcode = '23514';
  end if;

  insert into public.flash_participants (post_id, user_id)
  values (p_post_id, v_user)
  on conflict do nothing;

  select count(*) into v_count
    from public.flash_participants f where f.post_id = p_post_id;

  -- 정원 0 은 제한 없음이다.
  if v_capacity > 0 and v_count > v_capacity then
    raise exception '정원이 찼습니다 (%명)', v_capacity using errcode = '23514';
  end if;

  return v_count;
end;
$function$;

-- ══════════════════════════════════════════════════════════════════
-- 점검 고침(2026-12-01 라이트 점검) — 라이트 번개 방은 프로의 일을 하지 않는다 · 라이트 계정만 지우기
-- ══════════════════════════════════════════════════════════════════

-- 라이트 번개 글의 방인가 — 방(parties)은 글(flash_post_id, 글을 지우면 방도 cascade)의 판을 따른다
create or replace function economy.party_is_lite(p_party bigint) returns boolean
language sql stable security definer set search_path = public, economy as $$
  select exists (
    select 1 from public.parties q join public.posts p on p.id = q.flash_post_id
     where q.id = p_party and p.edition = 'LITE')
$$;
revoke all on function economy.party_is_lite(bigint) from public, anon, authenticated;

-- 체인 기록: 방 출발(PARTY_START) — 0078 본문 그대로 + 라이트 번개 방은 남기지 않는다(라이트는 블록체인 없음 · 하루 체인 몫도 쓰지 않는다)
create or replace function economy.chain_activity_on_party_start() returns trigger
language plpgsql security definer set search_path = public, economy as $$
begin
  if new.status <> 'COUNTDOWN' or old.status = 'COUNTDOWN' then
    return null;
  end if;
  if new.flash_post_id is not null
     and exists (select 1 from public.posts p where p.id = new.flash_post_id and p.edition = 'LITE') then
    return null;
  end if;
  perform economy.activity_enqueue('PARTY_START', 'party_start:' || new.id, new.host_id,
    economy.game_day(coalesce(new.starts_at, now())),
    jsonb_build_object('party_id', new.id, 'crew_id', new.crew_id));
  return null;
end $$;
revoke all on function economy.chain_activity_on_party_start() from public;

-- 체인 기록: 번개 출석(FLASH_RUN) — 0078 본문 그대로 + 라이트 번개 방은 남기지 않는다
create or replace function economy.chain_activity_on_party_run() returns trigger
language plpgsql security definer set search_path = public, economy as $$
declare
  v_flash bigint;
  v_n int;
begin
  select p.flash_post_id into v_flash from public.parties p where p.id = new.party_id;
  if v_flash is null then
    return null;
  end if;
  if exists (select 1 from public.posts x where x.id = v_flash and x.edition = 'LITE') then
    return null;
  end if;
  select count(*)::int into v_n from public.party_runs r where r.party_id = new.party_id;
  if v_n < 2 then
    return null;
  end if;
  perform economy.activity_enqueue('FLASH_RUN', 'flash:' || new.party_id || ':' || new.user_id, new.user_id,
    economy.game_day(new.starts_at),
    jsonb_build_object('party_id', new.party_id, 'together', v_n));
  return null;
end $$;
revoke all on function economy.chain_activity_on_party_run() from public;

-- 프로 러닝이 묶일 방 — 0117 본문 그대로 + 라이트 번개 방은 건너뛴다. 같은 사람이 라이트 번개 방에서 출발한 무렵에 올린 프로 러닝이
-- 그 방의 러닝(번개 인원 보너스 · 함께 달린 사람 · 번개 보너스 한 번)으로 정산되지 않게. 두 칸짜리(0109)는 이것을 부른다
CREATE OR REPLACE FUNCTION economy.party_for(p_user uuid, p_started_at timestamp with time zone, p_ended_at timestamp with time zone, OUT party_id bigint, OUT size integer)
 RETURNS record
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with recursive p as (
    select r.party_id, r.starts_at from public.party_runs r
     where r.user_id = p_user
       -- 0117: 출발 2분 앞 ~ 3분 뒤에 시작한 러닝만 그 방의 러닝이다(예전 ±10분 — 출발을 놓친 뒤 혼자 시작한 러닝이 크루 러닝으로 정산됐다).
       -- 앱은 2분 넘게 늦은 출발을 켜지 않는다(LATE_START). 폰 시계 차이 몇십 초까지 넉넉히
       and r.starts_at between p_started_at - interval '3 minutes'
                           and p_started_at + interval '2 minutes'
       and (p_ended_at is null or r.starts_at < p_ended_at + interval '1 minute')
       -- 0135: 라이트 번개 방은 프로 러닝의 방이 아니다(라이트 러닝은 lite_record_run 으로만 오른다)
       and not exists (
         select 1 from public.parties q join public.posts x on x.id = q.flash_post_id
          where q.id = r.party_id and x.edition = 'LITE')
     order by abs(extract(epoch from (r.starts_at - p_started_at)))
     limit 1),
  e as (
    select n.user_a, n.user_b
      from public.party_near n join p on n.party_id = p.party_id
     where n.last_at >= p.starts_at + interval '2 minutes'),
  g(u) as (
    select p_user
    union
    select case when e.user_a = g.u then e.user_b else e.user_a end
      from e join g on g.u = e.user_a or g.u = e.user_b)
  select p.party_id,
         case when coalesce(economy.setting('party_bonus_rule') #>> '{}', 'ALL') = 'ALL'
              then greatest((select count(*)::int from public.party_runs r where r.party_id = p.party_id), 1)
              else (select count(*)::int from g) end
    from p
$function$;
revoke all on function economy.party_for(uuid, timestamptz, timestamptz) from public, anon, authenticated;

-- 라이트 계정만 지운다 — 라이트 표의 이 사람 줄(포인트 원장 · 러닝 · 신발 · 계정)만. 프로 계정 · 기록 · 신발 · SUP 와 로그인(auth)은 그대로다
-- (프로의 계정 삭제 account_delete 는 모두 지운다). 다음에 라이트로 들어오면 lite_join 이 새 계정 · 기본 신발을 만든다.
-- 라이트를 꺼 두어도(lite_enabled false) 지울 수 있다. 같은 사람의 올리기와 줄을 선다(계정 줄을 잠근다)
create or replace function public.lite_account_delete() returns json
language plpgsql security definer set search_path = public, economy as $$
declare
  v_user uuid := auth.uid();
  v_runs int;
begin
  if v_user is null then
    raise exception '로그인이 필요합니다' using errcode = '28000';
  end if;
  perform 1 from public.lite_accounts a where a.user_id = v_user for update;
  delete from economy.lite_points where user_id = v_user;
  delete from public.lite_runs where user_id = v_user;
  get diagnostics v_runs = row_count;
  delete from public.lite_shoes where user_id = v_user;
  delete from public.lite_accounts where user_id = v_user;
  return json_build_object('ok', true, 'runs', v_runs);
end $$;
revoke all on function public.lite_account_delete() from public, anon;
grant execute on function public.lite_account_delete() to authenticated;
