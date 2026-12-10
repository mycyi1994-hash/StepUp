-- 0138 — Apple 로 로그인도 들인다 (2026-12-02, iOS 앱)
--
-- App Store 는 구글 로그인을 주는 앱에 Apple 로 로그인도 함께 달라고 한다(가이드라인 4.8). 0126 의 문지기 · 가입 훅 · 이름 트리거(0127)는
-- 구글 계정만 들였다 — 이제 구글 · Apple 둘(economy.login_providers). 이메일 · 익명 · 전화는 예전처럼 시험 계정 · 워커 계정만.
-- 끄기(구글만 — 예전 그대로): update public.economy_settings set value = '"OFF"' where key = 'apple_login';
-- public.access_gate · public.hook_before_user_created · public.handle_new_user 는 0138 이 마지막 정의다 — 다시 고칠 때 0138 을 복사한다.
-- Supabase 대시보드 › Authentication › Providers › Apple 을 켜야 Apple 로그인이 실제로 된다(사용자 몫 — docs/운영-배포후-할일.md).

insert into public.economy_settings (key, value) values ('apple_login', '"ON"') on conflict (key) do nothing;

-- 앱 계정으로 들이는 로그인 — 구글은 늘, Apple 은 스위치가 ON 일 때
create or replace function economy.login_providers() returns text[]
language sql stable security definer set search_path = public, economy as $$
  select case when coalesce(economy.setting('apple_login') #>> '{}', 'ON') = 'ON'
              then array['google', 'apple'] else array['google'] end
$$;
revoke all on function economy.login_providers() from public, anon, authenticated;

-- 0126 의 가입 훅 — 구글 · Apple 가입은 그대로
create or replace function public.hook_before_user_created(event jsonb) returns jsonb
language plpgsql stable security definer set search_path = public, economy as $$
declare
  v_user jsonb := coalesce(event -> 'user', '{}'::jsonb);
  v_provider text := coalesce(v_user -> 'app_metadata' ->> 'provider', '');
  v_email text := lower(btrim(coalesce(v_user ->> 'email', '')));
  v_allow text := lower(replace(coalesce(economy.setting('signup_email_allowlist') #>> '{}', ''), ' ', ''));
begin
  if v_provider = any (economy.login_providers()) then
    return '{}'::jsonb;
  end if;
  if v_email <> '' and v_email = any (string_to_array(v_allow, ',')) then
    return '{}'::jsonb;
  end if;
  return jsonb_build_object('error', jsonb_build_object('http_code', 403, 'message', 'Google 또는 Apple 로그인으로만 가입할 수 있어요'));
end $$;
revoke all on function public.hook_before_user_created(jsonb) from public, anon, authenticated;
do $$ begin
  if exists (select 1 from pg_roles where rolname = 'supabase_auth_admin') then
    execute 'grant execute on function public.hook_before_user_created(jsonb) to supabase_auth_admin';
  end if;
end $$;

-- 0126 의 문지기 — 구글 · Apple 계정은 그대로 지나간다(나머지 줄은 0126 그대로)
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
    v_min := coalesce(economy.setting_num('app_min_version_code'), 0)::int;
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

-- 0127 의 새 계정 이름 — 구글 · Apple 이 준 이름만(16자 · 제어 문자 없이). Apple 은 처음 로그인 때만 이름을 주고, 앱이 메타데이터로
-- 넘기지 않으면 비어 있다 — 그때는 '러너'(내 정보에서 바꾼다). 그 밖(이메일 가입 등)은 사용자가 적어 보낸 값이라 쓰지 않는다
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_name text;
begin
  if coalesce(new.raw_app_meta_data ->> 'provider', '') = any (economy.login_providers()) then
    v_name := left(btrim(regexp_replace(coalesce(new.raw_user_meta_data ->> 'full_name', new.raw_user_meta_data ->> 'name', ''), '[[:cntrl:]]', '', 'g')), 16);
  end if;
  insert into public.profiles (id, display_name)
  values (new.id, coalesce(nullif(v_name, ''), '러너'))
  on conflict (id) do nothing;
  return new;
end;
$$;
