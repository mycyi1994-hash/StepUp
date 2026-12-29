-- 접근 정책을 확정하지 못한 변경 요청은 쓰기 전에 보류한다.
-- 기존 서비스의 읽기 동작과 명시적인 접근 거부 판정은 유지한다.
create or replace function public.access_gate() returns void
language plpgsql stable security definer set search_path = public, economy as $$
declare
  v_read boolean := coalesce(current_setting('request.method', true), '') in ('GET', 'HEAD', 'OPTIONS');
  v_block boolean := false;
  v_path text;
  v_uid uuid;
  v_min int;
  v_ver int;
  v_old boolean := false;
  v_email_blocked boolean := false;
begin
  -- 0120: 운영자가 정한 판(app_min_version_code, 스토어 번호)보다 낮은 앱은 막는다 — 앱은 요청마다 머리글 x-stepup-version 을 보낸다(없으면 0 = 예전 앱).
  -- 로그인한 앱 요청만(홈페이지 · 운영자 페이지는 anon). 계정 삭제 · 푸시 끊기는 막지 않는다. 판정 오류일 때 변경 요청은 재시도한다
  begin
    -- 0139: 플랫폼마다 따로 — iOS 는 app_min_version_code_ios, 안드로이드는 예전 값
    v_min := coalesce(economy.setting_num(case when economy.request_platform() = 'ios' then 'app_min_version_code_ios'
                                               else 'app_min_version_code' end), 0)::int;
    if v_min > 0 and coalesce(auth.jwt() ->> 'role', '') = 'authenticated'
       and coalesce(current_setting('request.path', true), '') !~ '/rpc/(account_delete|push_unregister|is_admin)$' then
      v_ver := coalesce(nullif(left(regexp_replace(coalesce(current_setting('request.headers', true)::json ->> 'x-stepup-version', ''), '[^0-9]', '', 'g'), 9), '')::bigint % 1000, 0)::int;  -- 0126: 9자리까지(넘치면 예외로 문을 지나가던 것)
      v_old := v_ver < v_min;
    end if;
  exception when others then
    if not v_read then
      raise exception 'access_check_unavailable' using errcode = 'PT503';
    end if;
    v_old := false;
  end;
  if v_old then
    raise exception 'update_required' using errcode = 'PT426', detail = '새 판으로 업데이트해야 합니다', hint = 'update_required';
  end if;
  -- 0126: 이메일 · 비밀번호 계정은 시험 계정 목록(economy.test_accounts)에 있을 때만 — 시험 계정 때문에 이메일 로그인을 켜 두어도
  -- 누구나 API 로 이메일 가입해 부계정을 만들지 못하게(2026-11-24 보안 점검). 계정 삭제는 지나간다. 끄기: email_accounts_rule = 'ALL'
  begin
    -- 구글 · Apple 로그인만 그대로(0138 — economy.login_providers). 그 밖(이메일 · 익명 · 전화 …)은 시험 계정 목록 · 워커 계정(어테스터 · 코칭)일 때만
    if coalesce(auth.jwt() ->> 'role', '') = 'authenticated'
       -- 구글 · Apple 로 묶인 계정인가: providers 배열(이메일로 시작해 구글을 붙인 계정도 들어온다)이 기준, 배열이 없으면 provider 한 값
       and (case when jsonb_typeof(auth.jwt() -> 'app_metadata' -> 'providers') = 'array'
                 then not ((auth.jwt() -> 'app_metadata' -> 'providers') ?| economy.login_providers())
                 when auth.jwt() -> 'app_metadata' ? 'provider'
                 then not (coalesce(auth.jwt() -> 'app_metadata' ->> 'provider', '') = any (economy.login_providers()))
                 else false   -- app_metadata 가 아예 없는 요청(Supabase 로그인은 늘 넣는다) — 아래 줄에서 따로 본다
            end
            or coalesce((auth.jwt() ->> 'is_anonymous')::boolean, false))
       and coalesce(economy.setting('email_accounts_rule') #>> '{}', 'TEST_ONLY') = 'TEST_ONLY'
       and coalesce(current_setting('request.path', true), '') !~ '/rpc/account_delete$'
       and auth.uid()::text is distinct from (economy.setting('attester_user_id') #>> '{}')
       and auth.uid()::text is distinct from (economy.setting('coaching_worker_user_id') #>> '{}')
       and not exists (select 1 from economy.test_accounts t where t.user_id = auth.uid()) then
      v_email_blocked := true;
    end if;
  exception when others then
    if not v_read then
      raise exception 'access_check_unavailable' using errcode = 'PT503';
    end if;
    v_email_blocked := false;
  end;
  if v_email_blocked then
    raise exception 'access_required' using errcode = 'PT403', detail = '이 계정으로는 들어갈 수 없습니다', hint = 'email_not_allowed';
  end if;
  begin
    if economy.access_mode() <> 'OPEN' then
      v_uid := auth.uid();
      v_path := coalesce(current_setting('request.path', true), '');
      if v_uid is not null
         and coalesce(auth.jwt() ->> 'role', '') = 'authenticated'
         and v_path !~ '/rpc/(access_[a-z_]+|account_delete|is_admin)$'
         and not coalesce(economy.access_ok(v_uid), false) then
        v_block := true;
      end if;
    end if;
  exception when others then
    if not v_read then
      raise exception 'access_check_unavailable' using errcode = 'PT503';
    end if;
    -- 문지기가 판정 오류일 때 변경 요청은 재시도한다
    v_block := false;
  end;
  if v_block then
    raise exception 'access_required' using errcode = 'PT403',
      detail = '접속 코드가 필요합니다', hint = 'access_required';
  end if;
end $$;
revoke all on function public.access_gate() from public;

do $$ begin
  if exists (select from pg_roles where rolname = 'authenticator') then
    if not exists (
      select from pg_db_role_setting d join pg_roles r on r.oid=d.setrole
      where r.rolname='authenticator' and d.setdatabase=0
        and 'pgrst.db_pre_request=public.access_gate'=any(d.setconfig)
    ) then
      execute 'alter role authenticator set pgrst.db_pre_request to ''public.access_gate''';
    end if;
    perform pg_notify('pgrst', 'reload config');
  end if;
end $$;
