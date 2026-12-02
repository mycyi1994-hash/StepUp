-- 0136 — 함께 달리기 보너스 2판: 번개 인원 · 크루 랜선 / 만나서 표 · 크루 레벨 · 번개 3분 뒤 출발 (2026-12-02)
--
-- 사용자 결정(2026-12-02, docs/together-bonus-v2-2026-12-02.md):
--   1) 번개러닝(늘 랜선) 인원 보너스 = 함께 달린 사람 수(나 포함) %: 2명 2 · 3명 3 · 4명 4 · 5명 5 · 6명 이상 8(상한).
--      예전 party_multiplier(+10%/명 · 상한 +50%)를 대신한다. 함께 달린 사람(0120 ACTIVE — 목표 50% · 10분 · 확인된 걸음 1,500) ·
--      together_settle(차이만 더함 · 24시간)은 그대로.
--   2) 크루 인원 보너스(0070 crew_headcount_bonus 를 대신한다) — 표 둘:
--      랜선: 2명 2 · 3명 4 · 4명 6 · 5명 8 · 6명 10 · 7 ~ 9명 +1.25/명 · 10명 15 · 11 ~ 14명 +1/명 · 15명 20 · 16 ~ 19명 +2/명 · 20명 이상 30
--      만나서: 2명 6 · 3명 12 · 4명 18 · 5명 24 · 6명 30 · 7 ~ 9명 +3.75/명 · 10명 45 · 11 ~ 14명 +3/명 · 15명 60 · 16 ~ 19명 +4/명 · 20명 이상 80
--      만나서 표는 만나서 방(run_mode TOGETHER)에서 실제로 곁에 있던 사람만 — 출발 무렵(90초 안)과 2분 뒤 서로 곁(크루 500m,
--      party_ping 이 적는 party_near — 0071 NEAR 판정과 같은 이음)에 있던 무리 가운데 함께 달린 사람이 둘 이상이면 그 인원의 만나서 표,
--      아니면 랜선 표(함께 달린 모두의 인원). 둘 가운데 큰 쪽.
--   3) 크루 레벨(거리 문턱 crew_level_km 그대로): 공용 체력 보너스 = 레벨 × 1%(0070 의 6% × (Lv − 1) 대신) ·
--      SUP 레벨 보너스 = Lv1 0 · Lv2 ~ 14 +1/레벨(Lv14 13) · Lv15 15 · 16 17 · 17 19 · 18 21 · 19 23 · Lv20 25(0070 의 1% × (Lv − 1) 대신).
--      랜선 크루 러닝은 레벨 SUP 보너스의 30%(crew_level_remote_share), 만나서는 전부. 만나서 방도 올릴 때는 30% 만 주고
--      곁 판정이 되면 together_settle 이 나머지 70% 를 더한다(차이만 — 되돌려 받지 않는다).
--   4) 번개 대기실: 방을 연 지 3분(flash_early_start_sec)이 지나고 남은 사람이 모두 준비했으면 출발 시각을 기다리지 않고 바로 출발한다 —
--      혼자 남은 사람도 출발할 수 있다. 혼자 달린 번개는 인원 보너스가 없다(혼자 러닝과 같다). 크루 방은 예전 그대로 준비 2명 이상.
--   5) 되돌리기: update public.economy_settings set value = '"OLD"' where key = 'together_bonus_rule';  — 표 · 레벨 · 레벨 30% 가 예전 그대로.
--      번개 3분 출발만 끄기: update public.economy_settings set value = '0' where key = 'flash_early_start_sec';
--
-- 함수 모양(인자 · 돌려주는 값)은 바꾸지 않았다(예전 앱 1.17.1 그대로). 표 함수는 설정을 읽어 immutable → stable.
-- 새 칸: economy.crew_runs.level_paid · level_full · level_top · in_person · in_person_n.
-- together_settle · party_auto_tick 은 0136 이 마지막 정의다 — 다시 고칠 때 0136 을 복사한다.

insert into public.economy_settings (key, value) values
  ('together_bonus_rule', '"V2"'),          -- 'V2' = 이 파일의 표 · 'OLD' = 0070 · 0003 의 예전 표
  ('crew_level_remote_share', '0.3'),       -- 랜선 크루 러닝이 받는 레벨 SUP 보너스의 몫
  ('flash_early_start_sec', '180')          -- 번개 방을 연 뒤 이 초가 지나면 모두 준비했을 때 바로 출발(0 = 끔)
on conflict (key) do nothing;

alter table economy.crew_runs add column if not exists level_paid numeric(6, 4);
alter table economy.crew_runs add column if not exists level_full numeric(6, 4);
alter table economy.crew_runs add column if not exists level_top numeric(20, 4) not null default 0;
alter table economy.crew_runs add column if not exists in_person boolean;
alter table economy.crew_runs add column if not exists in_person_n int;
comment on column economy.crew_runs.level_paid is '올릴 때 준 레벨 SUP 보너스 비율 — 2판이면 랜선 몫(30%)부터 (0136)';
comment on column economy.crew_runs.level_full is '만나서 함께 달렸을 때의 레벨 SUP 보너스 비율(그 레벨의 전부) (0136)';
comment on column economy.crew_runs.level_top is '만나서 함께 달려 나중에 더한 레벨 보너스 SUP — level_sup 안에 들어 있다 (0136)';
comment on column economy.crew_runs.in_person is '만나서 방에서 곁 판정이 됐는가(null = 판정 없음 · 랜선 방) (0136)';
comment on column economy.crew_runs.in_person_n is '곁에 있던 함께 달린 크루원 수(나 포함) (0136)';

-- ════════════════════════════════════════════════════════════════════
--  1. 규칙 · 표
-- ════════════════════════════════════════════════════════════════════
create or replace function economy.together_v2() returns boolean
language sql stable security definer set search_path = public, economy as $$
  select upper(coalesce(economy.setting('together_bonus_rule') #>> '{}', 'V2')) <> 'OLD'
$$;
revoke all on function economy.together_v2() from public, anon, authenticated;

-- 번개 인원 보너스(비율) — 함께 달린 사람 수(나 포함)
create or replace function economy.flash_headcount_bonus(p_n int) returns numeric
language sql immutable set search_path = '' as $$
  select case when coalesce(p_n, 1) >= 6 then 0.08
              when p_n >= 2 then 0.01 * p_n
              else 0 end::numeric
$$;

-- 크루 인원 보너스(비율) — 랜선 · 만나서
create or replace function economy.crew_headcount_bonus_v2(p_n int, p_in_person boolean) returns numeric
language sql immutable set search_path = '' as $$
  select case when coalesce(p_in_person, false) then
    case when coalesce(p_n, 1) >= 20 then 0.80
         when p_n >= 16 then 0.60 + 0.04 * (p_n - 15)
         when p_n = 15 then 0.60
         when p_n >= 11 then 0.45 + 0.03 * (p_n - 10)
         when p_n = 10 then 0.45
         when p_n >= 7 then 0.30 + 0.0375 * (p_n - 6)
         when p_n >= 2 then 0.06 * (p_n - 1)
         else 0 end
  else
    case when coalesce(p_n, 1) >= 20 then 0.30
         when p_n >= 16 then 0.20 + 0.02 * (p_n - 15)
         when p_n = 15 then 0.20
         when p_n >= 11 then 0.15 + 0.01 * (p_n - 10)
         when p_n = 10 then 0.15
         when p_n >= 7 then 0.10 + 0.0125 * (p_n - 6)
         when p_n >= 2 then 0.02 * (p_n - 1)
         else 0 end
  end::numeric
$$;

-- 크루 레벨 SUP 보너스(비율, 만나서 — 전부) · 공용 체력 보너스(비율)
create or replace function economy.crew_level_reward_v2(p_level int) returns numeric
language sql immutable set search_path = '' as $$
  select case when least(greatest(coalesce(p_level, 1), 1), 20) >= 15 then 0.15 + 0.02 * (least(greatest(coalesce(p_level, 1), 1), 20) - 15)
              else 0.01 * (least(greatest(coalesce(p_level, 1), 1), 20) - 1) end::numeric
$$;
create or replace function economy.crew_level_stamina_v2(p_level int) returns numeric
language sql immutable set search_path = '' as $$
  select 0.01 * least(greatest(coalesce(p_level, 1), 1), 20)
$$;

-- 랜선 크루 러닝이 받는 레벨 SUP 보너스의 몫(0 ~ 1)
create or replace function economy.crew_level_remote_share() returns numeric
language sql stable security definer set search_path = public, economy as $$
  select least(greatest(economy.fx('crew_level_remote_share', 0.3), 0), 1)
$$;
revoke all on function economy.crew_level_remote_share() from public, anon, authenticated;

-- 예전 이름은 그대로 두고 설정을 따른다 — 'OLD' 면 0003 · 0070 의 값과 똑같다.
-- 번개 · 옛 방 인원 배수(0003): 2판은 1 + 번개 표
create or replace function economy.party_multiplier(party_size int) returns numeric
language sql stable set search_path = '' as $$
  select case when economy.together_v2() then 1 + economy.flash_headcount_bonus(party_size)
              else 1 + 0.10 * least(greatest(coalesce(party_size, 1) - 1, 0), 5) end
$$;
-- 크루 인원 보너스(0070): 2판은 랜선 표(만나서 표는 together_settle 이 곁 판정으로 고른다)
create or replace function economy.crew_headcount_bonus(p_n int) returns numeric
language sql stable set search_path = '' as $$
  select case when economy.together_v2() then economy.crew_headcount_bonus_v2(p_n, false)
    else case
      when coalesce(p_n, 1) >= 20 then 1.50
      when p_n >= 7 then 0.50 + 0.02 * (p_n - 6)
      when p_n = 6 then 0.50
      when p_n >= 2 then 0.05 * (p_n - 1)
      else 0
    end end::numeric
$$;
-- 공용 체력 보너스(0070)
create or replace function economy.crew_level_stamina(p_level int) returns numeric
language sql stable set search_path = '' as $$
  select case when economy.together_v2() then economy.crew_level_stamina_v2(p_level)
              else 0.06 * (least(greatest(coalesce(p_level, 1), 1), 20) - 1) end::numeric
$$;
-- 레벨 SUP 보너스(0070) — 그 레벨의 전부(만나서). 랜선 몫은 crew_runs 에 넣을 때 줄인다(아래 트리거)
create or replace function economy.crew_level_reward(p_level int) returns numeric
language sql stable set search_path = '' as $$
  select case when economy.together_v2() then economy.crew_level_reward_v2(p_level)
              else 0.01 * (least(greatest(coalesce(p_level, 1), 1), 20) - 1) end::numeric
$$;
revoke all on function economy.party_multiplier(int) from public;
revoke all on function economy.crew_headcount_bonus(int) from public;
revoke all on function economy.crew_level_stamina(int) from public;
revoke all on function economy.crew_level_reward(int) from public;
revoke all on function economy.flash_headcount_bonus(int) from public;
revoke all on function economy.crew_headcount_bonus_v2(int, boolean) from public;
revoke all on function economy.crew_level_reward_v2(int) from public;
revoke all on function economy.crew_level_stamina_v2(int) from public;

-- ════════════════════════════════════════════════════════════════════
--  2. 크루 러닝: 레벨 보너스 30% 먼저 · 곁 무리
-- ════════════════════════════════════════════════════════════════════
-- 출발 때(party_start) 넣는 참여 줄의 레벨 보너스 — 2판이면 그 레벨의 전부를 level_full 에 두고,
-- 랜선 방은 30% 만(늘), 만나서 방은 함께 달린 사람을 세는 규칙(ACTIVE)이면 30% 먼저(곁 판정이 되면 together_settle 이 나머지),
-- 예전 규칙(ALL · NEAR)이면 전부
create or replace function economy.crew_run_level_v2() returns trigger
language plpgsql security definer set search_path = public, economy as $$
declare
  v_remote boolean;
begin
  if not economy.together_v2() or new.level_paid is not null then
    return new;
  end if;
  select coalesce(p.run_mode, 'TOGETHER') = 'REMOTE' into v_remote from public.parties p where p.id = new.party_id;
  new.level_full := coalesce(new.level_pct, 0);
  if coalesce(v_remote, false) or economy.together_on('CREW') then
    new.level_pct := round(new.level_full * economy.crew_level_remote_share(), 4);
  end if;
  new.level_paid := new.level_pct;
  return new;
end $$;
revoke all on function economy.crew_run_level_v2() from public, anon, authenticated;
drop trigger if exists crew_runs_level_v2 on economy.crew_runs;
create trigger crew_runs_level_v2 before insert on economy.crew_runs for each row execute function economy.crew_run_level_v2();

-- 그 방에서 출발 무렵(90초 안)에 곁에 있었고 2분 뒤에도 곁에 있던 무리(나 포함) — 0071 NEAR 판정(crew_run_bonus_eval)과 같은 이음
create or replace function economy.crew_near_group(p_party bigint, p_user uuid) returns table (u uuid)
language sql stable security definer set search_path = public, economy as $$
  with recursive st as (
    select c.started_at from economy.crew_runs c where c.party_id = p_party and c.user_id = p_user),
  e as (
    select n.user_a, n.user_b from public.party_near n cross join st
     where n.party_id = p_party
       and n.first_at <= st.started_at + interval '90 seconds'
       and n.last_at >= st.started_at + interval '2 minutes'),
  g(u) as (
    select p_user
    union
    select case when e.user_a = g.u then e.user_b else e.user_a end
      from e join g on g.u = e.user_a or g.u = e.user_b)
  select g.u from g
$$;
revoke all on function economy.crew_near_group(bigint, uuid) from public, anon, authenticated;

-- ════════════════════════════════════════════════════════════════════
--  3. 함께 달린 보너스 정산 — 0122 본문 + 만나서 표 · 레벨의 남은 몫(0136)
-- ════════════════════════════════════════════════════════════════════
create or replace function economy.together_settle(p_party bigint)
returns int language plpgsql security definer set search_path = public, economy as $$
declare
  v_crew boolean;
  v_from timestamptz;
  v_until timestamptz;
  v_n int;
  v_nn int;
  s public.walk_sessions;
  v_frac numeric;
  v_target numeric;
  v_diff numeric;
  v_room numeric;
  v_pay numeric;
  v_count int := 0;
  v_q boolean;
  v_c economy.crew_runs;
  v_lvl numeric;
  v_tbase numeric;
  v_blend_pay numeric;
  v_blend_base numeric;
  v_ref text;
  -- 0136
  v_v2 boolean := economy.together_v2();
  v_meet boolean;
  v_lvl_paid numeric;
  v_inp boolean;
  v_near_n int;
  v_lvltop_base numeric;
  v_lvl_pay numeric;
begin
  select p.crew_id is not null, coalesce(p.run_mode, 'TOGETHER') <> 'REMOTE' into v_crew, v_meet from public.parties p where p.id = p_party;
  if not found or not economy.together_on(case when v_crew then 'CREW' else 'FLASH' end) then
    return 0;
  end if;
  perform pg_advisory_xact_lock(hashtext('together:' || p_party));
  v_from := coalesce((select min(c.started_at) from economy.crew_runs c where c.party_id = p_party),
                     (select min(r.starts_at) from public.party_runs r where r.party_id = p_party),
                     (select min(x.started_at) from public.walk_sessions x where x.party_id = p_party));
  if v_from is null then
    return 0;
  end if;
  v_until := v_from + make_interval(hours => greatest(economy.fx('together_topup_hours', 24), 0)::int);
  select count(*)::int into v_n from public.walk_sessions x
   where x.party_id = p_party and x.together_base is not null and x.created_at <= v_until and economy.together_qualifies(x);
  -- 크루는 올린 러닝 모두(함께 달리지 못한 러닝도 — 효율 8 : 2 의 아래 끝으로 받았으면 내 신발 값으로 돌려준다), 번개는 함께 달린 사람만
  for s in select * from public.walk_sessions x
            where x.party_id = p_party and x.together_base is not null and (v_crew or economy.together_qualifies(x))
            order by x.user_id, x.id for update loop
    v_q := economy.together_qualifies(s);
    v_nn := case when s.created_at <= v_until then v_n else v_n + 1 end;
    v_blend_pay := 0;
    v_lvl_pay := 0;
    if v_crew then
      select * into v_c from economy.crew_runs r where r.user_id = s.user_id and r.party_id = p_party;
      v_frac := case when v_q then economy.crew_headcount_bonus(v_nn) else 0 end;
      -- 0136: 올릴 때 받은 레벨 보너스(level_paid — 만나서 방도 랜선 몫 30% 만 먼저)와 받을 레벨 보너스(v_lvl)
      v_lvl_paid := coalesce(v_c.level_paid, v_c.level_pct, 0);
      v_lvl := v_lvl_paid;
      v_inp := false;
      v_near_n := 0;
      if v_v2 then
        -- 2판: 랜선 표가 바탕. 만나서 방은 출발 무렵 · 2분 뒤 서로 곁(크루 500m — party_near)에 있던 함께 달린 크루원이 둘 이상이면
        -- 만나서 표(그 무리 인원)와 레벨 보너스 전부. 곁이 아니면 랜선 표 · 레벨 30% 그대로
        if v_q and v_meet then
          select count(distinct g.u)::int into v_near_n
            from economy.crew_near_group(p_party, s.user_id) g
           where g.u = s.user_id
              or exists (select 1 from public.walk_sessions x
                          where x.party_id = p_party and x.user_id = g.u and x.together_base is not null
                            and x.created_at <= v_until and economy.together_qualifies(x));
          if v_near_n >= 2 then
            v_inp := true;
            v_frac := greatest(v_frac, economy.crew_headcount_bonus_v2(v_near_n, true));
            v_lvl := greatest(coalesce(v_c.level_full, v_lvl_paid), v_lvl_paid);
          end if;
        end if;
      end if;
      -- 기본 몫: 함께 달린 사람은 내 신발 80% + 함께 달린 크루원 평균 20%(아래 끝), 함께 달리지 못한 사람은 내 신발 그대로
      -- (경로가 받쳐 준 러닝만 — 경로 없는 러닝은 올릴 때 받은 값 그대로, 경로 없는 러닝 상한을 넘지 않게). 올릴 때 받은 값 아래로는 가지 않는다
      v_tbase := s.together_base;
      if s.together_unit is not null and economy.crew_blend_share() > 0 then
        if v_q then
          v_tbase := round(s.together_unit * economy.crew_blend_mult(p_party, s.user_id, 1 + coalesce(v_c.shoe_eff_bps, 0) / 10000.0,
                                                                   coalesce(s.together_unit, 0)), 4);
        elsif s.gps_backed then
          v_tbase := round(s.together_unit * (1 + coalesce(v_c.shoe_eff_bps, 0) / 10000.0), 4);
        end if;
      end if;
      v_tbase := greatest(v_tbase, s.together_base);
      -- 받을 몫 전체 = 기본 × (1 + 레벨 + 인원) — 올릴 때 이미 받은 기본 × (1 + 레벨)을 뺀 것이 더해 줄 몫
      v_target := round(v_tbase * (1 + v_lvl + v_frac) - s.together_base * (1 + v_lvl_paid), 4);
      v_blend_base := greatest(round((v_tbase - s.together_base) * (1 + v_lvl_paid), 4) - coalesce(v_c.blend_sup, 0), 0);
      -- 0136: 만나서 함께 달렸으면 레벨 보너스의 남은 몫(올릴 때 30% → 전부)
      v_lvltop_base := greatest(round(v_tbase * (v_lvl - v_lvl_paid), 4) - coalesce(v_c.level_top, 0), 0);
    else
      v_frac := economy.party_multiplier(v_nn) - 1;
      v_target := round(s.together_base * v_frac, 4);
      v_blend_base := 0;
      v_lvltop_base := 0;
    end if;
    v_diff := v_target - s.together_paid;
    -- 0122: 그 사람의 원장 자물쇠를 기다리지 않고 잡아 본다. 그 사람이 지금 다른 것을 기록하는 중이면(하루 최대를 둘이 함께 읽어 넘던 것)
    -- 미뤄 두고, 그 사람이 다음에 러닝을 올릴 때 이 방을 다시 정산한다(together_pending_run). 내 자물쇠는 이미 잡고 있어 늘 잡힌다
    if v_diff >= 0.0001 and not pg_try_advisory_xact_lock(hashtext('ledger:' || s.user_id::text)) then
      insert into economy.together_pending (party_id, user_id) values (p_party, s.user_id) on conflict do nothing;
      v_diff := 0;
    end if;
    if v_diff >= 0.0001 then
      v_room := case when economy.daily_max_on() then economy.day_room(s.user_id, economy.game_day(s.started_at), s.day_max) else v_diff end;
      v_pay := round(least(v_diff, greatest(v_room, 0)), 4);
      if v_pay > 0 then
        v_blend_pay := least(v_pay, v_blend_base);
        v_lvl_pay := least(v_pay - v_blend_pay, v_lvltop_base);
        -- 같은 인원에서도 크루 평균이 오르면 다시 더한다 — 같은 원장 이름이면 차례 번호를 붙인다(정산은 방마다 하나씩이라 겹치지 않는다)
        v_ref := 'together:' || s.id || ':' || v_nn;
        if exists (select 1 from public.sup_ledger l where l.user_id = s.user_id and l.ref = v_ref) then
          v_ref := v_ref || ':' || (select count(*) + 1 from public.sup_ledger l where l.user_id = s.user_id and l.ref like 'together:' || s.id || ':%');
        end if;
        insert into public.sup_ledger (user_id, kind, amount, description, ref, occurred_at)
        values (s.user_id, 'EARN_PARTY', v_pay,
                case when v_crew and v_pay - v_blend_pay < 0.0001 then format('크루 평균 효율 (함께 달린 %s명)', v_nn)
                     else format('함께 달린 보너스 (%s명)', v_nn) end,
                v_ref, s.ended_at)
        on conflict do nothing;
        if found then
          update public.walk_sessions x set points_awarded = x.points_awarded + v_pay, together_paid = x.together_paid + v_pay where x.id = s.id;
          if v_crew then
            -- 크루 평균 효율 몫은 기본 · 레벨 줄에(1 : 레벨), 레벨의 남은 몫(0136)은 레벨 줄에, 나머지는 인원 줄에
            update economy.crew_runs r
               set base_sup = coalesce(r.base_sup, 0) + round(v_blend_pay / (1 + v_lvl_paid), 4),
                   level_sup = coalesce(r.level_sup, 0) + (v_blend_pay - round(v_blend_pay / (1 + v_lvl_paid), 4)) + v_lvl_pay,
                   level_top = r.level_top + v_lvl_pay,
                   blend_sup = r.blend_sup + v_blend_pay,
                   headcount_sup = coalesce(r.headcount_sup, 0) + (v_pay - v_blend_pay - v_lvl_pay),
                   total_sup = coalesce(r.total_sup, 0) + v_pay
             where r.user_id = s.user_id and r.party_id = p_party;
          end if;
          v_count := v_count + 1;
        end if;
      end if;
    end if;
    if v_q then
      update public.walk_sessions x set together_n = v_nn, party_size = greatest(v_nn, 1) where x.id = s.id;
      if v_crew then
        update economy.crew_runs r
           set bonus_status = 'CONFIRMED', bonus_count = v_nn, bonus_pct = v_frac,
               bonus_reason = case when v_nn < 2 then 'TOO_FEW' end,
               in_person = case when v_v2 and v_meet then v_inp else r.in_person end,
               in_person_n = case when v_inp then v_near_n else r.in_person_n end,
               level_pct = case when v_v2 and r.level_paid is not null then v_lvl else r.level_pct end
         where r.user_id = s.user_id and r.party_id = p_party;
      end if;
    end if;
  end loop;
  -- 함께 달리지 못한 사람(문턱 아래)은 인원 보너스 없음으로 적는다(결과 화면이 "확인 중"에 머물지 않게)
  if v_crew then
    update economy.crew_runs r
       set bonus_status = 'CONFIRMED', bonus_count = 1, bonus_pct = 0, bonus_reason = 'NOT_TOGETHER'
     where r.party_id = p_party and r.session_id is not null and r.bonus_status = 'PENDING'
       and not exists (select 1 from public.walk_sessions x where x.id = r.session_id and economy.together_qualifies(x));
  end if;
  return v_count;
end $$;
revoke all on function economy.together_settle(bigint) from public, anon, authenticated;

-- ════════════════════════════════════════════════════════════════════
--  4. 번개 대기실: 연 지 3분 · 모두 준비면 바로 출발 — 0132 본문 + 이른 출발
-- ════════════════════════════════════════════════════════════════════
create or replace function economy.party_auto_tick(p_party bigint) returns void
language plpgsql security definer set search_path = public, economy as $$
declare
  v_p public.parties;
  v_starter uuid;
  v_sub text;
  v_claims text;
  v_early boolean;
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

  -- 0136: 번개 방은 연 지 3분(flash_early_start_sec)이 지나고 남은 사람이 모두 준비했으면 출발 시각을 기다리지 않는다 —
  -- 혼자 남은 사람도 준비하면 출발한다(혼자 달리면 인원 보너스는 없다). 크루 방은 예전 그대로(출발 시각 · 준비 2명)
  v_early := v_p.crew_id is null
     and economy.fx('flash_early_start_sec', 180) > 0
     and now() >= v_p.created_at + make_interval(secs => economy.fx('flash_early_start_sec', 180)::int)
     and not exists (select 1 from public.party_members m where m.party_id = p_party and not m.ready);
  if not v_early and (v_p.plan_at is null or v_p.plan_at > now()) then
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

-- ════════════════════════════════════════════════════════════════════
--  5. 앱이 읽는 규칙 표 — 0071 + 만나서 표 · 랜선 레벨 몫 · 번개 표 · 규칙 판
-- ════════════════════════════════════════════════════════════════════
create or replace function economy.crew_run_rules()
returns jsonb
language sql stable security definer set search_path = public, economy as $$
  select jsonb_build_object(
    'room_max', economy.crew_room_max(),
    'near_m', economy.crew_near_m(),
    'confirm_sec', 120,
    'drain_per_min', 60 / economy.durability_sec_per_point(),
    'requires_phone', coalesce((economy.setting('crew_bonus_requires_phone') #>> '{}')::boolean, true),
    'headcount', (select jsonb_agg(jsonb_build_object('n', n, 'bonus', economy.crew_headcount_bonus(n)) order by n)
                    from generate_series(1, 20) n),
    'levels', (select jsonb_agg(jsonb_build_object('level', l, 'km', coalesce(economy.crew_level_km(l), 0),
                                                   'stamina', economy.crew_level_stamina(l),
                                                   'reward', economy.crew_level_reward(l)) order by l)
                 from generate_series(1, 20) l),
    -- 0136 — 'headcount' 는 랜선 표(예전 앱도 이것을 읽는다), 만나서 표 · 랜선이 받는 레벨 몫 · 번개 표는 새 앱만
    'bonus_rule', case when economy.together_v2() then 'V2' else 'OLD' end,
    'headcount_in_person', case when economy.together_v2() then
                             (select jsonb_agg(jsonb_build_object('n', n, 'bonus', economy.crew_headcount_bonus_v2(n, true)) order by n)
                                from generate_series(1, 20) n) end,
    'level_remote_share', case when economy.together_v2() then economy.crew_level_remote_share() else 1 end,
    'flash_headcount', (select jsonb_agg(jsonb_build_object('n', n, 'bonus', economy.party_multiplier(n) - 1) order by n)
                          from generate_series(1, 10) n),
    'flash_early_start_sec', greatest(economy.fx('flash_early_start_sec', 180), 0)::int)
$$;
revoke all on function economy.crew_run_rules() from public, anon, authenticated;
