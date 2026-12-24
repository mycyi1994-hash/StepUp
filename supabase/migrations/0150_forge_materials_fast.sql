-- ════════════════════════════════════════════════════════════════════
--  0150 — 강화 화면이 신발이 많은 사람에게 열리지 않던 것 (2026-12-24)
-- ════════════════════════════════════════════════════════════════════
-- 사용자 문의: 신발 강화를 누르면 "강화 정보를 불러오지 못했어요" · 며칠이 지나도 같다.
-- 까닭: forge_xp_materials 가 재료마다 아까운 재료 표시(forge_xp_precious)를 붙이는데, 그 안의 TOP_LEVEL · TOP_EFFICIENCY 가
--   forge_account_after 를 두 번 · earn_cap_factor 를 한 번 부르고, 셋 모두 가진 신발 전체를 shoe_effective 로 다시 훑는다.
--   → 신발 N 켤레면 shoe_effective 를 3N² 번. 로컬에서 20켤레 0.08초 · 60켤레 0.4초 · 150켤레 2초(운영 DB 는 더 느리다) —
--   신발을 많이 가진 사람은 요청 시간 한도를 넘겨 늘 실패했다.
-- 고침: 같은 값을 한 번에 센다 — 신발마다 shoe_effective 를 두 번까지, 그 신발을 뺀 나머지의 최고값은 "가장 큰 값 · 그 개수 · 둘째 값"으로.
--   임시 표 없이(stable 그대로). 응답 모양 · 값 · 표시의 차례는 0118 그대로다(forge_xp_precious 는 그대로 둔다 — 이제 부르는 곳이 없다).
--   **public.forge_xp_materials 는 0150 이 마지막 정의다** — 다시 고칠 때 0150 을 복사한다.

create or replace function public.forge_xp_materials(p_target bigint)
returns jsonb language plpgsql stable security definer set search_path = public, economy as $$
declare
  v_user uuid := auth.uid();
  t public.market_sneakers;
  v_block text;
  v_need int;
  v_runner boolean;
  v_by_shoe boolean;
  v_energy_now numeric;
  v_cap_now numeric;
  -- 지금 가진(앱 안 · 가진) 신발의 레벨 · 적립 상한 값 — 가장 큰 값 · 그 개수 · 둘째 값(forge_account_after 와 같은 식)
  v_lvl1 int; v_lvl1_n int; v_lvl2 int;
  v_cap1 numeric; v_cap1_n int; v_cap2 numeric;
begin
  if v_user is null then
    raise exception '로그인이 필요합니다' using errcode = '28000';
  end if;
  select * into t from public.market_sneakers where id = p_target;
  v_block := economy.forge_xp_target_block(v_user, t);
  if v_block is not null then
    return jsonb_build_object('error', v_block);
  end if;
  v_need := economy.forge_need(t.rarity, t.level);

  -- 재료마다 forge_account_after(v_user, t.id, t.level, [재료]) 를 부르던 것과 같은 값을 한 번에 센다
  v_runner := economy.runner_on();
  v_by_shoe := coalesce((economy.setting('earn_cap_by_shoe') #>> '{}')::boolean, true);
  v_energy_now := economy.energy_max(v_user);
  v_cap_now := economy.earn_cap_factor(v_user);
  with owned as materialized (
    select case when s.id = t.id then t.level when s.origin in ('IMPORT', 'MINT') then 1 else s.level end as lvl,
           (10000 + e.efficiency_bps) / 14000.0 as capv
      from public.market_sneakers s
      left join lateral economy.shoe_effective(s) e on true
     where s.owner_id = v_user and s.chain_state = 'APP' and s.status = 'OWNED'),
  top as (select max(lvl) as lvl1, max(capv) as cap1 from owned)
  select top.lvl1,
         (select count(*) from owned where lvl = top.lvl1),
         (select max(lvl) from owned where lvl < top.lvl1),
         top.cap1,
         (select count(*) from owned where capv = top.cap1),
         (select max(capv) from owned where capv < top.cap1)
    into v_lvl1, v_lvl1_n, v_lvl2, v_cap1, v_cap1_n, v_cap2
    from top;

  return jsonb_build_object(
    'ok', true, 'rule_version', 'forge-xp-1',
    'target', economy.forge_xp_target_json(t),
    'items', coalesce((
      select jsonb_agg(jsonb_build_object(
          'id', x.id, 'rarity', x.rarity, 'level', x.level, 'model_id', x.model_id, 'variant', x.variant,
          'q', x.q, 'stars', economy.shoe_stars(x.q), 'durability_pct', x.durability_pts,
          'own', x.own, 'inherit', x.inherit, 'repair_part', x.repair_part, 'value', x.own + x.inherit,
          'pct', economy.forge_pct(x.own + x.inherit, v_need),
          'block', coalesce(x.block, case when x.own + x.inherit <= 0 then 'NO_VALUE' end),
          'precious', x.precious)
        order by (coalesce(x.block, case when x.own + x.inherit <= 0 then 'NO_VALUE' end) is not null), x.own + x.inherit, x.id)
        from (select m.id, m.rarity, m.level, m.model_id, m.variant, m.durability_pts, v.own, v.inherit, v.repair_part, v.q,
                     economy.forge_xp_block(v_user, m, t) as block,
                     -- 0118 forge_xp_precious 와 같은 차례 · 같은 조건
                     to_jsonb(array_remove(array[
                       case when economy.rarity_ord(m.rarity) > economy.rarity_ord(t.rarity) then 'HIGHER_GRADE' end,
                       case when m.level >= 2 then 'LEVELED' end,
                       case when v.q >= 0.65 then 'STARS3' end,
                       case when m.model_id is not null and coalesce(mc.n, 0) <= 1 then 'LAST_MODEL' end,
                       case when coalesce(m.lock_km, 0) > 0 and coalesce(m.km_run, 0) >= m.lock_km then 'SELL_UNLOCKED' end,
                       case when (case when v_runner then v_energy_now
                                       else economy.energy_max_for_level(coalesce(
                                              case when o.inside and o.lvl = v_lvl1 and v_lvl1_n = 1 then v_lvl2 else v_lvl1 end, 1)) end)
                                 < v_energy_now then 'TOP_LEVEL' end,
                       case when (case when not v_by_shoe then 1
                                       else greatest(1, coalesce(
                                              case when o.inside and o.capv = v_cap1 and v_cap1_n = 1 then v_cap2 else v_cap1 end, 1)) end)
                                 < v_cap_now then 'TOP_EFFICIENCY' end
                     ]::text[], null)) as precious
                from public.market_sneakers m
                cross join lateral economy.forge_xp_value(m) v
                -- 이 재료가 위 owned 에 드는가 · 그 값(owned 와 같은 식 — 재료는 대상이 아니다)
                cross join lateral (select (m.chain_state = 'APP' and m.status = 'OWNED') as inside,
                                           case when m.origin in ('IMPORT', 'MINT') then 1 else m.level end as lvl,
                                           (10000 + (economy.shoe_effective(m)).efficiency_bps) / 14000.0 as capv) o
                left join (select s2.model_id, count(*) as n from public.market_sneakers s2
                            where s2.owner_id = v_user and s2.status <> 'BURNED' and s2.model_id is not null
                            group by s2.model_id) mc on mc.model_id = m.model_id
               where m.owner_id = v_user and m.id <> t.id and m.status <> 'BURNED') x), '[]'::jsonb),
    'crit', jsonb_build_object('chance', economy.fx('forge_xp_crit_chance', 0.1), 'mult', economy.fx('forge_xp_crit_mult', 2)),
    'max_materials', economy.fx('forge_xp_max_materials', 10)::int);
end $$;

revoke all on function public.forge_xp_materials(bigint) from public, anon;
grant execute on function public.forge_xp_materials(bigint) to authenticated;
