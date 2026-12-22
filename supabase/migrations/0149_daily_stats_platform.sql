-- 0149 — 매일 숫자를 iOS · 안드로이드로 나눠 받기 (2026-12-22)
--
-- 사용자 "텔레로 보고받는데 iOS 랑 안드로이드 따로" → "메시지 두 개를 따로 · 지금 문구 자체가 보기 힘듦".
--   1) 앱 판 보고(app_client_report)가 플랫폼도 적는다 — iOS 앱은 모든 요청에 머리글 x-stepup-platform: ios 를 보낸다(0139),
--      안드로이드는 보내지 않는다(economy.request_platform 이 'android'). 앱은 고치지 않는다.
--      예전에 적힌 줄은 한 번 채운다: 푸시 주소의 플랫폼 · iOS 에서만 생기는 기록(iOS 접속 선물 · iOS 주소 확인) → 없으면 android.
--   2) public.daily_stats_v2() — 같은 키(x-stats-key)로, 어제 숫자를 플랫폼마다 나눈 JSON 을 돌려준다.
--      글은 워크플로(.github/workflows/daily-stats.yml)가 tools/daily_stats_message.py 로 만든다 — 글 모양을 바꿀 때 서버를 다시 올리지 않게.
--      예전 public.daily_stats()(마크다운 한 덩어리 — Claude 대화용)는 그대로 둔다.
--   사람의 플랫폼 = 마지막으로 판을 알린 앱. 알린 적 없으면 푸시 주소 → iOS 기록 → android 순.

alter table public.app_clients add column if not exists platform text
  check (platform is null or platform in ('android', 'ios'));

create or replace function public.app_client_report(p_version_code int, p_version_name text default '') returns void
language plpgsql security definer set search_path = public, economy as $$
declare
  v_user uuid := auth.uid();
  v_platform text := economy.request_platform();
begin
  if v_user is null or p_version_code is null or p_version_code < 1 then
    return;
  end if;
  insert into public.app_clients as c (user_id, version_code, version_name, platform)
  values (v_user, p_version_code, left(coalesce(p_version_name, ''), 40), v_platform)
  on conflict (user_id) do update
    set version_code = excluded.version_code, version_name = excluded.version_name, platform = excluded.platform, seen_at = now();
end $$;
revoke all on function public.app_client_report(int, text) from public, anon;
grant execute on function public.app_client_report(int, text) to authenticated;

-- 이 사람의 플랫폼 — 판을 알린 앱이 먼저, 없으면 푸시 주소 · iOS 에서만 생기는 기록, 그것도 없으면 android
create or replace function economy.user_platform(p_user uuid) returns text
language sql stable security definer set search_path = public, economy as $$
  select coalesce(
    (select c.platform from public.app_clients c where c.user_id = p_user),
    (select t.platform from public.push_tokens t where t.user_id = p_user order by t.updated_at desc limit 1),
    case when exists (select 1 from economy.welcome_gift_given g where g.user_id = p_user and g.source = 'IOS_ACCESS')
           or exists (select 1 from economy.ios_profile_links l where l.user_id = p_user)
         then 'ios' end,
    'android')
$$;
revoke all on function economy.user_platform(uuid) from public, anon, authenticated;

-- 예전 줄 채우기 — 이 마이그레이션 전에 판을 알린 사람(다시 올려도 빈 칸만)
update public.app_clients c
   set platform = coalesce(
     (select t.platform from public.push_tokens t where t.user_id = c.user_id order by t.updated_at desc limit 1),
     case when exists (select 1 from economy.welcome_gift_given g where g.user_id = c.user_id and g.source = 'IOS_ACCESS')
            or exists (select 1 from economy.ios_profile_links l where l.user_id = c.user_id)
          then 'ios' end,
     'android')
 where c.platform is null;

-- 어제(한국 날짜) 숫자를 플랫폼마다 — 숫자만, 개인 정보 없음. 셈은 0124 daily_stats_report 와 같다
create or replace function economy.daily_stats_data(p_exclude text default null) returns jsonb
language plpgsql security definer set search_path = public, economy as $$
declare
  v_d date := economy.game_day(now()) - 1;
  v_d0 timestamptz := economy.game_day_start(v_d);
  v_d1 timestamptz := economy.game_day_start(v_d + 1);
  v_m0 timestamptz := economy.game_day_start(v_d - 29);
  v_out jsonb := '{}'::jsonb;
  v_p text;
  v_row jsonb;
begin
  create temp table if not exists pg_temp.ds_pf (user_id uuid primary key, platform text, created_at timestamptz) on commit drop;
  create temp table if not exists pg_temp.ds_a (user_id uuid, day date, platform text) on commit drop;
  truncate pg_temp.ds_pf, pg_temp.ds_a;

  insert into pg_temp.ds_pf
  select u.id, economy.user_platform(u.id), u.created_at
    from auth.users u
   where not (lower(coalesce(u.email, '')) = any (string_to_array(lower(replace(coalesce(p_exclude, economy.setting('stats_exclude_emails') #>> '{}', ''), ' ', '')), ',')))
     and coalesce(u.email, '') not ilike '%@sim.test' and coalesce(u.email, '') not ilike '%@example.com';

  -- 사람 · 날 — 앱을 열었거나(출석) 러닝을 올렸다
  insert into pg_temp.ds_a
  select distinct x.user_id, x.day, pf.platform
    from (
      select j.user_id, substring(j.ref from '(\d{4}-\d{2}-\d{2})$')::date as day
        from public.chain_jobs j
       where j.kind = 'CHECK_IN' and j.user_id is not null and j.created_at >= v_m0 - interval '2 days'
             and j.ref ~ '\d{4}-\d{2}-\d{2}$'
      union
      select s.user_id, economy.game_day(s.started_at)
        from public.walk_sessions s
       where s.started_at >= v_m0 and s.verdict <> 'VOID'
    ) x
    join pg_temp.ds_pf pf on pf.user_id = x.user_id;

  foreach v_p in array array['android', 'ios'] loop
    select jsonb_build_object(
      'dau',          (select count(distinct user_id) from pg_temp.ds_a where platform = v_p and day = v_d),
      'dau_prev',     (select count(distinct user_id) from pg_temp.ds_a where platform = v_p and day = v_d - 1),
      'dau_week_ago', (select count(distinct user_id) from pg_temp.ds_a where platform = v_p and day = v_d - 7),
      'wau',          (select count(distinct user_id) from pg_temp.ds_a where platform = v_p and day between v_d - 6 and v_d),
      'wau_prev',     (select count(distinct user_id) from pg_temp.ds_a where platform = v_p and day between v_d - 13 and v_d - 7),
      'mau',          (select count(distinct user_id) from pg_temp.ds_a where platform = v_p and day between v_d - 29 and v_d),
      'signups',      (select count(*) from pg_temp.ds_pf where platform = v_p and created_at >= v_d0 and created_at < v_d1),
      'code_in',      (select count(*) from economy.access_grants g join pg_temp.ds_pf pf on pf.user_id = g.user_id
                        where pf.platform = v_p and g.source = 'CODE' and g.granted_at >= v_d0 and g.granted_at < v_d1),
      'users_total',  (select count(*) from pg_temp.ds_pf where platform = v_p),
      'd1_base',      (select count(*) from pg_temp.ds_pf where platform = v_p and economy.game_day(created_at) = v_d - 1),
      'd1_back',      (select count(*) from pg_temp.ds_pf pf where pf.platform = v_p and economy.game_day(pf.created_at) = v_d - 1
                         and exists (select 1 from pg_temp.ds_a a where a.user_id = pf.user_id and a.day = v_d)),
      'd7_base',      (select count(*) from pg_temp.ds_pf where platform = v_p and economy.game_day(created_at) = v_d - 7),
      'd7_back',      (select count(*) from pg_temp.ds_pf pf where pf.platform = v_p and economy.game_day(pf.created_at) = v_d - 7
                         and exists (select 1 from pg_temp.ds_a a where a.user_id = pf.user_id and a.day = v_d)),
      'run_n',        r.run_n, 'runners', r.runners, 'km', round(r.km, 1), 'minutes', round(r.minutes),
      'run_void',     r.run_void, 'run_flagged', r.run_flagged,
      'crew_runners', (select count(*) from economy.crew_runs c join pg_temp.ds_pf pf on pf.user_id = c.user_id
                        where pf.platform = v_p and c.day = v_d),
      'sup_in',       (select round(coalesce(sum(l.amount), 0), 1) from public.sup_ledger l join pg_temp.ds_pf pf on pf.user_id = l.user_id
                        where pf.platform = v_p and l.occurred_at >= v_d0 and l.occurred_at < v_d1 and l.amount > 0),
      'sup_out',      (select round(coalesce(-sum(l.amount), 0), 1) from public.sup_ledger l join pg_temp.ds_pf pf on pf.user_id = l.user_id
                        where pf.platform = v_p and l.occurred_at >= v_d0 and l.occurred_at < v_d1 and l.amount < 0),
      'posts',        (select count(*) from public.posts po join pg_temp.ds_pf pf on pf.user_id = po.author_id
                        where pf.platform = v_p and po.created_at >= v_d0 and po.created_at < v_d1),
      'flash_posts',  (select count(*) from public.posts po join pg_temp.ds_pf pf on pf.user_id = po.author_id
                        where pf.platform = v_p and po.created_at >= v_d0 and po.created_at < v_d1 and po.category = 'FLASH'),
      -- 차트용 — 최근 30일 날마다(오래된 날부터): 들어온 사람 · 러닝 · 새로 가입
      'series',       (select jsonb_agg(jsonb_build_object(
                          'd', to_char(g.day, 'YYYY-MM-DD'),
                          'dau', (select count(distinct a.user_id) from pg_temp.ds_a a where a.platform = v_p and a.day = g.day),
                          'runs', (select count(*) from public.walk_sessions s join pg_temp.ds_pf pf on pf.user_id = s.user_id
                                    where pf.platform = v_p and s.verdict <> 'VOID'
                                      and s.started_at >= economy.game_day_start(g.day) and s.started_at < economy.game_day_start(g.day + 1)),
                          'signups', (select count(*) from pg_temp.ds_pf pf where pf.platform = v_p
                                       and pf.created_at >= economy.game_day_start(g.day) and pf.created_at < economy.game_day_start(g.day + 1)))
                        order by g.day)
                         from (select (v_d - i)::date as day from generate_series(0, 29) i) g),
      -- 앱 판(지난 30일 활성 가운데) — 스토어 번호 = versionCode % 1000, 알리지 않은 사람은 예전 판
      'versions',     (select coalesce(jsonb_agg(jsonb_build_object('v', ver, 'n', n) order by ver desc), '[]'::jsonb)
                         from (select coalesce((c.version_code % 1000)::text, 'old') as ver, count(*) as n
                                 from (select distinct user_id from pg_temp.ds_a where platform = v_p and day between v_d - 29 and v_d) m
                                 left join public.app_clients c on c.user_id = m.user_id
                                group by 1) x)
    ) into v_row
    from (
      select count(*) filter (where s.verdict <> 'VOID') as run_n,
             count(distinct s.user_id) filter (where s.verdict <> 'VOID') as runners,
             coalesce(sum(s.distance_meters) filter (where s.verdict <> 'VOID'), 0)::numeric / 1000.0 as km,
             coalesce(sum(s.duration_sec) filter (where s.verdict <> 'VOID'), 0)::numeric / 60.0 as minutes,
             count(*) filter (where s.verdict = 'VOID') as run_void,
             count(*) filter (where s.verdict = 'FLAGGED') as run_flagged
        from public.walk_sessions s join pg_temp.ds_pf pf on pf.user_id = s.user_id
       where pf.platform = v_p and s.started_at >= v_d0 and s.started_at < v_d1
    ) r;
    v_out := v_out || jsonb_build_object(v_p, v_row);
  end loop;

  return v_out || jsonb_build_object(
    'day', to_char(v_d, 'YYYY-MM-DD'),
    'dow', extract(dow from v_d)::int,
    'system', jsonb_build_object(
      'chain_jobs', (select count(*) from public.chain_jobs j where j.created_at >= v_d0 and j.created_at < v_d1),
      'chain_queue', (select count(*) from public.chain_jobs j where j.status in ('QUEUED', 'CLAIMED')),
      'chain_failed_7d', (select count(*) from public.chain_jobs j where j.status = 'FAILED' and j.created_at >= v_d0 - interval '6 days')));
end $$;
revoke all on function economy.daily_stats_data(text) from public, anon, authenticated;

-- 읽기 전용 문 — 0124 의 daily_stats() 와 같은 키. 틀리면 42501(까닭 없이)
create or replace function public.daily_stats_v2() returns jsonb
language plpgsql security definer set search_path = public, economy as $$
declare
  v_key text;
  v_id bigint;
begin
  begin
    v_key := nullif(current_setting('request.headers', true), '')::jsonb ->> 'x-stats-key';
  exception when others then v_key := null;
  end;
  select k.id into v_id from economy.stats_keys k
   where k.revoked_at is null and k.key_hash = encode(sha256(convert_to(coalesce(v_key, ''), 'UTF8')), 'hex');
  if v_id is null then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  update economy.stats_keys set last_used_at = now() where id = v_id;
  return economy.daily_stats_data(null);
end $$;
revoke all on function public.daily_stats_v2() from public;
grant execute on function public.daily_stats_v2() to anon, authenticated;
