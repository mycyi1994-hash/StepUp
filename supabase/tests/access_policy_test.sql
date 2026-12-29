-- 모의 정책 조회 장애에서 읽기와 쓰기 처리를 따로 확인한다.
begin;
create or replace function economy.access_mode() returns text
language plpgsql stable security definer set search_path = '' as $$
begin raise exception 'synthetic test failure'; end $$;
set local role authenticated;
do $$
declare verb text;
begin
  foreach verb in array array['POST','PUT','PATCH','DELETE',''] loop
    perform set_config('request.method',verb,true);
    begin
      perform public.access_gate();
      raise exception 'write should be deferred';
    exception when sqlstate 'PT503' then
      assert sqlerrm = 'access_check_unavailable';
    end;
  end loop;
  foreach verb in array array['GET','HEAD','OPTIONS'] loop
    perform set_config('request.method',verb,true);
    perform public.access_gate();
  end loop;
end $$;
rollback;
