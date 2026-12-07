-- 0133 — 시험 계정은 능력치 5판(행운 · 착화감 +% · 성장 · 에픽 이상 효과)으로 (2026-12-01)
--
-- 사용자 "테스트 apk 에 반영해서 내가 하게". 테스트 APK 도 운영 서버라 전체 스위치(stat_v5_switch)는 스토어 판(1.17.1) 사용자까지 바꾼다.
-- 그래서 시험 계정(economy.test_accounts — 0125 · 0126, 테스트 APK 의 "시험 계정으로 들어가기")만 5판으로 둔다:
--   · 이미 있는 시험 계정은 이번에 한 번 5판으로(신발 포인트를 한 번 되돌림 — stat_v5_tester 와 같다)
--   · 앞으로 test_account_seed 로 더한 계정도 저절로(트리거)
-- 다른 계정은 그대로 — 켜기 · 끄기는 예전처럼 economy.stat_v5_tester('이메일', true / false).

create or replace function economy.test_account_v5()
returns trigger language plpgsql security definer set search_path = public, economy as $$
begin
  if not exists (select 1 from economy.stat_v5_users u where u.user_id = new.user_id) then
    insert into economy.stat_v5_users (user_id) values (new.user_id) on conflict do nothing;
    perform economy.v5_reset_shoes(new.user_id);
  end if;
  return new;
end $$;
revoke all on function economy.test_account_v5() from public, anon, authenticated;

-- 거래 끝에 — test_account_seed 가 계정을 목록에 넣은 뒤 신발을 만들므로, 만든 신발까지 한 번에 되돌린다
drop trigger if exists test_accounts_v5 on economy.test_accounts;
create constraint trigger test_accounts_v5 after insert on economy.test_accounts
  deferrable initially deferred
  for each row execute function economy.test_account_v5();

-- 이미 있는 시험 계정 — 한 번만(표시 test_accounts_v5_0133). 다시 올려도 운영자가 stat_v5_tester(…, false) 로 끈 계정을 다시 켜지 않는다
do $$
declare
  r record;
begin
  if exists (select 1 from public.economy_settings where key = 'test_accounts_v5_0133') then
    return;
  end if;
  for r in select t.user_id from economy.test_accounts t
            where not exists (select 1 from economy.stat_v5_users u where u.user_id = t.user_id) loop
    insert into economy.stat_v5_users (user_id) values (r.user_id) on conflict do nothing;
    perform economy.v5_reset_shoes(r.user_id);
  end loop;
  insert into public.economy_settings (key, value) values ('test_accounts_v5_0133', 'true'::jsonb)
  on conflict (key) do nothing;
end $$;
