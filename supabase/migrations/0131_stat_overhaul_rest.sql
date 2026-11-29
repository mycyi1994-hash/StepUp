-- 0131 — 대격변 마저: 시험 계정에만 켜기 · 성장 · 에픽 이상 효과 ①~⑤ · 줍기 경험치 · 경험치 병 · 크루 행운 미리보기 (2026-11-29)
--
-- 사용자 "테스트 apk 로 써봐야하니까 다 해야지". 설계 docs/stat-overhaul-2026-11-21.md 9.0 · 11.2 · 13 · 13.6, 만든 것은
-- docs/stat-overhaul-v5-build-2026-11-29.md. 0130 은 운영에 나갔으니 고친 정의는 여기에 둔다(마지막 정의).
--
-- 시험 계정에만 켜기: 테스트 APK 도 운영 서버를 쓴다 — 전체를 켜면(economy.stat_v5_switch) 예전 앱 사용자까지 바뀐다.
--   select economy.stat_v5_tester('시험 계정 이메일', true);    -- 그 계정만 5판(신발 포인트를 한 번 되돌림 · 하루 에너지 끝 16.5)
--   select economy.stat_v5_tester('시험 계정 이메일', false);   -- 되돌리기
-- 규칙은 신발 주인(owner_id) · 지금 로그인한 사람으로 고른다(economy.stat_v5_for) — 전체 스위치(stat_rule "V5")를 켜면 모두.
--
-- 새로 셈하는 것(5판인 사람만):
--   성장(11.2)   러닝이 끝나면 그 신발에 경험치 = 경험치 걸음 × 0.166 × 3.1^(등급 − 1, 레어까지 1)
--                경험치 걸음 = 적립한 걸음(에너지 · 크루 공용 체력 안) 가운데 닳기 전 몫 · CLEAN · 경로가 받쳐 준 러닝만
--   줍기(9.0)    에픽 이상은 조각 · 상자 대신 경험치 소 300 · 중 600 · 대 3,100 — 만렙이면 가방의 경험치 병(다른 신발에 붓는다)
--   ① 경험치 러닝  에픽 이상 · 혼자 러닝 · 행운 끝에서 20 · 15 · 10 · 8% → 이번 러닝 경험치 × 2 · 3 · 4 · 5
--   ② 강화 대성공  10% + 10%Λ · 제 값 × [2, 2, 3, 4, 5, 6](등급) — 물려주는 몫은 그대로 · Λ 는 그 레벨에 들어선 때의 값
--   ③ 보너스 포인트 레벨이 오를 때 30%Λ → + 1 · 2 · 3 · 4(에픽 ~ 피니시)
--   ④ 잠재 각성   레드라인 · 피니시 5레벨마다 40%Λ → 효율 · 내구도 · 착화감 가운데 범위 안 자리가 가장 낮은 것 + 범위의 10 · 15%(끝까지) · 셋 다 끝이면 포인트 + 3 · 4
--   ⑤ 한계 돌파   피니시 만렙 뒤 달린 경험치가 통 하나(만렙 바로 아래)만큼 찰 때마다 50% + 50%Λ → 포인트 + 1(상한 16)
-- 다섯 모두 SUP 를 바로 찍지 않는다 — 경험치 · 포인트 · 능력치로 신발을 키운다.

-- ════════════════════════════════════════════════════════════════════
--  1. 설정 · 칸 · 표
-- ════════════════════════════════════════════════════════════════════
insert into public.economy_settings (key, value) values
  ('v5_xp_per_step', '0.166'),
  ('v5_xp_grade_growth', '3.1'),
  ('v5_xp_run_chance', '[0.20, 0.15, 0.10, 0.08]'),
  ('v5_xp_run_mult', '[2, 3, 4, 5]'),
  ('v5_crit_chance', '[0.10, 0.10]'),
  ('v5_crit_mult', '[2, 2, 3, 4, 5, 6]'),
  ('v5_bonus_point_chance', '0.30'),
  ('v5_bonus_points', '[1, 2, 3, 4]'),
  ('v5_awaken_chance', '0.40'),
  ('v5_awaken_share', '[0.10, 0.15]'),
  ('v5_awaken_points', '[3, 4]'),
  ('v5_limit_chance', '[0.5, 0.5]'),
  ('v5_limit_cap', '16'),
  ('v5_find_xp', '[300, 600, 3100]')
on conflict (key) do nothing;

alter table public.market_sneakers add column if not exists pts_bonus int not null default 0;
alter table public.market_sneakers add column if not exists luck_at_level numeric(6, 4);
alter table public.market_sneakers add column if not exists limit_xp bigint not null default 0;
alter table public.market_sneakers add column if not exists limit_count int not null default 0;
comment on column public.market_sneakers.pts_bonus is '레벨 표 밖에서 더 받은 포인트(0131 — ③ 보너스 · ④ 셋 다 끝 · ⑤ 한계 돌파)';
comment on column public.market_sneakers.luck_at_level is '지금 레벨에 들어선 때의 행운 λ(0131 — ② · ③ · ④ 는 이 값으로 굴린다, 다시 나누기 꼼수 막기)';
alter table if exists economy.backup_0066_market_sneakers add column if not exists pts_bonus int;
alter table if exists economy.backup_0066_market_sneakers add column if not exists luck_at_level numeric(6, 4);
alter table if exists economy.backup_0066_market_sneakers add column if not exists limit_xp bigint;
alter table if exists economy.backup_0066_market_sneakers add column if not exists limit_count int;

-- 5판을 쓰는 시험 계정
create table if not exists economy.stat_v5_users (
  user_id uuid primary key references auth.users (id) on delete cascade,
  added_at timestamptz not null default now()
);
alter table economy.stat_v5_users enable row level security;
-- 경험치 병(만렙 신발이 주운 경험치 — 내 다른 신발에 붓는다)
create table if not exists economy.xp_bottles (
  user_id uuid primary key references auth.users (id) on delete cascade,
  xp bigint not null default 0 check (xp >= 0),
  updated_at timestamptz not null default now()
);
alter table economy.xp_bottles enable row level security;
-- 잠재 각성 기록(오른 몫 — 뽑기 씨앗 · draw_verify 는 처음 값 그대로)
create table if not exists economy.v5_awakenings (
  id bigint generated always as identity primary key,
  sneaker_id bigint not null references public.market_sneakers (id) on delete cascade,
  level int not null,
  stat text not null,
  before_value numeric not null,
  after_value numeric not null,
  created_at timestamptz not null default now()
);
alter table economy.v5_awakenings enable row level security;
create index if not exists v5_awakenings_shoe on economy.v5_awakenings (sneaker_id);
revoke all on economy.stat_v5_users, economy.xp_bottles, economy.v5_awakenings from public, anon, authenticated;

-- 이 사람(신발 주인 · 로그인한 사람)에게 5판인가
create or replace function economy.stat_v5_for(p_user uuid) returns boolean
language sql stable security definer set search_path = public, economy as $$
  select economy.stat_v5_on() or (p_user is not null and exists (select 1 from economy.stat_v5_users u where u.user_id = p_user))
$$;
revoke all on function economy.stat_v5_for(uuid) from public, anon, authenticated;

-- ════════════════════════════════════════════════════════════════════
--  2. 0130 의 갈래를 주인 기준으로
-- ════════════════════════════════════════════════════════════════════
create or replace function economy.dur_max_for(p_owner uuid, p_base int, p_rarity text, p_pts int) returns int
language sql stable security definer set search_path = public, economy as $$
  select case when economy.stat_v5_for(p_owner)
              then round(p_base * (1 + economy.v5_b(p_rarity) * economy.v5_curve(coalesce(p_pts, 0), p_rarity)))::int
              else (p_base + round(p_base * economy.point_rate_of(p_rarity) * coalesce(p_pts, 0) / 10000.0))::int end
$$;
revoke all on function economy.dur_max_for(uuid, int, text, int) from public, anon, authenticated;

create or replace function economy.shoe_effective(s public.market_sneakers, out efficiency_bps integer, out comfort_bps integer,
    out level integer, out durability numeric, out points_total integer, out points_free integer)
returns record language plpgsql stable security definer set search_path = public, economy as $$
declare
  v5 boolean := economy.stat_v5_for(s.owner_id);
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
  points_total := economy.points_total_of(s.origin, s.rarity, s.level) + coalesce(s.pts_bonus, 0);
  points_free := points_total - s.pts_eff - s.pts_comfort - s.pts_dur - coalesce(s.pts_luck, 0);
end $$;
revoke all on function economy.shoe_effective(public.market_sneakers) from public, anon, authenticated;

create or replace function economy.wear_mult(s public.market_sneakers)
returns numeric language sql stable security definer set search_path = public, economy as $$
  select case when economy.stat_v5_for(s.owner_id) then 1
              else power(economy.eff_point_mult(s), least(greatest(economy.fx('eff_wear_exp', 1), 0), 1)) end
$$;
create or replace function economy.energy_mult(s public.market_sneakers)
returns numeric language sql stable security definer set search_path = public, economy as $$
  select case when economy.stat_v5_for(s.owner_id) then 1
              else power(economy.eff_point_mult(s), least(greatest(economy.fx('eff_energy_exp', 1), 0), 1)) end
$$;
create or replace function economy.eff_point_mult(s public.market_sneakers)
returns numeric language sql stable security definer set search_path = public, economy as $$
  select case when s.id is null or s.origin in ('IMPORT', 'MINT') then 1
              when economy.stat_v5_for(s.owner_id) then 1 + economy.v5_b(s.rarity) * economy.v5_curve(s.pts_eff, s.rarity)
              else 1 + economy.point_rate_of(s.rarity) * coalesce(s.pts_eff, 0) / 10000.0 end
$$;
create or replace function economy.dur_point_mult(s public.market_sneakers)
returns numeric language sql stable security definer set search_path = public, economy as $$
  select case when s.id is null or s.origin in ('IMPORT', 'MINT') then 1
              when economy.stat_v5_for(s.owner_id) then 1 + economy.v5_b(s.rarity) * economy.v5_curve(s.pts_dur, s.rarity)
              else 1 + economy.point_rate_of(s.rarity) * coalesce(s.pts_dur, 0) / 10000.0 end
$$;
create or replace function economy.repair_unit_of(s public.market_sneakers)
returns numeric language sql stable security definer set search_path = public, economy as $$
  select case when economy.stat_v5_for(s.owner_id) then
           round(coalesce(economy.setting_num('repair_share'), 0.45) * 110 * economy.points_per_step() / 5
                 * (10000 + (economy.shoe_effective(s)).efficiency_bps) / 10000.0
                 / economy.eff_point_mult(s) / economy.dur_point_mult(s), 8)
         else
           round(coalesce(economy.setting_num('repair_share'), 0.45) * 110 * economy.points_per_step() / 5
                 * (10000 + (economy.shoe_effective(s)).efficiency_bps) / 10000.0
                 / economy.wear_mult(s)
                 / power(economy.dur_point_mult(s), least(greatest(economy.fx('dur_repair_exp', 1), 0), 1)), 8) end
$$;
-- 닳은 뒤 적립 — 지금 러닝을 올리는 사람이 5판이면 13%
create or replace function economy.worn_rate() returns numeric
language sql stable security definer set search_path = public, economy as $$
  select case when economy.stat_v5_for(auth.uid()) then least(greatest(economy.fx('v5_worn_rate', 0.13), 0), 1)
              else economy.worn_rate_v4() end
$$;
revoke all on function economy.wear_mult(public.market_sneakers), economy.energy_mult(public.market_sneakers),
  economy.eff_point_mult(public.market_sneakers), economy.dur_point_mult(public.market_sneakers),
  economy.repair_unit_of(public.market_sneakers), economy.worn_rate() from public, anon, authenticated;

-- 하루 에너지 — 5판인 사람은 러너 레벨 끝이 16.5(약 60분)
create or replace function economy.energy_max(p_user uuid) returns numeric
language sql stable security definer set search_path = public, economy as $$
  select case when economy.runner_on() then
           greatest(case when economy.stat_v5_for(p_user)
                         then least(greatest(economy.fx('runner_energy_base', 5.5), 0)
                                    + greatest(economy.fx('runner_energy_per_level', 0.55), 0)
                                      * greatest(coalesce((select r.level from economy.runner_levels r where r.user_id = p_user), 1) - 1, 0),
                                    greatest(economy.fx('v5_energy_cap', 16.5), economy.fx('runner_energy_cap', 16.5)))
                         else economy.runner_energy_for(coalesce((select r.level from economy.runner_levels r where r.user_id = p_user), 1)) end,
                    coalesce((select r.legacy_energy from economy.runner_levels r where r.user_id = p_user), 0))
         else economy.energy_max_for_level(coalesce((
           select max(case when s.origin in ('IMPORT', 'MINT') then 1 else s.level end)
             from public.market_sneakers s
            where s.owner_id = p_user and s.chain_state = 'APP' and s.status = 'OWNED'), 1)) end
$$;
revoke all on function economy.energy_max(uuid) from public;

-- 남은 내구도 ↔ 남은 비율(0116 그대로) — 최대 내구도만 주인 기준(5판이면 굽이)
create or replace function economy.sneaker_durability_sync() returns trigger
language plpgsql as $$
begin
  if new.dur_base is null then
    new.dur_base := economy.durability_roll(new.rarity, hashtext('dur:' || new.id::text)::bigint);
  end if;
  new.dur_max := economy.dur_max_for(new.owner_id, new.dur_base, new.rarity, new.pts_dur);
  if tg_op = 'UPDATE' and old.dur_now is not null
     and new.dur_now is not distinct from old.dur_now
     and new.dur_max is not distinct from old.dur_max
     and new.durability_pts is distinct from old.durability_pts then
    new.dur_now := round(new.dur_max * new.durability_pts / 100);
  elsif new.dur_now is null then
    new.dur_now := round(new.dur_max * coalesce(new.durability_pts, 100) / 100);
  end if;
  -- 5 · 10 · 15 …레벨에 닿으면 그 신발 내구도 가득 (0116)
  if tg_op = 'UPDATE' and new.level / 5 > old.level / 5 then
    new.dur_now := new.dur_max;
  end if;
  new.dur_now := least(greatest(new.dur_now, 0), new.dur_max);
  new.durability_pts := round(100.0 * new.dur_now / new.dur_max, 2);
  if tg_op = 'UPDATE' and new.durability_pts is distinct from old.durability_pts then
    new.durability := floor(new.durability_pts)::int;
  end if;
  return new;
end $$;

-- 포인트 합 · 최대 내구도 검사 — 주인 기준 · 표 밖 포인트(pts_bonus)까지
alter table public.market_sneakers drop constraint if exists market_sneakers_points_check;
alter table public.market_sneakers add constraint market_sneakers_points_check check (
  dur_base > 0 and dur_max = economy.dur_max_for(owner_id, dur_base, rarity, pts_dur) and dur_now >= 0 and dur_now <= dur_max
  and pts_eff >= 0 and pts_comfort >= 0 and pts_dur >= 0 and pts_luck >= 0 and pts_bonus >= 0
  and pts_eff + pts_comfort + pts_dur + pts_luck <= economy.points_total_of(origin, rarity, level) + pts_bonus) not valid;

-- ════════════════════════════════════════════════════════════════════
--  3. ③ 보너스 포인트 · ④ 잠재 각성 — 레벨이 오를 때(어느 길이든: 달리기 · 재료 · 병)
--     이름이 a 로 시작해 내구도 맞추기(market_sneakers_durability)보다 먼저 돈다 — ④ 로 오른 내구도를 그 트리거가 최대 내구도에 반영한다
-- ════════════════════════════════════════════════════════════════════
create or replace function economy.v5_on_level() returns trigger
language plpgsql security definer set search_path = public, economy as $$
declare
  v_ord int := coalesce(economy.rarity_ord(new.rarity), 0);
  v_lam numeric;
  v_l int;
  v_u numeric;
  r record;
  v_pe numeric; v_pd numeric; v_pc numeric;
  v_stat text;
  v_share numeric;
  v_before numeric;
  v_after numeric;
  c record;
begin
  if tg_op = 'INSERT' then
    return new;
  end if;
  if new.level <= old.level or new.origin in ('IMPORT', 'MINT') or not economy.stat_v5_for(new.owner_id) then
    if new.level is distinct from old.level then
      new.luck_at_level := economy.v5_lambda(new);
    end if;
    return new;
  end if;
  v_lam := coalesce(old.luck_at_level, economy.v5_lambda(old));
  for v_l in old.level + 1 .. new.level loop
    -- ③ 보너스 포인트(에픽 이상)
    if v_ord >= 2 and economy.luck_u(new.owner_id, 'bonus:' || new.id || ':' || v_l) < economy.fx('v5_bonus_point_chance', 0.30) * v_lam then
      new.pts_bonus := coalesce(new.pts_bonus, 0) + economy.lx('v5_bonus_points', v_ord - 2, 1)::int;
    end if;
    -- ④ 잠재 각성(레드라인 · 피니시, 5레벨마다)
    if v_ord >= 4 and v_l % 5 = 0
       and economy.luck_u(new.owner_id, 'awaken:' || new.id || ':' || v_l) < economy.fx('v5_awaken_chance', 0.40) * v_lam then
      v_share := economy.lx('v5_awaken_share', v_ord - 4, 0.1);
      v_pe := (new.efficiency_bps - economy.stat_efficiency(new.rarity, 0))::numeric
              / greatest(economy.stat_efficiency(new.rarity, 1) - economy.stat_efficiency(new.rarity, 0), 1);
      v_pd := (new.dur_base - economy.stat_durability(new.rarity, 0))::numeric
              / greatest(economy.stat_durability(new.rarity, 1) - economy.stat_durability(new.rarity, 0), 1);
      c := economy.v5_comfort_range(new.rarity);
      v_pc := (coalesce(new.comfort_v5, c.lo) - c.lo) / greatest(c.hi - c.lo, 0.0001);
      v_stat := null;
      if least(v_pe, v_pd, v_pc) < 0.9999 then
        v_stat := case when v_pe <= v_pd and v_pe <= v_pc then 'EFFICIENCY' when v_pd <= v_pc then 'DURABILITY' else 'COMFORT' end;
      end if;
      if v_stat = 'EFFICIENCY' then
        v_before := new.efficiency_bps;
        new.efficiency_bps := least(new.efficiency_bps + round(v_share * (economy.stat_efficiency(new.rarity, 1) - economy.stat_efficiency(new.rarity, 0)))::int,
                                    economy.stat_efficiency(new.rarity, 1));
        v_after := new.efficiency_bps;
      elsif v_stat = 'DURABILITY' then
        v_before := new.dur_base;
        new.dur_base := least(new.dur_base + round(v_share * (economy.stat_durability(new.rarity, 1) - economy.stat_durability(new.rarity, 0)))::int,
                              economy.stat_durability(new.rarity, 1));
        v_after := new.dur_base;
      elsif v_stat = 'COMFORT' then
        v_before := new.comfort_v5;
        new.comfort_v5 := least(round(coalesce(new.comfort_v5, c.lo) + v_share * (c.hi - c.lo), 4), c.hi);
        v_after := new.comfort_v5;
      else
        new.pts_bonus := coalesce(new.pts_bonus, 0) + economy.lx('v5_awaken_points', v_ord - 4, 3)::int;
        v_stat := 'POINTS';
        v_before := 0; v_after := economy.lx('v5_awaken_points', v_ord - 4, 3);
      end if;
      insert into economy.v5_awakenings (sneaker_id, level, stat, before_value, after_value)
      values (new.id, v_l, v_stat, v_before, v_after);
    end if;
  end loop;
  new.luck_at_level := economy.v5_lambda(new);
  return new;
end $$;
revoke all on function economy.v5_on_level() from public, anon, authenticated;
drop trigger if exists market_sneakers_a_v5_level on public.market_sneakers;
create trigger market_sneakers_a_v5_level before update of level on public.market_sneakers
  for each row execute function economy.v5_on_level();

-- ════════════════════════════════════════════════════════════════════
--  4. ② 강화 대성공 — 확률 10% + 10%Λ · 배수는 등급마다(제 값에만). 0118 · 0123 의 강화 본문은 그대로 두고 두 값만 이 함수로 바꿔 끼운다
-- ════════════════════════════════════════════════════════════════════
create or replace function economy.v5_crit_chance(p_user uuid, p_target bigint) returns numeric
language sql stable security definer set search_path = public, economy as $$
  select case when economy.stat_v5_for(p_user) then
           economy.lx('v5_crit_chance', 0, 0.10) + economy.lx('v5_crit_chance', 1, 0.10)
             * coalesce((select coalesce(t.luck_at_level, economy.v5_lambda(t)) from public.market_sneakers t where t.id = p_target), 0)
         else economy.fx('forge_xp_crit_chance', 0.1) end
$$;
create or replace function economy.v5_crit_mult(p_user uuid, p_target bigint) returns numeric
language sql stable security definer set search_path = public, economy as $$
  select case when economy.stat_v5_for(p_user) then
           economy.lx('v5_crit_mult', coalesce((select economy.rarity_ord(t.rarity) from public.market_sneakers t where t.id = p_target), 0), 2)
         else economy.fx('forge_xp_crit_mult', 2) end
$$;
revoke all on function economy.v5_crit_chance(uuid, bigint), economy.v5_crit_mult(uuid, bigint) from public, anon, authenticated;

do $$
declare
  v_src text;
  v_new text;
begin
  -- 견적(서명에 확률 · 배수가 들어간다 — 같은 값으로)
  select pg_get_functiondef('economy.forge_xp_quote_for(uuid, bigint, bigint[])'::regprocedure) into v_src;
  v_new := replace(replace(v_src, 'economy.fx(''forge_xp_crit_chance'', 0.1)', 'economy.v5_crit_chance(p_user, p_target)'),
                   'economy.fx(''forge_xp_crit_mult'', 2)', 'economy.v5_crit_mult(p_user, p_target)');
  if v_new = v_src and position('v5_crit_chance' in v_src) = 0 then
    raise exception '0131: forge_xp_quote_for 의 대성공 자리를 찾지 못했습니다';
  end if;
  execute v_new;
  -- 넣기
  select pg_get_functiondef('public.forge_xp_add(uuid, bigint, bigint[], text)'::regprocedure) into v_src;
  v_new := replace(replace(v_src, 'economy.fx(''forge_xp_crit_chance'', 0.1)', 'economy.v5_crit_chance(auth.uid(), p_target)'),
                   'economy.fx(''forge_xp_crit_mult'', 2)', 'economy.v5_crit_mult(auth.uid(), p_target)');
  if v_new = v_src and position('v5_crit_chance' in v_src) = 0 then
    raise exception '0131: forge_xp_add 의 대성공 자리를 찾지 못했습니다';
  end if;
  execute v_new;
end $$;

-- ════════════════════════════════════════════════════════════════════
--  5. 러닝을 올린 뒤 — 0130 + 성장 · ① · 에픽 이상 줍기 경험치 · ⑤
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
  -- 0131: 성장 · 에픽 이상 효과
  v_ord int := 0;
  v_find_xp bigint := 0;
  v_pre numeric := 1;
  v_xp_steps bigint := 0;
  v_run_xp bigint := 0;
  v_xp_mult int := 1;
  v_ap record;
  v_levels int := 0;
  v_bottle bigint := 0;
  v_limit int := 0;
  v_lneed bigint;
  v_lxp bigint;
  v_lcount int;
  v_lbonus int;
  v_k int := 0;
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
    v_ord := coalesce(economy.rarity_ord(shoe.rarity), 0);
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
          -- 에픽 이상은 조각 · 상자 대신 강화 경험치(9.0 — 소 300 · 중 600 · 대 3,100)
          if v_ord >= 2 then
            v_loot := case v_loot when 'SHARD1' then 'XP' || economy.lx('v5_find_xp', 0, 300)::int
                                  when 'SHARD2' then 'XP' || economy.lx('v5_find_xp', 1, 600)::int
                                  when 'BOX' then 'XP' || economy.lx('v5_find_xp', 2, 3100)::int else v_loot end;
          end if;
          if v_loot like 'XP%' then
            v_find_xp := v_find_xp + substr(v_loot, 3)::bigint;
          elsif v_loot in ('SHARD1', 'SHARD2') then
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

  -- ── 성장(11.2) — 달린 만큼 그 신발에 경험치 · ① 경험치 러닝 · 줍기 경험치 · 만렙이면 병 · 피니시 ⑤ 한계 돌파 ──
  -- 경험치 걸음 = 적립한 걸음(에너지 · 크루 공용 체력 안) 가운데 닳기 전 몫 · CLEAN · 경로가 받쳐 준 러닝만(13.6 #1 · #7)
  if shoe.id is not null and shoe.origin not in ('IMPORT', 'MINT') and s.verdict = 'CLEAN' and s.gps_backed then
    v_pre := case when not v_personal then 1 when v_dur0 <= 0 then 0
                  else least(1, v_dur0 * economy.durability_sec_per_point() / greatest(s.duration_sec, 1)) end;
    v_xp_steps := floor(coalesce(s.rewarded_steps, 0) * v_pre);
    v_run_xp := floor(v_xp_steps * economy.fx('v5_xp_per_step', 0.166)
                      * power(economy.fx('v5_xp_grade_growth', 3.1), greatest(v_ord - 1, 0)));
    -- ① 경험치 러닝 — 에픽 이상 · 혼자 러닝만(크루는 굴리지 않는다) · 출발 때 행운 · 행운 끝에서 20 · 15 · 10 · 8%
    if v_personal and v_ord >= 2 and v_run_xp > 0 then
      v_p := economy.lx('v5_xp_run_chance', v_ord - 2, 0.1) * v_lam / greatest(economy.v5_luck_max(shoe.rarity) / 100.0, 0.01);
      if economy.luck_u(v_user, 'xprun:' || p_session) < v_p then
        v_xp_mult := economy.lx('v5_xp_run_mult', v_ord - 2, 2)::int;
        v_run_xp := v_run_xp * v_xp_mult;
      end if;
    end if;
  end if;
  if shoe.id is not null and (v_run_xp > 0 or v_find_xp > 0) then
    select * into shoe from public.market_sneakers m where m.id = shoe.id for update;
    if shoe.level < economy.max_level(shoe.rarity) and shoe.status = 'OWNED' and shoe.owner_id = v_user then
      select * into v_ap from economy.forge_xp_apply(shoe.rarity, shoe.level, coalesce(shoe.forge_xp, 0), v_run_xp + v_find_xp);
      update public.market_sneakers m set level = v_ap.level, forge_xp = v_ap.xp, updated_at = now() where m.id = shoe.id
      returning * into shoe;
      v_levels := v_ap.levels;
      -- 이번에 만렙이 된 피니시 — 넘친 몫은 ⑤ 로(재료 · 병은 받지 않는다 — 달리기 몫만 셈하려고 줍기 몫은 뺀다)
      if v_ap.level >= economy.max_level(shoe.rarity) and v_ord = 5 then
        v_lxp := greatest(v_ap.overflow - v_find_xp, 0);
      else
        v_lxp := 0;
      end if;
    else
      -- 만렙 — 줍기 경험치는 가방의 경험치 병, 달리기 경험치는 피니시만 ⑤ 로(그 밖은 버린다 — 13.6 #3)
      if v_find_xp > 0 then
        insert into economy.xp_bottles (user_id, xp) values (v_user, v_find_xp)
        on conflict (user_id) do update set xp = economy.xp_bottles.xp + excluded.xp, updated_at = now();
        v_bottle := v_find_xp;
      end if;
      v_lxp := case when v_ord = 5 then v_run_xp else 0 end;
    end if;
    -- ⑤ 한계 돌파 — 달린 경험치가 만렙 바로 아래 통 하나만큼 찰 때마다 50% + 50%Λ 로 포인트 + 1(상한 16)
    if v_lxp > 0 and v_ord = 5 and shoe.level >= economy.max_level(shoe.rarity)
       and coalesce(shoe.limit_count, 0) < economy.fx('v5_limit_cap', 16) then
      v_lneed := greatest(coalesce(economy.forge_need(shoe.rarity, economy.max_level(shoe.rarity) - 1), 1), 1);
      v_lxp := coalesce(shoe.limit_xp, 0) + v_lxp;
      v_lcount := coalesce(shoe.limit_count, 0);
      v_lbonus := 0;
      while v_lxp >= v_lneed and v_lcount < economy.fx('v5_limit_cap', 16) loop
        v_lxp := v_lxp - v_lneed;
        v_k := v_k + 1;
        if economy.luck_u(v_user, 'limit:' || shoe.id || ':' || p_session || ':' || v_k)
           < economy.lx('v5_limit_chance', 0, 0.5) + economy.lx('v5_limit_chance', 1, 0.5) * v_lam then
          v_lcount := v_lcount + 1;
          v_lbonus := v_lbonus + 1;
        end if;
      end loop;
      if v_lcount >= economy.fx('v5_limit_cap', 16) then v_lxp := 0; end if;
      update public.market_sneakers m set limit_xp = v_lxp, limit_count = v_lcount, pts_bonus = m.pts_bonus + v_lbonus, updated_at = now()
       where m.id = shoe.id;
      v_limit := v_lbonus;
    end if;
    v_res := v_res || jsonb_build_object('xp', v_run_xp + v_find_xp - v_bottle, 'xp_run', v_run_xp, 'xp_find', v_find_xp,
                                         'xp_mult', v_xp_mult, 'levels', v_levels, 'bottle', v_bottle, 'limit_points', v_limit);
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
begin
  -- 5판(전체 · 시험 계정): 달리기 전 신발 상태(남은 · 최대 내구도 · 손상) — 착화감의 상태 · 손상 · 출발 버프 · 경험치 걸음을 셈한다
  if v5 and auth.uid() is not null then
    select coalesce(jsonb_object_agg(m.id::text, jsonb_build_object('dur', m.dur_now, 'max', m.dur_max, 'dmg', m.damaged_at is not null)), '{}'::jsonb)
      into v_snap
      from public.market_sneakers m where m.owner_id = auth.uid();
  end if;
  select * into r from economy.record_session_v4(p_started_at, p_ended_at, p_steps, p_duration_sec, p_track, p_boost_bps,
                                                 p_party_size, p_faction, p_mock_location, p_sneaker);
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

-- ════════════════════════════════════════════════════════════════════
--  6. 포인트 나누기 · 경험치 병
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
  v5 boolean := economy.stat_v5_for(auth.uid());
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
  if p_luck > coalesce(v.pts_luck, 0) and not v5 then
    raise exception '행운은 새 능력치 규칙에서 나눌 수 있습니다' using errcode = '22023';
  end if;
  v_total := economy.points_total_of(v.origin, v.rarity, v.level) + coalesce(v.pts_bonus, 0);
  if p_efficiency + p_comfort + p_durability + p_luck > v_total then
    raise exception '포인트가 모자랍니다' using errcode = '23514';
  end if;
  v_lowered := p_efficiency < v.pts_eff or p_comfort < v.pts_comfort or p_durability < v.pts_dur or p_luck < v.pts_luck;
  if v_lowered and not v.pts_respec then
    raise exception '나눈 포인트는 되돌릴 수 없습니다' using errcode = '23514';
  end if;
  if not v5 and p_comfort > v.pts_comfort
     and economy.comfort_with_points(v.comfort_bps, v.rarity, p_comfort) > economy.comfort_cap_bps() then
    raise exception '착화감은 에너지 70%%를 아끼는 데까지 올릴 수 있습니다' using errcode = '23514';
  end if;
  v_max_old := economy.dur_max_for(v_user, v.dur_base, v.rarity, v.pts_dur);
  v_max_new := economy.dur_max_for(v_user, v.dur_base, v.rarity, p_durability);
  update public.market_sneakers
     set pts_eff = p_efficiency, pts_comfort = p_comfort, pts_dur = p_durability, pts_luck = p_luck,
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

-- 경험치 병을 내 신발에 붓는다 — 만렙 · 예전 신발 · 태운 신발은 안 된다. 만렙을 넘친 몫은 병에 남는다
create or replace function public.xp_bottle_pour(p_sneaker bigint) returns jsonb
language plpgsql security definer set search_path = public, economy as $$
declare
  v_user uuid := auth.uid();
  v public.market_sneakers;
  v_have bigint;
  a record;
begin
  if v_user is null then
    raise exception '로그인이 필요합니다' using errcode = '28000';
  end if;
  perform pg_advisory_xact_lock(hashtext('ledger:' || v_user::text));
  select b.xp into v_have from economy.xp_bottles b where b.user_id = v_user for update;
  if coalesce(v_have, 0) <= 0 then
    return jsonb_build_object('ok', false, 'code', 'empty');
  end if;
  v := economy.my_app_sneaker(v_user, p_sneaker);
  if v.origin in ('IMPORT', 'MINT') then
    return jsonb_build_object('ok', false, 'code', 'legacy');
  end if;
  if v.level >= economy.max_level(v.rarity) then
    return jsonb_build_object('ok', false, 'code', 'max_level');
  end if;
  select * into a from economy.forge_xp_apply(v.rarity, v.level, coalesce(v.forge_xp, 0), v_have);
  update public.market_sneakers m set level = a.level, forge_xp = a.xp, updated_at = now() where m.id = v.id;
  update economy.xp_bottles b set xp = a.overflow, updated_at = now() where b.user_id = v_user;
  return jsonb_build_object('ok', true, 'poured', v_have - a.overflow, 'left', a.overflow, 'level', a.level, 'levels', a.levels);
end $$;
revoke all on function public.xp_bottle_pour(bigint) from public, anon;
grant execute on function public.xp_bottle_pour(bigint) to authenticated;

-- ════════════════════════════════════════════════════════════════════
--  7. 앱이 읽는 것 — 규칙은 그 사람 기준 · 효과 · 병
-- ════════════════════════════════════════════════════════════════════
create or replace function public.my_sneakers_v5() returns jsonb
language plpgsql stable security definer set search_path = public, economy as $$
declare v_user uuid := auth.uid();
begin
  if v_user is null then
    raise exception '로그인이 필요합니다' using errcode = '28000';
  end if;
  return jsonb_build_object(
    'rule', case when economy.stat_v5_for(v_user) then 'V5' else 'V4' end,
    'worn_rate', economy.fx('v5_worn_rate', 0.13),
    'bottle_xp', coalesce((select b.xp from economy.xp_bottles b where b.user_id = v_user), 0),
    'shoes', coalesce((
      select jsonb_agg(jsonb_build_object(
               'id', m.id,
               'luck', round(economy.v5_lambda(m) * 100, 1),
               'luck_base', m.luck_base,
               'luck_max', economy.v5_luck_max(m.rarity),
               'luck_entry', round(coalesce(m.luck_at_level, economy.v5_lambda(m)) * 100, 1),
               'points_luck', m.pts_luck,
               'points_bonus', m.pts_bonus,
               'comfort_pct', round(economy.v5_comfort(m) * 100, 2),
               'comfort_base_pct', round(coalesce(m.comfort_v5, 0) * 100, 2),
               'efficiency_mult', round(((10000 + m.efficiency_bps) / 10000.0) * economy.v5_k(m.rarity)
                                        * (1 + economy.v5_b(m.rarity) * economy.v5_curve(m.pts_eff, m.rarity)), 4),
               'durability_mult', round(1 + economy.v5_b(m.rarity) * economy.v5_curve(m.pts_dur, m.rarity), 4),
               'energy_mult', round(1 + economy.v5_b(m.rarity) / 2 * economy.v5_curve(m.pts_dur, m.rarity), 4),
               'damaged', m.damaged_at is not null,
               'b', economy.v5_b(m.rarity),
               'tau_points', round(economy.fx('v5_tau', 0.2) * economy.points_total_of('DRAW', m.rarity, economy.max_level(m.rarity)), 2),
               'xp_per_step', round(economy.fx('v5_xp_per_step', 0.166)
                                    * power(economy.fx('v5_xp_grade_growth', 3.1), greatest(coalesce(economy.rarity_ord(m.rarity), 0) - 1, 0)), 4),
               'awakenings', (select count(*) from economy.v5_awakenings a where a.sneaker_id = m.id),
               'limit_count', m.limit_count,
               'limit_cap', economy.fx('v5_limit_cap', 16),
               'limit_xp', m.limit_xp,
               'limit_need', case when coalesce(economy.rarity_ord(m.rarity), 0) = 5
                                  then economy.forge_need(m.rarity, economy.max_level(m.rarity) - 1) end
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

-- 확률 고지 — 세 순간 · 등급 비율 · 줍는 것(에픽 이상은 경험치) · 그 등급의 효과
create or replace function public.luck_odds(p_sneaker bigint default null) returns jsonb
language plpgsql stable security definer set search_path = public, economy as $$
declare
  v_user uuid := auth.uid();
  m public.market_sneakers;
  v_lam numeric;
  v_entry numeric;
  v_ord int;
  v_max numeric;
  v_eff jsonb := '[]'::jsonb;
begin
  if v_user is null then
    raise exception '로그인이 필요합니다' using errcode = '28000';
  end if;
  select * into m from public.market_sneakers s
   where s.owner_id = v_user and (s.id = p_sneaker or (p_sneaker is null and s.id = (select e.id from economy.equipped_sneaker(v_user) e)));
  v_lam := economy.v5_lambda(m);
  v_entry := coalesce(m.luck_at_level, v_lam);
  v_ord := coalesce(economy.rarity_ord(m.rarity), 0);
  v_max := greatest(economy.v5_luck_max(m.rarity) / 100.0, 0.01);
  v_eff := v_eff || jsonb_build_object('kind', 'CRIT', 'chance', round(economy.v5_crit_chance(v_user, m.id), 4),
                                       'size', economy.v5_crit_mult(v_user, m.id));
  if v_ord >= 2 then
    v_eff := v_eff || jsonb_build_object('kind', 'XP_RUN', 'chance', round(economy.lx('v5_xp_run_chance', v_ord - 2, 0.1) * v_lam / v_max, 4),
                                         'size', economy.lx('v5_xp_run_mult', v_ord - 2, 2));
    v_eff := v_eff || jsonb_build_object('kind', 'BONUS_POINT', 'chance', round(economy.fx('v5_bonus_point_chance', 0.3) * v_entry, 4),
                                         'size', economy.lx('v5_bonus_points', v_ord - 2, 1));
  end if;
  if v_ord >= 4 then
    v_eff := v_eff || jsonb_build_object('kind', 'AWAKEN', 'chance', round(economy.fx('v5_awaken_chance', 0.4) * v_entry, 4),
                                         'size', economy.lx('v5_awaken_share', v_ord - 4, 0.1));
  end if;
  if v_ord = 5 then
    v_eff := v_eff || jsonb_build_object('kind', 'LIMIT', 'chance', round(economy.lx('v5_limit_chance', 0, 0.5) + economy.lx('v5_limit_chance', 1, 0.5) * v_lam, 4),
                                         'size', 1, 'cap', economy.fx('v5_limit_cap', 16), 'count', m.limit_count);
  end if;
  return jsonb_build_object(
    'luck', round(v_lam * 100, 1),
    'grade', m.rarity,
    'start', round(least(economy.lx('luck_start', 0, 0.03) + economy.lx('luck_start', 1, 0.22) * v_lam, economy.lx('luck_caps', 0, 0.5)), 4),
    'find', round(least(economy.lx('luck_find', 0, 0.06) + economy.lx('luck_find', 1, 0.30) * v_lam, economy.lx('luck_caps', 1, 0.7)), 4),
    'reward', round(least(economy.lx('luck_reward', 0, 0.015) + economy.lx('luck_reward', 1, 0.09) * v_lam, economy.lx('luck_caps', 2, 0.25)), 4),
    'tiers', jsonb_build_array(round(0.70 - 0.20 * v_lam, 4), round(0.25 + 0.12 * v_lam, 4), round(0.05 + 0.08 * v_lam, 4)),
    'loot', case when v_ord >= 2 then jsonb_build_object(
        'S', jsonb_build_object('XP' || economy.lx('v5_find_xp', 0, 300)::int, 1.0),
        'M', jsonb_build_object('XP' || economy.lx('v5_find_xp', 1, 600)::int, 0.55, 'ENERGY_DRINK', 0.28, 'RUN_BOOSTER', 0.17),
        'L', jsonb_build_object('XP' || economy.lx('v5_find_xp', 2, 3100)::int, 0.60, 'DURABILITY_RESET', 0.25, 'REWARD_DOUBLE', 0.10, 'ENERGY_RESET', 0.05))
      else jsonb_build_object(
        'S', jsonb_build_object('SHARD1', 1.0),
        'M', jsonb_build_object('SHARD2', 0.55, 'ENERGY_DRINK', 0.28, 'RUN_BOOSTER', 0.17),
        'L', jsonb_build_object('BOX', 0.60, 'DURABILITY_RESET', 0.25, 'REWARD_DOUBLE', 0.10, 'ENERGY_RESET', 0.05)) end,
    'damage_mult', round(1 - economy.lx('luck_passive', 0, 0.5) * v_lam, 4),
    'find_daily_cap', economy.lx('luck_find_daily_cap', 0, 6),
    'pity_step', economy.lx('luck_pity', 0, 0.04),
    'energy_step', economy.lx('luck_energy_step', 0, 5),
    'effects', v_eff
  );
end $$;
revoke all on function public.luck_odds(bigint) from public, anon;
grant execute on function public.luck_odds(bigint) to authenticated;

-- 크루 대기실 행운 미리보기 — 지금 준비한 사람들의 행운 합으로(올린 뒤에는 함께 달린 사람으로 다시 센다 — 미리보기는 위 끝)
create or replace function public.crew_luck_preview(p_party bigint) returns jsonb
language plpgsql stable security definer set search_path = public, economy as $$
declare
  v_user uuid := auth.uid();
  v_crew uuid;
  v_n int;
  v_s numeric;
  v_g numeric;
  v_lvl int;
begin
  if v_user is null then
    raise exception '로그인이 필요합니다' using errcode = '28000';
  end if;
  if not economy.stat_v5_for(v_user) then
    return jsonb_build_object('on', false);
  end if;
  if not exists (select 1 from public.party_members pm where pm.party_id = p_party and pm.user_id = v_user) then
    return jsonb_build_object('on', false);
  end if;
  select p.crew_id into v_crew from public.parties p where p.id = p_party;
  select count(*), coalesce(sum(economy.v5_lambda(e)), 0) into v_n, v_s
    from public.party_members pm
    left join lateral economy.equipped_sneaker(pm.user_id) e on true
   where pm.party_id = p_party and (pm.ready or pm.user_id = v_user);
  select coalesce(c.level, 1) into v_lvl from public.crews c where c.id = v_crew;
  v_g := 1 - exp(-v_s / greatest(economy.lx('crew_luck_scale', 0, 3), 0.1));
  return jsonb_build_object(
    'on', true,
    'people', v_n,
    'luck_sum', round(v_s * 100, 1),
    'buff_pct', round(least((economy.lx('crew_luck_buff', 0, 0.02) + (economy.lx('crew_luck_buff', 1, 0.12) - economy.lx('crew_luck_buff', 0, 0.02)) * v_g)
                            * (1 + economy.lx('crew_luck_scale', 1, 0.02) * (coalesce(v_lvl, 1) - 1)), economy.lx('crew_luck_buff', 2, 0.15)) * 100, 1),
    'flat_max', round((economy.lx('crew_luck_flat', 0, 1) + (economy.lx('crew_luck_flat', 1, 12) - economy.lx('crew_luck_flat', 0, 1)) * v_g)
                      * (1 + economy.lx('crew_luck_scale', 2, 0.03) * (coalesce(v_lvl, 1) - 1)), 1)
  );
end $$;
revoke all on function public.crew_luck_preview(bigint) from public, anon;
grant execute on function public.crew_luck_preview(bigint) to authenticated;

-- ════════════════════════════════════════════════════════════════════
--  8. 켜기 · 끄기 — 전체(0130 고침) · 시험 계정
-- ════════════════════════════════════════════════════════════════════
create or replace function economy.v5_reset_shoes(p_user uuid) returns int
language plpgsql security definer set search_path = public, economy as $$
declare v_n int;
begin
  update public.market_sneakers m
     set pts_eff = 0, pts_comfort = 0, pts_dur = 0, pts_luck = 0, pts_respec = true,
         dur_max = economy.dur_max_for(m.owner_id, m.dur_base, m.rarity, 0),
         dur_now = least(round(m.dur_now::numeric * economy.dur_max_for(m.owner_id, m.dur_base, m.rarity, 0) / greatest(m.dur_max, 1))::int,
                         economy.dur_max_for(m.owner_id, m.dur_base, m.rarity, 0)),
         damaged_at = case when economy.stat_v5_for(m.owner_id) then m.damaged_at end,
         updated_at = now()
   where m.origin not in ('IMPORT', 'MINT') and (p_user is null or m.owner_id = p_user);
  get diagnostics v_n = row_count;
  -- 레벨에 들어선 때의 행운 = 지금(포인트 0)
  update public.market_sneakers m set luck_at_level = economy.v5_lambda(m)
   where m.origin not in ('IMPORT', 'MINT') and (p_user is null or m.owner_id = p_user);
  return v_n;
end $$;
revoke all on function economy.v5_reset_shoes(uuid) from public, anon, authenticated;

create or replace function economy.stat_v5_switch() returns jsonb
language plpgsql security definer set search_path = public, economy as $$
declare v_n int;
begin
  insert into public.economy_settings (key, value) values ('stat_rule', '"V5"')
  on conflict (key) do update set value = excluded.value;
  insert into public.economy_settings (key, value) values ('runner_energy_cap', to_jsonb(economy.fx('v5_energy_cap', 16.5)))
  on conflict (key) do update set value = excluded.value;
  -- 이미 5판인 시험 계정은 그대로 둔다(나눈 포인트를 다시 되돌리지 않게)
  update public.market_sneakers m
     set pts_eff = 0, pts_comfort = 0, pts_dur = 0, pts_luck = 0, pts_respec = true,
         dur_max = economy.dur_max_for(m.owner_id, m.dur_base, m.rarity, 0),
         dur_now = least(round(m.dur_now::numeric * economy.dur_max_for(m.owner_id, m.dur_base, m.rarity, 0) / greatest(m.dur_max, 1))::int,
                         economy.dur_max_for(m.owner_id, m.dur_base, m.rarity, 0)),
         luck_at_level = null, updated_at = now()
   where m.origin not in ('IMPORT', 'MINT')
     and (m.owner_id is null or not exists (select 1 from economy.stat_v5_users u where u.user_id = m.owner_id));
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
  -- 시험 계정이 아닌 사람만 예전으로(행운 포인트는 예전 규칙에 없다 — 되돌려 다시 나누게)
  update public.market_sneakers m
     set pts_eff = 0, pts_comfort = 0, pts_dur = 0, pts_luck = 0, pts_respec = true,
         dur_max = economy.dur_max_for(m.owner_id, m.dur_base, m.rarity, 0),
         dur_now = least(round(m.dur_now::numeric * economy.dur_max_for(m.owner_id, m.dur_base, m.rarity, 0) / greatest(m.dur_max, 1))::int,
                         economy.dur_max_for(m.owner_id, m.dur_base, m.rarity, 0)),
         damaged_at = null, updated_at = now()
   where m.origin not in ('IMPORT', 'MINT')
     and (m.owner_id is null or not exists (select 1 from economy.stat_v5_users u where u.user_id = m.owner_id));
  get diagnostics v_n = row_count;
  return jsonb_build_object('rule', 'V4', 'shoes_reset', v_n);
end $$;
revoke all on function economy.stat_v5_off() from public, anon, authenticated;

-- 시험 계정 하나만 5판으로(또는 되돌리기) — SQL 창에서만
create or replace function economy.stat_v5_tester(p_email text, p_on boolean default true) returns jsonb
language plpgsql security definer set search_path = public, economy as $$
declare
  v_user uuid;
  v_n int;
begin
  select u.id into v_user from auth.users u where lower(u.email) = lower(trim(p_email));
  if v_user is null then
    raise exception '그 이메일의 계정이 없습니다' using errcode = '22023';
  end if;
  if p_on then
    insert into economy.stat_v5_users (user_id) values (v_user) on conflict do nothing;
  else
    delete from economy.stat_v5_users where user_id = v_user;
  end if;
  v_n := economy.v5_reset_shoes(v_user);
  return jsonb_build_object('user', v_user, 'v5', economy.stat_v5_for(v_user), 'shoes_reset', v_n,
                            'energy_max', economy.energy_max(v_user));
end $$;
revoke all on function economy.stat_v5_tester(text, boolean) from public, anon, authenticated;
