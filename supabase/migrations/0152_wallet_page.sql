-- 별도 웹 지갑의 계정 확인. 앱의 세션을 브라우저에 전달하거나 저장하지 않는다.
-- 번호만으로는 로그인할 수 없고 웹에서 별도로 로그인한 같은 사용자만 한 번 확인할 수 있다.
create table if not exists economy.wallet_page_tickets (
  app_session uuid primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  ticket uuid not null unique,
  expires_at timestamptz not null
);
alter table economy.wallet_page_tickets enable row level security;
revoke all on table economy.wallet_page_tickets from public, anon, authenticated;
create index if not exists wallet_page_expiry on economy.wallet_page_tickets(expires_at);

create or replace function public.wallet_page_begin() returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  u uuid := auth.uid();
  s uuid := (auth.jwt()->>'session_id')::uuid;
  t uuid := gen_random_uuid();
begin
  if u is null or s is null or not exists (
    select 1 from auth.sessions where id = s and user_id = u
  ) then
    raise exception '로그인이 필요합니다' using errcode = '28000';
  end if;
  delete from economy.wallet_page_tickets where expires_at <= now();
  insert into economy.wallet_page_tickets(app_session, user_id, ticket, expires_at)
    values(s, u, t, now() + interval '5 minutes')
    on conflict (app_session) do update set ticket = excluded.ticket, expires_at = excluded.expires_at;
  return t;
end $$;

create or replace function public.wallet_page_finish(p_ticket uuid) returns boolean
language plpgsql security definer set search_path = '' as $$
begin
  delete from economy.wallet_page_tickets t
    where t.ticket = p_ticket and t.user_id = auth.uid() and t.expires_at > now()
      and exists (select 1 from auth.sessions s where s.id = t.app_session and s.user_id = t.user_id);
  return found;
end $$;

revoke all on function public.wallet_page_begin(), public.wallet_page_finish(uuid) from public, anon, authenticated;
grant execute on function public.wallet_page_begin(), public.wallet_page_finish(uuid) to authenticated;
