-- 프로필 연결은 별도 주소 · 보상 없음(0148) · 대신 iOS 접속 선물 한 번(0148). 0145 와 0148 사이에 받은 iOS 선물은 남아 쓰이고 결과는 계정 귀속(0145).
-- 테스트용 DB 안에서만 실행. 설정을 켜도 귀속이 유지되어야 한다.
begin;
set local client_min_messages = notice;
insert into auth.users(id) values ('10000000-1111-4000-8000-000000000145'), ('20000000-1111-4000-8000-000000000145');
update public.economy_settings set value = 'true' where key in ('shoe_chain_enabled','chain_jobs_enabled');
update public.economy_settings set value = '10' where key = 'premium_run_daily_cap';
select set_config('request.jwt.claim.sub','10000000-1111-4000-8000-000000000145',true);
select set_config('request.headers','{"x-stepup-platform":"ios"}',true);
set local role authenticated;
select public.economy_bootstrap();
do $$
declare m text; n text;
begin
  assert (select not wallet_linked and gift_on_link = 0 from public.ios_draw_status());
  m := public.ios_wallet_challenge();
  n := substring(m from '확인 번호: ([0-9a-f]{32})');
  assert m = E'STEPUP iOS · 계정 주소 확인\n계정: ' || auth.uid() || E'\n확인 번호: ' || n || E'\n';
  perform set_config('test.ios_nonce',n,true);
  begin
    perform public.attester_ios_profile_link(auth.uid(),'0x'||repeat('1',40),n);
    raise exception 'attester required';
  exception when insufficient_privilege then null; end;
end $$;
reset role;
select set_config('request.jwt.claims','{"role":"stepup_attester"}',true);
set local role stepup_attester;
do $$
declare u uuid := '10000000-1111-4000-8000-000000000145'; n text := current_setting('test.ios_nonce');
begin
  begin
    perform public.attester_wallet_link(u,'0x'||repeat('1',40),n);
    raise exception 'profile nonce used for web';
  exception when invalid_parameter_value then null; end;
  assert public.attester_ios_profile_link(u,'0x'||repeat('1',40),n) is true;
  begin
    perform public.attester_ios_profile_link(u,'0x'||repeat('1',40),n);
    raise exception 'request repeated';
  exception when invalid_parameter_value then null; end;
  raise notice '  OK   0145 전용 문장·역할·일회용 번호';
end $$;
reset role;
select set_config('request.jwt.claims','{}',true);
do $$ begin
  assert not exists (select 1 from public.wallet_links where user_id = auth.uid());
  assert not exists (select 1 from public.wallet_history where user_id = auth.uid());
  assert not exists (select 1 from public.draw_grants where user_id = auth.uid() and kind = 'GIFT');
  assert (select gift_left = 0 from economy.ios_profile_links where user_id = auth.uid());
  raise notice '  OK   0148 iOS 첫 연결에 상급 뽑기 · 선물 없음';
  -- 0145 와 0148 사이에 연결해 선물이 남은 계정 — 그 수는 그대로 쓰이고 신발은 계정 귀속
  update economy.ios_profile_links set gift_left = 10 where user_id = auth.uid();
  perform economy.ledger_apply(auth.uid(),'CHAIN_DEPOSIT',3,'private detail','ios-test');
  perform economy.ledger_apply('20000000-1111-4000-8000-000000000145','CHAIN_DEPOSIT',4,'other','ios-test-other');
end $$;
set local role authenticated;
do $$ declare i int; shoe bigint; row_data jsonb;
begin
  assert (select to_jsonb(w) = jsonb_build_object('address','0x'||repeat('1',40)) from public.ios_wallet_address() w);
  assert (select wallet_linked and gift_on_link = 0 and reward_left = 10 and link_gift_left = 10
            and not to_jsonb(s) ? 'chain_paused' from public.ios_draw_status() s);
  assert (select not wallet_linked and reward_left = 0 and gift_on_link = 0 from public.draw_status_v2());
  assert (select count(*) = 1 and bool_and(kind = 'ACCOUNT_TRANSFER' and amount = 3
            and not to_jsonb(h) ?| array['description','ref','user_id']) from public.ios_sup_history h);
  for i in 1..10 loop
    shoe := public.ios_premium_draw();
    assert (select link_gift_left = 10-i and reward_left = 10-i from public.ios_draw_status());
  end loop;
  assert (select used = 10 and granted = used from public.draw_grants where user_id = auth.uid() and kind = 'GIFT');
  assert (select reward_left = 0 from public.draw_status_v2());
  perform set_config('test.ios_shoe',shoe::text,true);
  select s into row_data from public.ios_my_sneakers() s where (s->>'id')::bigint = shoe;
  assert row_data ?& array['place','serial_number','level','equipped','repair_cost_per_unit'];
  assert not row_data ?| array['token_id','can_withdraw','chain_state','mint_number','genesis_no'];
  begin
    perform public.ios_premium_draw();
    raise exception 'eleventh draw';
  exception when check_violation then null; end;
  raise notice '  OK   0145 계정별 최소 응답·10회 소진·11회 거절';
end $$;
reset role;
select set_config('request.headers','{}',true);
do $$
declare shoe bigint := current_setting('test.ios_shoe')::bigint;
begin
  assert (select count(*) = 10 from public.market_sneakers s join economy.ios_bound_shoes b on b.sneaker_id = s.id
           where owner_id = auth.uid() and not withdrawable and s.token_id is null);
  perform economy.vault_mint_enqueue(shoe);
  assert not exists (select 1 from public.chain_jobs where user_id = auth.uid());
  begin
    update public.market_sneakers set status = 'LISTED' where id = shoe;
    raise exception 'listed';
  exception when check_violation then null; end;
  begin
    update public.market_sneakers set owner_id = '20000000-1111-4000-8000-000000000145' where id = shoe;
    raise exception 'transferred';
  exception when check_violation then null; end;
  begin
    update public.market_sneakers set withdrawable = true where id = shoe;
    raise exception 'withdrawable';
  exception when check_violation then null; end;
  begin
    update public.market_sneakers set chain_state = 'WITHDRAWING' where id = shoe;
    raise exception 'withdrawal';
  exception when check_violation then null; end;
  begin
    insert into public.chain_ops(user_id,kind,wallet,sneaker_id,deadline)
      values(auth.uid(),'BONUS_MINT','0x'||repeat('1',40),shoe,now()+interval '1 hour');
    raise exception 'mint';
  exception when check_violation then null; end;
  raise notice '  OK   0145 다른 플랫폼에서도 판매 등록·양도·출금·작업 등록 차단';
end $$;

-- 웹에서 별도로 서명하면 웹 주소는 바뀌지만 보상은 추가되지 않는다.
select public.wallet_link_challenge();
select set_config('request.jwt.claims','{"role":"stepup_attester"}',true);
do $$ begin
  assert public.attester_wallet_link(auth.uid(),'0x'||repeat('2',40),
          (select nonce from public.wallet_link_nonces where user_id = auth.uid())) is false;
  assert (select public.ios_wallet_address()->>'address' = '0x'||repeat('1',40));
  assert (select address = '0x'||repeat('2',40) from public.wallet_links where user_id = auth.uid());
end $$;
select set_config('request.jwt.claims','{}',true);
select set_config('request.headers','{"x-stepup-platform":"ios"}',true);
update public.wallet_links set linked_at = now()-interval '1 day' where user_id = auth.uid();
insert into public.walk_sessions(user_id,started_at,ended_at,duration_sec,steps,distance_meters,verdict,gps_credit_m)
values (auth.uid(),now()-interval '1 hour',now(),3600,3000,2200,'CLEAN',2200);
do $$ begin
  assert not exists (select 1 from public.premium_run_progress where user_id = auth.uid());
  assert (select reward_left = 0 from public.ios_draw_status());
  update public.market_sneakers set status = 'BURNED', owner_id = null, equipped = false
   where id = (select min(sneaker_id) from economy.ios_bound_shoes where sneaker_id <> current_setting('test.ios_shoe')::bigint);
  assert (select used = 10 and granted = used from public.draw_grants where user_id = auth.uid() and kind = 'GIFT');
  update public.draw_grants set granted = granted + 1 where user_id = auth.uid() and kind = 'GIFT';
  perform public.ios_premium_draw();
  assert (select reward_left = 0 from public.ios_draw_status());
  assert not exists (select 1 from public.chain_jobs where user_id = auth.uid() and kind = 'VAULT_MINT');
  assert (select used = 11 and granted = used from public.draw_grants where user_id = auth.uid() and kind = 'GIFT');
  raise notice '  OK   0145 웹 재연결·거리 보상 없음·강화 재료 소모 후 업적 보존·일반 선물 사용';
end $$;

-- 이전 웹 이용자가 iOS에 처음 연결하는 경우
select set_config('request.jwt.claim.sub','20000000-1111-4000-8000-000000000145',true);
select public.wallet_link_challenge();
select set_config('request.jwt.claims','{"role":"stepup_attester"}',true);
do $$ declare n text;
begin
  select nonce into n from public.wallet_link_nonces where user_id = auth.uid();
  begin
    perform public.attester_wallet_link(auth.uid(),'0x'||repeat('1',40),n);
    raise exception 'duplicate address';
  exception when unique_violation then null; end;
  assert public.attester_wallet_link(auth.uid(),'0x'||repeat('3',40),n) is true;
  assert (select gift_on_link = 0 and not wallet_linked from public.ios_draw_status());
  perform public.ios_wallet_challenge();
  update economy.ios_link_nonces set created_at = now()-interval '11 minutes' where user_id = auth.uid();
  begin
    perform public.attester_ios_profile_link(auth.uid(),'0x'||repeat('4',40),
        (select nonce from economy.ios_link_nonces where user_id = auth.uid()));
    raise exception 'expired';
  exception when invalid_parameter_value then null; end;
  perform public.ios_wallet_challenge();
  assert public.attester_ios_profile_link(auth.uid(),'0x'||repeat('4',40),
           (select nonce from economy.ios_link_nonces where user_id = auth.uid())) is false;
  assert (select address = '0x'||repeat('3',40) from public.wallet_links where user_id = auth.uid());
  assert (select link_gift_left = 0 and wallet_linked and reward_left = 10 from public.ios_draw_status());
  raise notice '  OK   0145 주소 중복·만료·기존 웹 연결과 지급 내역 보존';
end $$;
-- 계정 삭제 시 기존 스키마가 신발을 계정과 분리한다. 귀속된 신발도 삭제를 막으면 안 된다.
select set_config('request.jwt.claims','{}',true);
select set_config('request.jwt.claim.sub','10000000-1111-4000-8000-000000000145',true);
delete from auth.users where id = auth.uid();
do $$ declare shoe bigint := current_setting('test.ios_shoe')::bigint;
begin
  assert not exists (select 1 from economy.ios_profile_links where user_id = auth.uid());
  assert (select user_id is null from economy.ios_address_history where address = '0x'||repeat('1',40));
  assert (select owner_id is null from public.market_sneakers where id = shoe);
  begin
    update public.market_sneakers set owner_id = '20000000-1111-4000-8000-000000000145' where id = shoe;
    raise exception 'reassigned';
  exception when check_violation then null; end;
  raise notice '  OK   0145 계정 삭제·주소 분리·신발 재배정 거절';
end $$;

-- 0148 iOS 접속 선물 — 계정마다 한 번, 웹 · Android 지갑 첫 연결 선물과 합쳐 한 번
reset role;
select set_config('request.jwt.claims','{}',true);
insert into auth.users(id) values ('30000000-1111-4000-8000-000000000148'), ('40000000-1111-4000-8000-000000000148'),
                                  ('50000000-1111-4000-8000-000000000148'), ('60000000-1111-4000-8000-000000000148');
-- iOS 로 먼저 접속한 계정: 10회 한 번, 나중에 Android 에서 처음 연결해도 연결 선물은 없다(첫 지갑 표시는 그대로)
select set_config('request.jwt.claim.sub','30000000-1111-4000-8000-000000000148',true);
select set_config('request.headers','{"x-stepup-platform":"ios"}',true);
set local role authenticated;
do $$ begin
  assert (select gift_on_link = 10 from public.draw_status());
  assert public.ios_access_gift() = 10;
  assert public.ios_access_gift() = 0;
  assert (select reward_left = 10 and gift_on_link = 0 and link_gift_left = 0 from public.ios_draw_status());
  assert (select gift_on_link = 0 from public.draw_status());
end $$;
reset role;
select set_config('request.headers','{}',true);
select public.wallet_link_challenge();
select set_config('request.jwt.claims','{"role":"stepup_attester"}',true);
do $$ begin
  assert public.attester_wallet_link(auth.uid(),'0x'||repeat('5',40),
          (select nonce from public.wallet_link_nonces where user_id = auth.uid())) is true;
  assert (select granted = 10 from public.draw_grants where user_id = auth.uid() and kind = 'GIFT');
  assert (select source = 'IOS_ACCESS' from economy.welcome_gift_given where user_id = auth.uid());
end $$;
-- Android 에서 먼저 연결 선물을 받은 계정: iOS 접속 선물 없음
select set_config('request.jwt.claims','{}',true);
select set_config('request.jwt.claim.sub','40000000-1111-4000-8000-000000000148',true);
select public.wallet_link_challenge();
select set_config('request.jwt.claims','{"role":"stepup_attester"}',true);
do $$ begin
  assert public.attester_wallet_link(auth.uid(),'0x'||repeat('6',40),
          (select nonce from public.wallet_link_nonces where user_id = auth.uid())) is true;
  assert (select granted = 10 from public.draw_grants where user_id = auth.uid() and kind = 'GIFT');
end $$;
select set_config('request.jwt.claims','{}',true);
select set_config('request.headers','{"x-stepup-platform":"ios"}',true);
set local role authenticated;
do $$ begin
  assert public.ios_access_gift() = 0;
  assert (select reward_left = 10 from public.ios_draw_status());
end $$;
-- iOS 가 아닌 요청 · 꺼 둔 설정은 주지 않는다
select set_config('request.jwt.claim.sub','50000000-1111-4000-8000-000000000148',true);
select set_config('request.headers','{}',true);
do $$ begin
  assert public.ios_access_gift() = 0;
end $$;
reset role;
update public.economy_settings set value = '0' where key = 'ios_access_gift_draws';
select set_config('request.headers','{"x-stepup-platform":"ios"}',true);
set local role authenticated;
do $$ begin
  assert public.ios_access_gift() = 0;
end $$;
reset role;
update public.economy_settings set value = '10' where key = 'ios_access_gift_draws';
do $$ begin
  assert not exists (select 1 from economy.welcome_gift_given where user_id = '50000000-1111-4000-8000-000000000148');
  assert not exists (select 1 from public.draw_grants where user_id = '50000000-1111-4000-8000-000000000148' and kind = 'GIFT');
end $$;
-- 배포 때 한 번(표시): 그 전에 주소를 연결한 계정은 받은 것으로 친다, 다시 불러도 그 뒤 연결은 건드리지 않는다
do $$ begin
  assert economy.welcome_gift_seed_0148() is null;
  insert into public.wallet_history(address,user_id) values ('0x'||repeat('7',40),'60000000-1111-4000-8000-000000000148');
  assert economy.welcome_gift_seed_0148() is null;
  assert not exists (select 1 from economy.welcome_gift_given where user_id = '60000000-1111-4000-8000-000000000148');
  delete from public.economy_settings where key = 'welcome_gift_seed_0148';
  assert economy.welcome_gift_seed_0148() >= 1;
  assert (select source = 'LINK_BEFORE' from economy.welcome_gift_given where user_id = '60000000-1111-4000-8000-000000000148');
end $$;
select set_config('request.jwt.claim.sub','60000000-1111-4000-8000-000000000148',true);
set local role authenticated;
do $$ begin
  assert public.ios_access_gift() = 0;
  raise notice '  OK   0148 iOS 접속 선물 10회 한 번 · 지갑 연결 선물과 합쳐 계정마다 한 번 · iOS 만 · 끄기 · 배포 때 한 번 표시';
end $$;
reset role;
rollback;
