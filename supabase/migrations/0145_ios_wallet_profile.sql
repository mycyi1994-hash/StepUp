-- 0145. iOS의 선택적 공개 주소 확인과 계정 전용 상급 뽑기
-- 기존 wallet_links / wallet_history는 웹의 수령·입금 판정에도 쓰인다. iOS 서명으로는 둘 다 쓰지 않는다.
-- 이전 연결은 출처를 구분할 수 없다. 주소를 이관하거나 이미 지급한 GIFT를 다시 지급하지 않는다.
create table if not exists economy.ios_address_history (
  address text primary key check (address ~ '^0x[0-9a-f]{40}$'),
  user_id uuid references auth.users on delete set null,
  first_linked_at timestamptz not null default now()
);
create index if not exists ios_address_history_user on economy.ios_address_history(user_id);
create table if not exists economy.ios_profile_links (
  user_id uuid primary key references auth.users on delete cascade,
  address text unique not null references economy.ios_address_history(address),
  linked_at timestamptz not null default now(),
  gift_left integer not null default 0 check (gift_left between 0 and 10)
);
create table if not exists economy.ios_link_nonces (
  user_id uuid primary key references auth.users on delete cascade,
  nonce text not null,
  created_at timestamptz not null default now()
);
create table if not exists economy.ios_bound_shoes (
  sneaker_id bigint primary key references public.market_sneakers(id) on delete cascade
);
revoke all on economy.ios_address_history, economy.ios_profile_links, economy.ios_link_nonces,
              economy.ios_bound_shoes from public, anon, authenticated, stepup_attester;

create or replace function public.ios_wallet_challenge() returns text
language plpgsql security definer set search_path = public, economy as $$
declare
  v_user uuid := auth.uid();
  v_nonce text := replace(gen_random_uuid()::text, '-', '');
begin
  if v_user is null then raise exception '로그인이 필요합니다' using errcode = '28000'; end if;
  if exists (select 1 from economy.ios_profile_links where user_id = v_user) and not economy.mfa_ok() then
    raise exception '연결한 주소를 바꾸려면 2단계 인증이 필요합니다' using errcode = '42501';
  end if;
  insert into economy.ios_link_nonces(user_id,nonce) values (v_user,v_nonce)
  on conflict (user_id) do update set nonce = excluded.nonce, created_at = now();
  return E'STEPUP iOS · 계정 주소 확인\n계정: ' || v_user || E'\n확인 번호: ' || v_nonce || E'\n';
end $$;
revoke all on function public.ios_wallet_challenge() from public, anon;
grant execute on function public.ios_wallet_challenge() to authenticated;

create or replace function public.attester_ios_profile_link(p_user uuid, p_address text, p_nonce text)
returns boolean language plpgsql security definer set search_path = public, economy as $$
declare
  v_addr text := lower(p_address);
  v_first boolean;
begin
  perform economy.attester_guard();
  if v_addr is null or v_addr !~ '^0x[0-9a-f]{40}$' then
    raise exception '지갑 주소가 올바르지 않습니다' using errcode = '22023';
  end if;
  delete from economy.ios_link_nonces
   where user_id = p_user and nonce = p_nonce and created_at > now() - interval '10 minutes';
  if not found then raise exception '확인 번호가 맞지 않거나 만료되었습니다' using errcode = '22023'; end if;

  -- 두 종류의 연결이 동시에 와도 사용자, 주소 순으로 잠그고 첫 연결을 한 번만 판정한다.
  perform pg_advisory_xact_lock(hashtext('ledger:' || p_user::text));
  perform pg_advisory_xact_lock(hashtext('link-address:' || v_addr));
  if exists (select 1 from public.wallet_history where address = v_addr and user_id is distinct from p_user)
     or exists (select 1 from economy.ios_address_history where address = v_addr and user_id is distinct from p_user) then
    raise exception '다른 계정에 연결된 적 있는 지갑입니다' using errcode = '23505';
  end if;

  v_first := not exists (select 1 from public.wallet_history where user_id = p_user)
         and not exists (select 1 from economy.ios_address_history where user_id = p_user);
  insert into economy.ios_address_history(address,user_id) values (v_addr,p_user) on conflict (address) do nothing;
  insert into economy.ios_profile_links(user_id,address,gift_left)
  values (p_user,v_addr,case when v_first then 10 else 0 end)
  on conflict (user_id) do update set address = excluded.address, linked_at = now();
  perform economy.security_notice(p_user, 'WALLET_LINKED',
    jsonb_build_object('address', left(v_addr, 6) || '…' || right(v_addr, 4)));
  return v_first;
end $$;
revoke all on function public.attester_ios_profile_link(uuid,text,text) from public, anon;
grant execute on function public.attester_ios_profile_link(uuid,text,text) to stepup_attester, authenticated;

create or replace function public.ios_wallet_address() returns jsonb
language sql stable security definer set search_path = public, economy as $$
  select jsonb_build_object('address',l.address) from economy.ios_profile_links l where l.user_id = auth.uid()
$$;
revoke all on function public.ios_wallet_address() from public, anon;
grant execute on function public.ios_wallet_address() to authenticated;

-- 0137: 웹과 Android도 첫 연결 여부와 주소 재사용 여부만 양쪽 기록으로 확인한다.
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
  delete from public.wallet_link_nonces
                  where user_id = p_user and nonce = p_nonce
                    and created_at > now() - interval '10 minutes';
  if not found then
    raise exception '확인 번호가 맞지 않거나 만료되었습니다' using errcode = '22023';
  end if;

  perform pg_advisory_xact_lock(hashtext('ledger:' || p_user::text));

  perform pg_advisory_xact_lock(hashtext('link-address:' || v_addr));
  if exists (select 1 from economy.ios_address_history where address = v_addr and user_id is distinct from p_user)
     or exists (select 1 from public.wallet_history
              where address = v_addr and user_id is distinct from p_user) then
    raise exception '다른 계정에 연결된 적 있는 지갑입니다' using errcode = '23505';
  end if;

  v_first := not exists (select 1 from economy.ios_address_history where user_id = p_user)
             and not exists (select 1 from public.wallet_history where user_id = p_user)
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

-- 0042: 연결 상태는 플랫폼별, 최초 선물 여부는 공통.
create or replace function public.draw_status()
returns table (
  daily_left int,
  daily_total int,
  signup_left int,
  signup_granted int,
  wallet_linked boolean,
  gift_on_link int,
  gift_left int,
  run_left int,
  genesis_left int,
  run_progress_m double precision,
  run_step_m int,
  run_today int,
  run_daily_cap int,
  chain_paused boolean
)
language plpgsql stable security definer set search_path = public, economy as $$
declare
  v_user uuid := auth.uid();
  v_day date := economy.game_day(now());
  v_daily int := greatest(coalesce(economy.setting_num('daily_free_draws'), 0)::int, 0);
begin
  if v_user is null then
    raise exception '로그인이 필요합니다' using errcode = '28000';
  end if;
  return query
  select
    greatest(v_daily - coalesce((select d.used from public.draw_daily d
                                  where d.user_id = v_user and d.day = v_day), 0), 0),
    v_daily,
    coalesce((select g.granted - g.used from public.draw_grants g where g.user_id = v_user and g.kind = 'FREE'), 0),
    coalesce((select g.granted from public.draw_grants g where g.user_id = v_user and g.kind = 'FREE'), 0),
    exists (select 1 from public.wallet_links w where w.user_id = v_user),
    case when exists (select 1 from public.wallet_history h where h.user_id = v_user)
           or exists (select 1 from economy.ios_address_history h where h.user_id = v_user) then 0 else 10 end,
    coalesce((select g.granted - g.used from public.draw_grants g where g.user_id = v_user and g.kind = 'BONUS'), 0),
    coalesce((select g.granted - g.used from public.draw_grants g where g.user_id = v_user and g.kind = 'RUN'), 0),
    coalesce((select g.genesis_granted - g.genesis_used from public.draw_grants g
               where g.user_id = v_user and g.kind = 'BONUS'), 0),
    coalesce((select p.meters from public.premium_run_progress p where p.user_id = v_user), 0),
    coalesce(economy.setting_num('premium_run_step_m'), 1000)::int,
    coalesce((select case when p.day = v_day then p.day_granted else 0 end
                from public.premium_run_progress p where p.user_id = v_user), 0),
    coalesce(economy.setting_num('premium_run_daily_cap'), 0)::int,
    coalesce((economy.setting('chain_paused') #>> '{}')::boolean, false);
end $$;

revoke all on function public.draw_status() from public, anon;
grant execute on function public.draw_status() to authenticated;

-- 0137: 설정 상한이 바뀌어도 iOS 러닝 제외.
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
  -- 과거에 웹 주소를 따로 연결한 계정도 iOS 러닝에는 거리별 선물을 지급하지 않는다.
  if economy.request_platform() = 'ios' then return null; end if;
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

create or replace function public.ios_draw_status()
returns table (daily_left int, daily_total int, signup_left int, signup_granted int,
               wallet_linked boolean, gift_on_link int, link_gift_left int, reward_left int)
language sql stable security definer set search_path = public, economy as $$
  select s.daily_left, s.daily_total, s.signup_left, s.signup_granted,
         l.user_id is not null, s.gift_on_link, coalesce(l.gift_left,0),
         s.reward_left + coalesce(l.gift_left,0)
    from public.draw_status_v2() s
    left join economy.ios_profile_links l on l.user_id = auth.uid()
$$;
revoke all on function public.ios_draw_status() from public, anon;
grant execute on function public.ios_draw_status() to authenticated;

-- 원본 표(다른 플랫폼 포함)의 모양이 달라져도 새 칸이 iOS로 따라오지 않는다.
create or replace function public.ios_my_sneakers() returns setof jsonb
language sql stable security definer set search_path = public, economy as $$
  select to_jsonb(item) from (
    select s.id, s.faction, s.rarity, s.variant, s.level, s.max_level, s.efficiency_bps,
           s.comfort_bps, s.durability, s.equipped, s.origin, s.status, s.model_id,
           case when s.chain_state = 'APP' then 'APP' else 'UNAVAILABLE' end as place,
           s.mint_number as serial_number, s.durability_now, s.durability_max, s.durability_base,
           s.efficiency_base_bps, s.comfort_base_bps, s.points_total, s.points_free,
           s.points_efficiency, s.points_comfort, s.points_durability, s.points_respec,
           s.repair_cost_per_unit
      from public.my_sneakers() s
  ) item order by item.equipped desc, item.id
$$;
revoke all on function public.ios_my_sneakers() from public, anon;
grant execute on function public.ios_my_sneakers() to authenticated;

-- 설명·참조 번호 등 자유 형식 데이터 없이 금액, 종류, 시각은 대조할 수 있게 한다.
create or replace view public.ios_sup_history with (security_invoker = true) as
  select id, case
    when kind in ('CHAIN_DEPOSIT','CHAIN_WITHDRAW') then 'ACCOUNT_TRANSFER'
    when kind = 'CHAIN_REFUND' then 'ACCOUNT_REVERSAL'
    when kind in ('EARN_WALK','EARN_PARTY','EARN_EVENT','BONUS_GOAL','EARN_COURSE','EARN_INVITE',
                  'SPEND_UPGRADE','SPEND_BOOST','SPEND_DRAW','SPEND_REPAIR') then kind
    else 'OTHER' end as kind, amount, occurred_at
  from public.sup_ledger where user_id = (select auth.uid());
revoke all on public.ios_sup_history from public, anon, authenticated;
grant select on public.ios_sup_history to authenticated;

-- 계정 귀속은 요청 플랫폼이나 운영 설정에 의존하지 않는다. 신기, 수리, 강화와 재료 소모는 가능하다.
create or replace function economy.ios_shoe_guard() returns trigger
language plpgsql security definer set search_path = public, economy as $$
begin
  if exists (select 1 from economy.ios_bound_shoes where sneaker_id = old.id) and (
      new.id is distinct from old.id or new.withdrawable or new.token_id is not null or
      new.chain_state is distinct from 'APP' or new.status not in ('OWNED','BURNED') or
      -- 계정 삭제 시 기존 FK의 ON DELETE SET NULL은 허용한다. 비워진 신발은 다시 배정할 수 없다.
      (new.owner_id is distinct from old.owner_id and not (
        new.owner_id is null and (new.status = 'BURNED' or not exists (
          select 1 from auth.users where id = old.owner_id
        ))
      ))
  ) then
    raise exception '계정에 귀속된 신발입니다' using errcode = '23514';
  end if;
  return new;
end $$;
revoke all on function economy.ios_shoe_guard() from public, anon, authenticated;
drop trigger if exists ios_bound_shoe_guard on public.market_sneakers;
create trigger ios_bound_shoe_guard before update of id, owner_id, status, chain_state, token_id, withdrawable
  on public.market_sneakers for each row execute function economy.ios_shoe_guard();

-- 0078 등에서 뽑기 직후 생성되는 활동 작업도 포함한다. 일반 iOS 요청은 0139의 플랫폼 헤더를 사용하고
-- 전용 뽑기는 헤더가 없어도 트랜잭션 안에서 직접 표시한다. 뒤늦은 재등록은 신발 번호로 막는다.
create or replace function economy.ios_job_guard() returns trigger
language plpgsql security definer set search_path = public, economy as $$
begin
  -- 참조한 신발이 삭제되면 기존 작업의 외래 키 정리는 허용한다.
  if tg_op = 'UPDATE' and new.sneaker_id is null then return new; end if;
  if economy.request_platform() = 'ios' or current_setting('stepup.ios_drawing', true) = 'on'
     or (new.sneaker_id is not null and exists (
       select 1 from economy.ios_bound_shoes where sneaker_id = new.sneaker_id
     )) then return null; end if;
  return new;
end $$;
revoke all on function economy.ios_job_guard() from public, anon, authenticated;
drop trigger if exists ios_job_guard on public.chain_jobs;
create trigger ios_job_guard before insert or update of sneaker_id on public.chain_jobs
  for each row execute function economy.ios_job_guard();

create or replace function economy.ios_operation_guard() returns trigger
language plpgsql security definer set search_path = public, economy as $$
begin
  if new.sneaker_id is not null and exists (
    select 1 from economy.ios_bound_shoes where sneaker_id = new.sneaker_id
  ) then raise exception '계정에 귀속된 신발입니다' using errcode = '23514'; end if;
  return new;
end $$;
revoke all on function economy.ios_operation_guard() from public, anon, authenticated;
drop trigger if exists ios_operation_guard on public.chain_ops;
create trigger ios_operation_guard before insert or update of sneaker_id on public.chain_ops
  for each row execute function economy.ios_operation_guard();

-- 전용 잔여 횟수는 웹 보너스 발행·일반 뽑기 RPC에서 쓸 수 없다. 먼저 소진하고 일반 선물을 쓴다.
-- 기존 GIFT는 출처가 섞여 있으므로 잔액을 임의로 분류하거나 소급 차감하지 않는다.
create or replace function public.ios_premium_draw() returns bigint
language plpgsql security definer set search_path = public, economy as $$
declare
  v_user uuid := auth.uid();
  v_min text := nullif(economy.setting('premium_min_rarity') #>> '{}', '');
  v_id bigint;
  v_bound boolean;
  v_prev text := current_setting('stepup.ios_drawing', true);
begin
  if v_user is null then raise exception '로그인이 필요합니다' using errcode = '28000'; end if;
  perform pg_advisory_xact_lock(hashtext('ledger:' || v_user::text));
  update economy.ios_profile_links set gift_left = gift_left - 1 where user_id = v_user and gift_left > 0;
  v_bound := found;
  if not v_bound then
    update public.draw_grants set used = used + 1 where user_id = v_user and kind = 'GIFT' and used < granted;
    if not found then raise exception '상급 뽑기가 남아 있지 않습니다' using errcode = '23514'; end if;
  end if;

  perform set_config('stepup.ios_drawing', 'on', true);
  v_id := economy.draw_create(v_user, 'BONUS_DRAW', v_min, false);
  if v_bound then
    update public.market_sneakers set withdrawable = false where id = v_id;
    insert into economy.ios_bound_shoes(sneaker_id) values (v_id);
    -- 업적은 draw_grants.used를 읽는다. 이미 사용한 한 회만 발급과 사용에 함께 기록해
    -- 신발을 강화 재료로 써도 누적 횟수가 유지된다. 다른 플랫폼의 사용 가능 잔액은 그대로다.
    insert into public.draw_grants as g (user_id,kind,granted,used) values (v_user,'GIFT',1,1)
    on conflict (user_id,kind) do update set granted = g.granted + 1, used = g.used + 1;
  end if;
  perform set_config('stepup.ios_drawing', coalesce(v_prev,''), true);
  return v_id;
end $$;
revoke all on function public.ios_premium_draw() from public, anon;
grant execute on function public.ios_premium_draw() to authenticated;
