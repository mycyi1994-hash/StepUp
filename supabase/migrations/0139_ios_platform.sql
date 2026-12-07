-- 0139 — iOS 앱을 위한 서버 몫 (2026-12-02): 푸시 플랫폼 · 플랫폼별 최소 판 · 새 앱 판단
--
-- 1) push_register(p_token, p_locale, p_platform) — iOS 앱은 'ios' 로 적는다(FCM 토큰 — push-send 는 그대로 FCM HTTP v1, apns 묶음을 더했다).
--    예전 두 인자 판은 그대로(늘 android).
-- 2) 강제 업데이트 판을 플랫폼마다: 앱이 머리글 x-stepup-platform 을 보낸다(iOS 'ios', 없으면 android).
--    iOS 는 app_min_version_code_ios(0 = 끔), 안드로이드는 예전 app_min_version_code. iOS 판 번호(CFBundleVersion)는 안드로이드 스토어 번호와 따로 센다.
-- 3) economy.request_app_version() — 새 앱 기능(0132 저절로 출발 등)을 가르는 판. iOS 앱은 처음부터 지금 서버 기능을 다 알므로 999 로 본다.
-- public.access_gate 는 0139 가 마지막 정의다(0138 본문 + 플랫폼별 판) — 다시 고칠 때 0139 를 복사한다.

insert into public.economy_settings (key, value) values ('app_min_version_code_ios', '0') on conflict (key) do nothing;

-- 이 요청을 보낸 앱의 플랫폼 — 'ios' 아니면 'android'
create or replace function economy.request_platform() returns text
language plpgsql stable set search_path = public, economy as $$
begin
  return case when lower(coalesce(nullif(current_setting('request.headers', true), '')::json ->> 'x-stepup-platform', '')) = 'ios'
              then 'ios' else 'android' end;
exception when others then
  return 'android';
end $$;
revoke all on function economy.request_platform() from public, anon, authenticated;

create or replace function economy.request_app_version() returns int
language plpgsql stable set search_path = public, economy as $$
begin
  if economy.request_platform() = 'ios' then
    return 999;   -- 0139: iOS 앱은 처음부터 새 앱 기능을 다 안다(판 번호는 강제 업데이트에만 — access_gate)
  end if;
  return coalesce(nullif(left(regexp_replace(coalesce(nullif(current_setting('request.headers', true), '')::json ->> 'x-stepup-version', ''),
                                             '[^0-9]', '', 'g'), 9), '')::bigint % 1000, 0)::int;
exception when others then
  return 0;
end $$;
revoke all on function economy.request_app_version() from public, anon, authenticated;

create or replace function public.push_register(p_token text, p_locale text, p_platform text)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_platform text := case when lower(coalesce(p_platform, '')) = 'ios' then 'ios' else 'android' end;
begin
  if auth.uid() is null then
    raise exception '로그인이 필요합니다' using errcode = '28000';
  end if;
  if coalesce(length(p_token), 0) not between 20 and 4096 then
    raise exception '알림 토큰이 올바르지 않습니다' using errcode = '22023';
  end if;
  delete from public.push_tokens
   where user_id = auth.uid()
     and token <> p_token
     and token not in (
       select t.token from public.push_tokens t
        where t.user_id = auth.uid()
        order by t.updated_at desc
        limit 9
     );
  insert into public.push_tokens (token, user_id, locale, platform, updated_at)
  values (p_token, auth.uid(), left(coalesce(nullif(p_locale, ''), 'ko'), 10), v_platform, now())
  on conflict (token) do update
    set user_id = excluded.user_id,
        locale = excluded.locale,
        platform = excluded.platform,
        updated_at = now();
end;
$$;
revoke all on function public.push_register(text, text, text) from public, anon;
grant execute on function public.push_register(text, text, text) to authenticated;

-- 0138 의 문지기 — 강제 업데이트 판만 플랫폼별로(나머지 줄은 0138 그대로)
create or replace function public.access_gate() returns void
language plpgsql stable security definer set search_path = public, economy as $$
declare
  v_block boolean := false;
  v_path text;
  v_uid uuid;
  v_min int;
  v_ver int;
  v_old boolean := false;
  v_email_blocked boolean := false;
begin
  -- 0120: 운영자가 정한 판(app_min_version_code, 스토어 번호)보다 낮은 앱은 막는다 — 앱은 요청마다 머리글 x-stepup-version 을 보낸다(없으면 0 = 예전 앱).
  -- 로그인한 앱 요청만(홈페이지 · 운영자 페이지는 anon). 계정 삭제 · 푸시 끊기는 막지 않는다. 고장 나도 앱 전체를 멈추지 않는다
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
         and not coalesce(economy.access_ok(v_uid), true) then
        v_block := true;
      end if;
    end if;
  exception when others then
    -- 문지기가 고장 나도 앱 전체를 멈추지 않는다
    v_block := false;
  end;
  if v_block then
    raise exception 'access_required' using errcode = 'PT403',
      detail = '접속 코드가 필요합니다', hint = 'access_required';
  end if;
end $$;
revoke all on function public.access_gate() from public;
