-- 로컬 스키마 검사 전용. 서비스 계정을 사용하지 않는다.
begin;
create table if not exists auth.sessions (id uuid primary key, user_id uuid not null);
insert into auth.users(id) values ('aa000000-1111-4000-8000-000000000152'), ('bb000000-1111-4000-8000-000000000152');
insert into auth.sessions(id,user_id) values ('cc000000-1111-4000-8000-000000000152','aa000000-1111-4000-8000-000000000152');
set local role authenticated;
select set_config('request.jwt.claim.sub','aa000000-1111-4000-8000-000000000152',true);
select set_config('request.jwt.claims','{"session_id":"cc000000-1111-4000-8000-000000000152"}',true);

do $$
declare
  first_ticket uuid := public.wallet_page_begin();
  current_ticket uuid := public.wallet_page_begin();
begin
  if has_function_privilege('anon', 'public.wallet_page_begin()', 'execute')
     or has_function_privilege('anon', 'public.wallet_page_finish(uuid)', 'execute') then
    raise exception 'anonymous access';
  end if;
  if public.wallet_page_finish(first_ticket) then raise exception 'superseded'; end if;
  perform set_config('request.jwt.claim.sub','bb000000-1111-4000-8000-000000000152',true);
  if public.wallet_page_finish(current_ticket) then raise exception 'account mismatch'; end if;
  perform set_config('request.jwt.claim.sub','aa000000-1111-4000-8000-000000000152',true);
  if not public.wallet_page_finish(current_ticket) then raise exception 'same account'; end if;
  if public.wallet_page_finish(current_ticket) then raise exception 'already consumed'; end if;
end $$;
reset role;
do $$
declare
  t uuid := public.wallet_page_begin();
begin
  update economy.wallet_page_tickets set expires_at = now() where ticket = t;
  if public.wallet_page_finish(t) then raise exception 'expired'; end if;
  t := public.wallet_page_begin();
  delete from auth.sessions where id = 'cc000000-1111-4000-8000-000000000152';
  if public.wallet_page_finish(t) then raise exception 'closed app session'; end if;
end $$;
rollback;
