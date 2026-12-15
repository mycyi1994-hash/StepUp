-- 0148. iOS 주소 확인에는 보상이 없다(2026-12-15 — App Store 심사 2.5.19 · 3.1.1, 사용자 "10회 보상 빼고").
-- 0145 의 iOS 첫 연결 선물(상급 뽑기 10회)을 없앤다. 주소 확인 · 중복 막기 · 계정 귀속 · 체인 작업 막기는 0145 그대로.
-- 이미 받은 iOS 선물(ios_profile_links.gift_left — 0145 와 이 판 사이에 연결한 계정)은 되돌리지 않는다(ios_premium_draw 가 먼저 쓴다).
-- 웹 · Android 의 attester_wallet_link(첫 연결 GIFT 10)는 그대로다 — iOS 연결 기록(ios_address_history)이 있는 계정은
-- 그쪽에서도 첫 연결이 아니다(0145 그대로).
-- **public.attester_ios_profile_link · public.ios_draw_status 는 0148 이 마지막 정의다** — 다시 고칠 때 0148 을 복사한다.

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
