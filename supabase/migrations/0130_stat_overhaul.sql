-- 0130 — 능력치 대격변(경제 5판) · 행운 (2026-11-29, 꺼 둔 채)
--
-- 사용자 "대격변 패치까지 해놔". 설계: docs/stat-overhaul-2026-11-21.md(능력치 넷 · 굽이 · B · K) · docs/luck-spec-2026-11-21.md(행운).
-- 이 판에서 만드는 것과 미룬 것: docs/stat-overhaul-v5-build-2026-11-29.md.
--
-- 켜기 전에는 지금 셈과 똑같다(stat_rule = "V4"). 켜는 것은 공지 · 새 앱이 나간 뒤 SQL 창에서 한 번:
--     select economy.stat_v5_switch();      -- 규칙 V5 · 하루 에너지 상한 16.5 · 모든 신발 포인트 되돌림 · 행운 · 착화감 옮기기
-- 되돌리기: select economy.stat_v5_off();   -- 규칙 V4 · 에너지 상한 10(포인트는 되돌린 채 — 다시 나누면 된다)
--
-- 5판 규칙(stat_rule = V5)
--   굽이     효과 = 한계 × (1 − e^(−포인트 ÷ τ)), τ = 그 등급 만렙 포인트의 20% — 넷 모두
--   효율     걸음당 SUP = 0.0118 × 뽑은 효율 × K(등급) × (1 + B(등급) × 굽이). 신발을 빨리 닳게 하지도, 에너지를 더 쓰게 하지도 않는다
--   내구도   최대 내구도 × (1 + B × 굽이) · 에너지 1 로 걷는 걸음 × (1 + B/2 × 굽이). 가득 수리비는 그대로(포인트와 상관없다)
--   착화감   이 러닝 SUP × (뽑은 착화감 + B × 굽이) × 상태 — 상태 = 내구도 50% 이상 1, 0% 까지 줄어 0(다 닳은 구간은 없다)
--   행운     λ = 뽑은 값 + (끝 − 뽑은 값) × 굽이, 끝 = 등급마다(일반 40 … 피니시 100). 출발 · 줍기 · 보상 · 크루(늘 발동)
--   닳은 뒤  적립 13% · 0% 로 출발했으면 끝난 뒤 (50 − 레벨)% × (1 − 0.5 λ) 로 손상 — 100% 수리 전까지 적립 0 · 앱은 출발을 막는다
--   에너지   하루 에너지는 러너 레벨(0121) — 켤 때 상한 runner_energy_cap 을 16.5(약 60분)로 올린다
--
-- 셈의 자리: record_session 의 본문(0123)은 economy.record_session_v4 로 옮기고, public.record_session 은 그것을 부른 뒤
-- 5판이면 economy.v5_after_session 이 착화감 · 행운 · 손상을 따로 줄로 더한다(원장 EARN_WALK · ref 'v5:<러닝>:…').
-- **이 뒤로 record_session 의 셈을 고칠 때는 economy.record_session_v4 를 고친다** — public.record_session 을 0123 본문으로
-- 다시 만들면 5판 몫이 사라진다(이 파일을 다시 올리면 되살아난다).

-- ════════════════════════════════════════════════════════════════════
--  1. 설정 · 비밀 값
-- ════════════════════════════════════════════════════════════════════
insert into public.economy_settings (key, value) values
  ('stat_rule', '"V4"'),
  -- 등급마다 한계 B · 뽑은 효율에 곱하는 K — tools/economy_sim/stats_v5_fit.txt(만렙 하루 · 레벨 값이 지금과 같게 맞춘 값)
  ('v5_b', '{"COMMON": 0.134, "RARE": 0.217, "EPIC": 0.37, "LEGENDARY": 0.531, "REDLINE": 0.661, "FINISH": 0.785}'),
  ('v5_k', '{"COMMON": 0.907, "RARE": 0.864, "EPIC": 0.824, "LEGENDARY": 0.795, "REDLINE": 0.767, "FINISH": 0.753}'),
  ('v5_tau', '0.2'),
  ('v5_worn_rate', '0.13'),
  ('v5_cond_full', '0.5'),
  ('v5_energy_cap', '16.5'),
  -- 행운(luck-spec 12장)
  ('luck_start', '[0.03, 0.22]'),
  ('luck_find', '[0.06, 0.30]'),
  ('luck_reward', '[0.015, 0.09]'),
  ('luck_caps', '[0.50, 0.70, 0.25]'),
  ('luck_reward_bonus', '[0.10, 0.30]'),
  ('luck_reward_flat', '[8, 1.2]'),
  ('luck_flat_cap', '0.10'),
  ('luck_min_steps', '1500'),
  ('luck_reward_runs', '[2, 2]'),
  ('luck_energy_step', '5'),
  ('luck_flow', '[1.5, 1.5, 2, 2.0]'),
  ('luck_streak', '[0.03, 7]'),
  ('luck_pity', '[0.04, 10]'),
  ('luck_find_daily_cap', '6'),
  ('luck_start_buffs', '[0.30, 0.50, 1.0]'),
  ('luck_passive', '[0.5, 0.10]'),
  ('luck_event_mult', '1'),
  ('crew_luck_buff', '[0.02, 0.12, 0.15]'),
  ('crew_luck_flat', '[1, 12]'),
  ('crew_flat_share', '[0.10, 0.25, 20]'),
  ('crew_luck_scale', '[3, 0.02, 0.03]')
on conflict (key) do nothing;

insert into economy.app_secrets (name, value)
values ('luck_salt', encode(sha256(convert_to(gen_random_uuid()::text || gen_random_uuid()::text || clock_timestamp()::text, 'UTF8')), 'hex'))
on conflict (name) do nothing;

-- ════════════════════════════════════════════════════════════════════
--  2. 신발 — 행운 · 5판 착화감 · 손상
-- ════════════════════════════════════════════════════════════════════
alter table public.market_sneakers add column if not exists luck_base int;
alter table public.market_sneakers add column if not exists pts_luck int not null default 0;
alter table public.market_sneakers add column if not exists comfort_v5 numeric(6, 4);
alter table public.market_sneakers add column if not exists damaged_at timestamptz;
-- 0066 의 백업 표는 신발 표와 칸이 같아야 한다(검사가 초기화를 다시 부른다 — 0118 forge_xp 와 같이)
alter table if exists economy.backup_0066_market_sneakers add column if not exists luck_base int;
alter table if exists economy.backup_0066_market_sneakers add column if not exists pts_luck int;
alter table if exists economy.backup_0066_market_sneakers add column if not exists comfort_v5 numeric(6, 4);
alter table if exists economy.backup_0066_market_sneakers add column if not exists damaged_at timestamptz;
comment on column public.market_sneakers.luck_base is '뽑은 행운 0 ~ 100(등급 범위 안 — 씨앗으로 한 번 정한다, 0130)';
comment on column public.market_sneakers.pts_luck is '행운에 나눈 포인트(0130 — 5판에서만 쓴다)';
comment on column public.market_sneakers.comfort_v5 is '5판 뽑은 착화감(최종 SUP +몫, 0.025 × 등급 ~ + 0.05) — 지금 착화감 자리를 그대로 옮긴다(0130)';
comment on column public.market_sneakers.damaged_at is '0% 로 출발해 손상된 때(0130) — 100% 수리하면 비운다. 손상된 동안 적립 0';

create or replace function economy.stat_v5_on() returns boolean
language sql stable security definer set search_path = public, economy as $$
  select coalesce(economy.setting('stat_rule') #>> '{}', 'V4') = 'V5'
$$;
revoke all on function economy.stat_v5_on() from public;

-- 등급 순번 · 행운 · 착화감 범위
create or replace function economy.v5_luck_range(p_rarity text, out lo int, out hi int)
language sql immutable set search_path = public, economy as $$
  select case p_rarity when 'COMMON' then 0 when 'RARE' then 4 when 'EPIC' then 8 when 'LEGENDARY' then 12
                       when 'REDLINE' then 16 else 20 end,
         case p_rarity when 'COMMON' then 8 when 'RARE' then 14 when 'EPIC' then 20 when 'LEGENDARY' then 26
                       when 'REDLINE' then 32 else 40 end
$$;
create or replace function economy.v5_luck_max(p_rarity text) returns numeric
language sql immutable set search_path = public, economy as $$ select 40 + 12 * coalesce(economy.rarity_ord(p_rarity), 0)::numeric $$;
create or replace function economy.v5_comfort_range(p_rarity text, out lo numeric, out hi numeric)
language sql immutable set search_path = public, economy as $$
  select 0.025 * coalesce(economy.rarity_ord(p_rarity), 0), 0.025 * coalesce(economy.rarity_ord(p_rarity), 0) + 0.05
$$;

revoke all on function economy.v5_luck_range(text), economy.v5_luck_max(text), economy.v5_comfort_range(text) from public;

-- 0 ~ 1 의 자리 — 씨앗(없으면 신발 번호)으로 한 번
create or replace function economy.v5_roll(p_key text) returns numeric
language sql immutable set search_path = public, economy as $$
  select (('x' || substr(md5(p_key), 1, 12))::bit(48)::bigint % 1000000) / 999999.0
$$;
revoke all on function economy.v5_roll(text) from public;

-- 새 신발 · 아직 값이 없는 신발에 행운 · 5판 착화감을 넣는다(규칙과 상관없이 — 켜는 날 다시 셀 필요가 없게)
create or replace function economy.v5_fill_shoe() returns trigger
language plpgsql security definer set search_path = public, economy as $$
declare
  r record;
  c record;
  q numeric;
begin
  -- 등급이 바뀌면(운영자 · 검사) 그 등급 범위로 다시
  if tg_op = 'UPDATE' and new.rarity is distinct from old.rarity then
    new.luck_base := null;
    new.comfort_v5 := null;
  end if;
  if new.luck_base is null then
    r := economy.v5_luck_range(new.rarity);
    new.luck_base := r.lo + round((r.hi - r.lo) * economy.v5_roll('luck:' || coalesce(new.id, 0) || ':' || coalesce(new.mint_number, 0)))::int;
  end if;
  if new.comfort_v5 is null then
    -- 지금 착화감이 범위 안 어디쯤인지(0 ~ 1)를 그대로 새 범위에 — 잘 뽑은 신발은 그대로 잘 뽑은 신발
    r := economy.comfort_range(new.rarity);
    q := case when r.hi > r.lo then least(greatest((coalesce(new.comfort_bps, r.lo) - r.lo)::numeric / (r.hi - r.lo), 0), 1) else 0.5 end;
    c := economy.v5_comfort_range(new.rarity);
    new.comfort_v5 := round(c.lo + (c.hi - c.lo) * q, 4);
  end if;
  -- 다 고쳐졌으면 손상은 풀린다(수리 · 내구도 초기화권 · 레벨 업의 가득 채움 — 어느 길이든)
  if new.damaged_at is not null and new.dur_max > 0 and new.dur_now >= new.dur_max then
    new.damaged_at := null;
  end if;
  return new;
end $$;
drop trigger if exists market_sneakers_v5_fill on public.market_sneakers;
create trigger market_sneakers_v5_fill before insert or update on public.market_sneakers
  for each row execute function economy.v5_fill_shoe();

-- 이미 있는 신발에 한 번(트리거가 채운다)
update public.market_sneakers set luck_base = luck_base where luck_base is null or comfort_v5 is null;

-- ════════════════════════════════════════════════════════════════════
--  3. 굽이 · 한계 — 등급마다 B · K · τ
-- ════════════════════════════════════════════════════════════════════
create or replace function economy.v5_b(p_rarity text) returns numeric
language sql stable security definer set search_path = public, economy as $$
  select coalesce((economy.setting('v5_b') ->> p_rarity)::numeric,
                  case p_rarity when 'COMMON' then 0.134 when 'RARE' then 0.217 when 'EPIC' then 0.37
                                when 'LEGENDARY' then 0.531 when 'REDLINE' then 0.661 else 0.785 end)
$$;
create or replace function economy.v5_k(p_rarity text) returns numeric
language sql stable security definer set search_path = public, economy as $$
  select coalesce((economy.setting('v5_k') ->> p_rarity)::numeric,
                  case p_rarity when 'COMMON' then 0.907 when 'RARE' then 0.864 when 'EPIC' then 0.824
                                when 'LEGENDARY' then 0.795 when 'REDLINE' then 0.767 else 0.753 end)
$$;
-- 굽이 0 ~ 1 — 1 − e^(−포인트 ÷ (τ × 만렙 포인트))
create or replace function economy.v5_curve(p_pts int, p_rarity text) returns numeric
language sql stable security definer set search_path = public, economy as $$
  select case when coalesce(p_pts, 0) <= 0 then 0
              else 1 - exp(-p_pts::numeric / greatest(economy.fx('v5_tau', 0.2)
                       * economy.points_total_of('DRAW', p_rarity, economy.max_level(p_rarity)), 1)) end
$$;
revoke all on function economy.v5_b(text), economy.v5_k(text), economy.v5_curve(int, text) from public;

-- 행운 λ(0 ~ 1)
create or replace function economy.v5_lambda(s public.market_sneakers) returns numeric
language sql stable security definer set search_path = public, economy as $$
  select case when s.id is null or s.origin in ('IMPORT', 'MINT') then 0
              else least(greatest((coalesce(s.luck_base, 0)
                     + greatest(economy.v5_luck_max(s.rarity) - coalesce(s.luck_base, 0), 0) * economy.v5_curve(s.pts_luck, s.rarity))
                     / 100.0, 0), 1) end
$$;
-- 착화감(최종 SUP +몫, 상태 1 일 때)
create or replace function economy.v5_comfort(s public.market_sneakers) returns numeric
language sql stable security definer set search_path = public, economy as $$
  select case when s.id is null or s.origin in ('IMPORT', 'MINT') then 0
              else coalesce(s.comfort_v5, 0) + economy.v5_b(s.rarity) * economy.v5_curve(s.pts_comfort, s.rarity) end
$$;
revoke all on function economy.v5_lambda(public.market_sneakers), economy.v5_comfort(public.market_sneakers) from public;

-- ── 지금 셈의 자리에 5판을 넣는다 — 규칙이 V4 면 예전과 똑같다 ──
-- 효율: 5판이면 (1 + 뽑은 효율) × K × (1 + B × 굽이) − 1. 착화감 자리(에너지 절약 bps)는 5판이면 내구도 포인트의 에너지 몫
create or replace function economy.shoe_effective(s public.market_sneakers, out efficiency_bps integer, out comfort_bps integer,
    out level integer, out durability numeric, out points_total integer, out points_free integer)
returns record language plpgsql stable security definer set search_path = public, economy as $$
declare
  v5 boolean := economy.stat_v5_on();
begin
  if s.origin in ('IMPORT', 'MINT') then
    efficiency_bps := 0; comfort_bps := 0; level := 1;
  elsif v5 then
    efficiency_bps := greatest(round((10000 + s.efficiency_bps) * economy.v5_k(s.rarity)
                                     * (1 + economy.v5_b(s.rarity) * economy.v5_curve(s.pts_eff, s.rarity))) - 10000, -9000)::int;
    comfort_bps := round(10000 * (1 - 1 / (1 + economy.v5_b(s.rarity) / 2 * economy.v5_curve(s.pts_dur, s.rarity))))::int;
    level := s.level;
  else
    efficiency_bps := (round((10000 + s.efficiency_bps) * (1 + economy.point_rate_of(s.rarity) * s.pts_eff / 10000.0)) - 10000)::int;
    comfort_bps := least(economy.comfort_with_points(s.comfort_bps, s.rarity, s.pts_comfort), economy.comfort_cap_bps());
    level := s.level;
  end if;
  durability := s.durability_pts;
  points_total := economy.points_total_of(s.origin, s.rarity, s.level);
  points_free := points_total - s.pts_eff - s.pts_comfort - s.pts_dur - case when v5 then coalesce(s.pts_luck, 0) else 0 end;
end $$;

-- 최대 내구도: 5판이면 뽑은 값 × (1 + B × 굽이)
create or replace function economy.dur_max_of(p_base int, p_rarity text, p_pts int) returns int
language sql stable security definer set search_path = public, economy as $$
  select case when economy.stat_v5_on()
              then round(p_base * (1 + economy.v5_b(p_rarity) * economy.v5_curve(coalesce(p_pts, 0), p_rarity)))::int
              else (p_base + round(p_base * economy.point_rate_of(p_rarity) * coalesce(p_pts, 0) / 10000.0))::int end
$$;

revoke all on function economy.shoe_effective(public.market_sneakers), economy.dur_max_of(int, text, int) from public, anon, authenticated;

-- 효율의 부작용(빨리 닳음 · 에너지 더 씀)은 5판에 없다
create or replace function economy.wear_mult(s public.market_sneakers)
returns numeric language sql stable security definer set search_path = public, economy as $$
  select case when economy.stat_v5_on() then 1
              else power(economy.eff_point_mult(s), least(greatest(economy.fx('eff_wear_exp', 1), 0), 1)) end
$$;
create or replace function economy.energy_mult(s public.market_sneakers)
returns numeric language sql stable security definer set search_path = public, economy as $$
  select case when economy.stat_v5_on() then 1
              else power(economy.eff_point_mult(s), least(greatest(economy.fx('eff_energy_exp', 1), 0), 1)) end
$$;

-- 포인트 배수 — 5판이면 굽이(1 + B × 굽이). 수리비(0119 repair_unit_of)는 이 둘로 나눠 "가득 수리비는 포인트와 상관없다"를 지킨다
create or replace function economy.eff_point_mult(s public.market_sneakers)
returns numeric language sql stable security definer set search_path = public, economy as $$
  select case when s.id is null or s.origin in ('IMPORT', 'MINT') then 1
              when economy.stat_v5_on() then 1 + economy.v5_b(s.rarity) * economy.v5_curve(s.pts_eff, s.rarity)
              else 1 + economy.point_rate_of(s.rarity) * coalesce(s.pts_eff, 0) / 10000.0 end
$$;
create or replace function economy.dur_point_mult(s public.market_sneakers)
returns numeric language sql stable security definer set search_path = public, economy as $$
  select case when s.id is null or s.origin in ('IMPORT', 'MINT') then 1
              when economy.stat_v5_on() then 1 + economy.v5_b(s.rarity) * economy.v5_curve(s.pts_dur, s.rarity)
              else 1 + economy.point_rate_of(s.rarity) * coalesce(s.pts_dur, 0) / 10000.0 end
$$;
create or replace function economy.repair_unit_of(s public.market_sneakers)
returns numeric language sql stable security definer set search_path = public, economy as $$
  select case when economy.stat_v5_on() then
           round(coalesce(economy.setting_num('repair_share'), 0.45) * 110 * economy.points_per_step() / 5
                 * (10000 + (economy.shoe_effective(s)).efficiency_bps) / 10000.0
                 / economy.eff_point_mult(s) / economy.dur_point_mult(s), 8)
         else
           round(coalesce(economy.setting_num('repair_share'), 0.45) * 110 * economy.points_per_step() / 5
                 * (10000 + (economy.shoe_effective(s)).efficiency_bps) / 10000.0
                 / economy.wear_mult(s)
                 / power(economy.dur_point_mult(s), least(greatest(economy.fx('dur_repair_exp', 1), 0), 1)), 8) end
$$;

-- 닳은 뒤 적립 — 5판 13%
do $$
begin
  -- worn_rate 의 지금 정의(0119)를 economy.worn_rate_v4 로 옮기고 5판 갈래로 감싼다. 다시 올릴 때는 0119 가 방금 다시 만든 것을 옮긴다
  drop function if exists economy.worn_rate_v4();
  alter function economy.worn_rate() rename to worn_rate_v4;
end $$;
revoke all on function economy.worn_rate_v4() from public, anon, authenticated;
create or replace function economy.worn_rate() returns numeric
language sql stable security definer set search_path = public, economy as $$
  select case when economy.stat_v5_on() then least(greatest(economy.fx('v5_worn_rate', 0.13), 0), 1)
              else economy.worn_rate_v4() end
$$;
revoke all on function economy.worn_rate() from public, anon, authenticated;

-- 포인트 합 검사에 행운을 넣는다
alter table public.market_sneakers drop constraint if exists market_sneakers_points_check;
alter table public.market_sneakers add constraint market_sneakers_points_check check (
  dur_base > 0 and dur_max = economy.dur_max_of(dur_base, rarity, pts_dur) and dur_now >= 0 and dur_now <= dur_max
  and pts_eff >= 0 and pts_comfort >= 0 and pts_dur >= 0 and pts_luck >= 0
  and pts_eff + pts_comfort + pts_dur + pts_luck <= economy.points_total_of(origin, rarity, level)) not valid;

-- ════════════════════════════════════════════════════════════════════
--  4. 포인트 나누기 — 5판은 넷
-- ════════════════════════════════════════════════════════════════════
create or replace function public.sneaker_points_set_v5(p_id bigint, p_efficiency integer, p_comfort integer, p_durability integer,
    p_luck integer, p_request uuid default null)
returns integer
language plpgsql security definer set search_path = public, economy as $$
declare
  v_user uuid := auth.uid();
  v public.market_sneakers;
  v_prev numeric;
  v_total int;
  v_lowered boolean;
  v_free int;
  v_max_old int;
  v_max_new int;
begin
  if v_user is null then
    raise exception '로그인이 필요합니다' using errcode = '28000';
  end if;
  perform pg_advisory_xact_lock(hashtext('ledger:' || v_user::text));
  if p_request is not null then
    select r.result into v_prev from economy.request_receipts r where r.user_id = v_user and r.request_id = p_request;
    if found then
      return v_prev::int;
    end if;
  end if;
  v := economy.my_app_sneaker(v_user, p_id);
  if v.origin in ('IMPORT', 'MINT') then
    raise exception '예전 신발은 포인트가 없습니다' using errcode = '22023';
  end if;
  if p_efficiency is null or p_comfort is null or p_durability is null or p_luck is null
     or p_efficiency < 0 or p_comfort < 0 or p_durability < 0 or p_luck < 0 then
    raise exception '포인트가 올바르지 않습니다' using errcode = '22023';
  end if;
  if p_luck > 0 and not economy.stat_v5_on() then
    raise exception '행운은 새 능력치 규칙에서 나눌 수 있습니다' using errcode = '22023';
  end if;
  v_total := economy.points_total_of(v.origin, v.rarity, v.level);
  if p_efficiency + p_comfort + p_durability + p_luck > v_total then
    raise exception '포인트가 모자랍니다' using errcode = '23514';
  end if;
  v_lowered := p_efficiency < v.pts_eff or p_comfort < v.pts_comfort or p_durability < v.pts_dur or p_luck < v.pts_luck;
  if v_lowered and not v.pts_respec then
    raise exception '나눈 포인트는 되돌릴 수 없습니다' using errcode = '23514';
  end if;
  if not economy.stat_v5_on() and p_comfort > v.pts_comfort
     and economy.comfort_with_points(v.comfort_bps, v.rarity, p_comfort) > economy.comfort_cap_bps() then
    raise exception '착화감은 에너지 70%%를 아끼는 데까지 올릴 수 있습니다' using errcode = '23514';
  end if;
  v_max_old := economy.dur_max_of(v.dur_base, v.rarity, v.pts_dur);
  v_max_new := economy.dur_max_of(v.dur_base, v.rarity, p_durability);
  update public.market_sneakers
     set pts_eff = p_efficiency, pts_comfort = p_comfort, pts_dur = p_durability, pts_luck = p_luck,
         -- 남은 내구도는 비율을 지킨다(0119)
         dur_now = least(round(dur_now::numeric * v_max_new / greatest(v_max_old, 1))::int, v_max_new),
         pts_respec = pts_respec and not v_lowered,
         updated_at = now()
   where id = p_id;
  v_free := v_total - p_efficiency - p_comfort - p_durability - p_luck;
  if p_request is not null then
    insert into economy.request_receipts (user_id, request_id, kind, result)
    values (v_user, p_request, 'POINTS:' || p_id, v_free);
  end if;
  return v_free;
end $$;
revoke all on function public.sneaker_points_set_v5(bigint, integer, integer, integer, integer, uuid) from public, anon;
grant execute on function public.sneaker_points_set_v5(bigint, integer, integer, integer, integer, uuid) to authenticated;

-- 예전 앱(셋) — 행운은 그대로 둔 채 넷으로
create or replace function public.sneaker_points_set(p_id bigint, p_efficiency integer, p_comfort integer, p_durability integer,
    p_request uuid default null)
returns integer
language plpgsql security definer set search_path = public, economy as $$
declare v public.market_sneakers;
begin
  if auth.uid() is null then
    raise exception '로그인이 필요합니다' using errcode = '28000';
  end if;
  v := economy.my_app_sneaker(auth.uid(), p_id);
  return public.sneaker_points_set_v5(p_id, p_efficiency, p_comfort, p_durability, coalesce(v.pts_luck, 0), p_request);
end $$;

-- ════════════════════════════════════════════════════════════════════
--  5. 행운 상태 · 러닝마다 5판 결과
-- ════════════════════════════════════════════════════════════════════
create table if not exists economy.luck_state (
  user_id uuid primary key references auth.users (id) on delete cascade,
  carry numeric(10, 4) not null default 0,          -- 줍기까지 쌓인 에너지(러닝 · 날을 넘어)
  pity int not null default 0,                      -- 아깝다 게이지
  find_seq int not null default 0,                  -- 줍기 굴림 순번(다시 굴리기 없음)
  finds_day date,
  finds_n int not null default 0,
  reward_day date,
  reward_n int not null default 0,
  start_day date,
  start_n int not null default 0,
  afterglow_until timestamptz,                      -- 여운 — 보상 행운이 터진 뒤 24시간
  shards int not null default 0,                    -- 상자 조각(5개 → 일반 상자)
  updated_at timestamptz not null default now()
);
alter table economy.luck_state enable row level security;

create table if not exists economy.v5_sessions (
  session_id bigint primary key references public.walk_sessions (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  result jsonb not null default '{}'::jsonb,
  extra_sup numeric(20, 4) not null default 0,
  created_at timestamptz not null default now()
);
alter table economy.v5_sessions enable row level security;
create index if not exists v5_sessions_user on economy.v5_sessions (user_id, created_at desc);
revoke all on economy.luck_state, economy.v5_sessions from public, anon, authenticated;

-- 다시 굴릴 수 없는 굴림 — 계정 · 종류 · 순번에 묶인 0 ~ 1
create or replace function economy.luck_u(p_user uuid, p_key text) returns numeric
language sql stable security definer set search_path = public, economy as $$
  select (('x' || substr(md5(coalesce((select s.value from economy.app_secrets s where s.name = 'luck_salt'), '')
                             || ':' || p_user || ':' || p_key), 1, 12))::bit(48)::bigint % 1000000) / 1000000.0
$$;
revoke all on function economy.luck_u(uuid, text) from public;

-- 설정 배열의 칸
create or replace function economy.lx(p_key text, p_i int, p_default numeric) returns numeric
language sql stable security definer set search_path = public, economy as $$
  select coalesce((economy.setting(p_key) ->> p_i)::numeric, p_default)
$$;
revoke all on function economy.lx(text, int, numeric) from public;

-- 연속으로 달린 날(유효 러닝이 있는 한국 날짜, 오늘 포함 · 최대 n)
create or replace function economy.luck_streak_days(p_user uuid, p_day date, p_max int) returns int
language plpgsql stable security definer set search_path = public, economy as $$
declare d int := 0;
begin
  while d < p_max and exists (
    select 1 from public.walk_sessions s
     where s.user_id = p_user and s.verdict <> 'VOID'
       and s.started_at >= economy.game_day_start(p_day - d) and s.started_at < economy.game_day_start(p_day - d + 1)) loop
    d := d + 1;
  end loop;
  return d;
end $$;
revoke all on function economy.luck_streak_days(uuid, date, int) from public;

-- ════════════════════════════════════════════════════════════════════
--  6. 러닝을 올린 뒤 — 착화감 · 행운 · 손상(5판)
-- ════════════════════════════════════════════════════════════════════
create or replace function economy.v5_after_session(p_session bigint, p_snap jsonb) returns jsonb
language plpgsql security definer set search_path = public, economy as $$
declare
  s public.walk_sessions;
  shoe public.market_sneakers;
  st economy.luck_state;
  v_user uuid;
  v_day date;
  v_before jsonb;
  v_dur0 numeric;
  v_max0 numeric;
  v_damaged0 boolean := false;
  v_personal boolean;
  v_valid boolean;
  v_lam numeric := 0;
  v_points numeric;
  v_cmf numeric := 0;
  v_cond numeric := 0;
  v_full_share numeric := 1;
  v_life_sec numeric;
  v_p0 numeric; v_p1 numeric; v_hi numeric; v_lo numeric; v_top numeric; v_bot numeric;
  v_streak numeric := 1;
  v_mult numeric := 1;
  v_res jsonb := '{}'::jsonb;
  v_extra numeric := 0;
  v_add numeric;
  v_room numeric;
  v_buff text;
  v_p numeric;
  v_u numeric;
  v_energy numeric;
  v_rolls int;
  v_found int := 0;
  v_chain boolean := false;
  v_tier text;
  v_finds jsonb := '[]'::jsonb;
  v_loot text;
  v_sh int := 0;
  v_boxes int := 0;
  v_pct numeric := 0;
  v_flat numeric := 0;
  v_hit boolean := false;
  v_n int; v_crew_s numeric; v_g numeric; v_lvl int; v_buffpct numeric; v_crewflat numeric; v_share numeric;
  v_new_account boolean;
  v_dmg_p numeric;
  v_luck numeric;
  v_wear int;
  v_seq int;
begin
  select * into s from public.walk_sessions w where w.id = p_session;
  if not found or exists (select 1 from economy.v5_sessions x where x.session_id = p_session) then
    return coalesce((select x.result from economy.v5_sessions x where x.session_id = p_session), '{}'::jsonb);
  end if;
  v_user := s.user_id;
  v_day := economy.game_day(s.started_at);
  v_personal := s.energy_pool <> 'CREW';
  v_points := coalesce(s.points_awarded, 0);
  insert into economy.v5_sessions (session_id, user_id) values (p_session, v_user);

  if s.sneaker_id is not null then
    select * into shoe from public.market_sneakers m where m.id = s.sneaker_id;
    v_before := p_snap -> s.sneaker_id::text;
    v_dur0 := coalesce((v_before ->> 'dur')::numeric, shoe.dur_now);
    v_max0 := greatest(coalesce((v_before ->> 'max')::numeric, shoe.dur_max), 1);
    v_damaged0 := coalesce((v_before ->> 'dmg')::boolean, false);
    v_lam := economy.v5_lambda(shoe);
  end if;
  v_valid := s.verdict = 'CLEAN' and s.gps_backed and coalesce(s.verified_steps, 0) >= economy.lx('luck_min_steps', 0, 1500)
             and (select coalesce(p.created_at, now()) from public.profiles p where p.id = v_user) <= s.started_at;

  -- ── 손상된 신발로 달렸다 — 적립 없음(앱은 출발을 막는다) ──
  if v_personal and v_damaged0 then
    if v_points > 0 then
      perform economy.ledger_apply(v_user, 'EARN_WALK', -v_points, '손상된 신발 — 100% 수리 전에는 적립이 없습니다', 'v5:' || p_session || ':damaged');
    end if;
    update public.walk_sessions w set points_awarded = 0,
           verdict_reason = concat_ws(' · ', nullif(w.verdict_reason, ''), '손상된 신발은 100% 수리 전까지 적립이 없습니다')
     where w.id = p_session;
    v_res := jsonb_build_object('damaged_shoe', true, 'extra', -v_points);
    update economy.v5_sessions set result = v_res, extra_sup = -v_points where session_id = p_session;
    return v_res;
  end if;

  if s.verdict = 'VOID' then
    update economy.v5_sessions set result = '{}'::jsonb where session_id = p_session;
    return '{}'::jsonb;
  end if;

  insert into economy.luck_state (user_id) values (v_user) on conflict do nothing;
  select * into st from economy.luck_state where user_id = v_user for update;
  v_streak := 1 + economy.lx('luck_streak', 0, 0.03) * least(economy.luck_streak_days(v_user, v_day, economy.lx('luck_streak', 1, 7)::int),
                                                          economy.lx('luck_streak', 1, 7));
  v_streak := v_streak * greatest(economy.fx('luck_event_mult', 1), 0);
  v_new_account := (select p.created_at from public.profiles p where p.id = v_user)
                   > now() - make_interval(days => coalesce(economy.setting_num('new_account_days'), 7)::int);

  if v_personal and shoe.id is not null then
    -- ── 출발 행운 — 그날 n번째 유효 러닝에 묶인다 ──
    if v_valid then
      if st.start_day is distinct from v_day then st.start_day := v_day; st.start_n := 0; end if;
      st.start_n := st.start_n + 1;
      v_p := (economy.lx('luck_start', 0, 0.03) + economy.lx('luck_start', 1, 0.22) * v_lam) * v_streak
             * case when st.afterglow_until is not null and st.afterglow_until > s.started_at then economy.lx('luck_flow', 3, 2.0) else 1 end;
      v_p := least(v_p, economy.lx('luck_caps', 0, 0.50));
      if economy.luck_u(v_user, 'start:' || v_day || ':' || st.start_n) < v_p then
        v_u := economy.luck_u(v_user, 'startkind:' || v_day || ':' || st.start_n);
        v_buff := case when v_u < 1 / 3.0 then 'ENERGY' when v_u < 2 / 3.0 then 'WEAR' else 'LUCK' end;
        v_mult := economy.lx('luck_flow', 0, 1.5);
        if v_buff = 'ENERGY' and coalesce(s.energy_used, 0) > 0 then
          -- 가벼운 발걸음 — 이 러닝의 에너지 −30%
          update public.energy_days e set used = greatest(e.used - round(s.energy_used * economy.lx('luck_start_buffs', 0, 0.30), 4), 0)
           where e.user_id = v_user and e.day = v_day;
          update public.walk_sessions w set energy_used = round(w.energy_used * (1 - economy.lx('luck_start_buffs', 0, 0.30)), 4)
           where w.id = p_session;
          s.energy_used := round(s.energy_used * (1 - economy.lx('luck_start_buffs', 0, 0.30)), 4);
        elsif v_buff = 'WEAR' then
          -- 튼튼한 끈 — 이 러닝에 닳은 양 −50%
          v_wear := greatest(round(v_dur0)::int - shoe.dur_now, 0);
          if v_wear > 0 then
            update public.market_sneakers m set dur_now = least(m.dur_now + floor(v_wear * economy.lx('luck_start_buffs', 1, 0.50))::int, m.dur_max)
             where m.id = shoe.id returning * into shoe;
          end if;
        elsif v_buff = 'LUCK' then
          -- 좋은 예감 — 보상 운(0.7 ~ 1.3)이 1 아래였으면 1 까지 메운다
          v_luck := coalesce(s.reward_luck, 1);
          if v_luck > 0 and v_luck < 1 and v_points > 0 then
            v_add := round(v_points * (1 / v_luck - 1), 4);
            v_res := v_res || jsonb_build_object('start_luck_sup', v_add);
            v_extra := v_extra + v_add;
          end if;
        end if;
      end if;
    end if;

    -- ── 착화감 — 이 러닝 SUP × 착화감 × 상태(가득 구간만) ──
    v_cmf := economy.v5_comfort(shoe);
    if v_cmf > 0 and v_points > 0 then
      v_p0 := least(v_dur0 / v_max0, 1);
      v_p1 := greatest(shoe.dur_now::numeric / greatest(shoe.dur_max, 1), 0);
      if v_p0 > 0 then
        v_life_sec := v_dur0 * economy.durability_sec_per_point();
        v_full_share := least(1, v_life_sec / greatest(s.duration_sec, 1));
        -- 상태의 평균 — 50% 위는 1, 아래로 곧게 줄어든다
        v_hi := v_p0; v_lo := case when v_full_share < 1 then 0 else v_p1 end;
        if v_hi > v_lo then
          v_top := least(v_hi, economy.fx('v5_cond_full', 0.5)); v_bot := least(v_lo, economy.fx('v5_cond_full', 0.5));
          v_cond := (greatest(greatest(v_hi, economy.fx('v5_cond_full', 0.5)) - greatest(v_lo, economy.fx('v5_cond_full', 0.5)), 0)
                     + case when v_top > v_bot then (v_top * v_top - v_bot * v_bot) / (2 * economy.fx('v5_cond_full', 0.5)) else 0 end)
                    / (v_hi - v_lo);
        else
          v_cond := least(1, v_hi / economy.fx('v5_cond_full', 0.5));
        end if;
        -- 적립 가운데 가득 구간의 몫(닳은 구간은 13% 로 들어 있다)
        v_full_share := v_full_share / (v_full_share + economy.worn_rate() * (1 - v_full_share));
        v_add := round(v_points * v_full_share * v_cmf * v_cond, 4);
        if v_add > 0 then
          v_res := v_res || jsonb_build_object('comfort', v_add);
          v_extra := v_extra + v_add;
        end if;
      end if;
    end if;

    -- ── 줍기 — 쓴 에너지 5 마다 한 번(러닝 · 날을 넘어) ──
    if v_valid and coalesce(s.energy_used, 0) > 0 then
      v_energy := st.carry + s.energy_used;
      v_rolls := floor(v_energy / greatest(economy.lx('luck_energy_step', 0, 5), 0.5))::int;
      st.carry := v_energy - v_rolls * greatest(economy.lx('luck_energy_step', 0, 5), 0.5);
      if st.finds_day is distinct from v_day then st.finds_day := v_day; st.finds_n := 0; end if;
      for i in 1 .. v_rolls loop
        exit when st.finds_n >= economy.lx('luck_find_daily_cap', 0, 6);
        st.find_seq := st.find_seq + 1;
        v_seq := st.find_seq;
        v_p := (economy.lx('luck_find', 0, 0.06) + economy.lx('luck_find', 1, 0.30) * v_lam) * v_streak
               * case when v_buff is not null then v_mult else 1 end
               + st.pity * economy.lx('luck_pity', 0, 0.04);
        v_p := least(v_p, economy.lx('luck_caps', 1, 0.70));
        if st.pity >= economy.lx('luck_pity', 1, 10) or economy.luck_u(v_user, 'find:' || v_seq) < v_p then
          st.pity := 0;
          st.finds_n := st.finds_n + 1;
          v_found := v_found + 1;
          v_u := economy.luck_u(v_user, 'findtier:' || v_seq);
          v_tier := case when v_u < 0.70 - 0.20 * v_lam then 'S' when v_u < 0.95 - 0.08 * v_lam then 'M' else 'L' end;
          if v_chain then v_tier := case v_tier when 'S' then 'M' else 'L' end; end if;
          v_chain := true;
          v_u := economy.luck_u(v_user, 'findloot:' || v_seq);
          v_loot := case v_tier
            when 'S' then 'SHARD1'
            when 'M' then case when v_u < 0.55 then 'SHARD2' when v_u < 0.83 then 'ENERGY_DRINK' else 'RUN_BOOSTER' end
            else case when v_u < 0.60 then 'BOX' when v_u < 0.85 then 'DURABILITY_RESET' when v_u < 0.95 then 'REWARD_DOUBLE' else 'ENERGY_RESET' end end;
          if v_loot in ('SHARD1', 'SHARD2') then
            st.shards := st.shards + case v_loot when 'SHARD1' then 1 else 2 end;
            v_sh := v_sh + case v_loot when 'SHARD1' then 1 else 2 end;
            while st.shards >= 5 loop
              st.shards := st.shards - 5;
              perform economy.box_grant(v_user, 'SHARD:' || p_session || ':' || v_seq || ':' || v_boxes, 'FREE', v_day);
              v_boxes := v_boxes + 1;
            end loop;
          elsif v_loot = 'BOX' then
            perform economy.box_grant(v_user, 'LUCKBOX:' || p_session || ':' || v_seq, 'FREE', v_day);
            v_boxes := v_boxes + 1;
          elsif exists (select 1 from economy.item_kinds k where k.kind = v_loot) then
            perform economy.item_add(v_user, v_loot, 1);
          end if;
          v_finds := v_finds || jsonb_build_object('tier', v_tier, 'loot', v_loot);
        else
          st.pity := st.pity + 1;
          v_chain := false;
        end if;
      end loop;
      if jsonb_array_length(v_finds) > 0 or v_rolls > 0 then
        v_res := v_res || jsonb_build_object('finds', v_finds, 'rolls', v_rolls, 'pity', st.pity, 'shards', st.shards, 'boxes', v_boxes);
      end if;
    end if;

    -- ── 보상 행운 — 퍼센트 · 고정을 따로(에너지 2 이상 · 하루 두 러닝) ──
    if v_valid and v_points > 0 and coalesce(s.energy_used, 0) >= economy.lx('luck_reward_runs', 0, 2) then
      if st.reward_day is distinct from v_day then st.reward_day := v_day; st.reward_n := 0; end if;
      if st.reward_n < economy.lx('luck_reward_runs', 1, 2) then
        st.reward_n := st.reward_n + 1;
        v_p := (economy.lx('luck_reward', 0, 0.015) + economy.lx('luck_reward', 1, 0.09) * v_lam) * v_streak
               * case when v_found >= economy.lx('luck_flow', 2, 2) then economy.lx('luck_flow', 1, 1.5) else 1 end;
        v_p := least(v_p, economy.lx('luck_caps', 2, 0.25));
        if economy.luck_u(v_user, 'rpct:' || p_session) < v_p then
          v_u := economy.luck_u(v_user, 'rpctsize:' || p_session);
          v_pct := economy.lx('luck_reward_bonus', 0, 0.10)
                   + (economy.lx('luck_reward_bonus', 1, 0.30) - economy.lx('luck_reward_bonus', 0, 0.10)) * v_u * v_u;
          v_add := round(v_points * v_pct, 4);
          v_res := v_res || jsonb_build_object('reward_pct', round(v_pct, 4), 'reward_pct_sup', v_add);
          v_extra := v_extra + v_add;
          v_hit := true;
        end if;
        if economy.luck_u(v_user, 'rflat:' || p_session) < v_p then
          v_flat := least(economy.lx('luck_reward_flat', 0, 8) + economy.lx('luck_reward_flat', 1, 1.2) * shoe.level,
                          v_points * economy.fx('luck_flat_cap', 0.10) * case when v_new_account then 0.5 else 1 end);
          v_flat := round(greatest(v_flat, 0), 4);
          if v_flat > 0 then
            v_res := v_res || jsonb_build_object('reward_flat_sup', v_flat);
            v_extra := v_extra + v_flat;
            v_hit := true;
          end if;
        end if;
        if v_hit then
          st.afterglow_until := now() + interval '24 hours';
        end if;
      end if;
    end if;

    -- ── 0% 로 출발했다 — 끝난 뒤 손상 굴림 ──
    if v_dur0 <= 0 and s.verdict <> 'VOID' then
      v_dmg_p := greatest(50 - shoe.level, 0) / 100.0 * (1 - economy.lx('luck_passive', 0, 0.5) * v_lam);
      if economy.luck_u(v_user, 'damage:' || p_session) < v_dmg_p then
        update public.market_sneakers m set damaged_at = now() where m.id = shoe.id;
        v_res := v_res || jsonb_build_object('damaged', true);
      end if;
    end if;
    if v_buff is not null then
      v_res := v_res || jsonb_build_object('start_buff', v_buff);
    end if;
    v_res := v_res || jsonb_build_object('luck', round(v_lam * 100, 1));
  elsif not v_personal and v_valid and v_points > 0 then
    -- ── 크루 행운 — 늘 발동(지금까지 함께 달린 사람의 행운 합으로 · 아래 끝) ──
    select count(*), coalesce(sum(economy.v5_lambda(m)), 0) into v_n, v_crew_s
      from public.walk_sessions w join public.market_sneakers m on m.id = w.sneaker_id
     where w.party_id = s.party_id and w.energy_pool = 'CREW' and economy.together_qualifies(w);
    v_n := greatest(v_n, 1);
    select coalesce(c.level, 1) into v_lvl from public.crews c where c.id = s.crew_id;
    v_g := 1 - exp(-v_crew_s / greatest(economy.lx('crew_luck_scale', 0, 3), 0.1));
    v_buffpct := least((economy.lx('crew_luck_buff', 0, 0.02) + (economy.lx('crew_luck_buff', 1, 0.12) - economy.lx('crew_luck_buff', 0, 0.02)) * v_g)
                       * (1 + economy.lx('crew_luck_scale', 1, 0.02) * (coalesce(v_lvl, 1) - 1)), economy.lx('crew_luck_buff', 2, 0.15));
    v_crewflat := (economy.lx('crew_luck_flat', 0, 1) + (economy.lx('crew_luck_flat', 1, 12) - economy.lx('crew_luck_flat', 0, 1)) * v_g)
                  * (1 + economy.lx('crew_luck_scale', 2, 0.03) * (coalesce(v_lvl, 1) - 1));
    v_share := economy.lx('crew_flat_share', 0, 0.10) + (economy.lx('crew_flat_share', 1, 0.25) - economy.lx('crew_flat_share', 0, 0.10))
               * least(greatest(v_n - 2, 0)::numeric / greatest(economy.lx('crew_flat_share', 2, 20) - 2, 1), 1);
    v_crewflat := least(v_crewflat, v_points * v_share * case when v_new_account then 0.5 else 1 end);
    v_add := round(v_points * v_buffpct, 4);
    v_res := v_res || jsonb_build_object('crew_buff', round(v_buffpct, 4), 'crew_buff_sup', v_add, 'crew_flat_sup', round(v_crewflat, 4),
                                         'crew_luck_people', v_n);
    v_extra := v_extra + v_add + round(v_crewflat, 4);
  end if;

  update economy.luck_state x set carry = st.carry, pity = st.pity, find_seq = st.find_seq, finds_day = st.finds_day, finds_n = st.finds_n,
         reward_day = st.reward_day, reward_n = st.reward_n, start_day = st.start_day, start_n = st.start_n,
         afterglow_until = st.afterglow_until, shards = st.shards, updated_at = now()
   where x.user_id = v_user;

  -- ── 하루 최대 SUP 안에서 — 넘는 몫은 주지 않는다 ──
  if v_extra > 0 then
    if economy.daily_max_on() then
      if s.day_max is not null then
        v_room := greatest(s.day_max - economy.day_earned(v_user, v_day), 0);
        v_extra := least(v_extra, v_room);
      end if;
    end if;
    v_extra := round(v_extra, 4);
    if v_extra > 0 then
      perform economy.ledger_apply(v_user, 'EARN_WALK', v_extra, '러닝 — 착화감 · 행운', 'v5:' || p_session);
      update public.walk_sessions w set points_awarded = w.points_awarded + v_extra where w.id = p_session;
    end if;
  end if;
  v_res := v_res || jsonb_build_object('extra', v_extra);
  update economy.v5_sessions set result = v_res, extra_sup = v_extra where session_id = p_session;
  return v_res;
end $$;
revoke all on function economy.v5_after_session(bigint, jsonb) from public;

-- ════════════════════════════════════════════════════════════════════
--  7. record_session — 본문은 economy.record_session_v4(0123), 겉은 5판을 더한다
-- ════════════════════════════════════════════════════════════════════
do $$
begin
  -- 다시 올릴 때: 0123 이 public.record_session 을 본문으로 다시 만들었다 — 예전 사본을 지우고 새 본문을 옮긴다
  if exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
              where n.nspname = 'economy' and p.proname = 'record_session_v4') then
    drop function economy.record_session_v4(timestamptz, timestamptz, int, int, text, int, int, text, boolean, bigint);
  end if;
  alter function public.record_session(timestamptz, timestamptz, int, int, text, int, int, text, boolean, bigint) rename to record_session_v4;
  alter function public.record_session_v4(timestamptz, timestamptz, int, int, text, int, int, text, boolean, bigint) set schema economy;
end $$;
revoke all on function economy.record_session_v4(timestamptz, timestamptz, int, int, text, int, int, text, boolean, bigint) from public, anon, authenticated;

create function public.record_session(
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
begin
  -- 5판: 달리기 전 신발 상태(남은 · 최대 내구도 · 손상) — 착화감의 상태 · 손상 · 출발 버프를 셈한다
  if economy.stat_v5_on() and auth.uid() is not null then
    select coalesce(jsonb_object_agg(m.id::text, jsonb_build_object('dur', m.dur_now, 'max', m.dur_max, 'dmg', m.damaged_at is not null)), '{}'::jsonb)
      into v_snap
      from public.market_sneakers m where m.owner_id = auth.uid();
  end if;
  select * into r from economy.record_session_v4(p_started_at, p_ended_at, p_steps, p_duration_sec, p_track, p_boost_bps,
                                                 p_party_size, p_faction, p_mock_location, p_sneaker);
  if economy.stat_v5_on() and r.session_id is not null then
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

-- ════════════════════════════════════════════════════════════════════
--  8. 앱이 읽는 것
-- ════════════════════════════════════════════════════════════════════
-- 내 신발의 5판 값(규칙 · 능력치 넷 · 손상). 5판이 꺼져 있어도 값을 준다(앱이 미리 보여 줄 수 있게, rule 로 가른다)
create or replace function public.my_sneakers_v5() returns jsonb
language plpgsql stable security definer set search_path = public, economy as $$
declare v_user uuid := auth.uid();
begin
  if v_user is null then
    raise exception '로그인이 필요합니다' using errcode = '28000';
  end if;
  return jsonb_build_object(
    'rule', coalesce(economy.setting('stat_rule') #>> '{}', 'V4'),
    'worn_rate', economy.fx('v5_worn_rate', 0.13),
    'shoes', coalesce((
      select jsonb_agg(jsonb_build_object(
               'id', m.id,
               'luck', round(economy.v5_lambda(m) * 100, 1),
               'luck_base', m.luck_base,
               'luck_max', economy.v5_luck_max(m.rarity),
               'points_luck', m.pts_luck,
               'comfort_pct', round(economy.v5_comfort(m) * 100, 2),
               'comfort_base_pct', round(coalesce(m.comfort_v5, 0) * 100, 2),
               'efficiency_mult', round(((10000 + m.efficiency_bps) / 10000.0) * economy.v5_k(m.rarity)
                                        * (1 + economy.v5_b(m.rarity) * economy.v5_curve(m.pts_eff, m.rarity)), 4),
               'durability_mult', round(1 + economy.v5_b(m.rarity) * economy.v5_curve(m.pts_dur, m.rarity), 4),
               'energy_mult', round(1 + economy.v5_b(m.rarity) / 2 * economy.v5_curve(m.pts_dur, m.rarity), 4),
               'damaged', m.damaged_at is not null,
               'b', economy.v5_b(m.rarity),
               'tau_points', round(economy.fx('v5_tau', 0.2) * economy.points_total_of('DRAW', m.rarity, economy.max_level(m.rarity)), 2)
             ) order by m.id)
        from public.market_sneakers m
       where m.owner_id = v_user and m.status = 'OWNED' and m.origin not in ('IMPORT', 'MINT')), '[]'::jsonb),
    'luck_state', (select jsonb_build_object('pity', x.pity, 'shards', x.shards, 'carry', x.carry,
                                             'afterglow', x.afterglow_until is not null and x.afterglow_until > now())
                     from economy.luck_state x where x.user_id = v_user)
  );
end $$;
revoke all on function public.my_sneakers_v5() from public, anon;
grant execute on function public.my_sneakers_v5() to authenticated;

-- 이 러닝의 5판 결과(결과 화면 · 기록 "이번 러닝의 행운") — 앱은 서버 러닝 번호를 모르니 시작 시각으로 찾는다(한 사람 · 한 시각에 러닝 하나)
create or replace function public.run_luck(p_started_at timestamptz) returns jsonb
language sql stable security definer set search_path = public, economy as $$
  select coalesce((select x.result from economy.v5_sessions x join public.walk_sessions w on w.id = x.session_id
                    where w.user_id = auth.uid() and w.started_at = p_started_at order by w.id desc limit 1), '{}'::jsonb)
$$;
revoke all on function public.run_luck(timestamptz) from public, anon;
grant execute on function public.run_luck(timestamptz) to authenticated;

-- 확률 고지 — 지금 신은(또는 고른) 신발의 세 확률 · 등급 비율 · 줍는 것(luck-spec 14장). 꾸준함 · 흐름 · 게이지 전의 기본 값
create or replace function public.luck_odds(p_sneaker bigint default null) returns jsonb
language plpgsql stable security definer set search_path = public, economy as $$
declare
  v_user uuid := auth.uid();
  m public.market_sneakers;
  v_lam numeric;
begin
  if v_user is null then
    raise exception '로그인이 필요합니다' using errcode = '28000';
  end if;
  select * into m from public.market_sneakers s
   where s.owner_id = v_user and (s.id = p_sneaker or (p_sneaker is null and s.id = (select e.id from economy.equipped_sneaker(v_user) e)));
  v_lam := economy.v5_lambda(m);
  return jsonb_build_object(
    'luck', round(v_lam * 100, 1),
    'start', round(least(economy.lx('luck_start', 0, 0.03) + economy.lx('luck_start', 1, 0.22) * v_lam, economy.lx('luck_caps', 0, 0.5)), 4),
    'find', round(least(economy.lx('luck_find', 0, 0.06) + economy.lx('luck_find', 1, 0.30) * v_lam, economy.lx('luck_caps', 1, 0.7)), 4),
    'reward', round(least(economy.lx('luck_reward', 0, 0.015) + economy.lx('luck_reward', 1, 0.09) * v_lam, economy.lx('luck_caps', 2, 0.25)), 4),
    'tiers', jsonb_build_array(round(0.70 - 0.20 * v_lam, 4), round(0.25 + 0.12 * v_lam, 4), round(0.05 + 0.08 * v_lam, 4)),
    'loot', jsonb_build_object(
      'S', jsonb_build_object('SHARD1', 1.0),
      'M', jsonb_build_object('SHARD2', 0.55, 'ENERGY_DRINK', 0.28, 'RUN_BOOSTER', 0.17),
      'L', jsonb_build_object('BOX', 0.60, 'DURABILITY_RESET', 0.25, 'REWARD_DOUBLE', 0.10, 'ENERGY_RESET', 0.05)),
    'damage_mult', round(1 - economy.lx('luck_passive', 0, 0.5) * v_lam, 4),
    'find_daily_cap', economy.lx('luck_find_daily_cap', 0, 6),
    'pity_step', economy.lx('luck_pity', 0, 0.04),
    'energy_step', economy.lx('luck_energy_step', 0, 5)
  );
end $$;
revoke all on function public.luck_odds(bigint) from public, anon;
grant execute on function public.luck_odds(bigint) to authenticated;

-- ════════════════════════════════════════════════════════════════════
--  9. 켜기 · 끄기(SQL 창 — 앱 역할은 부를 수 없다)
-- ════════════════════════════════════════════════════════════════════
create or replace function economy.stat_v5_switch() returns jsonb
language plpgsql security definer set search_path = public, economy as $$
declare v_n int;
begin
  insert into public.economy_settings (key, value) values ('stat_rule', '"V5"')
  on conflict (key) do update set value = excluded.value;
  insert into public.economy_settings (key, value) values ('runner_energy_cap', to_jsonb(economy.fx('v5_energy_cap', 16.5)))
  on conflict (key) do update set value = excluded.value;
  -- 능력치의 뜻이 바뀌었다 — 모든 신발 포인트를 되돌리고 한 번 처음부터 나누게 한다. 최대 내구도는 5판 식으로(남은 비율은 그대로)
  update public.market_sneakers m
     set pts_eff = 0, pts_comfort = 0, pts_dur = 0, pts_luck = 0, pts_respec = true,
         dur_max = economy.dur_max_of(m.dur_base, m.rarity, 0),
         dur_now = least(round(m.dur_now::numeric * economy.dur_max_of(m.dur_base, m.rarity, 0) / greatest(m.dur_max, 1))::int,
                         economy.dur_max_of(m.dur_base, m.rarity, 0)),
         updated_at = now()
   where m.origin not in ('IMPORT', 'MINT');
  get diagnostics v_n = row_count;
  insert into public.economy_settings (key, value) values ('stat_v5_switched_at', to_jsonb(now()::text))
  on conflict (key) do update set value = excluded.value;
  return jsonb_build_object('rule', 'V5', 'shoes_reset', v_n);
end $$;
revoke all on function economy.stat_v5_switch() from public, anon, authenticated;

create or replace function economy.stat_v5_off() returns jsonb
language plpgsql security definer set search_path = public, economy as $$
declare v_n int;
begin
  insert into public.economy_settings (key, value) values ('stat_rule', '"V4"')
  on conflict (key) do update set value = excluded.value;
  insert into public.economy_settings (key, value) values ('runner_energy_cap', '10')
  on conflict (key) do update set value = excluded.value;
  -- 행운 포인트는 예전 규칙에 없다 — 모두 되돌려 다시 나누게
  update public.market_sneakers m
     set pts_eff = 0, pts_comfort = 0, pts_dur = 0, pts_luck = 0, pts_respec = true,
         dur_max = economy.dur_max_of(m.dur_base, m.rarity, 0),
         dur_now = least(round(m.dur_now::numeric * economy.dur_max_of(m.dur_base, m.rarity, 0) / greatest(m.dur_max, 1))::int,
                         economy.dur_max_of(m.dur_base, m.rarity, 0)),
         damaged_at = null, updated_at = now()
   where m.origin not in ('IMPORT', 'MINT');
  get diagnostics v_n = row_count;
  return jsonb_build_object('rule', 'V4', 'shoes_reset', v_n);
end $$;
revoke all on function economy.stat_v5_off() from public, anon, authenticated;
