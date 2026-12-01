-- 0134 — 베타 초대 코드: 일주일에 하나 · 7일 지나면 끝 · 새 코드를 만들면 앞 코드도 끝 (2026-12-01)
--
-- 사용자 "일주일에 하나만 · 1주마다 이전 코드는 비활성화(쌓아 둘 수 없음)".
--   · 한도 — 지금부터 거슬러 168시간 안에 1개(0113 의 굴러가는 7일 그대로, 값만 3 → 1). 하루 한도(1)는 그대로 둔다.
--   · 기한 — 만든 뒤 7일(access_user_code_days 14 → 7). 그래서 새 코드를 만들 수 있을 때 앞 코드는 이미 끝나 있다.
--   · 새 코드를 만들면 그 사람의 아직 안 쓴 앞 코드를 바로 끝낸다(설정을 다시 올려도 쌓이지 않게 — 규칙 `access_code_rule` 'WEEKLY_ONE').
--   · 이번에 한 번: 지금 살아 있는 사용자 코드는 사람마다 가장 최근 것만 남기고, 남긴 것도 만든 뒤 7일까지만.
-- 되돌리기: access_code_rule 'OLD' + 두 설정을 예전 값(3 · 14)으로.
-- 운영자 코드(ADMIN)는 건드리지 않는다. 이미 들어온 사람의 권한도 그대로다(코드는 들어올 때만 쓴다).

insert into public.economy_settings (key, value) values
  ('access_code_rule', '"WEEKLY_ONE"'::jsonb)
on conflict (key) do nothing;

-- 한 번만(표시 access_weekly_one_0134) · 운영자가 이미 다른 값으로 바꿨으면 그 값을 따른다(0113 과 같은 방식)
create or replace function economy.access_weekly_one_0134() returns boolean
language plpgsql security definer set search_path = public, economy as $$
declare v_changed boolean := false;
begin
  if exists (select 1 from public.economy_settings where key = 'access_weekly_one_0134') then
    return false;
  end if;
  update public.economy_settings set value = '1'::jsonb, updated_at = now()
   where key = 'access_user_weekly_codes' and economy.setting_num('access_user_weekly_codes') = 3;
  v_changed := found;
  update public.economy_settings set value = '7'::jsonb, updated_at = now()
   where key = 'access_user_code_days' and economy.setting_num('access_user_code_days') = 14;
  v_changed := v_changed or found;
  -- 살아 있는 사용자 코드 — 사람마다 가장 최근 것만, 그것도 만든 뒤 7일까지
  update economy.access_codes c set revoked_at = now(), revoked_reason = 'weekly_one_0134'
   where c.kind = 'USER' and c.revoked_at is null and c.used_count < c.max_uses
     and (c.expires_at is null or c.expires_at > now())
     and exists (select 1 from economy.access_codes n
                  where n.kind = 'USER' and n.created_by = c.created_by and n.created_at > c.created_at);
  update economy.access_codes c set expires_at = least(coalesce(c.expires_at, c.created_at + interval '7 days'), c.created_at + interval '7 days')
   where c.kind = 'USER' and c.revoked_at is null;
  insert into public.economy_settings (key, value) values ('access_weekly_one_0134', 'true'::jsonb)
  on conflict (key) do nothing;
  return v_changed;
end $$;
revoke all on function economy.access_weekly_one_0134() from public;

do $$ begin perform economy.access_weekly_one_0134(); end $$;

-- 만들기 — 0113 본문 + 새 코드를 넣기 전에 앞의 안 쓴 코드를 끝낸다
create or replace function economy.access_code_issue_core(p_user uuid) returns jsonb
language plpgsql security definer set search_path = public, economy as $$
declare
  q jsonb;
  v_code text;
  v_exp timestamptz := now() + make_interval(days => greatest(coalesce(economy.setting_num('access_user_code_days'), 14)::int, 1));
begin
  if not economy.access_can_issue(p_user) then
    return jsonb_build_object('error', 'not_allowed');
  end if;
  q := economy.access_issue_quota(p_user);
  if (q ->> 'left')::int <= 0 then
    return q || jsonb_build_object('error', case when q ->> 'limited_by' = 'WEEK' then 'weekly_limit' else 'daily_limit' end);
  end if;
  if coalesce(economy.setting('access_code_rule') #>> '{}', 'WEEKLY_ONE') = 'WEEKLY_ONE' then
    update economy.access_codes set revoked_at = now(), revoked_reason = 'next_code'
     where kind = 'USER' and created_by = p_user and revoked_at is null and used_count < max_uses
       and (expires_at is null or expires_at > now());   -- 기한이 지난 코드는 "기한 지남" 그대로 둔다
  end if;
  v_code := economy.access_new_code();
  insert into economy.access_codes (code, kind, created_by, max_uses, expires_at)
  values (v_code, 'USER', p_user, 1, v_exp);
  return economy.access_issue_quota(p_user) || jsonb_build_object('code', economy.access_pretty(v_code), 'expires_at', v_exp);
end $$;
revoke all on function economy.access_code_issue_core(uuid) from public;
