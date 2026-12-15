-- 0137 — 지갑 보상은 선물 상급 뽑기(GIFT) · 첫 뽑기 에픽 확정(Genesis) 없앰 (2026-12-02)
--
-- 운영에서 본 것: 지갑 첫 연결 선물(BONUS 10, 0025)과 지갑 연결 뒤 1km 러닝 선물(RUN, 0042)은 스토어 판(지갑 · 체인 없는 판)에서
-- 보이지도 쓰이지도 않는다 — 스토어 판의 상급 뽑기는 선물(GIFT, draw_status_v2 의 reward_left)만 센다. 지갑을 연결해도 받은 것을 못 쓴다.
-- 사용자 결정: 지갑 보상은 GIFT 로 · "첫 보너스 뽑기 에픽 이상 확정"은 모두 없앤다("에픽 확정을 없애 전부").
--   · 지갑 첫 연결(attester_wallet_link — 0025 본문) — GIFT +10(이미 있는 GIFT 줄에 더한다). 첫 연결 규칙 · 검사는 그대로, Genesis 없음.
--   · 1km 러닝(economy.premium_run_credit — 0042 본문) — GIFT 로. 거리 · 하루 상한 · 연결 뒤 시작한 러닝만 · 진행 줄은 그대로.
--   · 상급 뽑기(premium_draw — 0112 본문) · 지갑 보너스 발행(bonus_draw_request — 0066 본문) — Genesis 를 쓰지 않는다(늘 상급 표 그대로).
--     함수 모양은 그대로(스토어 1.17.1 · 1.20.0 이 부른다).
--   · 한 번만(표시 wallet_draws_gift_0137): 사람마다 안 쓴 BONUS · RUN 을 GIFT 로 옮기고(옮긴 줄은 다 쓴 것으로), Genesis 는 모두 쓴 것으로.
--     그래서 draw_status 의 gift_left · run_left · genesis_left 는 0, 모두 reward_left(GIFT)로 — 웹3 판도 두 번 세지 않는다.
-- 되돌리는 스위치는 두지 않는다(사용자 "전부"). 0066 의 초기화(BONUS 10 · Genesis 1)는 표시(shoe_economy_v3_reset)로 한 번만 돌았다.

-- ── 지갑 첫 연결 — GIFT +10 ───────────────────────────────────────────────
create or replace function public.attester_wallet_link(p_user uuid, p_address text, p_nonce text)
returns boolean
language plpgsql security definer set search_path = public, economy as $$
declare
  v_addr text := lower(p_address);
  v_first boolean;
begin
  perform economy.attester_guard();
  if v_addr !~ '^0x[0-9a-f]{40}$' then
    raise exception '지갑 주소가 올바르지 않습니다' using errcode = '22023';
  end if;
  if not exists (select 1 from public.wallet_link_nonces
                  where user_id = p_user and nonce = p_nonce
                    and created_at > now() - interval '10 minutes') then
    raise exception '확인 번호가 맞지 않거나 만료되었습니다' using errcode = '22023';
  end if;
  delete from public.wallet_link_nonces where user_id = p_user;

  perform pg_advisory_xact_lock(hashtext('ledger:' || p_user::text));

  if exists (select 1 from public.wallet_history
              where address = v_addr and user_id is distinct from p_user) then
    raise exception '다른 계정에 연결된 적 있는 지갑입니다' using errcode = '23505';
  end if;

  v_first := not exists (select 1 from public.wallet_history where user_id = p_user)
             and not exists (select 1 from public.wallet_history where address = v_addr);

  insert into public.wallet_history (address, user_id) values (v_addr, p_user)
  on conflict (address) do nothing;

  insert into public.wallet_links (user_id, address) values (p_user, v_addr)
  on conflict (user_id) do update
    set address = excluded.address,
        changed_at = case when public.wallet_links.address = excluded.address
                          then public.wallet_links.changed_at else now() end;

  -- 첫 연결 선물 — 선물 상급 뽑기(GIFT)에 더한다(스토어 판도 보고 쓴다, 0137). 한 번만인 것은 v_first 가 지킨다
  if v_first then
    insert into public.draw_grants as d (user_id, kind, granted)
    values (p_user, 'GIFT', 10)
    on conflict (user_id, kind) do update set granted = d.granted + excluded.granted;
  end if;

  perform economy.security_notice(p_user, 'WALLET_LINKED',
    jsonb_build_object('address', left(v_addr, 6) || '…' || right(v_addr, 4)));
  return v_first;
end $$;

-- ── 1km 러닝 — GIFT 로 ───────────────────────────────────────────────────
create or replace function economy.premium_run_credit() returns trigger
language plpgsql security definer set search_path = public, economy as $$
declare
  v_linked timestamptz;
  v_step double precision := economy.setting_num('premium_run_step_m');
  v_cap int := greatest(coalesce(economy.setting_num('premium_run_daily_cap'), 0)::int, 0);
  v_day date := economy.game_day(now());
  v_meters double precision;
  v_pday date;
  v_given int;
  v_total double precision;
  v_whole int;
  v_give int;
begin
  if new.verdict = 'VOID' or coalesce(new.gps_credit_m, 0) <= 0 or coalesce(v_step, 0) <= 0 then
    return null;
  end if;
  select w.linked_at into v_linked from public.wallet_links w where w.user_id = new.user_id;
  if v_linked is null or new.started_at < v_linked then
    return null;
  end if;

  insert into public.premium_run_progress (user_id) values (new.user_id)
  on conflict (user_id) do nothing;
  select p.meters, p.day, p.day_granted into v_meters, v_pday, v_given
    from public.premium_run_progress p where p.user_id = new.user_id for update;
  if v_pday is distinct from v_day then
    v_given := 0;
  end if;

  v_total := v_meters + new.gps_credit_m;
  v_whole := floor(v_total / v_step)::int;
  v_give := least(v_whole, greatest(v_cap - v_given, 0));

  update public.premium_run_progress
     set meters = v_total - v_whole * v_step,
         day = v_day,
         day_granted = v_given + v_give,
         updated_at = now()
   where user_id = new.user_id;

  if v_give > 0 then
    insert into public.draw_grants (user_id, kind, granted) values (new.user_id, 'GIFT', v_give)
    on conflict (user_id, kind) do update set granted = public.draw_grants.granted + excluded.granted;
  end if;
  return null;
end $$;
revoke all on function economy.premium_run_credit() from public;

-- ── 상급 뽑기 — 0112 그대로, Genesis 없음 ─────────────────────────────────
/*
 * 1) 선물(GIFT) — 지갑 · 체인 상태와 상관없이(지갑 첫 연결 · 1km 러닝 · 업데이트 선물 모두 여기에 든다, 0137).
 * 2) 선물이 없으면 예전 줄(BONUS → RUN) — 0137 이 모두 GIFT 로 옮겨 보통은 비어 있다. 지갑 · 체인 조건은 예전 그대로.
 * 늘 상급 표(premium_min_rarity)로 굴린다 — 에픽 확정 없음.
 */
create or replace function public.premium_draw()
returns bigint
language plpgsql security definer set search_path = public, economy as $$
declare
  v_user uuid := auth.uid();
  v_min text := nullif(economy.setting('premium_min_rarity') #>> '{}', '');
  v_id bigint;
begin
  if v_user is null then
    raise exception '로그인이 필요합니다' using errcode = '28000';
  end if;

  perform pg_advisory_xact_lock(hashtext('ledger:' || v_user::text));

  update public.draw_grants set used = used + 1
   where user_id = v_user and kind = 'GIFT' and used < granted;
  if not found then
    perform economy.withdraw_gate(v_user, false);
    update public.draw_grants set used = used + 1
     where user_id = v_user and kind = 'BONUS' and used < granted;
    if not found then
      update public.draw_grants set used = used + 1
       where user_id = v_user and kind = 'RUN' and used < granted;
      if not found then
        raise exception '상급 뽑기가 남아 있지 않습니다' using errcode = '23514';
      end if;
    end if;
  end if;

  v_id := economy.draw_create(v_user, 'BONUS_DRAW', v_min, false);
  perform economy.vault_mint_enqueue(v_id);
  return v_id;
end $$;
revoke all on function public.premium_draw() from public, anon;
grant execute on function public.premium_draw() to authenticated;

-- ── 지갑 보너스 발행 — 0066 그대로 + 선물(GIFT)부터, Genesis 없음 (신발 체인이 꺼져 있으면 55000 그대로) ──
create or replace function public.bonus_draw_request()
returns uuid
language plpgsql security definer set search_path = public, economy as $$
declare
  v_user uuid := auth.uid();
  v_wallet text;
  v_min text := nullif(economy.setting('premium_min_rarity') #>> '{}', '');
  v_id bigint;
  v_op uuid := gen_random_uuid();
begin
  if v_user is null then
    raise exception '로그인이 필요합니다' using errcode = '28000';
  end if;

  if not economy.shoe_chain_on() then
    raise exception '신발을 지갑으로 발행하는 기능은 준비 중입니다' using errcode = '55000';
  end if;
  perform pg_advisory_xact_lock(hashtext('ledger:' || v_user::text));
  perform pg_advisory_xact_lock(hashtext('chain:withdraw'));
  v_wallet := economy.withdraw_gate(v_user, false);

  if economy.mints_today('BONUS_MINT') >= economy.setting_num('bonus_mint_global_daily') then
    raise exception '오늘 발행 한도가 찼습니다. 내일 다시 해 주세요' using errcode = '23514';
  end if;

  -- 지갑 보상이 선물(GIFT)로 들어오므로 선물부터, 그다음 예전 줄(BONUS)
  update public.draw_grants set used = used + 1
   where user_id = v_user and kind = 'GIFT' and used < granted;
  if not found then
    update public.draw_grants set used = used + 1
     where user_id = v_user and kind = 'BONUS' and used < granted;
    if not found then
      raise exception '보너스 뽑기가 남아 있지 않습니다' using errcode = '23514';
    end if;
  end if;

  v_id := economy.draw_create(v_user, 'BONUS_DRAW', v_min, false);
  update public.market_sneakers set chain_state = 'WITHDRAWING' where id = v_id;

  insert into public.chain_ops (id, user_id, kind, wallet, sneaker_id, deadline)
  values (v_op, v_user, 'BONUS_MINT', v_wallet, v_id, economy.op_deadline());
  return v_op;
end $$;
revoke all on function public.bonus_draw_request() from public, anon;
grant execute on function public.bonus_draw_request() to authenticated;

-- ── 한 번만 — 안 쓴 BONUS · RUN 을 GIFT 로, Genesis 는 쓴 것으로 ──────────────
-- 이미 했으면(표시 wallet_draws_gift_0137) null, 했으면 옮긴 사람 수. 옮기는 동안 뽑기가 끼어들지 않게 표를 잠근다.
create or replace function economy.wallet_draws_gift_0137()
returns int
language plpgsql security definer set search_path = public, economy as $$
declare
  v_users int;
  v_draws int;
begin
  if exists (select 1 from public.economy_settings where key = 'wallet_draws_gift_0137') then
    return null;
  end if;
  lock table public.draw_grants in exclusive mode;

  create temporary table wallet_gift_0137 on commit drop as
  select g.user_id, sum(g.granted - g.used)::int as n
    from public.draw_grants g
   where g.kind in ('BONUS', 'RUN') and g.used < g.granted
   group by g.user_id;
  select count(*), coalesce(sum(n), 0) into v_users, v_draws from wallet_gift_0137;

  insert into public.draw_grants as d (user_id, kind, granted)
  select m.user_id, 'GIFT', m.n from wallet_gift_0137 m
  on conflict (user_id, kind) do update set granted = d.granted + excluded.granted;

  update public.draw_grants set used = granted where kind in ('BONUS', 'RUN') and used < granted;
  update public.draw_grants set genesis_used = genesis_granted where genesis_used < genesis_granted;

  insert into public.admin_audit (actor, action, target, detail)
  values (null, 'wallet_draws_gift', '0137', jsonb_build_object('users', v_users, 'draws', v_draws));
  insert into public.economy_settings (key, value) values ('wallet_draws_gift_0137', to_jsonb(now()::text))
  on conflict (key) do nothing;
  drop table wallet_gift_0137;
  return v_users;
end $$;
revoke all on function economy.wallet_draws_gift_0137() from public;

do $$ begin perform economy.wallet_draws_gift_0137(); end $$;
