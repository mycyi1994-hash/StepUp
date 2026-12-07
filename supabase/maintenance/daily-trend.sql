-- 날짜별 가입 · 코드 입력 · 접속 (한국 날짜) — Supabase 대시보드 › SQL Editor 에 붙여 넣고 Run. 읽기만 한다.
--
-- 숫자는 저장소에 남기지 않는다(공개 저장소 — CLAUDE.md "공개 저장소"). 결과는 SQL 창에서만 본다.
-- 위의 days 값(기본 60일)을 바꾸면 기간이 바뀐다.
--
-- 칸:
--   새_계정 · 누적_계정       auth.users — 구글로 처음 로그인한 날(앱을 깔고 로그인까지 한 사람)
--   코드_입력 · 누적_코드      economy.access_grants source 'CODE' — 베타 초대 코드를 넣고 들어온 날(거둔 권한은 뺀다)
--   접속자                   그날 앱을 열었거나(출석 CHECK_IN) 러닝을 올린 사람(무효 러닝 빼고) — 매일 숫자(0124)와 같은 셈
--   걸음_올린_사람            그날 하루 걸음을 올린 사람(public.daily_steps — 앱을 켜지 않아도 걸음 일꾼이 한 시간마다 올린다,
--                            앱이 깔려 있고 로그인돼 있는 사람에 가깝다)
--
-- 빼는 계정: 설정 stats_exclude_emails(쉼표) · 시험 계정(economy.test_accounts) · @sim.test · @example.com
-- 설치 수는 서버가 모른다 — Google Play Console › 통계(설치한 기기 · 사용자 획득). 테스트 APK 설치는 어디에도 세지 않는다.
-- 주의: 출석(CHECK_IN)은 체인 기록이 켜져 있을 때만 남는다(chain_activity_enabled) — 꺼져 있으면 접속자는 러닝한 사람만.

with
  p as (select 60 as days),
  r as (
    select d::date as day
      from p, generate_series(economy.game_day(now()) - (p.days - 1), economy.game_day(now()), interval '1 day') d
  ),
  ex as (
    select u.id from auth.users u
     where lower(u.email) = any (string_to_array(lower(replace(coalesce(economy.setting('stats_exclude_emails') #>> '{}', ''), ' ', '')), ','))
        or u.email ilike '%@sim.test' or u.email ilike '%@example.com'
    union
    select t.user_id from economy.test_accounts t
  ),
  signups as (
    select economy.game_day(u.created_at) as day, count(*) as n
      from auth.users u where u.id not in (select id from ex) group by 1
  ),
  codes as (
    select economy.game_day(g.granted_at) as day, count(*) as n
      from economy.access_grants g
     where g.source = 'CODE' and g.revoked_at is null and g.user_id not in (select id from ex) group by 1
  ),
  act as (
    select j.user_id, substring(j.ref from '(\d{4}-\d{2}-\d{2})$')::date as day
      from public.chain_jobs j, p
     where j.kind = 'CHECK_IN' and j.user_id is not null and j.ref ~ '\d{4}-\d{2}-\d{2}$'
       and j.created_at >= now() - make_interval(days => p.days + 2)
    union
    select s.user_id, economy.game_day(s.started_at)
      from public.walk_sessions s, p
     where s.verdict <> 'VOID' and s.started_at >= now() - make_interval(days => p.days + 1)
  ),
  active as (
    select day, count(distinct user_id) as n from act where user_id not in (select id from ex) group by 1
  ),
  steps as (
    select (date '1970-01-01' + d.epoch_day::int) as day, count(distinct d.user_id) as n
      from public.daily_steps d, p
     where d.epoch_day >= (economy.game_day(now()) - date '1970-01-01') - p.days and d.steps > 0
       and d.user_id not in (select id from ex)
     group by 1
  )
select
  r.day                                                                         as 날짜,
  coalesce(s.n, 0)                                                              as 새_계정,
  (select count(*) from auth.users u where economy.game_day(u.created_at) <= r.day and u.id not in (select id from ex)) as 누적_계정,
  coalesce(c.n, 0)                                                              as 코드_입력,
  (select count(*) from economy.access_grants g
    where g.source = 'CODE' and g.revoked_at is null and economy.game_day(g.granted_at) <= r.day
      and g.user_id not in (select id from ex))                                 as 누적_코드,
  coalesce(a.n, 0)                                                              as 접속자,
  coalesce(st.n, 0)                                                             as 걸음_올린_사람
from r
left join signups s on s.day = r.day
left join codes c on c.day = r.day
left join active a on a.day = r.day
left join steps st on st.day = r.day
order by r.day desc;
