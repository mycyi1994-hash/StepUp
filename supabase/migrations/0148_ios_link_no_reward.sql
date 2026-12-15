-- 0148. iOS 주소 확인에는 보상이 없다 · 대신 iOS 앱에 접속한 계정에 상급 뽑기 10회를 한 번(2026-12-15 — App Store 심사 2.5.19 · 3.1.1,
-- 사용자 "10회 보상 빼고" → "보상을 접속하면 다 주는 거로" · "iOS 접속만" · "같은 계정이 어느 쪽이든 한쪽에서 받았다면 주면 안 된다").
-- 0145 의 iOS 첫 연결 선물(상급 뽑기 10회)을 없앤다. 주소 확인 · 중복 막기 · 계정 귀속 · 체인 작업 막기는 0145 그대로.
-- 이미 받은 iOS 선물(ios_profile_links.gift_left — 0145 와 이 판 사이에 연결한 계정)은 되돌리지 않는다(ios_premium_draw 가 먼저 쓴다).
-- 계정마다 선물 10회는 한 번(economy.welcome_gift_given): iOS 접속 선물(ios_access_gift)이든 웹 · Android 지갑 첫 연결 선물이든 먼저 받은 쪽 하나.
-- 이 판을 올릴 때 한 번(표시 welcome_gift_seed_0148): 지금까지 주소를 연결한 계정(wallet_history · ios_address_history)은 받은 것으로 친다.
-- **public.attester_ios_profile_link · public.ios_draw_status · public.attester_wallet_link · public.draw_status 는 0148 이 마지막 정의다**
-- — 다시 고칠 때 0148 을 복사한다.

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
  -- 보상 없음(0148) — 새 줄의 gift_left 는 0, 다시 연결해도 남은 수는 그대로
  insert into economy.ios_profile_links(user_id,address,gift_left)
  values (p_user,v_addr,0)
  on conflict (user_id) do update set address = excluded.address, linked_at = now();
  perform economy.security_notice(p_user, 'WALLET_LINKED',
    jsonb_build_object('address', left(v_addr, 6) || '…' || right(v_addr, 4)));
  return v_first;
end $$;
revoke all on function public.attester_ios_profile_link(uuid,text,text) from public, anon;
grant execute on function public.attester_ios_profile_link(uuid,text,text) to stepup_attester, authenticated;

-- 모양은 0145 그대로(예전 iOS 시험판이 읽는다). gift_on_link 는 늘 0 — 예전 시험판도 연결 선물을 말하지 않는다.
create or replace function public.ios_draw_status()
returns table (daily_left int, daily_total int, signup_left int, signup_granted int,
               wallet_linked boolean, gift_on_link int, link_gift_left int, reward_left int)
language sql stable security definer set search_path = public, economy as $$
  select s.daily_left, s.daily_total, s.signup_left, s.signup_granted,
         l.user_id is not null, 0, coalesce(l.gift_left,0),
         s.reward_left + coalesce(l.gift_left,0)
    from public.draw_status_v2() s
    left join economy.ios_profile_links l on l.user_id = auth.uid()
$$;
revoke all on function public.ios_draw_status() from public, anon;
grant execute on function public.ios_draw_status() to authenticated;

-- 선물 10회를 받은 계정(계정마다 한 줄). LINK_BEFORE = 0148 전에 주소를 연결한 계정(그때의 첫 연결 선물),
-- WALLET_LINK = 웹 · Android 지갑 첫 연결 선물, IOS_ACCESS = iOS 접속 선물.
create table if not exists economy.welcome_gift_given (
  user_id uuid primary key references auth.users on delete cascade,
  source text not null check (source in ('LINK_BEFORE','WALLET_LINK','IOS_ACCESS')),
  given_at timestamptz not null default now()
);
revoke all on economy.welcome_gift_given from public, anon, authenticated, stepup_attester;

insert into public.economy_settings (key, value) values ('ios_access_gift_draws', '10'::jsonb)
on conflict (key) do nothing;

-- 한 번만(표시 welcome_gift_seed_0148) — 다시 올려도 그 뒤에 연결한 계정을 받은 것으로 치지 않는다.
-- 이미 했으면 null, 했으면 적은 계정 수. 주인이 지운 주소를 다시 써서 첫 연결 선물을 못 받은 드문 계정도 받은 것으로 친다.
create or replace function economy.welcome_gift_seed_0148() returns int
language plpgsql security definer set search_path = public, economy as $$
declare
  v_n int;
begin
  if exists (select 1 from public.economy_settings where key = 'welcome_gift_seed_0148') then
    return null;
  end if;
  insert into economy.welcome_gift_given (user_id, source)
  select t.user_id, 'LINK_BEFORE' from (
    select h.user_id from public.wallet_history h where h.user_id is not null
    union
    select i.user_id from economy.ios_address_history i where i.user_id is not null
  ) t
  on conflict (user_id) do nothing;
  get diagnostics v_n = row_count;
  insert into public.economy_settings (key, value) values ('welcome_gift_seed_0148', to_jsonb(now()::text));
  return v_n;
end $$;
revoke all on function economy.welcome_gift_seed_0148() from public;
do $$ begin perform economy.welcome_gift_seed_0148(); end $$;

-- iOS 앱이 접속할 때(로그인 · 접속 코드를 지난 뒤) 부른다. 이 계정이 선물을 받은 적 없으면 상급 뽑기(GIFT) 10회를 주고 준 수를,
-- 이미 받았거나 iOS 가 아니거나 꺼져 있으면(ios_access_gift_draws 0) 0 을 돌려준다. 여러 번 불러도 한 번만.
create or replace function public.ios_access_gift() returns int
language plpgsql security definer set search_path = public, economy as $$
declare
  v_user uuid := auth.uid();
  v_n int := greatest(coalesce(economy.setting_num('ios_access_gift_draws'), 0)::int, 0);
begin
  if v_user is null then
    raise exception '로그인이 필요합니다' using errcode = '28000';
  end if;
  if v_n = 0 or economy.request_platform() <> 'ios' then
    return 0;
  end if;
  perform pg_advisory_xact_lock(hashtext('ledger:' || v_user::text));
  insert into economy.welcome_gift_given (user_id, source) values (v_user, 'IOS_ACCESS')
  on conflict (user_id) do nothing;
  if not found then
    return 0;
  end if;
  insert into public.draw_grants as d (user_id, kind, granted) values (v_user, 'GIFT', v_n)
  on conflict (user_id, kind) do update set granted = d.granted + excluded.granted;
  return v_n;
end $$;
revoke all on function public.ios_access_gift() from public, anon;
grant execute on function public.ios_access_gift() to authenticated;

-- 0145 그대로 + 첫 연결 선물은 선물을 받은 적 없는 계정만(0148).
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

  -- 첫 연결 선물 — 선물 상급 뽑기(GIFT)에 더한다(스토어 판도 보고 쓴다, 0137). 한 번만인 것은 v_first 가 지키고,
  -- iOS 접속 선물을 이미 받은 계정은 받지 않는다(0148 — 계정마다 선물 10회는 한 번). 돌려주는 값(첫 지갑인지)은 그대로
  if v_first then
    insert into economy.welcome_gift_given (user_id, source) values (p_user, 'WALLET_LINK')
    on conflict (user_id) do nothing;
    if found then
      insert into public.draw_grants as d (user_id, kind, granted)
      values (p_user, 'GIFT', 10)
      on conflict (user_id, kind) do update set granted = d.granted + excluded.granted;
    end if;
  end if;

  perform economy.security_notice(p_user, 'WALLET_LINKED',
    jsonb_build_object('address', left(v_addr, 6) || '…' || right(v_addr, 4)));
  return v_first;
end $$;

-- 0145 그대로 + gift_on_link 는 선물을 받은 계정이면 0(0148 — Android 가 받지 못할 연결 선물을 말하지 않게).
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
           or exists (select 1 from economy.ios_address_history h where h.user_id = v_user)
           or exists (select 1 from economy.welcome_gift_given w where w.user_id = v_user) then 0 else 10 end,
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
