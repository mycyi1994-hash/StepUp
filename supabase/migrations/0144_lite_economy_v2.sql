-- 0144 — StepUp 라이트(LITE) 경제 2판: 포인트는 걸어서만 · 광고는 체력 회복 · 보상 2배권 · 플러스 구독 · 광고 없는 하루 (2026-12-08)
--
-- 사용자와 정한 것(docs/lite-economy-v2-2026-12-08.md · 약속 docs/lite-economy-v2-contract-2026-12.md · 숫자 tools/economy_sim/lite_v2.py):
--   - 포인트(1P = 1원 가치)는 걸어서만 — 체력이 덮은 걸음 1,000보마다 신은 신발 레벨의 값
--     lite_rate_lv1(1.0) ~ lite_rate_lv20(2.2)P, 레벨 사이는 곧게. 1P 미만 나머지는 계정마다 들고 있다가(point_frac) 1P 가 차면 준다.
--   - 체력 — 사람 · 한국 날짜(러닝 시작 기준)마다 하루 기본 lite_stamina_base_sec(10분), 플러스면 lite_plus_base_sec(20분).
--     러닝의 달린 시간이 체력을 쓴다. 모자라면 덮은 몫만 포인트, 남은 몫(시간 · 걸음)은 러닝에 적어 둔다(uncounted_*).
--   - 광고(또는 플러스)는 포인트를 직접 주지 않는다 — 체력 회복(10분 · 하루 5번, 그날 러닝의 남은 몫부터 채운다) ·
--     보상 2배권(그날 러닝 하나의 걸음 포인트만큼 더, 10분 몫 lite_slot_steps 까지 · 하루 3번 · 러닝마다 한 번).
--   - 하루 안전 상한 lite_day_cap(60P) — 셈이 어긋나도 이 위로는 안 나간다. 넘치면 넘친 몫과 나머지를 버린다.
--   - 신발 레벨은 유효 러닝의 모든 걸음 lite_v2_steps_per_level(10,000)마다 1레벨(체력과 상관없다).
--   - 광고 없는 하루 — 포인트 lite_noads_price(50)로 그날 자정(한국)까지 네이티브 광고 끔(포인트를 쓰는 첫 자리 · 하루 상한에 세지 않는다).
--   - 광고 확인 lite_ad_verify: 'CLIENT'(앱의 "봤음"을 믿는다 — 지금 기본) · 'SSV'(AdMob 서버 확인만, 엣지 함수 admob-ssv → lite_ad_ssv).
--   - 플러스(Play 구독 lite_plus_monthly) — 엣지 함수 play-billing 이 Play 에서 확인해 lite_plus 에 적는다(lite_plus_upsert). 광고 대신 바로 받기 · 기본 체력 2배.
-- 되돌리기: update public.economy_settings set value = '"V1"' where key = 'lite_economy_rule';
--   0135 그대로(30보 1P · 하루 최대 60 ~ 160P · 신발 2만 보 · lite_me · lite_record_run 의 답도 0135 모양 그대로). 광고 · 플러스 · 광고 없는 하루 함수는 {ok:false, reason:'v1'}.
-- 서비스 역할만 부르는 함수(lite_ad_ssv · lite_plus_upsert)는 엣지 함수가 PostgREST 로 부르므로 public 에 둔다(앱 역할 · anon 은 못 부른다 — push_claim_batch 와 같다).

insert into public.economy_settings (key, value) values
  ('lite_economy_rule', '"V2"'),
  ('lite_rate_lv1', '1.0'),
  ('lite_rate_lv20', '2.2'),
  ('lite_v2_steps_per_level', '10000'),
  ('lite_stamina_base_sec', '600'),
  ('lite_plus_base_sec', '1200'),
  ('lite_recover_sec', '600'),
  ('lite_recover_per_day', '5'),
  ('lite_double_per_day', '3'),
  ('lite_slot_steps', '1600'),
  ('lite_day_cap', '60'),
  ('lite_noads_price', '50'),
  ('lite_ad_verify', '"CLIENT"')
on conflict (key) do nothing;

-- ── 표 ─────────────────────────────────────────────────────────────

-- 계정: 1P 미만 나머지 · 광고 없는 하루가 끝나는 때
alter table public.lite_accounts add column if not exists point_frac numeric not null default 0;
alter table public.lite_accounts add column if not exists noads_until timestamptz;
do $$ begin
  alter table public.lite_accounts add constraint lite_accounts_point_frac_check check (point_frac >= 0 and point_frac < 1);
exception when duplicate_object then null; end $$;

-- 러닝: 체력이 덮은 시간 · 못 덮은 시간과 걸음 · 걸음 포인트(소수) · 회복 · 2배로 더해진 포인트.
-- points 는 이 러닝으로 들어간 포인트 모두(걸음 + 회복 + 2배) — 하루 상한(lite_day_points)이 이것을 더한다
alter table public.lite_runs add column if not exists counted_sec int not null default 0;
alter table public.lite_runs add column if not exists uncounted_sec int not null default 0;
alter table public.lite_runs add column if not exists uncounted_steps int not null default 0;
alter table public.lite_runs add column if not exists walk_exact numeric not null default 0;
alter table public.lite_runs add column if not exists recover_points int not null default 0;
alter table public.lite_runs add column if not exists double_points int not null default 0;
alter table public.lite_runs add column if not exists doubled boolean not null default false;
do $$ begin
  alter table public.lite_runs add constraint lite_runs_v2_check check (
    counted_sec >= 0 and uncounted_sec >= 0 and uncounted_steps >= 0 and walk_exact >= 0
    and recover_points >= 0 and double_points >= 0 and recover_points + double_points <= points);
exception when duplicate_object then null; end $$;
create index if not exists lite_runs_user_day_open on public.lite_runs (user_id, day, ended_at desc)
  where verdict = 'OK' and uncounted_sec > 0;

-- 체력 — 사람 · 한국 날짜마다 한 줄. 앱은 읽지 않는다(lite_me 가 보여 준다)
create table if not exists economy.lite_stamina (
  user_id uuid not null references auth.users (id) on delete cascade,
  day date not null,
  base_sec int not null check (base_sec >= 0),
  recovered_sec int not null default 0 check (recovered_sec >= 0),
  used_sec int not null default 0 check (used_sec >= 0),
  recovers int not null default 0 check (recovers >= 0),
  doubles int not null default 0 check (doubles >= 0),
  updated_at timestamptz not null default now(),
  primary key (user_id, day)
);
alter table economy.lite_stamina enable row level security;

-- 광고 표 — lite_ad_start 가 만들고 lite_ad_finish(앱) · lite_ad_ssv(AdMob 서버 확인)가 채운다. 같은 표는 한 번만 적용한다.
-- source: AD(앱이 광고를 봤다고 알림) · PLUS(플러스라 광고 없이) · SSV(AdMob 서버 확인이 채움). ad_tx 는 AdMob 거래 번호(한 번만)
create table if not exists economy.lite_ad_tickets (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  kind text not null check (kind in ('RECOVER', 'DOUBLE')),
  run_id uuid,
  state text not null default 'OPEN' check (state in ('OPEN', 'DONE', 'VOID')),
  source text not null default 'AD' check (source in ('AD', 'PLUS', 'SSV')),
  ad_tx text unique,
  ad_unit text,
  created_at timestamptz not null default now(),
  done_at timestamptz,
  result jsonb
);
alter table economy.lite_ad_tickets enable row level security;
create index if not exists lite_ad_tickets_user on economy.lite_ad_tickets (user_id, created_at desc);

-- 플러스 구독 — 사람마다 한 줄(가장 최근 구매). 쓰기는 서비스 역할(엣지 함수 play-billing)만, 앱은 제 줄을 읽기만
create table if not exists public.lite_plus (
  user_id uuid primary key references auth.users (id) on delete cascade,
  product_id text not null check (length(product_id) between 1 and 100),
  purchase_token text not null unique check (length(purchase_token) between 1 and 1000),
  state text not null check (length(state) between 1 and 60),
  expires_at timestamptz,
  auto_renew boolean not null default false,
  updated_at timestamptz not null default now(),
  raw jsonb not null default '{}'::jsonb
);
alter table public.lite_plus enable row level security;
comment on table public.lite_plus is '라이트 플러스 구독 — Play 구매를 엣지 함수(play-billing)가 확인해 적는다. 앱은 제 줄을 읽기만 (0144)';

-- 포인트 원장의 종류 — 러닝 · 체력 회복으로 채운 몫 · 2배 · 광고 없는 하루(음수)
alter table economy.lite_points drop constraint if exists lite_points_kind_check;
alter table economy.lite_points add constraint lite_points_kind_check check (kind in ('RUN', 'RECOVER', 'DOUBLE', 'NOADS'));

revoke all on economy.lite_stamina, economy.lite_ad_tickets from public, anon, authenticated;
revoke all on public.lite_plus from public, anon, authenticated;
grant select on public.lite_plus to authenticated;
drop policy if exists lite_plus_select_own on public.lite_plus;
create policy lite_plus_select_own on public.lite_plus for select to authenticated
  using ((select auth.uid()) = user_id);

-- ── 안쪽 함수: 셈 값 ───────────────────────────────────────────────

-- 2판인가 — 'V1' 만 예전(0135) 셈
create or replace function economy.lite_v2() returns boolean
language sql stable security definer set search_path = public, economy as $$
  select coalesce(economy.setting('lite_economy_rule') #>> '{}', 'V2') <> 'V1'
$$;
revoke all on function economy.lite_v2() from public, anon, authenticated;

-- 정수 설정(설정이 깨졌으면 기본값, 0 아래는 0)
create or replace function economy.lite_int(p_key text, p_default int) returns int
language sql stable security definer set search_path = public, economy as $$
  select greatest(coalesce(economy.setting_num(p_key), p_default), 0)::int
$$;
revoke all on function economy.lite_int(text, int) from public, anon, authenticated;

create or replace function economy.lite_v2_steps_per_level() returns int
language sql stable security definer set search_path = public, economy as $$
  select greatest(coalesce(economy.setting_num('lite_v2_steps_per_level'), 10000), 1)::int
$$;
revoke all on function economy.lite_v2_steps_per_level() from public, anon, authenticated;

create or replace function economy.lite_day_cap() returns int
language sql stable security definer set search_path = public, economy as $$
  select economy.lite_int('lite_day_cap', 60)
$$;
revoke all on function economy.lite_day_cap() from public, anon, authenticated;

-- 체력이 덮은 1,000보마다 P — Lv1 값에서 끝 레벨 값까지 곧게
create or replace function economy.lite_rate(p_level int) returns numeric
language sql stable security definer set search_path = public, economy as $$
  select greatest(
           coalesce(economy.setting_num('lite_rate_lv1'), 1.0)
           + (coalesce(economy.setting_num('lite_rate_lv20'), 2.2) - coalesce(economy.setting_num('lite_rate_lv1'), 1.0))
             * (least(greatest(coalesce(p_level, 1), 1), economy.lite_max_level()) - 1)::numeric
             / greatest(economy.lite_max_level() - 1, 1), 0)
$$;
revoke all on function economy.lite_rate(int) from public, anon, authenticated;

-- 10분 몫(lite_slot_steps)의 포인트 — 2배권이 더해 주는 상한 · 신발 화면 "10분에 N P"
create or replace function economy.lite_slot_points(p_level int) returns numeric
language sql stable security definer set search_path = public, economy as $$
  select economy.lite_int('lite_slot_steps', 1600) * economy.lite_rate(p_level) / 1000
$$;
revoke all on function economy.lite_slot_points(int) from public, anon, authenticated;

-- 광고 확인 방식
create or replace function economy.lite_ad_verify() returns text
language sql stable security definer set search_path = public, economy as $$
  select case when upper(coalesce(economy.setting('lite_ad_verify') #>> '{}', 'CLIENT')) = 'SSV' then 'SSV' else 'CLIENT' end
$$;
revoke all on function economy.lite_ad_verify() from public, anon, authenticated;

-- 플러스가 지금 살아 있는가 — 해지했어도(CANCELED) 낸 기간 끝까지 · 결제 유예(IN_GRACE_PERIOD) · 시험 지급(GRANT)
create or replace function economy.lite_plus_active(p_user uuid) returns boolean
language sql stable security definer set search_path = public, economy as $$
  select exists (select 1 from public.lite_plus p
                  where p.user_id = p_user and p.state in ('ACTIVE', 'IN_GRACE_PERIOD', 'CANCELED', 'GRANT')
                    and p.expires_at > now())
$$;
revoke all on function economy.lite_plus_active(uuid) from public, anon, authenticated;

-- 하루 기본 체력 — 플러스면 더 길다
create or replace function economy.lite_base_sec(p_user uuid) returns int
language sql stable security definer set search_path = public, economy as $$
  select case when economy.lite_plus_active(p_user) then economy.lite_int('lite_plus_base_sec', 1200)
              else economy.lite_int('lite_stamina_base_sec', 600) end
$$;
revoke all on function economy.lite_base_sec(uuid) from public, anon, authenticated;

-- 그날 체력 줄 — 없으면 만들고, 플러스가 그날 뒤늦게 켜졌으면 기본을 올린다(내리지 않는다). 줄을 잠근 채 돌아온다
create or replace function economy.lite_stamina_get(p_user uuid, p_day date) returns economy.lite_stamina
language plpgsql security definer set search_path = public, economy as $$
declare st economy.lite_stamina;
begin
  insert into economy.lite_stamina as s (user_id, day, base_sec) values (p_user, p_day, economy.lite_base_sec(p_user))
  on conflict (user_id, day) do update set base_sec = greatest(s.base_sec, excluded.base_sec)
  returning * into st;
  return st;
end $$;
revoke all on function economy.lite_stamina_get(uuid, date) from public, anon, authenticated;

-- 그날 남은 체력(읽기만 — 줄이 없으면 기본 그대로)
create or replace function economy.lite_stamina_left(p_user uuid, p_day date) returns int
language sql stable security definer set search_path = public, economy as $$
  select greatest(greatest(coalesce(s.base_sec, 0), economy.lite_base_sec(p_user))
                  + coalesce(s.recovered_sec, 0) - coalesce(s.used_sec, 0), 0)::int
    from (select 1) one
    left join economy.lite_stamina s on s.user_id = p_user and s.day = p_day
$$;
revoke all on function economy.lite_stamina_left(uuid, date) from public, anon, authenticated;

-- 포인트 넣기 — 나머지(point_frac)에 더해 1P 가 찬 만큼만 정수로. 그날(p_day — 러닝의 날) 하루 상한을 넘으면 넘친 몫과 나머지를 버린다.
-- 계정 줄을 잠그고 포인트 · 나머지를 고친다. 넣은 정수를 돌려준다 — 부른 쪽이 그 러닝의 points 에 더한다(하루 상한이 그 합을 센다)
create or replace function economy.lite_credit(p_user uuid, p_day date, p_exact numeric) returns int
language plpgsql security definer set search_path = public, economy as $$
declare
  v_frac numeric;
  v_total numeric;
  v_credit int;
  v_left int;
begin
  if coalesce(p_exact, 0) <= 0 then
    return 0;
  end if;
  select a.point_frac into v_frac from public.lite_accounts a where a.user_id = p_user for update;
  v_total := coalesce(v_frac, 0) + p_exact;
  v_credit := floor(v_total)::int;
  v_left := greatest(economy.lite_day_cap() - economy.lite_day_points(p_user, p_day), 0);
  if v_credit > v_left then
    v_credit := v_left;
    v_frac := 0;
  else
    v_frac := v_total - v_credit;
  end if;
  update public.lite_accounts set points = points + v_credit, point_frac = v_frac, updated_at = now() where user_id = p_user;
  return v_credit;
end $$;
revoke all on function economy.lite_credit(uuid, date, numeric) from public, anon, authenticated;

-- ── 내 상태 · 러닝 한 줄(2판 칸) ────────────────────────────────────

-- 라이트 내 상태(lite_me 의 모양) — 'V1' 이면 0135 본문 그대로. 2판은 예전 칸 모두 + 체력 · 값 · 상한 · 플러스 · 광고 없는 하루 · 남은 몫
create or replace function economy.lite_view(p_user uuid) returns json
language plpgsql stable security definer set search_path = public, economy as $$
declare
  a public.lite_accounts;
  s public.lite_shoes;
  st economy.lite_stamina;
  pl public.lite_plus;
  v_max int := economy.lite_max_level();
  v_today date;
  v_level int;
  v_spl int;
  v_base int;
  v_plus boolean;
  v_cap int;
  v_slot numeric;
  v_pending jsonb;
  v_extra jsonb;
begin
  if not economy.lite_v2() then
    -- 0135 그대로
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
  end if;

  -- 2판
  v_today := economy.game_day(now());
  v_spl := economy.lite_v2_steps_per_level();
  v_cap := economy.lite_day_cap();
  v_base := economy.lite_base_sec(p_user);
  v_plus := economy.lite_plus_active(p_user);
  select * into a from public.lite_accounts x where x.user_id = p_user;
  select * into s from public.lite_shoes x where x.user_id = p_user and x.worn;
  select * into st from economy.lite_stamina x where x.user_id = p_user and x.day = v_today;
  select * into pl from public.lite_plus x where x.user_id = p_user;
  v_level := least(coalesce(s.level, 1), v_max);
  v_slot := economy.lite_slot_points(v_level);
  select jsonb_build_object('run_id', r.id, 'uncounted_sec', r.uncounted_sec, 'uncounted_steps', r.uncounted_steps)
    into v_pending
    from public.lite_runs r
   where r.user_id = p_user and r.day = v_today and r.verdict = 'OK' and r.uncounted_sec > 0
   order by r.ended_at desc, r.id
   limit 1;

  v_extra := jsonb_build_object(
    'economy', 'V2',
    'stamina', jsonb_build_object(
      'base_sec', greatest(coalesce(st.base_sec, 0), v_base),
      'recovered_sec', coalesce(st.recovered_sec, 0),
      'used_sec', coalesce(st.used_sec, 0),
      'left_sec', greatest(greatest(coalesce(st.base_sec, 0), v_base) + coalesce(st.recovered_sec, 0) - coalesce(st.used_sec, 0), 0),
      'recover_sec', economy.lite_int('lite_recover_sec', 600),
      'recovers_left', greatest(economy.lite_int('lite_recover_per_day', 5) - coalesce(st.recovers, 0), 0),
      'doubles_left', greatest(economy.lite_int('lite_double_per_day', 3) - coalesce(st.doubles, 0), 0)),
    'rate', jsonb_build_object('per_1000', round(economy.lite_rate(v_level), 2), 'slot_points', round(v_slot, 2)),
    'day_cap', v_cap,
    'plus', jsonb_build_object(
      'active', v_plus,
      'until', case when v_plus then pl.expires_at end,
      'product_id', case when v_plus then pl.product_id end),
    'noads_until', case when a.noads_until > now() then a.noads_until end,
    'noads_price', economy.lite_int('lite_noads_price', 50),
    'ad_verify', economy.lite_ad_verify(),
    'pending', v_pending);

  if a.user_id is null then
    return (jsonb_build_object('joined', false, 'points', 0, 'total_m', 0, 'runs', 0,
                               'today_points', 0, 'today_cap', v_cap, 'shoe', null) || v_extra)::json;
  end if;
  return (jsonb_build_object(
    'joined', true,
    'points', a.points,
    'total_m', round(a.total_m)::bigint,
    'runs', a.runs,
    'today_points', economy.lite_day_points(p_user, v_today),
    'today_cap', v_cap,
    'shoe', case when s.id is null then null else jsonb_build_object(
      'id', s.id,
      'model', s.model,
      'level', v_level,
      'max_level', v_max,
      'steps_in_level', case when s.level >= v_max then 0 else least(s.steps_in_level, v_spl - 1) end,
      'steps_per_level', v_spl,
      'cap', round(v_slot)::int) end) || v_extra)::json;
end $$;
revoke all on function economy.lite_view(uuid) from public, anon, authenticated;

-- 러닝 한 줄의 2판 칸 — 체력 · 회복 · 2배. can_* 는 그 러닝의 날이 오늘(한국)이고 오늘 횟수 · 하루 상한이 남았을 때만
create or replace function economy.lite_run_extra(r public.lite_runs) returns jsonb
language plpgsql stable security definer set search_path = public, economy as $$
declare
  v_today date := economy.game_day(now());
  st economy.lite_stamina;
  v_frac numeric;
  v_cap_left int;
  v_can_rec boolean;
  v_can_dbl boolean;
  v_bonus int := 0;
begin
  select * into st from economy.lite_stamina x where x.user_id = r.user_id and x.day = v_today;
  select x.point_frac into v_frac from public.lite_accounts x where x.user_id = r.user_id;
  v_cap_left := greatest(economy.lite_day_cap() - economy.lite_day_points(r.user_id, v_today), 0);
  v_can_rec := r.verdict = 'OK' and r.day = v_today and r.uncounted_sec > 0 and v_cap_left > 0
               and coalesce(st.recovers, 0) < economy.lite_int('lite_recover_per_day', 5);
  v_can_dbl := r.verdict = 'OK' and r.day = v_today and not r.doubled and r.walk_exact > 0 and v_cap_left > 0
               and coalesce(st.doubles, 0) < economy.lite_int('lite_double_per_day', 3);
  if v_can_dbl then
    v_bonus := least(floor(coalesce(v_frac, 0) + least(r.walk_exact, economy.lite_slot_points(r.level_before)))::int, v_cap_left);
  end if;
  return jsonb_build_object(
    'counted_sec', r.counted_sec,
    'uncounted_sec', r.uncounted_sec,
    'uncounted_steps', r.uncounted_steps,
    'walk_points', r.points - r.recover_points - r.double_points,
    'recover_points', r.recover_points,
    'double_points', r.double_points,
    'doubled', r.doubled,
    'can_recover', v_can_rec,
    'can_double', v_can_dbl,
    'double_bonus', v_bonus);
end $$;
revoke all on function economy.lite_run_extra(public.lite_runs) from public, anon, authenticated;

-- 러닝 한 줄(lite_runs · lite_run 의 모양) — 0135 칸 그대로 + 2판이면 lite_run_extra 의 칸
create or replace function economy.lite_run_json(r public.lite_runs, p_detail boolean) returns jsonb
language plpgsql stable security definer set search_path = public, economy as $$
declare v jsonb;
begin
  v := jsonb_build_object(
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
            else '{}'::jsonb end;
  if economy.lite_v2() then
    v := v || economy.lite_run_extra(r);
  end if;
  return v;
end $$;
revoke all on function economy.lite_run_json(public.lite_runs, boolean) from public, anon, authenticated;

-- ── 러닝 올리기 ─────────────────────────────────────────────────────

-- 0135 lite_record_run 본문 그대로(사람만 인자로) — 'V1' 일 때 public.lite_record_run 이 부른다
create or replace function economy.lite_record_run_v1(p_user uuid, p jsonb) returns json
language plpgsql security definer set search_path = public, economy as $$
declare
  v_user uuid := p_user;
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
revoke all on function economy.lite_record_run_v1(uuid, jsonb) from public, anon, authenticated;

-- 2판 올리기 — 판정(무효 까닭)은 0135 그대로. 유효 러닝은 그날 체력이 덮은 시간만큼의 걸음 × 신발 레벨의 값 / 1,000 을
-- 나머지와 함께 넣고(하루 상한 안), 못 덮은 몫은 러닝에 적어 둔다. 신발은 모든 걸음으로 자란다(lite_v2_steps_per_level).
-- 답 = 0135 칸(today_cap 은 하루 안전 상한) + counted_sec · uncounted_sec · uncounted_steps · walk_points · can_recover · can_double ·
-- double_bonus · stamina_left_sec. can_* 는 러닝의 날이 오늘일 때만(다시 보내면 그때의 답 — 지금 값은 lite_run · lite_me)
create or replace function economy.lite_record_run_v2(p_user uuid, p jsonb) returns json
language plpgsql security definer set search_path = public, economy as $$
declare
  v_user uuid := p_user;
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
  v_today date := economy.game_day(now());
  v_used int;
  v_cap int := economy.lite_day_cap();
  v_points int := 0;
  v_level int;
  v_level_before int;
  v_left int;
  v_max int := economy.lite_max_level();
  v_spl int := economy.lite_v2_steps_per_level();
  v_run_id uuid := gen_random_uuid();
  v_answer jsonb;
  st economy.lite_stamina;
  v_stamina_left int;
  v_counted int := 0;
  v_counted_steps int := 0;
  v_unc_sec int := 0;
  v_unc_steps int := 0;
  v_exact numeric := 0;
  v_frac numeric;
  v_cap_left int;
  v_can_rec boolean := false;
  v_can_dbl boolean := false;
  v_bonus int := 0;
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

  perform economy.lite_ensure(v_user);

  select * into v_old from public.lite_runs r where r.user_id = v_user and r.client_id = v_client;
  if found then
    return v_old.answer::json;
  end if;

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

  if v_verdict = 'OK' and exists (
       select 1 from public.lite_runs r
        where r.user_id = v_user and r.verdict = 'OK' and r.started_at < v_end and r.ended_at > v_start) then
    v_verdict := 'VOID'; v_reason := '같은 시간에 올린 다른 러닝이 있어요';
  end if;

  v_day := economy.game_day(v_start);
  select * into v_shoe from public.lite_shoes s where s.user_id = v_user and s.worn for update;
  v_level_before := least(coalesce(v_shoe.level, 1), v_max);
  v_level := v_level_before;
  v_used := economy.lite_day_points(v_user, v_day);

  if v_verdict = 'OK' then
    -- 그날 체력이 덮은 시간만큼(걸음은 시간에 비례)
    st := economy.lite_stamina_get(v_user, v_day);
    v_counted := least(v_active, greatest(st.base_sec + st.recovered_sec - st.used_sec, 0));
    v_counted_steps := case when v_active > 0 then floor(v_steps::numeric * v_counted / v_active)::int else 0 end;
    v_unc_sec := v_active - v_counted;
    v_unc_steps := v_steps - v_counted_steps;
    v_exact := v_counted_steps * economy.lite_rate(v_level_before) / 1000;
    v_points := economy.lite_credit(v_user, v_day, v_exact);
    update economy.lite_stamina set used_sec = used_sec + v_counted, updated_at = now()
     where user_id = v_user and day = v_day
    returning * into st;
    v_stamina_left := greatest(st.base_sec + st.recovered_sec - st.used_sec, 0);

    -- 신은 신발이 자란다 — 모든 걸음으로, 끝 레벨에서 멈춘다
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

    -- 포인트 · 나머지는 lite_credit 가 고쳤다
    update public.lite_accounts
       set total_m = total_m + v_dist, runs = runs + 1, updated_at = now()
     where user_id = v_user;
    insert into economy.lite_points (user_id, delta, kind, ref) values (v_user, v_points, 'RUN', 'run:' || v_run_id);

    -- 광고(또는 플러스)로 더 받을 수 있는가 — 오늘 러닝만
    v_cap_left := greatest(v_cap - (v_used + v_points), 0);
    select a.point_frac into v_frac from public.lite_accounts a where a.user_id = v_user;
    v_can_rec := v_day = v_today and v_unc_sec > 0 and v_cap_left > 0
                 and st.recovers < economy.lite_int('lite_recover_per_day', 5);
    v_can_dbl := v_day = v_today and v_exact > 0 and v_cap_left > 0
                 and st.doubles < economy.lite_int('lite_double_per_day', 3);
    if v_can_dbl then
      v_bonus := least(floor(coalesce(v_frac, 0) + least(v_exact, economy.lite_slot_points(v_level_before)))::int, v_cap_left);
    end if;
  else
    v_stamina_left := economy.lite_stamina_left(v_user, v_day);
  end if;

  v_answer := jsonb_build_object(
    'ok', true,
    'run_id', v_run_id,
    'points', v_points,
    'today_points', v_used + v_points,
    'today_cap', v_cap,
    'level', v_level,
    'level_up', v_level > v_level_before,
    'verdict', v_verdict,
    'reason', v_reason,
    'counted_sec', v_counted,
    'uncounted_sec', v_unc_sec,
    'uncounted_steps', v_unc_steps,
    'walk_points', v_points,
    'can_recover', v_can_rec,
    'can_double', v_can_dbl,
    'double_bonus', v_bonus,
    'stamina_left_sec', v_stamina_left);

  insert into public.lite_runs (id, user_id, client_id, started_at, ended_at, day, active_sec, steps, distance_m, route,
                                flash_post_id, shoe_id, points, verdict, reason, level_before, level_after, answer,
                                counted_sec, uncounted_sec, uncounted_steps, walk_exact)
  values (v_run_id, v_user, v_client, v_start, v_end, v_day, v_active, v_steps, v_dist, v_route,
          v_flash, v_shoe.id, v_points, v_verdict, v_reason, v_level_before, v_level, v_answer,
          v_counted, v_unc_sec, v_unc_steps, v_exact);
  return v_answer::json;
end $$;
revoke all on function economy.lite_record_run_v2(uuid, jsonb) from public, anon, authenticated;

-- 라이트 러닝 올리기 — 앱이 부르는 이름 · 모양은 0135 그대로. 'V1' 이면 0135 셈, 아니면 2판
--   p = {client_id, started_at, ended_at, active_sec, steps, distance_m, route?, flash_post_id?}
create or replace function public.lite_record_run(p jsonb) returns json
language plpgsql security definer set search_path = public, economy as $$
declare v_user uuid := economy.lite_assert();
begin
  if economy.lite_v2() then
    return economy.lite_record_run_v2(v_user, p);
  end if;
  return economy.lite_record_run_v1(v_user, p);
end $$;
revoke all on function public.lite_record_run(jsonb) from public, anon;
grant execute on function public.lite_record_run(jsonb) to authenticated;

-- ── 광고 · 플러스로 받기 ─────────────────────────────────────────────

-- 지금 받을 수 없는 까닭(없으면 null) — 표를 만들 때와 적용할 때 같은 눈으로 본다.
--   RECOVER: limit(오늘 다 씀) · cap(오늘 하루 상한을 채움)
--   DOUBLE: no_run(내 유효 러닝이 아님) · not_today · already(그 러닝 이미 2배) · nothing(2배할 걸음 포인트 0) · limit · cap
create or replace function economy.lite_ad_refusal(p_user uuid, p_kind text, p_run uuid) returns text
language plpgsql stable security definer set search_path = public, economy as $$
declare
  v_today date := economy.game_day(now());
  st economy.lite_stamina;
  r public.lite_runs;
  v_cap_left int := greatest(economy.lite_day_cap() - economy.lite_day_points(p_user, economy.game_day(now())), 0);
begin
  select * into st from economy.lite_stamina x where x.user_id = p_user and x.day = v_today;
  if p_kind = 'RECOVER' then
    if coalesce(st.recovers, 0) >= economy.lite_int('lite_recover_per_day', 5) then
      return 'limit';
    end if;
  elsif p_kind = 'DOUBLE' then
    select * into r from public.lite_runs x where x.id = p_run and x.user_id = p_user;
    if p_run is null or not found or r.verdict <> 'OK' then
      return 'no_run';
    end if;
    if r.day <> v_today then
      return 'not_today';
    end if;
    if r.doubled then
      return 'already';
    end if;
    if r.walk_exact <= 0 then
      return 'nothing';
    end if;
    if coalesce(st.doubles, 0) >= economy.lite_int('lite_double_per_day', 3) then
      return 'limit';
    end if;
  else
    return 'kind_invalid';
  end if;
  if v_cap_left <= 0 then
    return 'cap';
  end if;
  return null;
end $$;
revoke all on function economy.lite_ad_refusal(uuid, text, uuid) from public, anon, authenticated;

-- 표 하나를 적용한다(부른 쪽이 계정 줄을 잠갔다) → {ok:true, result} | {ok:false, reason}.
--   RECOVER: 오늘 체력 + lite_recover_sec → 오늘 유효 러닝의 못 덮은 몫(늦게 끝난 것부터)을 그 러닝 레벨의 값으로 채운다 → 남는 체력은 다음 러닝에.
--   DOUBLE: min(그 러닝 걸음 포인트(소수), 10분 몫) 을 더한다. 둘 다 하루 상한 안 · 원장 한 줄(ref 'recover:<표>' · 'double:<표>')
create or replace function economy.lite_ad_apply(p_user uuid, p_ticket uuid, p_kind text, p_run uuid) returns jsonb
language plpgsql security definer set search_path = public, economy as $$
declare
  v_today date := economy.game_day(now());
  v_reason text;
  st economy.lite_stamina;
  r public.lite_runs;
  v_left int;
  v_take int;
  v_take_steps int;
  v_exact numeric;
  v_credit int;
  v_added int := 0;
  v_run uuid;
  v_points bigint;
begin
  if not economy.lite_v2() then
    return jsonb_build_object('ok', false, 'reason', 'v1');
  end if;
  v_reason := economy.lite_ad_refusal(p_user, p_kind, p_run);
  if v_reason is not null then
    return jsonb_build_object('ok', false, 'reason', v_reason);
  end if;
  st := economy.lite_stamina_get(p_user, v_today);

  if p_kind = 'RECOVER' then
    update economy.lite_stamina
       set recovered_sec = recovered_sec + economy.lite_int('lite_recover_sec', 600), recovers = recovers + 1, updated_at = now()
     where user_id = p_user and day = v_today
    returning * into st;
    for r in select * from public.lite_runs x
              where x.user_id = p_user and x.day = v_today and x.verdict = 'OK' and x.uncounted_sec > 0
              order by x.ended_at desc, x.id
              for update loop
      v_left := greatest(st.base_sec + st.recovered_sec - st.used_sec, 0);
      exit when v_left <= 0;
      v_take := least(r.uncounted_sec, v_left);
      v_take_steps := case when v_take >= r.uncounted_sec then r.uncounted_steps
                           else floor(r.uncounted_steps::numeric * v_take / r.uncounted_sec)::int end;
      v_exact := v_take_steps * economy.lite_rate(r.level_before) / 1000;
      v_credit := economy.lite_credit(p_user, v_today, v_exact);
      update public.lite_runs
         set uncounted_sec = uncounted_sec - v_take, uncounted_steps = uncounted_steps - v_take_steps,
             counted_sec = counted_sec + v_take, walk_exact = walk_exact + v_exact,
             recover_points = recover_points + v_credit, points = points + v_credit
       where id = r.id;
      update economy.lite_stamina set used_sec = used_sec + v_take, updated_at = now()
       where user_id = p_user and day = v_today
      returning * into st;
      v_added := v_added + v_credit;
      v_run := coalesce(v_run, r.id);
    end loop;
    insert into economy.lite_points (user_id, delta, kind, ref) values (p_user, v_added, 'RECOVER', 'recover:' || p_ticket);
  else
    select * into r from public.lite_runs x where x.id = p_run and x.user_id = p_user for update;
    v_exact := least(r.walk_exact, economy.lite_slot_points(r.level_before));
    v_credit := economy.lite_credit(p_user, v_today, v_exact);
    update public.lite_runs set doubled = true, double_points = double_points + v_credit, points = points + v_credit
     where id = r.id;
    update economy.lite_stamina set doubles = doubles + 1, updated_at = now()
     where user_id = p_user and day = v_today
    returning * into st;
    insert into economy.lite_points (user_id, delta, kind, ref) values (p_user, v_credit, 'DOUBLE', 'double:' || p_ticket);
    v_added := v_credit;
    v_run := r.id;
  end if;

  select a.points into v_points from public.lite_accounts a where a.user_id = p_user;
  return jsonb_build_object('ok', true, 'result', jsonb_build_object(
    'kind', p_kind,
    'stamina_left_sec', greatest(st.base_sec + st.recovered_sec - st.used_sec, 0),
    'points_added', v_added,
    'run_id', v_run,
    'recovers_left', greatest(economy.lite_int('lite_recover_per_day', 5) - st.recovers, 0),
    'doubles_left', greatest(economy.lite_int('lite_double_per_day', 3) - st.doubles, 0),
    'points', v_points));
end $$;
revoke all on function economy.lite_ad_apply(uuid, uuid, text, uuid) from public, anon, authenticated;

-- 광고 시작 — p_kind 'RECOVER' | 'DOUBLE'(p_run 필수 — 오늘 내 유효 러닝).
--   받을 수 없으면 {ok:false, reason}(limit · cap · no_run · not_today · already · nothing · v1).
--   플러스면 광고 없이 바로 → {ok:true, applied:true, result}.
--   아니면 표 → {ok:true, applied:false, ticket, verify} — 앱은 보상형 광고에 user_id = 내 id · custom_data = ticket 을 싣는다(SSV)
create or replace function public.lite_ad_start(p_kind text, p_run uuid default null) returns json
language plpgsql security definer set search_path = public, economy as $$
declare
  v_user uuid := economy.lite_assert();
  v_kind text := upper(btrim(coalesce(p_kind, '')));
  v_id uuid := gen_random_uuid();
  v_reason text;
  v_res jsonb;
begin
  if not economy.lite_v2() then
    return json_build_object('ok', false, 'reason', 'v1');
  end if;
  if v_kind not in ('RECOVER', 'DOUBLE') then
    raise exception 'kind_invalid' using errcode = '22023', detail = '받을 것을 고르지 못했어요';
  end if;
  perform economy.lite_ensure(v_user);
  v_reason := economy.lite_ad_refusal(v_user, v_kind, p_run);
  if v_reason is not null then
    return json_build_object('ok', false, 'reason', v_reason);
  end if;
  if economy.lite_plus_active(v_user) then
    v_res := economy.lite_ad_apply(v_user, v_id, v_kind, p_run);
    if not coalesce((v_res ->> 'ok')::boolean, false) then
      return v_res::json;
    end if;
    insert into economy.lite_ad_tickets (id, user_id, kind, run_id, state, source, done_at, result)
    values (v_id, v_user, v_kind, case when v_kind = 'DOUBLE' then p_run end, 'DONE', 'PLUS', now(), v_res -> 'result');
    return json_build_object('ok', true, 'applied', true, 'result', v_res -> 'result');
  end if;
  insert into economy.lite_ad_tickets (id, user_id, kind, run_id)
  values (v_id, v_user, v_kind, case when v_kind = 'DOUBLE' then p_run end);
  return json_build_object('ok', true, 'applied', false, 'ticket', v_id, 'verify', economy.lite_ad_verify());
end $$;
revoke all on function public.lite_ad_start(text, uuid) from public, anon;
grant execute on function public.lite_ad_start(text, uuid) to authenticated;

-- 광고를 끝까지 본 뒤(앱 — onUserEarnedReward).
--   이미 채운 표(SSV 가 먼저 왔거나 다시 부름)는 그때의 result. 'CLIENT' 면 지금 적용(10분 안). 'SSV' 면 AdMob 확인을 기다린다 → pending.
--   거절: expired(시간 지남) · unknown(내 표가 아님) · 적용할 때의 까닭(limit · cap · not_today …)
create or replace function public.lite_ad_finish(p_ticket uuid) returns json
language plpgsql security definer set search_path = public, economy as $$
declare
  v_user uuid := economy.lite_assert();
  t economy.lite_ad_tickets;
  v_res jsonb;
begin
  if not economy.lite_v2() then
    return json_build_object('ok', false, 'reason', 'v1');
  end if;
  if p_ticket is null then
    return json_build_object('ok', false, 'reason', 'unknown');
  end if;
  perform economy.lite_ensure(v_user);
  select * into t from economy.lite_ad_tickets x where x.id = p_ticket and x.user_id = v_user for update;
  if not found then
    return json_build_object('ok', false, 'reason', 'unknown');
  end if;
  if t.state = 'DONE' then
    return json_build_object('ok', true, 'applied', true, 'result', t.result);
  end if;
  if t.state = 'VOID' then
    return json_build_object('ok', false, 'reason', coalesce(t.result ->> 'reason', 'expired'));
  end if;
  if economy.lite_ad_verify() = 'SSV' then
    -- AdMob 확인은 보통 몇 초 — 늦게 오는 것까지 15분 기다린다
    if t.created_at < now() - interval '15 minutes' then
      update economy.lite_ad_tickets set state = 'VOID', done_at = now(), result = jsonb_build_object('reason', 'expired') where id = t.id;
      return json_build_object('ok', false, 'reason', 'expired');
    end if;
    return json_build_object('ok', true, 'applied', false, 'pending', true);
  end if;
  if t.created_at < now() - interval '10 minutes' then
    update economy.lite_ad_tickets set state = 'VOID', done_at = now(), result = jsonb_build_object('reason', 'expired') where id = t.id;
    return json_build_object('ok', false, 'reason', 'expired');
  end if;
  v_res := economy.lite_ad_apply(v_user, t.id, t.kind, t.run_id);
  if not coalesce((v_res ->> 'ok')::boolean, false) then
    update economy.lite_ad_tickets set state = 'VOID', done_at = now(), result = jsonb_build_object('reason', v_res ->> 'reason') where id = t.id;
    return v_res::json;
  end if;
  update economy.lite_ad_tickets set state = 'DONE', done_at = now(), result = v_res -> 'result' where id = t.id;
  return json_build_object('ok', true, 'applied', true, 'result', v_res -> 'result');
end $$;
revoke all on function public.lite_ad_finish(uuid) from public, anon;
grant execute on function public.lite_ad_finish(uuid) to authenticated;

-- AdMob 서버 확인(SSV) — 엣지 함수 admob-ssv 가 서명을 확인한 뒤 서비스 역할로 부른다(앱 역할 · anon 은 못 부른다).
--   p_user = 콜백의 user_id, p_ticket = custom_data, p_tx = transaction_id(한 번만), p_unit = ad_unit.
--   표가 그 사람 것이고 아직 열려 있으면 적용한다(확인 방식과 상관없이 — CLIENT 에서도 먼저 오면 이것이 채운다). 같은 거래 번호는 다시 적용하지 않는다
create or replace function public.lite_ad_ssv(p_user uuid, p_ticket uuid, p_tx text, p_unit text default null) returns json
language plpgsql security definer set search_path = public, economy as $$
declare
  v_tx text := nullif(btrim(coalesce(p_tx, '')), '');
  v_unit text := left(nullif(btrim(coalesce(p_unit, '')), ''), 200);
  t economy.lite_ad_tickets;
  v_res jsonb;
begin
  if p_user is null or p_ticket is null or v_tx is null or length(v_tx) > 200 then
    return json_build_object('ok', false, 'reason', 'invalid');
  end if;
  if exists (select 1 from economy.lite_ad_tickets x where x.ad_tx = v_tx) then
    return json_build_object('ok', true, 'applied', false, 'duplicate', true);
  end if;
  if not economy.lite_on() then
    return json_build_object('ok', false, 'reason', 'lite_disabled');
  end if;
  -- 앱의 lite_ad_finish · 러닝 올리기와 같은 차례로 잠근다(계정 줄 → 표)
  perform 1 from public.lite_accounts a where a.user_id = p_user for update;
  select * into t from economy.lite_ad_tickets x where x.id = p_ticket for update;
  if not found then
    return json_build_object('ok', false, 'reason', 'unknown');
  end if;
  if t.user_id <> p_user then
    return json_build_object('ok', false, 'reason', 'user_mismatch');
  end if;
  if exists (select 1 from economy.lite_ad_tickets x where x.ad_tx = v_tx) then
    return json_build_object('ok', true, 'applied', false, 'duplicate', true);
  end if;
  if t.state = 'DONE' then
    if t.ad_tx is null then
      update economy.lite_ad_tickets set ad_tx = v_tx, ad_unit = v_unit where id = t.id;
    end if;
    return json_build_object('ok', true, 'applied', false, 'already', true);
  end if;
  if t.state = 'VOID' then
    if t.ad_tx is null then
      update economy.lite_ad_tickets set ad_tx = v_tx, ad_unit = v_unit where id = t.id;
    end if;
    return json_build_object('ok', false, 'reason', coalesce(t.result ->> 'reason', 'void'));
  end if;
  if t.created_at < now() - interval '15 minutes' then
    update economy.lite_ad_tickets set state = 'VOID', done_at = now(), ad_tx = v_tx, ad_unit = v_unit,
                                       result = jsonb_build_object('reason', 'expired') where id = t.id;
    return json_build_object('ok', false, 'reason', 'expired');
  end if;
  v_res := economy.lite_ad_apply(t.user_id, t.id, t.kind, t.run_id);
  if not coalesce((v_res ->> 'ok')::boolean, false) then
    update economy.lite_ad_tickets set state = 'VOID', done_at = now(), ad_tx = v_tx, ad_unit = v_unit,
                                       result = jsonb_build_object('reason', v_res ->> 'reason') where id = t.id;
    return json_build_object('ok', false, 'reason', v_res ->> 'reason');
  end if;
  update economy.lite_ad_tickets set state = 'DONE', source = 'SSV', done_at = now(), ad_tx = v_tx, ad_unit = v_unit,
                                     result = v_res -> 'result' where id = t.id;
  return json_build_object('ok', true, 'applied', true);
end $$;
revoke all on function public.lite_ad_ssv(uuid, uuid, text, text) from public, anon, authenticated;

-- 광고 없는 하루 — 포인트 lite_noads_price 를 내고 오늘 자정(한국)까지 네이티브 광고를 끈다.
--   거절: short(포인트 모자람) · already(이미 광고 없음 — 오늘 산 것 · 플러스) · v1
create or replace function public.lite_noads_buy() returns json
language plpgsql security definer set search_path = public, economy as $$
declare
  v_user uuid := economy.lite_assert();
  a public.lite_accounts;
  v_price int := economy.lite_int('lite_noads_price', 50);
  v_today date := economy.game_day(now());
  v_until timestamptz;
begin
  if not economy.lite_v2() then
    return json_build_object('ok', false, 'reason', 'v1');
  end if;
  perform economy.lite_ensure(v_user);
  select * into a from public.lite_accounts x where x.user_id = v_user;
  if a.noads_until > now() or economy.lite_plus_active(v_user) then
    return json_build_object('ok', false, 'reason', 'already');
  end if;
  if a.points < v_price then
    return json_build_object('ok', false, 'reason', 'short');
  end if;
  v_until := economy.game_day_start(v_today + 1);
  update public.lite_accounts set points = points - v_price, noads_until = v_until, updated_at = now() where user_id = v_user;
  insert into economy.lite_points (user_id, delta, kind, ref) values (v_user, -v_price, 'NOADS', 'noads:' || v_user || ':' || v_today);
  return json_build_object('ok', true, 'noads_until', v_until, 'points', a.points - v_price);
end $$;
revoke all on function public.lite_noads_buy() from public, anon;
grant execute on function public.lite_noads_buy() to authenticated;

-- ── 플러스 ─────────────────────────────────────────────────────────

-- Play 구매를 적는다 — 엣지 함수 play-billing 이 Play 에서 확인한 값으로 부른다(서비스 역할만).
--   p_user 가 없으면(실시간 알림 RTDN) 토큰으로 사람을 찾는다. 다른 사람에게 묶인 토큰은 거절(42501 token_taken).
--   그 사람의 줄은 하나 — 같은 토큰이거나 만료가 더 늦은 구매일 때만 바꾼다(늦게 온 예전 구매가 새 구독을 덮지 않게)
--   → {ok, user_id, active, until} | {ok:false, reason: unknown_token | unknown_user}
create or replace function public.lite_plus_upsert(p_user uuid, p_product text, p_token text, p_state text,
                                                   p_expires timestamptz, p_auto boolean, p_raw jsonb default '{}'::jsonb)
returns json
language plpgsql security definer set search_path = public, economy as $$
declare
  v_token text := nullif(btrim(coalesce(p_token, '')), '');
  v_state text := upper(nullif(btrim(coalesce(p_state, '')), ''));
  v_owner uuid;
  v_user uuid := p_user;
begin
  if v_token is null or v_state is null or nullif(btrim(coalesce(p_product, '')), '') is null then
    raise exception 'plus_invalid' using errcode = '22023';
  end if;
  select x.user_id into v_owner from public.lite_plus x where x.purchase_token = v_token;
  if v_user is null then
    v_user := v_owner;
  end if;
  if v_user is null then
    return json_build_object('ok', false, 'reason', 'unknown_token');
  end if;
  if v_owner is not null and v_owner <> v_user then
    raise exception 'token_taken' using errcode = '42501', detail = '다른 계정의 구매예요';
  end if;
  if not exists (select 1 from auth.users u where u.id = v_user) then
    return json_build_object('ok', false, 'reason', 'unknown_user');
  end if;
  insert into public.lite_plus as x (user_id, product_id, purchase_token, state, expires_at, auto_renew, updated_at, raw)
  values (v_user, btrim(p_product), v_token, v_state, p_expires, coalesce(p_auto, false), now(), coalesce(p_raw, '{}'::jsonb))
  on conflict (user_id) do update
    set product_id = excluded.product_id, purchase_token = excluded.purchase_token, state = excluded.state,
        expires_at = excluded.expires_at, auto_renew = excluded.auto_renew, updated_at = now(), raw = excluded.raw
    where x.purchase_token = excluded.purchase_token
       or coalesce(x.expires_at, '-infinity'::timestamptz) <= coalesce(excluded.expires_at, '-infinity'::timestamptz);
  return json_build_object('ok', true, 'user_id', v_user, 'active', economy.lite_plus_active(v_user),
                           'until', (select x.expires_at from public.lite_plus x where x.user_id = v_user));
end $$;
revoke all on function public.lite_plus_upsert(uuid, text, text, text, timestamptz, boolean, jsonb) from public, anon, authenticated;

-- 시험 계정에 플러스 — SQL 창에서: select economy.lite_plus_grant('이메일', 30);  (0 이면 지금 끝낸다)
-- Play 구독이 살아 있는 사람에게는 주지 않는다(그 구매 줄을 덮지 않게)
create or replace function economy.lite_plus_grant(p_email text, p_days int) returns json
language plpgsql security definer set search_path = public, economy as $$
declare
  v_user uuid;
  v_from timestamptz;
  v_until timestamptz;
begin
  select u.id into v_user from auth.users u where lower(u.email) = lower(btrim(coalesce(p_email, ''))) limit 1;
  if v_user is null then
    raise exception 'user_not_found' using errcode = '22023', detail = '그 이메일의 계정이 없어요';
  end if;
  if exists (select 1 from public.lite_plus x where x.user_id = v_user and x.state <> 'GRANT' and economy.lite_plus_active(v_user)) then
    raise exception 'already_plus' using errcode = '22023', detail = 'Play 구독이 살아 있어요';
  end if;
  select greatest(coalesce(max(x.expires_at), now()), now()) into v_from
    from public.lite_plus x where x.user_id = v_user and x.state = 'GRANT';
  v_until := case when coalesce(p_days, 0) <= 0 then now() else v_from + make_interval(days => p_days) end;
  insert into public.lite_plus as x (user_id, product_id, purchase_token, state, expires_at, auto_renew, updated_at, raw)
  values (v_user, 'GRANT', 'grant:' || v_user, 'GRANT', v_until, false, now(), jsonb_build_object('granted_at', now()))
  on conflict (user_id) do update
    set product_id = 'GRANT', purchase_token = excluded.purchase_token, state = 'GRANT', expires_at = excluded.expires_at,
        auto_renew = false, updated_at = now(), raw = excluded.raw;
  return json_build_object('ok', true, 'user_id', v_user, 'until', v_until);
end $$;
revoke all on function economy.lite_plus_grant(text, int) from public, anon, authenticated;

-- ── 라이트 계정만 지우기 — 0135 본문 + 체력 · 광고 표. 플러스 줄은 남긴다(Play 구독은 계속 돈을 낸다 — 다시 들어오면 그대로 산다) ──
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
  delete from economy.lite_ad_tickets where user_id = v_user;
  delete from economy.lite_stamina where user_id = v_user;
  delete from public.lite_runs where user_id = v_user;
  get diagnostics v_runs = row_count;
  delete from public.lite_shoes where user_id = v_user;
  delete from public.lite_accounts where user_id = v_user;
  return json_build_object('ok', true, 'runs', v_runs);
end $$;
revoke all on function public.lite_account_delete() from public, anon;
grant execute on function public.lite_account_delete() to authenticated;

-- ── 서비스 역할 ─────────────────────────────────────────────────────
do $$
begin
  -- 로컬 검사용 Postgres 에는 service_role 이 없을 수 있다
  if exists (select 1 from pg_roles where rolname = 'service_role') then
    grant execute on function public.lite_ad_ssv(uuid, uuid, text, text) to service_role;
    grant execute on function public.lite_plus_upsert(uuid, text, text, text, timestamptz, boolean, jsonb) to service_role;
    -- play-billing 의 실시간 알림이 다시 구독(linkedPurchaseToken)한 사람을 찾을 때 읽는다(쓰기는 lite_plus_upsert 로만)
    grant select on public.lite_plus to service_role;
  end if;
end $$;

-- ── 한 번만(표시 lite_v2_relevel_0144): 2판의 레벨 걸음(1만 보)으로 신발 레벨을 다시 센다 — 올라가기만 한다 ──
-- 예전(2만 보)으로 쌓은 걸음이 새 기준의 레벨보다 낮게 남지 않게. 2판으로 올라갈 때만(V1 로 올리면 건너뛰고 표시도 남기지 않는다).
-- 이미 했거나 V1 이면 null, 했으면 올라간 신발 수
create or replace function economy.lite_v2_relevel_0144() returns int
language plpgsql security definer set search_path = public, economy as $$
declare
  v_spl int;
  v_max int;
  v_n int;
begin
  if exists (select 1 from public.economy_settings where key = 'lite_v2_relevel_0144') or not economy.lite_v2() then
    return null;
  end if;
  v_spl := economy.lite_v2_steps_per_level();
  v_max := economy.lite_max_level();
  update public.lite_shoes s
     set level = x.lv,
         steps_in_level = case when x.lv >= v_max then 0 else (s.total_steps - (x.lv - 1)::bigint * v_spl)::int end
    from (select y.id, least(1 + y.total_steps / v_spl, v_max)::int as lv from public.lite_shoes y for update) x
   where x.id = s.id and x.lv > s.level;
  get diagnostics v_n = row_count;
  insert into public.economy_settings (key, value) values ('lite_v2_relevel_0144', to_jsonb(now()::text))
  on conflict (key) do nothing;
  return v_n;
end $$;
revoke all on function economy.lite_v2_relevel_0144() from public, anon, authenticated;
select economy.lite_v2_relevel_0144();
