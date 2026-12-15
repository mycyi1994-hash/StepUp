-- 0140 스댕이 키우기 경제 — 사료 · 공 · 경험치 · 미션 · 쌓이는 공 · 도장 · 도전 과제 · 교환대 · 졸업 선물
--
-- 0129 를 고치지 않고 덧붙인다. pup_me() · pup_feed() 의 인자와 돌려주는 모양은 그대로(칸만 늘어난다).
-- 스위치 pup_economy_rule 은 "OFF" 로 올라간다 — OFF 면 0129 와 똑같이 돌고, 새 함수는 {on:true, economy:false} 만 돌려준다.
-- TEST 면 economy.test_accounts 만, ON 이면 모두. 대조군(pup_holdout)은 시험 계정이 아닌 사람 가운데 user_id 해시로 고른다.
-- 새 표는 RLS 를 켜고 앱 역할 권한을 거둔다 — security definer 함수로만 읽고 쓴다.
-- 0141(꾸미기) · 0142(테마 방 · 성격 · 친구 방)가 이 파일의 고리 함수(pup_view_ext · pup_give_deco · pup_autoplace · pup_grad_snapshot ·
-- pup_kind_open)를 다시 정의해 넓힌다 — 큰 함수를 복사하지 않게.

-- ════════════════════════════════════════════════════════════════════
--  1. 설정
-- ════════════════════════════════════════════════════════════════════
insert into public.economy_settings (key, value) values
  ('pup_economy_rule', '"OFF"'),
  ('pup_new_app_version', '33'),
  ('pup_xp_day_cap', '200'),
  ('pup_xp_day_cap_base', '100'),
  ('pup_xp_first_day_cap', '300'),
  ('pup_first_meet_gift', '"FOOD:6,BALL:12"'),
  ('pup_activity_codes', '["RUN","RUN_STEPS","GOAL","TOGETHER"]'),
  ('pup_xp_per_point', '100'),
  ('pup_food_fill', '20'),
  ('pup_fullness_max', '100'),
  ('pup_play', '{"xp":10,"xp_full":20,"cost":10}'),
  ('pup_pile', '{"every_min":180,"hold":2,"day_max":4}'),
  ('pup_missions', '[{"code":"ATTEND","food":1,"ball":2,"on":true},
                     {"code":"WALK2K","food":1,"ball":0,"steps":2000,"on":true},
                     {"code":"WALK6K","food":1,"ball":2,"steps":6000,"on":true},
                     {"code":"WALK10K","food":0,"ball":2,"steps":10000,"on":true},
                     {"code":"RUN","food":2,"ball":6,"min_sec":600,"min_m":1000,"min_steps":1200,"on":true},
                     {"code":"RUN2","food":1,"ball":2,"gap_min":60,"on":true},
                     {"code":"RUN_STEPS","food":0,"ball":2,"steps":3000,"on":true},
                     {"code":"GOAL","food":2,"ball":6,"on":true},
                     {"code":"TOGETHER","food":1,"ball":2,"solo_min_sec":1800,"on":true},
                     {"code":"REPAIR_W","food":0,"ball":2,"week":true,"on":true}]'),
  ('pup_late_claim_days', '1'),
  ('pup_void_strict', '{"days":30,"voids":3}'),
  ('pup_night', '{"from":22,"to":6}'),
  ('pup_week_rewards', '{"3":"FOOD:2","5":"BALL:5","7":"FOOD:3,BALL:5"}'),
  ('pup_week_missions', '[]'),
  ('pup_quests', '[{"code":"Q_RUN3","kind":"RUN","goal":3,"reward":"DECO:SCARF"},
                   {"code":"Q_DAYS7","kind":"DAYS","goal":7,"reward":"ROOM:RUG"},
                   {"code":"Q_DAYS30","kind":"DAYS","goal":30,"reward":"ROOM:DOGHOUSE"},
                   {"code":"Q_PLAY100","kind":"PLAY","goal":100,"reward":"BALL:10"},
                   {"code":"Q_WEEKFULL2","kind":"WEEKFULL","goal":2,"reward":"ROOM:TTPLUSH"},
                   {"code":"Q_REPAIR5","kind":"REPAIR","goal":5,"reward":"ROOM:BANDAGE"},
                   {"code":"Q_TOGETHER10","kind":"TOGETHER","goal":10,"reward":"ROOM:CHEER_FLAG"},
                   {"code":"Q_GRAD1","kind":"GRAD","goal":1,"reward":"FOOD:10,BALL:10"},
                   {"code":"Q_KM50","kind":"KM","goal":50,"reward":"FOOD:10,BALL:10"}]'),
  ('pup_mementos', '{"MEM_1K":{"m":1000},"MEM_5K":{"m":5000},"MEM_10K":{"m":10000},"MEM_HALF":{"m":21097},"MEM_100K":{"total_m":100000}}'),
  ('pup_exchange', '{"ROPE":40,"DISC":60,"SQUEAK":100}'),
  ('pup_events', '[{"code":"EV_WINTER","from":"12-01","to":"02-28","kind":"TOGETHER","goal":3,"reward":"DECO:SANTA_HAT"}]'),
  ('pup_gift_options', '{"BOX":"BOX:GIFT","PACK":"PACK:RUN_BOOSTER=2,ENERGY_DRINK=2,DURABILITY_RESET=1","DECO":"DECO_ORDER"}'),
  ('pup_gift_deco_order', '["CROWN","SET:WINTER"]'),
  ('pup_gift_deco_none', '"FOOD:10,BALL:20"'),
  ('pup_deco_sets', '{"WINTER":["SANTA_HAT","SCARF"]}'),
  ('pup_gift_box_min_days', '0'),
  ('pup_reward_fallback', '"FOOD:5,BALL:5"'),
  ('pup_holdout', '0.1'),
  ('pup_friend_rule', '"OFF"'),
  ('pup_friend_day_max', '5'),
  ('pup_friend_get_max', '3'),
  ('pup_friend_days', '14'),
  ('pup_lite_stage_reward', '"FOOD:5,BALL:5"'),
  ('pup_lite_gift_fallback', '"FOOD:10,BALL:10"'),
  ('pup_client', '{"sound_lead":1,"auto_sfx":false,"stage_rays":true,"assets_version":1}')
on conflict (key) do nothing;

-- ════════════════════════════════════════════════════════════════════
--  2. 표
-- ════════════════════════════════════════════════════════════════════
alter table economy.pup_state
  add column if not exists xp int not null default 0 check (xp >= 0),
  add column if not exists food int not null default 0 check (food >= 0),
  add column if not exists ball int not null default 0 check (ball >= 0),
  add column if not exists fullness int not null default 0 check (fullness between 0 and 1000),
  add column if not exists xp_day int not null default 0 check (xp_day >= 0),
  add column if not exists xp_on date,
  add column if not exists pile_from timestamptz,
  add column if not exists last_visit_at timestamptz,
  add column if not exists name text check (name is null or char_length(name) between 1 and 8),
  add column if not exists started_at timestamptz not null default now(),
  add column if not exists deco_head text,
  add column if not exists deco_neck text,
  add column if not exists econ boolean not null default false;

create table if not exists economy.pup_ledger (
  id bigint generated always as identity primary key,
  user_id uuid not null references auth.users on delete cascade,
  key text not null,
  day date not null,
  food int not null default 0,
  ball int not null default 0,
  xp int not null default 0,
  fullness int not null default 0,
  n int not null default 0,
  created_at timestamptz not null default now(),
  unique (user_id, key)
);
create index if not exists pup_ledger_user_day on economy.pup_ledger (user_id, day);

create table if not exists economy.pup_seasons (
  user_id uuid not null references auth.users on delete cascade,
  season int not null check (season >= 1),
  name text,
  gift text check (gift in ('BOX', 'PACK', 'DECO')),
  gift_reward_planned text,
  started_at timestamptz not null default now(),
  graduated_at timestamptz,
  gift_reward text,
  gift_substituted boolean not null default false,
  plays int not null default 0,
  pet_days int not null default 0,
  deco_head text,
  deco_neck text,
  primary key (user_id, season)
);

create table if not exists economy.pup_deco_kinds (
  code text primary key,
  slot text not null check (slot in ('HEAD', 'NECK', 'SHELF', 'ROOM')),
  sort int not null default 0,
  enabled boolean not null default true
);
insert into economy.pup_deco_kinds (code, slot, sort) values
  ('SANTA_HAT', 'HEAD', 10), ('CROWN', 'HEAD', 20), ('SCARF', 'NECK', 30),
  ('MEM_1K', 'SHELF', 100), ('MEM_5K', 'SHELF', 110), ('MEM_10K', 'SHELF', 120), ('MEM_HALF', 'SHELF', 130),
  ('MEM_100K', 'SHELF', 140), ('GRAD_FRAME', 'SHELF', 150),
  ('RUG', 'ROOM', 200), ('DOGHOUSE', 'ROOM', 210), ('TTPLUSH', 'ROOM', 220), ('BANDAGE', 'ROOM', 230),
  ('CHEER_FLAG', 'ROOM', 240), ('ROPE', 'ROOM', 250), ('DISC', 'ROOM', 260), ('SQUEAK', 'ROOM', 270)
on conflict (code) do nothing;

create table if not exists economy.pup_deco_owned (
  user_id uuid not null references auth.users on delete cascade,
  code text not null references economy.pup_deco_kinds,
  source text not null,
  got_at timestamptz not null default now(),
  placed boolean not null default false,
  primary key (user_id, code)
);

-- 2차(같이 놀기) — 표만
create table if not exists economy.pup_friend_plays (
  user_id uuid not null references auth.users on delete cascade,
  friend_id uuid not null references auth.users on delete cascade,
  day date not null,
  created_at timestamptz not null default now(),
  primary key (user_id, friend_id, day)
);

alter table economy.pup_ledger enable row level security;
alter table economy.pup_seasons enable row level security;
alter table economy.pup_deco_kinds enable row level security;
alter table economy.pup_deco_owned enable row level security;
alter table economy.pup_friend_plays enable row level security;
revoke all on economy.pup_ledger, economy.pup_seasons, economy.pup_deco_kinds, economy.pup_deco_owned,
              economy.pup_friend_plays from public, anon, authenticated;

-- ════════════════════════════════════════════════════════════════════
--  3. 작은 도우미(읽기만)
-- ════════════════════════════════════════════════════════════════════
create or replace function economy.pup_cfg_int(p_key text, p_field text, p_default int) returns int
language sql stable security definer set search_path = public, economy as $$
  select coalesce((economy.setting(p_key) ->> p_field)::int, p_default)
$$;

create or replace function economy.pup_per_point() returns int
language sql stable security definer set search_path = public, economy as $$
  select greatest(coalesce(economy.setting_num('pup_xp_per_point'), 100), 1)::int
$$;

create or replace function economy.pup_last_points() returns int
language sql stable security definer set search_path = public, economy as $$
  select s[array_length(s, 1)] from (select economy.pup_stage_points() s) x
$$;

create or replace function economy.pup_holdout(p_user uuid) returns boolean
language sql stable security definer set search_path = public, economy as $$
  select not exists (select 1 from economy.test_accounts t where t.user_id = p_user)
     and (abs(hashtext(p_user::text)::bigint) % 1000) < greatest(least(coalesce(economy.setting_num('pup_holdout'), 0), 1), 0) * 1000
$$;

create or replace function economy.pup_econ_on(p_user uuid) returns boolean
language sql stable security definer set search_path = public, economy as $$
  select coalesce(economy.setting('pup_rule') #>> '{}', 'ON') = 'ON'
     and case coalesce(economy.setting('pup_economy_rule') #>> '{}', 'OFF')
           when 'ON' then exists (select 1 from economy.test_accounts t where t.user_id = p_user)
                          or not economy.pup_holdout(p_user)
           when 'TEST' then exists (select 1 from economy.test_accounts t where t.user_id = p_user)
           else false end
$$;

-- 새 함수 앞머리 — 꺼졌으면 돌려줄 것, 켜졌으면 null
create or replace function economy.pup_gate(p_user uuid) returns jsonb
language sql stable security definer set search_path = public, economy as $$
  select case
    when coalesce(economy.setting('pup_rule') #>> '{}', 'ON') <> 'ON' then jsonb_build_object('on', false)
    when not economy.pup_econ_on(p_user) then jsonb_build_object('on', true, 'economy', false,
                                                                 'holdout', economy.pup_holdout(p_user)
                                                                   and coalesce(economy.setting('pup_economy_rule') #>> '{}', 'OFF') = 'ON')
    else null end
$$;

create or replace function economy.pup_mission_cfg(p_code text) returns jsonb
language sql stable security definer set search_path = public, economy as $$
  select m from jsonb_array_elements(coalesce(economy.setting('pup_missions'), '[]'::jsonb)) m
   where m ->> 'code' = p_code and coalesce((m ->> 'on')::boolean, true)
   limit 1
$$;

-- 미션 설정이 꺼져 있어도 판정 값은 기본값으로 읽는다
create or replace function economy.pup_mission_num(p_code text, p_field text, p_default numeric) returns numeric
language sql stable security definer set search_path = public, economy as $$
  select coalesce((select (m ->> p_field)::numeric from jsonb_array_elements(coalesce(economy.setting('pup_missions'), '[]'::jsonb)) m
                    where m ->> 'code' = p_code limit 1), p_default)
$$;

-- 이름: 앞뒤 공백을 지우고 1 ~ 8 글자, 한글 · 영문 · 숫자 · 라틴 글자 · 가나 · 한자만
create or replace function economy.pup_name_reason(p_name text) returns text
language sql immutable as $$
  select case
    when nullif(btrim(coalesce(p_name, '')), '') is null then 'name_empty'
    when char_length(btrim(p_name)) > 8 then 'name_long'
    when btrim(p_name) !~ '^[가-힣ㄱ-ㅎㅏ-ㅣA-Za-z0-9À-ÖØ-öø-ÿぁ-ゖァ-ヺー一-鿿 ]+$' then 'name_char'
    else null end
$$;

-- RUN 조건을 채운 러닝(활동일 범위) — 30일 VOID 가 잦으면 CLEAN 만
create or replace function economy.pup_runs(p_user uuid, p_from date, p_to date)
returns table (id bigint, started_at timestamptz, duration_sec int, credit_m double precision, together_n int, day date)
language sql stable security definer set search_path = public, economy as $$
  with v as (
    select coalesce(economy.pup_cfg_int('pup_void_strict', 'days', 30), 30) as days,
           coalesce(economy.pup_cfg_int('pup_void_strict', 'voids', 3), 3) as voids,
           economy.pup_mission_num('RUN', 'min_sec', 600) as min_sec,
           economy.pup_mission_num('RUN', 'min_m', 1000) as min_m,
           economy.pup_mission_num('RUN', 'min_steps', 1200) as min_steps),
  st as (
    select (select count(*) from public.walk_sessions w
             where w.user_id = p_user and w.verdict = 'VOID'
               and w.started_at >= economy.game_day_start(p_to - v.days + 1)
               and w.started_at < economy.game_day_start(p_to + 1)) >= v.voids as strict, v.*
      from v)
  select s.id, s.started_at, s.duration_sec, coalesce(s.gps_credit_m, 0), s.together_n, economy.game_day(s.started_at)
    from public.walk_sessions s, st
   where s.user_id = p_user
     and s.started_at >= economy.game_day_start(p_from) and s.started_at < economy.game_day_start(p_to + 1)
     and (s.verdict = 'CLEAN' or (s.verdict = 'FLAGGED' and not st.strict))
     and coalesce(s.gps_backed, false)
     and coalesce(s.reward_steps, s.backed_steps, 0) >= st.min_steps
     and (coalesce(s.duration_sec, 0) >= st.min_sec or coalesce(s.gps_credit_m, 0) >= st.min_m)
$$;

create or replace function economy.pup_day_steps(p_user uuid, p_day date) returns int
language sql stable security definer set search_path = public, economy as $$
  select coalesce((select d.steps from public.daily_steps d
                    where d.user_id = p_user and d.epoch_day = (p_day - date '1970-01-01')), 0)
$$;

-- 한 주(월요일)에 신발을 고친 적 — 무료 수리 또는 SUP 수리(태운 신발 수리비 제외)
create or replace function economy.pup_repaired(p_user uuid, p_from date, p_to date) returns int
language sql stable security definer set search_path = public, economy as $$
  select ((select count(*) from economy.repair_free_uses r
            where r.user_id = p_user and r.used_at >= economy.game_day_start(p_from) and r.used_at < economy.game_day_start(p_to + 1))
        + (select count(*) from public.sup_ledger l
            where l.user_id = p_user and l.kind = 'SPEND_REPAIR' and coalesce(l.ref, '') not like 'burnwear:%'
              and l.occurred_at >= economy.game_day_start(p_from) and l.occurred_at < economy.game_day_start(p_to + 1)))::int
$$;

-- 함께 달린 세션 중 아직 미션으로 받지 않은 것(가장 이른 것)
create or replace function economy.pup_together_open(p_user uuid, p_day date) returns bigint
language sql stable security definer set search_path = public, economy as $$
  select s.id from public.walk_sessions s
   where s.user_id = p_user and s.verdict in ('CLEAN', 'FLAGGED') and coalesce(s.together_n, 0) >= 2
     and s.started_at >= economy.game_day_start(p_day - 1) and s.started_at < economy.game_day_start(p_day + 1)
     and not exists (select 1 from economy.pup_ledger l where l.user_id = p_user and l.key = 'T:' || s.id)
   order by s.started_at limit 1
$$;

-- 미션 하나의 판정 {ready, visible, progress, goal}(받기와 상관없이)
create or replace function economy.pup_mission_ready(p_user uuid, p_code text, p_day date) returns jsonb
language plpgsql stable security definer set search_path = public, economy as $$
declare
  v_steps int;
  v_need int;
  v_n int;
  v_first record;
  v_mon date;
  v_ok boolean;
begin
  if p_code = 'ATTEND' then
    return jsonb_build_object('ready', true, 'visible', true, 'progress', null, 'goal', null);
  elsif p_code like 'WALK%' then
    v_need := economy.pup_mission_num(p_code, 'steps', 0)::int;
    v_steps := economy.pup_day_steps(p_user, p_day);
    return jsonb_build_object('ready', v_steps >= v_need, 'visible', true, 'progress', least(v_steps, v_need), 'goal', v_need);
  elsif p_code = 'RUN' then
    select coalesce(max(r.duration_sec), 0) / 60, count(*) into v_steps, v_n from economy.pup_runs(p_user, p_day, p_day) r;
    v_need := (economy.pup_mission_num('RUN', 'min_sec', 600) / 60)::int;
    return jsonb_build_object('ready', v_n > 0, 'visible', true, 'progress', least(v_steps, v_need), 'goal', v_need);
  elsif p_code = 'RUN2' then
    select r.* into v_first from economy.pup_runs(p_user, p_day, p_day) r order by r.started_at limit 1;
    v_ok := v_first.id is not null and exists (
      select 1 from economy.pup_runs(p_user, p_day, p_day) r2
       where r2.id <> v_first.id
         and r2.started_at >= v_first.started_at + make_interval(secs => coalesce(v_first.duration_sec, 0))
                              + make_interval(mins => economy.pup_mission_num('RUN2', 'gap_min', 60)::int));
    select count(*) into v_n from economy.pup_runs(p_user, p_day, p_day);
    return jsonb_build_object('ready', v_ok, 'visible', true, 'progress', least(v_n, 2), 'goal', 2);
  elsif p_code = 'RUN_STEPS' then
    v_need := economy.pup_mission_num(p_code, 'steps', 3000)::int;
    v_steps := coalesce(economy.verified_steps_on(p_user, p_day), 0);
    return jsonb_build_object('ready', v_steps >= v_need, 'visible', true, 'progress', least(v_steps, v_need), 'goal', v_need);
  elsif p_code = 'GOAL' then
    select g.goal, (g.met_at is not null)::int into v_need, v_n from economy.goal_days g where g.user_id = p_user and g.day = p_day;
    return jsonb_build_object('ready', coalesce(v_n, 0) = 1, 'visible', true,
                              'progress', least(economy.pup_day_steps(p_user, p_day), coalesce(v_need, 0)), 'goal', v_need);
  elsif p_code = 'TOGETHER' then
    v_ok := economy.pup_together_open(p_user, p_day) is not null
            or exists (select 1 from economy.pup_runs(p_user, p_day, p_day) r
                        where r.duration_sec >= economy.pup_mission_num('TOGETHER', 'solo_min_sec', 1800));
    return jsonb_build_object('ready', v_ok, 'visible', true, 'progress', null, 'goal', null);
  elsif p_code = 'REPAIR_W' then
    v_mon := economy.game_week(p_day);
    v_ok := economy.pup_repaired(p_user, v_mon, v_mon + 6) > 0;
    return jsonb_build_object('ready', v_ok,
      'visible', v_ok or exists (select 1 from public.market_sneakers m
                                  where m.owner_id = p_user and m.status = 'OWNED' and m.dur_now < m.dur_max),
      'progress', null, 'goal', null);
  end if;
  return jsonb_build_object('ready', false, 'visible', false, 'progress', null, 'goal', null);
end $$;

-- 그날 활동 신호(받기와 상관없이)
create or replace function economy.pup_activity_on(p_user uuid, p_day date) returns boolean
language sql stable security definer set search_path = public, economy as $$
  select exists (
    select 1 from jsonb_array_elements_text(coalesce(economy.setting('pup_activity_codes'), '[]'::jsonb)) c
     where (economy.pup_mission_ready(p_user, c, p_day) ->> 'ready')::boolean
        or (c = 'TOGETHER' and exists (select 1 from public.walk_sessions s
                                         where s.user_id = p_user and s.verdict in ('CLEAN', 'FLAGGED')
                                           and coalesce(s.together_n, 0) >= 2
                                           and s.started_at >= economy.game_day_start(p_day)
                                           and s.started_at < economy.game_day_start(p_day + 1))))
$$;

-- 오늘 상한 {cap, tier, boost_key}
create or replace function economy.pup_cap_info(p_user uuid, p_day date) returns jsonb
language plpgsql stable security definer set search_path = public, economy as $$
declare
  v_full int := coalesce(economy.setting_num('pup_xp_day_cap'), 200)::int;
  v_base int := coalesce(economy.setting_num('pup_xp_day_cap_base'), 100)::int;
  v_first int := coalesce(economy.setting_num('pup_xp_first_day_cap'), 300)::int;
  v_season int;
  v_used boolean;
  v_yday boolean;
  v_today boolean;
begin
  select s.season into v_season from economy.pup_state s where s.user_id = p_user;
  if coalesce(v_season, 1) = 1 and exists (select 1 from economy.pup_ledger l
                                             where l.user_id = p_user and l.key = 'FIRST_MEET' and l.day = p_day) then
    return jsonb_build_object('cap', v_first, 'tier', 'FIRST', 'boost_key', null);
  end if;
  v_used := exists (select 1 from economy.pup_ledger l where l.user_id = p_user and l.key like 'BOOST:%' and l.day = p_day);
  if v_used then
    return jsonb_build_object('cap', v_full, 'tier', 'FULL', 'boost_key', null);
  end if;
  v_yday := economy.pup_activity_on(p_user, p_day - 1)
            and not exists (select 1 from economy.pup_ledger l where l.user_id = p_user and l.key = 'BOOST:' || (p_day - 1));
  if v_yday then
    return jsonb_build_object('cap', v_full, 'tier', 'FULL', 'boost_key', 'BOOST:' || (p_day - 1));
  end if;
  v_today := economy.pup_activity_on(p_user, p_day)
             and not exists (select 1 from economy.pup_ledger l where l.user_id = p_user and l.key = 'BOOST:' || p_day);
  if v_today then
    return jsonb_build_object('cap', v_full, 'tier', 'FULL', 'boost_key', 'BOOST:' || p_day);
  end if;
  return jsonb_build_object('cap', v_base, 'tier', 'BASE', 'boost_key', null);
end $$;

create or replace function economy.pup_day_cap(p_user uuid, p_day date) returns int
language sql stable security definer set search_path = public, economy as $$
  select (economy.pup_cap_info(p_user, p_day) ->> 'cap')::int
$$;

-- 쌓이는 공 {ready_n, next_at, got_today}
create or replace function economy.pup_pile_state(p_user uuid) returns jsonb
language plpgsql stable security definer set search_path = public, economy as $$
declare
  v_every int := greatest(economy.pup_cfg_int('pup_pile', 'every_min', 180), 1);
  v_hold int := greatest(economy.pup_cfg_int('pup_pile', 'hold', 2), 0);
  v_max int := greatest(economy.pup_cfg_int('pup_pile', 'day_max', 4), 0);
  v_from timestamptz;
  v_day date := economy.game_day(now());
  v_got int;
  v_raw int;
  v_ready int;
begin
  select s.pile_from into v_from from economy.pup_state s where s.user_id = p_user;
  select count(*) into v_got from economy.pup_ledger l where l.user_id = p_user and l.key like 'P:' || v_day || ':%';
  if v_from is null then
    return jsonb_build_object('ready_n', 0, 'next_at', null, 'got_today', v_got, 'raw', 0);
  end if;
  v_raw := floor(extract(epoch from now() - v_from) / (v_every * 60))::int;
  v_ready := greatest(least(v_raw, v_hold, v_max - v_got), 0);
  return jsonb_build_object('ready_n', v_ready, 'raw', greatest(v_raw, 0), 'got_today', v_got,
    'next_at', case when v_got + v_ready >= v_max then economy.game_day_start(v_day + 1)
                    when v_raw >= v_hold then null
                    else v_from + make_interval(mins => v_every * (greatest(v_raw, 0) + 1)) end);
end $$;

-- 도장 — 그날 출석을 받았거나 활동 신호가 있으면
create or replace function economy.pup_stamp(p_user uuid, p_day date) returns boolean
language sql stable security definer set search_path = public, economy as $$
  select exists (select 1 from economy.pup_ledger l where l.user_id = p_user and l.key = 'M:' || p_day || ':ATTEND')
      or economy.pup_activity_on(p_user, p_day)
$$;

create or replace function economy.pup_stamps(p_user uuid, p_monday date) returns int
language sql stable security definer set search_path = public, economy as $$
  select count(*)::int from generate_series(0, 6) i
   where p_monday + i <= economy.game_day(now()) and economy.pup_stamp(p_user, p_monday + i)
$$;

-- 갈래 셈(도전 과제 · 이벤트 · 주별 미션) — 활동일 [p_from, p_to]
create or replace function economy.pup_count(p_user uuid, p_kind text, p_from date, p_to date) returns int
language plpgsql stable security definer set search_path = public, economy as $$
declare
  v int := 0;
begin
  if p_to < p_from then
    return 0;
  end if;
  case p_kind
    when 'RUN' then
      select count(*) into v from economy.pup_runs(p_user, p_from, p_to);
    when 'WALK' then
      select count(*) into v from public.daily_steps d
       where d.user_id = p_user and d.epoch_day between (p_from - date '1970-01-01') and (p_to - date '1970-01-01')
         and d.steps >= 10000;
    when 'WALK6K' then
      select count(*) into v from public.daily_steps d
       where d.user_id = p_user and d.epoch_day between (p_from - date '1970-01-01') and (p_to - date '1970-01-01')
         and d.steps >= 6000;
    when 'TOGETHER' then
      select count(*) into v from public.walk_sessions s
       where s.user_id = p_user and s.verdict in ('CLEAN', 'FLAGGED') and coalesce(s.together_n, 0) >= 2
         and s.started_at >= economy.game_day_start(p_from) and s.started_at < economy.game_day_start(p_to + 1);
    when 'REPAIR' then
      v := economy.pup_repaired(p_user, p_from, p_to);
    when 'DAYS' then
      select count(*) into v from economy.pup_ledger l
       where l.user_id = p_user and l.key like 'M:%:ATTEND' and l.day between p_from and p_to;
    when 'PLAY' then
      select coalesce(sum(l.n), 0) into v from economy.pup_ledger l
       where l.user_id = p_user and l.key like 'PLAY:%' and l.day between p_from and p_to;
    when 'WEEKFULL' then
      select count(*) into v from generate_series(economy.game_week(p_from), economy.game_week(p_to), interval '7 days') w
       where w::date >= p_from and w::date + 6 <= p_to and economy.pup_stamps(p_user, w::date) >= 7;
    when 'GRAD' then
      select count(*) into v from economy.pup_seasons s
       where s.user_id = p_user and s.graduated_at is not null and economy.game_day(s.graduated_at) between p_from and p_to;
    when 'KM' then
      select floor(coalesce(sum(s.gps_credit_m), 0) / 1000)::int into v from public.walk_sessions s
       where s.user_id = p_user and s.verdict in ('CLEAN', 'FLAGGED') and coalesce(s.gps_backed, false)
         and s.started_at >= economy.game_day_start(p_from) and s.started_at < economy.game_day_start(p_to + 1);
    else
      v := 0;
  end case;
  return coalesce(v, 0);
end $$;

-- 꾸미기 종류가 보이고 얻을 수 있는가(0141 이 phase 를 더한다)
create or replace function economy.pup_kind_open(p_code text) returns boolean
language sql stable security definer set search_path = public, economy as $$
  select coalesce((select k.enabled from economy.pup_deco_kinds k where k.code = p_code), false)
$$;

-- 보상 글 검사 — 아는 모양만 참
create or replace function economy.pup_reward_tokens(p_reward text) returns text[]
language plpgsql immutable as $$
declare
  t text;
  v_out text[] := '{}';
begin
  if p_reward is null or btrim(p_reward) = '' then
    return v_out;
  end if;
  foreach t in array string_to_array(p_reward, ',') loop
    t := btrim(t);
    if t ~ '^[A-Z0-9_]+=[0-9]+$' and array_length(v_out, 1) > 0 and v_out[array_length(v_out, 1)] like 'PACK:%' then
      v_out[array_length(v_out, 1)] := v_out[array_length(v_out, 1)] || ',' || t;
    else
      v_out := v_out || t;
    end if;
  end loop;
  return v_out;
end $$;

create or replace function economy.pup_reward_valid(p_reward text) returns boolean
language plpgsql stable security definer set search_path = public, economy as $$
declare
  t text;
  p text;
  v_tokens text[] := economy.pup_reward_tokens(p_reward);
begin
  if coalesce(array_length(v_tokens, 1), 0) = 0 then
    return false;
  end if;
  foreach t in array v_tokens loop
    if t in ('BOX:FREE', 'BOX:GIFT') or t ~ '^(FOOD|BALL):[1-9][0-9]{0,3}$' then
      continue;
    elsif t like 'ITEM:%' then
      if not exists (select 1 from economy.item_kinds k where k.kind = substr(t, 6)) then return false; end if;
    elsif t like 'PACK:%' then
      foreach p in array string_to_array(substr(t, 6), ',') loop
        if p !~ '^[A-Z0-9_]+=[1-9][0-9]{0,2}$'
           or not exists (select 1 from economy.item_kinds k where k.kind = split_part(p, '=', 1)) then
          return false;
        end if;
      end loop;
    elsif t ~ '^(DECO|ROOM):' then
      if not exists (select 1 from economy.pup_deco_kinds k where k.code = split_part(t, ':', 2)) then return false; end if;
    elsif t ~ '^THEME:(TH|RT)_[A-Z0-9_]+$' then
      if not exists (select 1 from economy.pup_deco_kinds k where k.code = split_part(t, ':', 2)) then return false; end if;
    elsif t like 'SET:%' then
      if jsonb_typeof(economy.setting('pup_deco_sets') -> substr(t, 5)) is distinct from 'array' then return false; end if;
    else
      return false;
    end if;
  end loop;
  return true;
end $$;

-- 보상 글의 사료 · 공(응답 칸)
create or replace function economy.pup_reward_fb(p_reward text, p_what text) returns int
language sql immutable as $$
  select coalesce(sum(substr(t, length(p_what) + 2)::int), 0)::int
    from unnest(economy.pup_reward_tokens(p_reward)) t where t ~ ('^' || p_what || ':[0-9]+$')
$$;

-- ════════════════════════════════════════════════════════════════════
--  4. 주기(쓰기) — 고리 함수 · pup_give · pup_grant_due
-- ════════════════════════════════════════════════════════════════════
create or replace function economy.pup_add_fb(p_user uuid, p_food int, p_ball int) returns void
language sql security definer set search_path = public, economy as $$
  update economy.pup_state set food = food + greatest(p_food, 0), ball = ball + greatest(p_ball, 0), updated_at = now()
   where user_id = p_user
$$;

create or replace function economy.pup_fallback(p_user uuid) returns text
language plpgsql security definer set search_path = public, economy as $$
declare
  v text := coalesce(economy.setting('pup_reward_fallback') #>> '{}', 'FOOD:5,BALL:5');
begin
  perform economy.pup_add_fb(p_user, economy.pup_reward_fb(v, 'FOOD'), economy.pup_reward_fb(v, 'BALL'));
  return v;
end $$;

-- 방 소품 · 기념품 자동 진열 — 0141 이 정의한다(0140 은 놓지 않는다)
create or replace function economy.pup_autoplace(p_user uuid, p_code text) returns jsonb
language sql security definer set search_path = public, economy as $$ select null::jsonb $$;

-- 꾸미기 하나 주기 {code, placed, substituted}(가진 것 · 꺼진 것은 대체 보상) — 0142 가 RT_ 테마를 넓힌다
create or replace function economy.pup_give_deco(p_user uuid, p_code text, p_source text) returns jsonb
language plpgsql security definer set search_path = public, economy as $$
begin
  if not economy.pup_kind_open(p_code) then
    return jsonb_build_object('code', p_code, 'substituted', true, 'fallback', economy.pup_fallback(p_user));
  end if;
  insert into economy.pup_deco_owned (user_id, code, source) values (p_user, p_code, p_source) on conflict do nothing;
  if not found then
    return jsonb_build_object('code', p_code, 'substituted', true, 'fallback', economy.pup_fallback(p_user));
  end if;
  return jsonb_build_object('code', p_code, 'substituted', false, 'placed', economy.pup_autoplace(p_user, p_code));
end $$;

-- 보상 주기 — 호출하는 쪽이 원장(또는 pup_rewards) 줄을 먼저 넣고 새로 넣었을 때만 부른다.
-- 사료 · 공은 한 문장 update — 부른 뒤에는 pup_state 를 다시 읽는다
create or replace function economy.pup_give(p_user uuid, p_key text, p_reward text, p_day date) returns jsonb
language plpgsql security definer set search_path = public, economy as $$
declare
  t text;
  p text;
  v_sub boolean := false;
  v_placed jsonb;
  v_g jsonb;
  v_c text;
  v_all boolean;
  i int := 0;
begin
  if not economy.pup_reward_valid(p_reward) then
    return jsonb_build_object('reward', p_reward, 'given', false, 'substituted', false);
  end if;
  foreach t in array economy.pup_reward_tokens(p_reward) loop
    i := i + 1;
    if t like 'BOX:%' then
      perform economy.box_grant(p_user, case when i = 1 then p_key else p_key || '#' || i end, substr(t, 5), p_day);
    elsif t like 'ITEM:%' then
      if exists (select 1 from economy.item_kinds k where k.kind = substr(t, 6) and k.enabled) then
        perform economy.item_add(p_user, substr(t, 6), 1);
      else
        perform economy.pup_fallback(p_user); v_sub := true;
      end if;
    elsif t like 'PACK:%' then
      foreach p in array string_to_array(substr(t, 6), ',') loop
        if exists (select 1 from economy.item_kinds k where k.kind = split_part(p, '=', 1) and k.enabled) then
          perform economy.item_add(p_user, split_part(p, '=', 1), split_part(p, '=', 2)::int);
        elsif not v_sub then
          perform economy.pup_fallback(p_user); v_sub := true;
        end if;
      end loop;
    elsif t ~ '^(DECO|ROOM|THEME):' then
      v_g := economy.pup_give_deco(p_user, split_part(t, ':', 2), p_key);
      v_sub := v_sub or (v_g ->> 'substituted')::boolean;
      v_placed := coalesce(v_placed, v_g -> 'placed');
    elsif t like 'SET:%' then
      v_all := true;
      for v_c in select jsonb_array_elements_text(economy.setting('pup_deco_sets') -> substr(t, 5)) loop
        if economy.pup_kind_open(v_c) and not exists (select 1 from economy.pup_deco_owned o where o.user_id = p_user and o.code = v_c) then
          insert into economy.pup_deco_owned (user_id, code, source) values (p_user, v_c, p_key) on conflict do nothing;
          v_placed := coalesce(v_placed, economy.pup_autoplace(p_user, v_c));
          v_all := false;
        end if;
      end loop;
      if v_all then
        perform economy.pup_fallback(p_user); v_sub := true;
      end if;
    elsif t like 'FOOD:%' then
      perform economy.pup_add_fb(p_user, substr(t, 6)::int, 0);
    elsif t like 'BALL:%' then
      perform economy.pup_add_fb(p_user, 0, substr(t, 6)::int);
    end if;
  end loop;
  return jsonb_build_object('reward', p_reward, 'given', true, 'substituted', v_sub, 'placed', v_placed);
end $$;

-- 단계 보상 — 마지막 단계이고 시즌 선물을 골랐으면 그 선물
create or replace function economy.pup_reward_for(p_user uuid, p_season int, p_stage int) returns text
language plpgsql stable security definer set search_path = public, economy as $$
declare
  v_gift text;
  v_planned text;
begin
  if p_stage = array_length(economy.pup_stage_points(), 1) then
    select s.gift, s.gift_reward_planned into v_gift, v_planned
      from economy.pup_seasons s where s.user_id = p_user and s.season = p_season;
    if v_gift = 'DECO' then
      return v_planned;
    elsif v_gift is not null then
      return nullif(economy.setting('pup_gift_options') ->> v_gift, '');
    end if;
  end if;
  return economy.pup_reward_of(p_stage);
end $$;

-- 네 인자 판(마지막 단계를 넣을지). 세 인자 판은 0129 이름 그대로 두고 아래에서 이것을 부르게 바꾼다
drop function if exists economy.pup_grant_due(uuid, int, int, boolean);
create function economy.pup_grant_due(p_user uuid, p_season int, p_stage int, p_include_last boolean)
returns jsonb
language plpgsql security definer set search_path = public, economy as $$
declare
  v_hours int := greatest(coalesce(economy.setting_num('pup_min_account_hours'), 24), 0)::int;
  v_n int := array_length(economy.pup_stage_points(), 1);
  v_econ boolean := economy.pup_econ_on(p_user);
  v_created timestamptz;
  v_out jsonb := '[]'::jsonb;
  v_reward text;
  v_g jsonb;
  s int;
begin
  select p.created_at into v_created from public.profiles p where p.id = p_user;
  if coalesce(v_created, now()) > now() - make_interval(hours => v_hours) then
    return v_out;
  end if;
  for s in 1 .. least(p_stage, v_n) loop
    continue when v_econ and s = v_n and not p_include_last;
    v_reward := economy.pup_reward_for(p_user, p_season, s);
    continue when v_reward is null or not economy.pup_reward_valid(v_reward);
    insert into economy.pup_rewards (user_id, season, stage, reward) values (p_user, p_season, s, v_reward)
    on conflict do nothing;
    continue when not found;
    v_g := economy.pup_give(p_user, 'PUP:' || p_season || ':' || s, v_reward, economy.game_day(now()));
    v_out := v_out || jsonb_build_object('stage', s, 'reward', v_reward,
                                         'substituted', coalesce((v_g ->> 'substituted')::boolean, false),
                                         'placed', v_g -> 'placed');
  end loop;
  return v_out;
end $$;

create or replace function economy.pup_grant_due(p_user uuid, p_season int, p_stage int) returns jsonb
language sql security definer set search_path = public, economy as $$
  select economy.pup_grant_due(p_user, p_season, p_stage, false)
$$;

-- 졸업 스냅샷 고리(0141 · 0142 가 넓힌다)
create or replace function economy.pup_grad_snapshot(p_user uuid, p_season int) returns void
language sql security definer set search_path = public, economy as $$
  update economy.pup_seasons x set deco_head = s.deco_head, deco_neck = s.deco_neck
    from economy.pup_state s where s.user_id = p_user and x.user_id = p_user and x.season = p_season
$$;

-- 졸업 표시(한 번) — 시즌 행 · GRAD 원장 · 스냅샷. p_count 면 seasons_done + 1
create or replace function economy.pup_grad_mark(p_user uuid, p_season int, p_count boolean, p_sub boolean) returns boolean
language plpgsql security definer set search_path = public, economy as $$
declare
  v_n int := array_length(economy.pup_stage_points(), 1);
  v_at timestamptz;
  v_reward text;
begin
  select r.granted_at, r.reward into v_at, v_reward from economy.pup_rewards r
   where r.user_id = p_user and r.season = p_season and r.stage = v_n;
  insert into economy.pup_ledger (user_id, key, day) values (p_user, 'GRAD:' || p_season, economy.game_day(coalesce(v_at, now())))
  on conflict do nothing;
  if not found then
    return false;
  end if;
  insert into economy.pup_seasons (user_id, season, started_at) values (p_user, p_season, coalesce(v_at, now()))
  on conflict do nothing;
  update economy.pup_seasons set graduated_at = coalesce(v_at, now()), gift_reward = coalesce(v_reward, 'BOX:GIFT'),
         gift_substituted = p_sub
   where user_id = p_user and season = p_season;
  perform economy.pup_grad_snapshot(p_user, p_season);
  if p_count then
    update economy.pup_state set seasons_done = seasons_done + 1, updated_at = now() where user_id = p_user;
  end if;
  return true;
end $$;

-- 옮기기와 맞추기 — 쓰기 함수가 pup_state 를 잠근 뒤 부른다. 새로 준 단계 보상 목록
create or replace function economy.pup_econ_sync(p_user uuid) returns jsonb
language plpgsql security definer set search_path = public, economy as $$
declare
  v economy.pup_state;
  v_last int := economy.pup_last_points();
  v_per int := economy.pup_per_point();
  v_max int;
  s int;
begin
  select * into v from economy.pup_state x where x.user_id = p_user;
  if not found then
    return '[]'::jsonb;
  end if;
  if not v.econ then
    -- 0129 에서 지난 시즌은 다 키운 것(새 시즌은 다 키운 다음 첫 밥에만 열렸다)
    for s in 1 .. v.season - 1 loop
      perform economy.pup_grad_mark(p_user, s, false, false);
    end loop;
    if not exists (select 1 from economy.pup_seasons x where x.user_id = p_user and x.season = v.season)
       and (v.points > 0 or exists (select 1 from economy.pup_feeds f where f.user_id = p_user and f.season = v.season)) then
      insert into economy.pup_seasons (user_id, season, started_at)
      values (p_user, v.season, coalesce((select min(f.fed_at) from economy.pup_feeds f where f.user_id = p_user and f.season = v.season), now()))
      on conflict do nothing;
    end if;
  end if;
  update economy.pup_state set xp = greatest(xp, points * v_per), econ = true,
         pile_from = coalesce(pile_from, now()), updated_at = now()
   where user_id = p_user;
  -- 끄는 동안 0129 가 시즌을 넘겼으면 앞 시즌은 졸업, 지금 시즌은 새로
  select max(x.season) into v_max from economy.pup_seasons x where x.user_id = p_user;
  if v_max is not null and v.season > v_max then
    for s in v_max .. v.season - 1 loop
      perform economy.pup_grad_mark(p_user, s, false, false);
    end loop;
    insert into economy.pup_seasons (user_id, season) values (p_user, v.season) on conflict do nothing;
    update economy.pup_state set xp = points * v_per where user_id = p_user;
  end if;
  -- 0129 에서 다 키운 시즌(아직 새 시즌 전) — 졸업으로 두어 새 시즌을 고르게
  if v.points >= v_last and exists (select 1 from economy.pup_seasons x where x.user_id = p_user and x.season = v.season)
     and exists (select 1 from economy.pup_rewards r where r.user_id = p_user and r.season = v.season
                   and r.stage = array_length(economy.pup_stage_points(), 1)) then
    perform economy.pup_grad_mark(p_user, v.season, false, false);
  end if;
  -- 달력처럼 시즌을 시작하면 받는 꾸미기(0141 에 종류가 생긴다)
  if exists (select 1 from economy.pup_seasons x where x.user_id = p_user) then
    insert into economy.pup_deco_owned (user_id, code, source)
    select p_user, k.code, 'START' from economy.pup_deco_kinds k where k.code = 'CAL' and k.enabled
    on conflict do nothing;
  end if;
  select * into v from economy.pup_state x where x.user_id = p_user;
  return economy.pup_grant_due(p_user, v.season, economy.pup_stage_of(v.points, economy.pup_stage_points()));
end $$;

-- 잠그고 맞춘 상태 — 쓰기 함수의 앞머리. 새로 준 단계 보상은 economy.pup_new 로(트랜잭션 안)
create or replace function economy.pup_lock(p_user uuid) returns jsonb
language plpgsql security definer set search_path = public, economy as $$
begin
  insert into economy.pup_state (user_id, econ) values (p_user, true) on conflict do nothing;
  perform 1 from economy.pup_state s where s.user_id = p_user for update;
  return economy.pup_econ_sync(p_user);
end $$;

-- ════════════════════════════════════════════════════════════════════
--  5. 상태 보기(읽기만)
-- ════════════════════════════════════════════════════════════════════
create or replace function economy.pup_view(p_user uuid) returns jsonb
language plpgsql stable security definer set search_path = public, economy as $$
declare
  v_day date := economy.game_day(now());
  v_stages int[] := economy.pup_stage_points();
  v_last int := v_stages[array_length(v_stages, 1)];
  v_hours int := greatest(coalesce(economy.setting_num('pup_min_account_hours'), 24), 0)::int;
  v economy.pup_state;
  v_created timestamptz;
  v_stage int;
  v_grown boolean;
  v_goal boolean;
  v_rewards jsonb;
  v_next int;
begin
  select * into v from economy.pup_state s where s.user_id = p_user;
  if not found then
    v.season := 1; v.points := 0; v.seasons_done := 0;
  end if;
  v_stage := economy.pup_stage_of(v.points, v_stages);
  v_grown := v.points >= v_last;
  v_goal := exists (select 1 from economy.goal_days g where g.user_id = p_user and g.day = v_day and g.met_at is not null);
  select p.created_at into v_created from public.profiles p where p.id = p_user;
  select coalesce(jsonb_agg(jsonb_build_object(
           'stage', i, 'at', v_stages[i], 'reward', economy.pup_reward_of(i),
           'got', exists (select 1 from economy.pup_rewards r where r.user_id = p_user and r.season = v.season and r.stage = i))
         order by i), '[]'::jsonb)
    into v_rewards
    from generate_series(1, array_length(v_stages, 1)) i;
  select min(x) into v_next from unnest(v_stages) x where x > v.points;
  return jsonb_build_object(
    'on', true,
    'day', v_day,
    'season', v.season,
    'points', v.points,
    'stage', v_stage,
    'stages', to_jsonb(v_stages),
    'next_at', v_next,
    'grown', v_grown,
    'fed_today', coalesce(v.last_meal = v_day, false),
    'snack_today', coalesce(v.last_snack = v_day, false),
    'goal_met', v_goal,
    'snack_ready', coalesce(v.last_meal = v_day, false) and coalesce(v.last_snack, date '1970-01-01') <> v_day and v_goal and not v_grown,
    'seasons_done', v.seasons_done,
    'rewards', v_rewards,
    'account_new', coalesce(v_created, now()) > now() - make_interval(hours => v_hours),
    'account_ready_at', coalesce(v_created, now()) + make_interval(hours => v_hours));
end $$;

-- 0141 · 0142 가 덧붙이는 칸
create or replace function economy.pup_view_ext(p_user uuid) returns jsonb
language sql stable security definer set search_path = public, economy as $$ select '{}'::jsonb $$;

create or replace function economy.pup_view_econ(p_user uuid) returns jsonb
language plpgsql stable security definer set search_path = public, economy as $$
declare
  v_day date := economy.game_day(now());
  v_stages int[] := economy.pup_stage_points();
  v_n int := array_length(v_stages, 1);
  v_last int := v_stages[v_n];
  v_per int := economy.pup_per_point();
  v_cost int := economy.pup_cfg_int('pup_play', 'cost', 10);
  v_fmax int := coalesce(economy.setting_num('pup_fullness_max'), 100)::int;
  v_late int := greatest(coalesce(economy.setting_num('pup_late_claim_days'), 1), 0)::int;
  v_night jsonb := coalesce(economy.setting('pup_night'), '{"from":22,"to":6}');
  v economy.pup_state;
  se economy.pup_seasons;
  v_xp int;
  v_points int;
  v_stage int;
  v_cap jsonb;
  v_capn int;
  v_xpday int;
  v_need boolean;
  v_missions jsonb := '[]'::jsonb;
  v_yday jsonb;
  v_pile jsonb;
  v_mon date := economy.game_week(v_day);
  v_wk jsonb;
  v_hour int := extract(hour from now() at time zone 'Asia/Seoul')::int;
  m jsonb;
  r jsonb;
  d date;
  v_code text;
  v_key text;
  v_left_food int := 0;
  v_left_ball int := 0;
  v_claimable int := 0;
  v_yfood int := 0;
  v_yball int := 0;
  v_ycodes text[] := '{}';
  v_from int;
  v_to int;
  v_quests int;
  v_ql jsonb;
begin
  select * into v from economy.pup_state s where s.user_id = p_user;
  if not found then
    v.season := 1; v.points := 0; v.seasons_done := 0; v.xp := 0; v.food := 0; v.ball := 0; v.fullness := 0;
    v.xp_day := 0; v.econ := true; v.started_at := now();
  end if;
  v_xp := case when v.econ then v.xp else greatest(v.xp, v.points * v_per) end;
  v_points := v.points;
  v_stage := economy.pup_stage_of(v_points, v_stages);
  select * into se from economy.pup_seasons x where x.user_id = p_user and x.season = v.season;
  v_need := se.season is null or se.graduated_at is not null;
  v_cap := economy.pup_cap_info(p_user, v_day);
  v_capn := (v_cap ->> 'cap')::int;
  v_xpday := case when v.xp_on = v_day then v.xp_day else 0 end;
  v_pile := economy.pup_pile_state(p_user);

  for m in select x from jsonb_array_elements(coalesce(economy.setting('pup_missions'), '[]'::jsonb)) x
            where coalesce((x ->> 'on')::boolean, true) loop
    v_code := m ->> 'code';
    for d in select generate_series(v_day - v_late, v_day, interval '1 day')::date order by 1 desc loop
      continue when v_code = 'ATTEND' and d <> v_day;
      continue when coalesce((m ->> 'week')::boolean, false) and d <> v_day;
      v_key := case when coalesce((m ->> 'week')::boolean, false) then 'M:' || economy.game_week(d) || ':' || v_code
                    else 'M:' || d || ':' || v_code end;
      r := economy.pup_mission_ready(p_user, v_code, d);
      r := r || jsonb_build_object('code', v_code, 'day', d,
                                   'claimed', exists (select 1 from economy.pup_ledger l where l.user_id = p_user and l.key = v_key),
                                   'food', coalesce((m ->> 'food')::int, 0), 'ball', coalesce((m ->> 'ball')::int, 0));
      if d = v_day then
        v_missions := v_missions || r;
        if (r ->> 'ready')::boolean and not (r ->> 'claimed')::boolean then
          v_left_food := v_left_food + (r ->> 'food')::int;
          v_left_ball := v_left_ball + (r ->> 'ball')::int;
          v_claimable := v_claimable + 1;
        end if;
      elsif (r ->> 'ready')::boolean and not (r ->> 'claimed')::boolean then
        v_yfood := v_yfood + (r ->> 'food')::int;
        v_yball := v_yball + (r ->> 'ball')::int;
        v_ycodes := v_ycodes || v_code;
        v_claimable := v_claimable + 1;
      end if;
    end loop;
  end loop;
  v_left_ball := v_left_ball + (v_pile ->> 'ready_n')::int;
  v_claimable := v_claimable + case when (v_pile ->> 'ready_n')::int > 0 then 1 else 0 end;

  select jsonb_build_object(
           'monday', v_mon,
           'stamps', (select jsonb_agg(v_mon + i <= v_day and economy.pup_stamp(p_user, v_mon + i) order by i) from generate_series(0, 6) i),
           'claimable', coalesce((select jsonb_agg(k::int order by k::int) from jsonb_object_keys(coalesce(economy.setting('pup_week_rewards'), '{}')) k
                                   where economy.pup_stamps(p_user, v_mon) >= k::int
                                     and not exists (select 1 from economy.pup_ledger l where l.user_id = p_user and l.key = 'W:' || v_mon || ':' || k)), '[]'),
           'claimed', coalesce((select jsonb_agg(split_part(l.key, ':', 3)::int order by l.key) from economy.pup_ledger l
                                 where l.user_id = p_user and l.key like 'W:' || v_mon || ':%'), '[]'),
           'prev', jsonb_build_object('monday', v_mon - 7,
             'claimable', coalesce((select jsonb_agg(k::int order by k::int) from jsonb_object_keys(coalesce(economy.setting('pup_week_rewards'), '{}')) k
                                     where v_day = v_mon and economy.pup_stamps(p_user, v_mon - 7) >= k::int
                                       and not exists (select 1 from economy.pup_ledger l where l.user_id = p_user and l.key = 'W:' || (v_mon - 7) || ':' || k)), '[]')))
    into v_wk;

  v_from := case when v_stage = 0 then 0 else v_stages[v_stage] end;
  v_to := case when v_stage >= v_n then null else v_stages[v_stage + 1] end;
  v_ql := economy.pup_quests_of(p_user);
  select count(*) into v_quests from (
    select q from jsonb_array_elements(v_ql -> 'quests') q union all
    select q from jsonb_array_elements(v_ql -> 'mementos') q union all
    select q from jsonb_array_elements(v_ql -> 'events') q) x
   where (x.q ->> 'claimable')::boolean;

  return economy.pup_view(p_user) || jsonb_build_object(
    'rewards', (select coalesce(jsonb_agg(jsonb_build_object(
                  'stage', i, 'at', v_stages[i], 'reward', economy.pup_reward_for(p_user, v.season, i),
                  'got', exists (select 1 from economy.pup_rewards r2 where r2.user_id = p_user and r2.season = v.season and r2.stage = i))
                order by i), '[]'::jsonb) from generate_series(1, v_n) i),
    'economy', true,
    'holdout', false,
    'server_now', now(),
    'xp', v_xp,
    'xp_day', v_xpday,
    'cap', v_capn,
    'food', v.food,
    'ball', v.ball,
    'fullness', v.fullness,
    'fullness_max', v_fmax,
    'mood', case when v.fullness >= v_cost then 'FULL' else 'HUNGRY' end,
    'bowl', least(5, ceil(v.fullness / 20.0))::int,
    'can_eat', v.food > 0 and v.fullness < v_fmax,
    'can_play', not v_need and v.ball > 0 and v_xpday < v_capn and v_xp < v_last * v_per,
    'cap_tier', v_cap ->> 'tier',
    'play_done_today', v_xpday >= v_capn,
    'base_cap_hit', v_cap ->> 'tier' = 'BASE' and v_xpday >= v_capn,
    'gauge', jsonb_build_object('from_stage', v_stage, 'to_stage', case when v_to is null then null else v_stage + 1 end,
                                'pct', case when v_to is null then 100
                                            else least(100, greatest(0, floor((v_xp - v_from * v_per) * 100.0 / ((v_to - v_from) * v_per))))::int end),
    'missions', v_missions,
    'yesterday', jsonb_build_object('food', v_yfood, 'ball', v_yball, 'codes', to_jsonb(v_ycodes)),
    'today', jsonb_build_object(
       'food_got', coalesce((select sum(greatest(l.food, 0)) from economy.pup_ledger l
                              where l.user_id = p_user and economy.game_day(l.created_at) = v_day), 0),
       'ball_got', coalesce((select sum(greatest(l.ball, 0)) from economy.pup_ledger l
                              where l.user_id = p_user and economy.game_day(l.created_at) = v_day), 0),
       'left_food', v_left_food, 'left_ball', v_left_ball, 'claimable', v_claimable),
    'pile', v_pile - 'raw',
    'attend', jsonb_build_object('claimed', exists (select 1 from economy.pup_ledger l where l.user_id = p_user and l.key = 'M:' || v_day || ':ATTEND')),
    'week', v_wk,
    'night', case when (v_night ->> 'from')::int > (v_night ->> 'to')::int
                  then v_hour >= (v_night ->> 'from')::int or v_hour < (v_night ->> 'to')::int
                  else v_hour >= (v_night ->> 'from')::int and v_hour < (v_night ->> 'to')::int end,
    'name', v.name,
    'gift', se.gift,
    'gift_reward_planned', se.gift_reward_planned,
    'season_started_at', se.started_at,
    'deco', jsonb_build_object('head', v.deco_head, 'neck', v.deco_neck,
       'shelf', coalesce((select jsonb_agg(o.code order by o.got_at) from economy.pup_deco_owned o join economy.pup_deco_kinds k on k.code = o.code
                           where o.user_id = p_user and o.placed and k.slot = 'SHELF'), '[]'),
       'room', coalesce((select jsonb_agg(o.code order by o.got_at) from economy.pup_deco_owned o join economy.pup_deco_kinds k on k.code = o.code
                          where o.user_id = p_user and o.placed and k.slot = 'ROOM'), '[]')),
    'client', coalesce(economy.setting('pup_client'), '{}'::jsonb),
    'ready_to_graduate', not v_need and v_points >= v_last,
    'need_season', v_need,
    'quests_claimable', v_quests,
    'stages_reached', coalesce((select jsonb_agg(jsonb_build_object('stage', x.stage, 'at', x.at) order by x.stage)
                                  from (select i as stage,
                                               coalesce((select l.created_at from economy.pup_ledger l where l.user_id = p_user and l.key = 'STAGE:' || v.season || ':' || i),
                                                        (select r3.granted_at from economy.pup_rewards r3 where r3.user_id = p_user and r3.season = v.season and r3.stage = i),
                                                        case when i = 1 then se.started_at end) as at
                                          from generate_series(1, v_stage) i) x), '[]'))
    || economy.pup_view_ext(p_user);
end $$;

-- 보기 · 응답에 늘 붙이는 것
create or replace function economy.pup_out(p_user uuid) returns jsonb
language sql stable security definer set search_path = public, economy as $$
  select economy.pup_view_econ(p_user)
$$;

-- ════════════════════════════════════════════════════════════════════
--  6. 미션 받기(쓰기 안쪽)
-- ════════════════════════════════════════════════════════════════════
create or replace function economy.pup_claim_core(p_user uuid, p_code text, p_day date) returns jsonb
language plpgsql security definer set search_path = public, economy as $$
declare
  v_today date := economy.game_day(now());
  v_late int := greatest(coalesce(economy.setting_num('pup_late_claim_days'), 1), 0)::int;
  m jsonb := economy.pup_mission_cfg(p_code);
  wm jsonb;
  v_key text;
  v_food int;
  v_ball int;
  v_t bigint;
  v_mon date;
  v_season int;
  v_g jsonb;
begin
  if p_day is null or p_day > v_today or p_day < v_today - v_late then
    return jsonb_build_object('ok', false, 'reason', 'late');
  end if;
  if m is null then
    -- 주별 미션(pup_week_missions)
    select x into wm from jsonb_array_elements(coalesce(economy.setting('pup_week_missions'), '[]'::jsonb)) x
     where x ->> 'code' = p_code and coalesce((x ->> 'on')::boolean, true) limit 1;
    if wm is null then
      return jsonb_build_object('ok', false, 'reason', 'off');
    end if;
    v_mon := economy.game_week(p_day);
    v_key := 'WM:' || v_mon || ':' || p_code;
    if exists (select 1 from economy.pup_ledger l where l.user_id = p_user and l.key = v_key) then
      return jsonb_build_object('ok', false, 'reason', 'done');
    end if;
    if economy.pup_count(p_user, wm ->> 'kind', v_mon, least(v_mon + 6, v_today)) < coalesce((wm ->> 'goal')::int, 1)
       or not economy.pup_reward_valid(wm ->> 'reward') then
      return jsonb_build_object('ok', false, 'reason', 'not_ready');
    end if;
    insert into economy.pup_ledger (user_id, key, day, food, ball)
    values (p_user, v_key, p_day, economy.pup_reward_fb(wm ->> 'reward', 'FOOD'), economy.pup_reward_fb(wm ->> 'reward', 'BALL'))
    on conflict do nothing;
    if not found then
      return jsonb_build_object('ok', false, 'reason', 'done');
    end if;
    v_g := economy.pup_give(p_user, 'PUPWM:' || v_mon || ':' || p_code, wm ->> 'reward', v_today);
    return jsonb_build_object('ok', true, 'claimed', jsonb_build_object('code', p_code, 'day', p_day,
      'food', economy.pup_reward_fb(wm ->> 'reward', 'FOOD'), 'ball', economy.pup_reward_fb(wm ->> 'reward', 'BALL'),
      'reward', wm ->> 'reward', 'placed', v_g -> 'placed'));
  end if;
  if p_code = 'ATTEND' and p_day <> v_today then
    return jsonb_build_object('ok', false, 'reason', 'late');
  end if;
  v_key := case when coalesce((m ->> 'week')::boolean, false) then 'M:' || economy.game_week(p_day) || ':' || p_code
                else 'M:' || p_day || ':' || p_code end;
  if exists (select 1 from economy.pup_ledger l where l.user_id = p_user and l.key = v_key) then
    return jsonb_build_object('ok', false, 'reason', 'done');
  end if;
  if not (economy.pup_mission_ready(p_user, p_code, p_day) ->> 'ready')::boolean then
    return jsonb_build_object('ok', false, 'reason', 'not_ready');
  end if;
  v_food := greatest(coalesce((m ->> 'food')::int, 0), 0);
  v_ball := greatest(coalesce((m ->> 'ball')::int, 0), 0);
  insert into economy.pup_ledger (user_id, key, day, food, ball) values (p_user, v_key, p_day, v_food, v_ball)
  on conflict do nothing;
  if not found then
    return jsonb_build_object('ok', false, 'reason', 'done');
  end if;
  if p_code = 'TOGETHER' then
    v_t := economy.pup_together_open(p_user, p_day);
    if v_t is not null then
      insert into economy.pup_ledger (user_id, key, day) values (p_user, 'T:' || v_t, p_day) on conflict do nothing;
    end if;
  end if;
  select s.season into v_season from economy.pup_state s where s.user_id = p_user;
  if p_code = 'ATTEND' then
    insert into economy.pup_feeds (user_id, day, kind, season) values (p_user, p_day, 'MEAL', v_season) on conflict do nothing;
    update economy.pup_state set last_meal = p_day where user_id = p_user;
  elsif p_code = 'GOAL' then
    insert into economy.pup_feeds (user_id, day, kind, season) values (p_user, p_day, 'SNACK', v_season) on conflict do nothing;
    update economy.pup_state set last_snack = greatest(coalesce(last_snack, p_day), p_day) where user_id = p_user;
  end if;
  perform economy.pup_add_fb(p_user, v_food, v_ball);
  return jsonb_build_object('ok', true, 'claimed', jsonb_build_object('code', p_code, 'day', p_day, 'food', v_food, 'ball', v_ball));
end $$;

-- 쌓인 공 받기 — 받은 것 또는 null
create or replace function economy.pup_pile_claim(p_user uuid) returns jsonb
language plpgsql security definer set search_path = public, economy as $$
declare
  v_day date := economy.game_day(now());
  v_every int := greatest(economy.pup_cfg_int('pup_pile', 'every_min', 180), 1);
  v_hold int := greatest(economy.pup_cfg_int('pup_pile', 'hold', 2), 0);
  st jsonb := economy.pup_pile_state(p_user);
  v_n int := (st ->> 'ready_n')::int;
  v_got int := (st ->> 'got_today')::int;
  i int;
begin
  if v_n <= 0 then
    return null;
  end if;
  for i in 1 .. v_n loop
    insert into economy.pup_ledger (user_id, key, day, ball) values (p_user, 'P:' || v_day || ':' || (v_got + i), v_day, 1);
  end loop;
  update economy.pup_state set
    pile_from = case when (st ->> 'raw')::int >= v_hold then now() else pile_from + make_interval(mins => v_every * v_n) end,
    ball = ball + v_n, updated_at = now()
   where user_id = p_user;
  return jsonb_build_object('code', 'PILE', 'day', v_day, 'food', 0, 'ball', v_n);
end $$;

-- ════════════════════════════════════════════════════════════════════
--  7. 도전 과제 · 기념품 · 이벤트 목록(읽기)
-- ════════════════════════════════════════════════════════════════════
create or replace function economy.pup_event_window(p_from text, p_to text, p_day date) returns daterange
language plpgsql immutable as $$
declare
  y int := extract(year from p_day)::int;
  f date;
  t date;
begin
  f := make_date(y, split_part(p_from, '-', 1)::int, split_part(p_from, '-', 2)::int);
  t := make_date(y, split_part(p_to, '-', 1)::int, split_part(p_to, '-', 2)::int);
  if f <= t then
    return case when p_day between f and t then daterange(f, t, '[]') else null end;
  end if;
  if p_day >= f then
    return daterange(f, make_date(y + 1, split_part(p_to, '-', 1)::int, split_part(p_to, '-', 2)::int), '[]');
  elsif p_day <= t then
    return daterange(make_date(y - 1, split_part(p_from, '-', 1)::int, split_part(p_from, '-', 2)::int), t, '[]');
  end if;
  return null;
end $$;

create or replace function economy.pup_quests_of(p_user uuid) returns jsonb
language plpgsql stable security definer set search_path = public, economy as $$
declare
  v_day date := economy.game_day(now());
  v_from date;
  q jsonb;
  v_out jsonb := '[]'::jsonb;
  v_mem jsonb := '[]'::jsonb;
  v_ev jsonb := '[]'::jsonb;
  v_p int;
  v_goal int;
  v_done boolean;
  v_win daterange;
  k text;
  c jsonb;
begin
  select economy.game_day(s.started_at) into v_from from economy.pup_state s where s.user_id = p_user;
  v_from := coalesce(v_from, v_day);
  for q in select x from jsonb_array_elements(coalesce(economy.setting('pup_quests'), '[]'::jsonb)) x
            where coalesce((x ->> 'on')::boolean, true) and coalesce(x ->> 'phase', '1b') <> '2' loop
    continue when not economy.pup_reward_valid(q ->> 'reward');
    continue when (q ->> 'reward') ~ '^(DECO|ROOM|THEME):' and not economy.pup_kind_open(split_part(q ->> 'reward', ':', 2));
    v_p := economy.pup_count(p_user, q ->> 'kind', v_from, v_day);
    v_goal := coalesce((q ->> 'goal')::int, 1);
    v_done := exists (select 1 from economy.pup_ledger l where l.user_id = p_user and l.key = 'Q:' || (q ->> 'code'));
    v_out := v_out || jsonb_build_object('code', q ->> 'code', 'kind', q ->> 'kind', 'goal', v_goal, 'progress', least(v_p, v_goal),
                                         'reward', q ->> 'reward', 'claimed', v_done, 'claimable', not v_done and v_p >= v_goal);
  end loop;
  for k, c in select * from jsonb_each(coalesce(economy.setting('pup_mementos'), '{}'::jsonb)) loop
    continue when not economy.pup_kind_open(k);
    if c ? 'total_m' then
      v_goal := (c ->> 'total_m')::int;
      select floor(coalesce(sum(s.gps_credit_m), 0))::int into v_p from public.walk_sessions s
       where s.user_id = p_user and s.verdict in ('CLEAN', 'FLAGGED') and coalesce(s.gps_backed, false);
    else
      v_goal := (c ->> 'm')::int;
      select floor(coalesce(max(s.gps_credit_m), 0))::int into v_p from public.walk_sessions s
       where s.user_id = p_user and s.verdict in ('CLEAN', 'FLAGGED') and coalesce(s.gps_backed, false);
    end if;
    v_done := exists (select 1 from economy.pup_ledger l where l.user_id = p_user and l.key = 'MEM:' || k);
    v_mem := v_mem || jsonb_build_object('code', k, 'goal', v_goal, 'progress', least(v_p, v_goal), 'claimed', v_done,
                                         'claimable', not v_done and v_p >= v_goal,
                                         'm', (select l.n from economy.pup_ledger l where l.user_id = p_user and l.key = 'MEM:' || k));
  end loop;
  for q in select x from jsonb_array_elements(coalesce(economy.setting('pup_events'), '[]'::jsonb)) x
            where coalesce((x ->> 'on')::boolean, true) and coalesce(x ->> 'phase', '1b') <> '2' loop
    continue when not economy.pup_reward_valid(q ->> 'reward');
    continue when (q ->> 'reward') ~ '^(DECO|ROOM|THEME):' and not economy.pup_kind_open(split_part(q ->> 'reward', ':', 2));
    v_win := economy.pup_event_window(q ->> 'from', q ->> 'to', v_day);
    continue when v_win is null;
    v_p := economy.pup_count(p_user, q ->> 'kind', lower(v_win), least(upper(v_win) - 1, v_day));
    v_goal := coalesce((q ->> 'goal')::int, 1);
    v_done := exists (select 1 from economy.pup_ledger l where l.user_id = p_user and l.key = 'EV:' || (q ->> 'code') || ':' || lower(v_win));
    v_ev := v_ev || jsonb_build_object('code', q ->> 'code', 'kind', q ->> 'kind', 'goal', v_goal, 'progress', least(v_p, v_goal),
                                       'reward', q ->> 'reward', 'from', lower(v_win), 'to', upper(v_win) - 1,
                                       'claimed', v_done, 'claimable', not v_done and v_p >= v_goal);
  end loop;
  return jsonb_build_object('quests', v_out, 'mementos', v_mem, 'events', v_ev);
end $$;

-- ════════════════════════════════════════════════════════════════════
--  8. 공개 함수
-- ════════════════════════════════════════════════════════════════════
create or replace function public.pup_me() returns jsonb
language plpgsql stable security definer set search_path = public, economy as $$
declare
  v_user uuid := auth.uid();
  v_gate jsonb;
begin
  if v_user is null then
    raise exception '로그인이 필요합니다' using errcode = '28000';
  end if;
  if coalesce(economy.setting('pup_rule') #>> '{}', 'ON') <> 'ON' then
    return jsonb_build_object('on', false);
  end if;
  v_gate := economy.pup_gate(v_user);
  if v_gate is not null then
    return economy.pup_view(v_user) || v_gate;
  end if;
  return economy.pup_view_econ(v_user);
end $$;

-- 밥 주기 — 새 앱 + 새 경제면 출석(ATTEND) 받기. 새 경제인 사람이 예전 앱으로 부르면 새 경제의 출석 · 목표 열쇠와
-- 하루 경험치 상한을 함께 쓰고, 시즌을 넘기거나 마지막 단계(졸업 선물)를 주지 않는다(그것은 pup_season_start · pup_graduate 만).
-- 새 경제 밖이면 0129 규칙(예전에 새 경제였던 행이면 경험치도 맞춘다)
create or replace function public.pup_feed() returns jsonb
language plpgsql security definer set search_path = public, economy as $$
declare
  v_user uuid := auth.uid();
  v_day date := economy.game_day(now());
  v_stages int[] := economy.pup_stage_points();
  v_last int;
  v_per int := economy.pup_per_point();
  v_base int := coalesce(economy.setting_num('pup_xp_day_cap_base'), 100)::int;
  v economy.pup_state;
  se economy.pup_seasons;
  v_kind text;
  v_key text;
  v_goal boolean;
  v_before int;
  v_new jsonb;
  v_completed boolean := false;
  v_rolled boolean := false;
  v_r jsonb;
  v_ci jsonb;
  v_cap int;
  v_add int;
  v_day_before int;
  i int;
begin
  if v_user is null then
    raise exception '로그인이 필요합니다' using errcode = '28000';
  end if;
  if coalesce(economy.setting('pup_rule') #>> '{}', 'ON') <> 'ON' then
    return jsonb_build_object('on', false);
  end if;
  v_last := v_stages[array_length(v_stages, 1)];

  if economy.pup_econ_on(v_user)
     and economy.request_app_version() >= coalesce(economy.setting_num('pup_new_app_version'), 33) then
    v_new := economy.pup_lock(v_user);
    v_r := economy.pup_claim_core(v_user, 'ATTEND', v_day);
    return economy.pup_out(v_user) || jsonb_build_object(
      'fed', case when (v_r ->> 'ok')::boolean then 'MEAL' end,
      'claimed', v_r -> 'claimed',
      'reason', v_r ->> 'reason',
      'new_rewards', v_new);
  end if;

  if economy.pup_econ_on(v_user) then
    v_new := economy.pup_lock(v_user);
    select * into v from economy.pup_state s where s.user_id = v_user;
    select * into se from economy.pup_seasons x where x.user_id = v_user and x.season = v.season;
    v_goal := exists (select 1 from economy.goal_days g where g.user_id = v_user and g.day = v_day and g.met_at is not null);
    if se.season is null or se.graduated_at is not null or v.points >= v_last then
      return economy.pup_view(v_user) || jsonb_build_object('fed', null,
        'reason', case when se.graduated_at is not null or v.points >= v_last then 'grown' else 'done' end,
        'new_rewards', v_new);
    end if;
    if v.last_meal is distinct from v_day then
      v_kind := 'MEAL';
      v_key := 'M:' || v_day || ':ATTEND';
    elsif coalesce(v.last_snack, date '1970-01-01') <> v_day and v_goal then
      v_kind := 'SNACK';
      v_key := 'M:' || v_day || ':GOAL';
    end if;
    if v_kind is not null then
      insert into economy.pup_ledger (user_id, key, day) values (v_user, v_key, v_day) on conflict do nothing;
      if not found then
        v_kind := null;
      end if;
    end if;
    if v_kind is null then
      return economy.pup_view(v_user) || jsonb_build_object('fed', null,
        'reason', case when not v_goal then 'goal' else 'done' end,
        'new_rewards', v_new);
    end if;
    if v.xp_on is distinct from v_day then
      v.xp_day := 0;
      v.xp_on := v_day;
    end if;
    v_ci := economy.pup_cap_info(v_user, v_day);
    v_cap := (v_ci ->> 'cap')::int;
    v_day_before := v.xp_day;
    v_add := greatest(least(v_per, v_cap - v.xp_day, v_last * v_per - v.xp), 0);
    v.xp := v.xp + v_add;
    v.xp_day := v.xp_day + v_add;
    v_before := v.points;
    v.points := least(v.xp / v_per, v_last);
    if v_ci ->> 'tier' = 'FULL' and v_day_before <= v_base and v.xp_day > v_base and v_ci ->> 'boost_key' is not null then
      insert into economy.pup_ledger (user_id, key, day) values (v_user, v_ci ->> 'boost_key', v_day) on conflict do nothing;
    end if;
    for i in economy.pup_stage_of(v_before, v_stages) + 1 .. economy.pup_stage_of(v.points, v_stages) loop
      insert into economy.pup_ledger (user_id, key, day) values (v_user, 'STAGE:' || v.season || ':' || i, v_day) on conflict do nothing;
    end loop;
    insert into economy.pup_feeds (user_id, day, kind, season) values (v_user, v_day, v_kind, v.season) on conflict do nothing;
    update economy.pup_state set
      points = v.points, xp = v.xp, xp_day = v.xp_day, xp_on = v.xp_on,
      last_meal = case when v_kind = 'MEAL' then v_day else last_meal end,
      last_snack = case when v_kind = 'SNACK' then v_day else last_snack end,
      updated_at = now()
    where user_id = v_user;
    v_new := v_new || economy.pup_grant_due(v_user, v.season, economy.pup_stage_of(v.points, v_stages));
    return economy.pup_view(v_user) || jsonb_build_object(
      'fed', v_kind,
      'stage_before', economy.pup_stage_of(v_before, v_stages),
      'completed', false,
      'new_rewards', v_new);
  end if;

  insert into economy.pup_state (user_id) values (v_user) on conflict do nothing;
  select * into v from economy.pup_state s where s.user_id = v_user for update;
  v_goal := exists (select 1 from economy.goal_days g where g.user_id = v_user and g.day = v_day and g.met_at is not null);

  if v.last_meal is distinct from v_day then
    v_kind := 'MEAL';
    if v.points >= v_last then
      v.season := v.season + 1;
      v.points := 0;
      v.last_snack := null;
      v_rolled := true;
    end if;
  elsif coalesce(v.last_snack, date '1970-01-01') <> v_day and v_goal and v.points < v_last then
    v_kind := 'SNACK';
  end if;

  if v_kind is null then
    v_new := economy.pup_grant_due(v_user, v.season, economy.pup_stage_of(v.points, v_stages));
    return economy.pup_view(v_user) || jsonb_build_object('fed', null,
      'reason', case when v.points >= v_last then 'grown' when not v_goal then 'goal' else 'done' end,
      'new_rewards', v_new);
  end if;

  v_before := v.points;
  v.points := least(v.points + 1, v_last);
  if v_before < v_last and v.points >= v_last then
    v.seasons_done := v.seasons_done + 1;
    v_completed := true;
  end if;
  insert into economy.pup_feeds (user_id, day, kind, season) values (v_user, v_day, v_kind, v.season)
  on conflict do nothing;
  if v.econ and v_rolled then
    -- 새 경제 행: 앞 시즌을 졸업으로 남기고 새 시즌은 경험치 0 부터
    perform economy.pup_grad_mark(v_user, v.season - 1, false, false);
    insert into economy.pup_seasons (user_id, season) values (v_user, v.season) on conflict do nothing;
  end if;
  update economy.pup_state set
    season = v.season,
    points = v.points,
    last_meal = case when v_kind = 'MEAL' then v_day else last_meal end,
    last_snack = case when v_kind = 'SNACK' then v_day else v.last_snack end,
    seasons_done = v.seasons_done,
    xp = case when econ then (case when v_rolled then 0 else xp end) else xp end,
    updated_at = now()
  where user_id = v_user;
  update economy.pup_state set xp = greatest(xp, points * v_per) where user_id = v_user and econ;
  v_new := economy.pup_grant_due(v_user, v.season, economy.pup_stage_of(v.points, v_stages), v_completed and v.econ);
  if v_completed and v.econ then
    perform economy.pup_grad_mark(v_user, v.season, false, false);
  end if;
  return economy.pup_view(v_user) || jsonb_build_object(
    'fed', v_kind,
    'stage_before', economy.pup_stage_of(v_before, v_stages),
    'completed', v_completed,
    'new_rewards', v_new);
end $$;

create or replace function public.pup_visit(p_petted_on date default null) returns jsonb
language plpgsql security definer set search_path = public, economy as $$
declare
  v_user uuid := auth.uid();
  v_day date := economy.game_day(now());
  v_gate jsonb;
  v_new jsonb;
  v_last timestamptz;
  v_season int;
  v_walk jsonb;
  v_sess bigint;
begin
  if v_user is null then
    raise exception '로그인이 필요합니다' using errcode = '28000';
  end if;
  v_gate := economy.pup_gate(v_user);
  if v_gate is not null then
    return v_gate;
  end if;
  v_new := economy.pup_lock(v_user);
  select s.last_visit_at, s.season into v_last, v_season from economy.pup_state s where s.user_id = v_user;
  if v_last is not null then
    select r.id into v_sess from economy.pup_runs(v_user, economy.game_day(v_last), v_day) r
      join public.walk_sessions w on w.id = r.id
     where coalesce(w.ended_at, w.started_at) > v_last order by w.started_at desc limit 1;
    if v_sess is not null then
      v_walk := jsonb_build_object('kind', 'RUN', 'session', v_sess);
    elsif economy.game_day(v_last) < v_day
          and economy.pup_day_steps(v_user, v_day) >= economy.pup_mission_num('WALK2K', 'steps', 2000) then
      v_walk := jsonb_build_object('kind', 'WALK', 'session', null);
    end if;
  end if;
  if p_petted_on is not null and p_petted_on between v_day - 1 and v_day then
    insert into economy.pup_ledger (user_id, key, day) values (v_user, 'PET:' || p_petted_on, p_petted_on) on conflict do nothing;
    if found then
      update economy.pup_seasons set pet_days = pet_days + 1 where user_id = v_user and season = v_season;
    end if;
  end if;
  update economy.pup_state set last_visit_at = now(), updated_at = now() where user_id = v_user;
  return economy.pup_out(v_user) || jsonb_build_object('walked_since_visit', v_walk, 'new_rewards', v_new);
end $$;

create or replace function public.pup_claim(p_code text, p_day date default null) returns jsonb
language plpgsql security definer set search_path = public, economy as $$
declare
  v_user uuid := auth.uid();
  v_gate jsonb;
  v_r jsonb;
begin
  if v_user is null then
    raise exception '로그인이 필요합니다' using errcode = '28000';
  end if;
  v_gate := economy.pup_gate(v_user);
  if v_gate is not null then
    return v_gate;
  end if;
  perform economy.pup_lock(v_user);
  if p_code = 'PILE' then
    v_r := economy.pup_pile_claim(v_user);
    v_r := case when v_r is null then jsonb_build_object('ok', false, 'reason', 'not_ready')
                else jsonb_build_object('ok', true, 'claimed', v_r) end;
  else
    v_r := economy.pup_claim_core(v_user, p_code, coalesce(p_day, economy.game_day(now())));
  end if;
  return economy.pup_out(v_user) || v_r;
end $$;

create or replace function public.pup_claim_all() returns jsonb
language plpgsql security definer set search_path = public, economy as $$
declare
  v_user uuid := auth.uid();
  v_day date := economy.game_day(now());
  v_late int := greatest(coalesce(economy.setting_num('pup_late_claim_days'), 1), 0)::int;
  v_gate jsonb;
  v_out jsonb := '[]'::jsonb;
  v_r jsonb;
  m jsonb;
  d date;
begin
  if v_user is null then
    raise exception '로그인이 필요합니다' using errcode = '28000';
  end if;
  v_gate := economy.pup_gate(v_user);
  if v_gate is not null then
    return v_gate;
  end if;
  perform economy.pup_lock(v_user);
  for m in select x from jsonb_array_elements(coalesce(economy.setting('pup_missions'), '[]'::jsonb)) x
            where coalesce((x ->> 'on')::boolean, true) loop
    for d in select generate_series(v_day - v_late, v_day, interval '1 day')::date order by 1 loop
      continue when (m ->> 'code' = 'ATTEND' or coalesce((m ->> 'week')::boolean, false)) and d <> v_day;
      v_r := economy.pup_claim_core(v_user, m ->> 'code', d);
      if (v_r ->> 'ok')::boolean then
        v_out := v_out || (v_r -> 'claimed');
      end if;
    end loop;
  end loop;
  v_r := economy.pup_pile_claim(v_user);
  if v_r is not null then
    v_out := v_out || v_r;
  end if;
  return economy.pup_out(v_user) || jsonb_build_object('ok', true, 'claimed', v_out);
end $$;

create or replace function public.pup_eat(p_count int, p_req uuid) returns jsonb
language plpgsql security definer set search_path = public, economy as $$
declare
  v_user uuid := auth.uid();
  v_day date := economy.game_day(now());
  v_fill int := greatest(coalesce(economy.setting_num('pup_food_fill'), 20), 1)::int;
  v_max int := coalesce(economy.setting_num('pup_fullness_max'), 100)::int;
  v_gate jsonb;
  v economy.pup_state;
  v_n int;
  v_was int;
begin
  if v_user is null then
    raise exception '로그인이 필요합니다' using errcode = '28000';
  end if;
  v_gate := economy.pup_gate(v_user);
  if v_gate is not null then
    return v_gate;
  end if;
  if p_req is null then
    raise exception '요청 번호가 필요합니다' using errcode = '22023';
  end if;
  perform economy.pup_lock(v_user);
  select l.n into v_was from economy.pup_ledger l where l.user_id = v_user and l.key = 'EAT:' || p_req;
  if found then
    return economy.pup_out(v_user) || jsonb_build_object('ok', true, 'replay', true, 'ate', jsonb_build_object('n', v_was));
  end if;
  select * into v from economy.pup_state s where s.user_id = v_user;
  v_n := least(greatest(coalesce(p_count, 0), 0), v.food, ceil(greatest(v_max - v.fullness, 0)::numeric / v_fill)::int);
  if v_n <= 0 then
    return economy.pup_out(v_user) || jsonb_build_object('ok', false,
      'reason', case when v.food <= 0 then 'no_food' when v.fullness >= v_max then 'full' else 'bad_count' end);
  end if;
  insert into economy.pup_ledger (user_id, key, day, food, fullness, n)
  values (v_user, 'EAT:' || p_req, v_day, -v_n, least(v_max, v.fullness + v_n * v_fill) - v.fullness, v_n);
  update economy.pup_state set food = food - v_n, fullness = least(v_max, fullness + v_n * v_fill), updated_at = now()
   where user_id = v_user;
  return economy.pup_out(v_user) || jsonb_build_object('ok', true, 'ate', jsonb_build_object('n', v_n));
end $$;

create or replace function public.pup_play(p_count int, p_req uuid) returns jsonb
language plpgsql security definer set search_path = public, economy as $$
declare
  v_user uuid := auth.uid();
  v_day date := economy.game_day(now());
  v_stages int[] := economy.pup_stage_points();
  v_per int := economy.pup_per_point();
  v_xp1 int := economy.pup_cfg_int('pup_play', 'xp', 10);
  v_xp2 int := economy.pup_cfg_int('pup_play', 'xp_full', 20);
  v_cost int := economy.pup_cfg_int('pup_play', 'cost', 10);
  v_base int := coalesce(economy.setting_num('pup_xp_day_cap_base'), 100)::int;
  v_gate jsonb;
  s economy.pup_state;
  se economy.pup_seasons;
  v_ci jsonb;
  v_cap int;
  v_last int;
  v_add int;
  v_got int := 0;
  v_n int := 0;
  v_dbl int := 0;
  v_was record;
  v_day_before int;
  v_stage_before int;
  v_stage_after int;
  v_new jsonb;
  i int;
begin
  if v_user is null then
    raise exception '로그인이 필요합니다' using errcode = '28000';
  end if;
  v_gate := economy.pup_gate(v_user);
  if v_gate is not null then
    return v_gate;
  end if;
  if p_req is null then
    raise exception '요청 번호가 필요합니다' using errcode = '22023';
  end if;
  perform economy.pup_lock(v_user);
  select l.n, l.xp, l.fullness into v_was from economy.pup_ledger l where l.user_id = v_user and l.key = 'PLAY:' || p_req;
  if found then
    return economy.pup_out(v_user) || jsonb_build_object('ok', true, 'replay', true,
      'played', jsonb_build_object('n', v_was.n, 'doubled', -v_was.fullness / greatest(v_cost, 1), 'xp', v_was.xp));
  end if;
  select * into s from economy.pup_state x where x.user_id = v_user;
  select * into se from economy.pup_seasons x where x.user_id = v_user and x.season = s.season;
  if se.season is null or se.graduated_at is not null then
    return economy.pup_out(v_user) || jsonb_build_object('ok', false, 'reason', 'no_season');
  end if;
  if s.xp_on is distinct from v_day then
    s.xp_day := 0;
    s.xp_on := v_day;
  end if;
  v_ci := economy.pup_cap_info(v_user, v_day);
  v_cap := (v_ci ->> 'cap')::int;
  v_last := v_stages[array_length(v_stages, 1)] * v_per;
  v_day_before := s.xp_day;
  v_stage_before := economy.pup_stage_of(s.points, v_stages);
  while v_n < least(greatest(coalesce(p_count, 0), 0), 50) and s.ball > 0 and s.xp_day < v_cap and s.xp < v_last loop
    if s.fullness >= v_cost then
      v_add := v_xp2;
      s.fullness := s.fullness - v_cost;
      v_dbl := v_dbl + 1;
    else
      v_add := v_xp1;
    end if;
    v_add := least(v_add, v_cap - s.xp_day, v_last - s.xp);
    s.xp := s.xp + v_add;
    s.xp_day := s.xp_day + v_add;
    s.ball := s.ball - 1;
    v_got := v_got + v_add;
    v_n := v_n + 1;
  end loop;
  if v_n = 0 then
    return economy.pup_out(v_user) || jsonb_build_object('ok', false, 'reason',
      case when s.xp >= v_last then 'grown'
           when s.ball <= 0 then 'no_ball'
           when s.xp_day >= v_cap and v_ci ->> 'tier' = 'BASE' then 'base_cap'
           when s.xp_day >= v_cap then 'cap'
           else 'bad_count' end);
  end if;
  s.points := least(s.xp / v_per, v_stages[array_length(v_stages, 1)]);
  insert into economy.pup_ledger (user_id, key, day, ball, xp, fullness, n)
  values (v_user, 'PLAY:' || p_req, v_day, -v_n, v_got, -v_cost * v_dbl, v_n);
  if v_ci ->> 'tier' = 'FULL' and v_day_before <= v_base and s.xp_day > v_base and v_ci ->> 'boost_key' is not null then
    insert into economy.pup_ledger (user_id, key, day) values (v_user, v_ci ->> 'boost_key', v_day) on conflict do nothing;
  end if;
  v_stage_after := economy.pup_stage_of(s.points, v_stages);
  for i in v_stage_before + 1 .. v_stage_after loop
    insert into economy.pup_ledger (user_id, key, day) values (v_user, 'STAGE:' || s.season || ':' || i, v_day) on conflict do nothing;
  end loop;
  update economy.pup_state set ball = s.ball, xp = s.xp, xp_day = s.xp_day, xp_on = s.xp_on, fullness = s.fullness,
         points = s.points, updated_at = now()
   where user_id = v_user;
  update economy.pup_seasons set plays = plays + v_n where user_id = v_user and season = s.season;
  v_new := economy.pup_grant_due(v_user, s.season, v_stage_after);
  return economy.pup_out(v_user) || jsonb_build_object('ok', true,
    'played', jsonb_build_object('n', v_n, 'doubled', v_dbl, 'xp', v_got),
    'stage_before', v_stage_before,
    'new_rewards', v_new,
    'reached_last', s.xp >= v_last,
    'cap_tier', v_ci ->> 'tier');
end $$;

create or replace function public.pup_season_start(p_name text, p_gift text) returns jsonb
language plpgsql security definer set search_path = public, economy as $$
declare
  v_user uuid := auth.uid();
  v_day date := economy.game_day(now());
  v_gate jsonb;
  v economy.pup_state;
  se economy.pup_seasons;
  v_reason text;
  v_season int;
  v_planned text;
  v_created timestamptz;
  t text;
  v_min int := greatest(coalesce(economy.setting_num('pup_gift_box_min_days'), 0), 0)::int;
  v_meet text;
begin
  if v_user is null then
    raise exception '로그인이 필요합니다' using errcode = '28000';
  end if;
  v_gate := economy.pup_gate(v_user);
  if v_gate is not null then
    return v_gate;
  end if;
  perform economy.pup_lock(v_user);
  select * into v from economy.pup_state x where x.user_id = v_user;
  select * into se from economy.pup_seasons x where x.user_id = v_user and x.season = v.season;
  if se.season is not null and se.graduated_at is null then
    return economy.pup_out(v_user) || jsonb_build_object('ok', false, 'reason', 'not_ready');
  end if;
  v_reason := economy.pup_name_reason(p_name);
  if v_reason is not null then
    return economy.pup_out(v_user) || jsonb_build_object('ok', false, 'reason', v_reason);
  end if;
  if p_gift is null or not (coalesce(economy.setting('pup_gift_options'), '{}'::jsonb) ? p_gift)
     or p_gift not in ('BOX', 'PACK', 'DECO') then
    return economy.pup_out(v_user) || jsonb_build_object('ok', false, 'reason', 'bad_gift');
  end if;
  if p_gift = 'BOX' and v_min > 0 then
    select p.created_at into v_created from public.profiles p where p.id = v_user;
    if coalesce(v_created, now()) > now() - make_interval(days => v_min) then
      return economy.pup_out(v_user) || jsonb_build_object('ok', false, 'reason', 'box_days',
        'box_ready_at', coalesce(v_created, now()) + make_interval(days => v_min));
    end if;
  end if;
  if p_gift = 'DECO' then
    for t in select jsonb_array_elements_text(coalesce(economy.setting('pup_gift_deco_order'), '[]'::jsonb)) loop
      if t like 'SET:%' then
        if exists (select 1 from jsonb_array_elements_text(economy.setting('pup_deco_sets') -> substr(t, 5)) c
                    where economy.pup_kind_open(c)
                      and not exists (select 1 from economy.pup_deco_owned o where o.user_id = v_user and o.code = c)) then
          v_planned := t; exit;
        end if;
      elsif economy.pup_kind_open(t) and not exists (select 1 from economy.pup_deco_owned o where o.user_id = v_user and o.code = t) then
        v_planned := 'DECO:' || t; exit;
      end if;
    end loop;
    v_planned := coalesce(v_planned, economy.setting('pup_gift_deco_none') #>> '{}');
  end if;
  v_season := case when se.season is null then v.season else v.season + 1 end;
  if v_season <> v.season then
    -- 하루 경험치(xp_day · xp_on)는 시즌을 바꿔도 그대로 — 새 날만 0 부터
    update economy.pup_state set season = v_season, points = 0, xp = 0, last_snack = null, updated_at = now()
     where user_id = v_user;
  end if;
  insert into economy.pup_seasons (user_id, season, name, gift, gift_reward_planned)
  values (v_user, v_season, btrim(p_name), p_gift, v_planned);
  update economy.pup_state set name = btrim(p_name), started_at = least(started_at, now()), updated_at = now() where user_id = v_user;
  if v_season = 1 then
    insert into economy.pup_ledger (user_id, key, day) values (v_user, 'FIRST_MEET', v_day) on conflict do nothing;
    if found then
      v_meet := coalesce(economy.setting('pup_first_meet_gift') #>> '{}', '');
      perform economy.pup_give(v_user, 'PUP:FIRST_MEET', v_meet, v_day);
    end if;
  end if;
  insert into economy.pup_deco_owned (user_id, code, source)
  select v_user, k.code, 'START' from economy.pup_deco_kinds k where k.code = 'CAL' and k.enabled
  on conflict do nothing;
  return economy.pup_out(v_user) || jsonb_build_object('ok', true, 'season', v_season);
end $$;

create or replace function public.pup_rename(p_name text) returns jsonb
language plpgsql security definer set search_path = public, economy as $$
declare
  v_user uuid := auth.uid();
  v_gate jsonb;
  v_reason text;
  v_season int;
begin
  if v_user is null then
    raise exception '로그인이 필요합니다' using errcode = '28000';
  end if;
  v_gate := economy.pup_gate(v_user);
  if v_gate is not null then
    return v_gate;
  end if;
  perform economy.pup_lock(v_user);
  v_reason := economy.pup_name_reason(p_name);
  if v_reason is not null then
    return economy.pup_out(v_user) || jsonb_build_object('ok', false, 'reason', v_reason);
  end if;
  select s.season into v_season from economy.pup_state s where s.user_id = v_user;
  if not exists (select 1 from economy.pup_seasons x where x.user_id = v_user and x.season = v_season) then
    return economy.pup_out(v_user) || jsonb_build_object('ok', false, 'reason', 'no_season');
  end if;
  update economy.pup_state set name = btrim(p_name), updated_at = now() where user_id = v_user;
  update economy.pup_seasons set name = btrim(p_name) where user_id = v_user and season = v_season and graduated_at is null;
  return economy.pup_out(v_user) || jsonb_build_object('ok', true);
end $$;

create or replace function public.pup_graduate() returns jsonb
language plpgsql security definer set search_path = public, economy as $$
declare
  v_user uuid := auth.uid();
  v_n int := array_length(economy.pup_stage_points(), 1);
  v_gate jsonb;
  v economy.pup_state;
  se economy.pup_seasons;
  v_g jsonb;
  v_sub boolean;
begin
  if v_user is null then
    raise exception '로그인이 필요합니다' using errcode = '28000';
  end if;
  v_gate := economy.pup_gate(v_user);
  if v_gate is not null then
    return v_gate;
  end if;
  perform economy.pup_lock(v_user);
  select * into v from economy.pup_state x where x.user_id = v_user;
  select * into se from economy.pup_seasons x where x.user_id = v_user and x.season = v.season;
  if se.season is null then
    return economy.pup_out(v_user) || jsonb_build_object('ok', false, 'reason', 'no_season');
  end if;
  if se.graduated_at is null then
    if v.points < economy.pup_last_points() then
      return economy.pup_out(v_user) || jsonb_build_object('ok', false, 'reason', 'not_ready');
    end if;
    v_g := economy.pup_grant_due(v_user, v.season, v_n, true);
    if not exists (select 1 from economy.pup_rewards r where r.user_id = v_user and r.season = v.season and r.stage = v_n) then
      return economy.pup_out(v_user) || jsonb_build_object('ok', false, 'reason', 'account_new');
    end if;
    v_sub := coalesce((select bool_or((x ->> 'substituted')::boolean) from jsonb_array_elements(v_g) x
                        where (x ->> 'stage')::int = v_n), false);
    perform economy.pup_grad_mark(v_user, v.season, true, v_sub);
    select * into se from economy.pup_seasons x where x.user_id = v_user and x.season = v.season;
    return economy.pup_out(v_user) || jsonb_build_object('ok', true,
      'gift', jsonb_build_object('code', se.gift, 'reward', se.gift_reward, 'got', true, 'substituted', se.gift_substituted,
                                 'placed', (select x -> 'placed' from jsonb_array_elements(v_g) x where (x ->> 'stage')::int = v_n limit 1)));
  end if;
  return economy.pup_out(v_user) || jsonb_build_object('ok', true, 'replay', true,
    'gift', jsonb_build_object('code', se.gift, 'reward', se.gift_reward, 'got', true, 'substituted', se.gift_substituted, 'placed', null));
end $$;

create or replace function public.pup_week_claim(p_monday date, p_n int) returns jsonb
language plpgsql security definer set search_path = public, economy as $$
declare
  v_user uuid := auth.uid();
  v_day date := economy.game_day(now());
  v_mon date := economy.game_week(economy.game_day(now()));
  v_gate jsonb;
  v_reward text;
  v_key text;
  v_g jsonb;
begin
  if v_user is null then
    raise exception '로그인이 필요합니다' using errcode = '28000';
  end if;
  v_gate := economy.pup_gate(v_user);
  if v_gate is not null then
    return v_gate;
  end if;
  perform economy.pup_lock(v_user);
  v_reward := economy.setting('pup_week_rewards') ->> p_n::text;
  if v_reward is null or not economy.pup_reward_valid(v_reward) then
    return economy.pup_out(v_user) || jsonb_build_object('ok', false, 'reason', 'bad_n');
  end if;
  -- 지난주 보상은 다음 주 월요일에만
  if p_monday is null or p_monday <> economy.game_week(p_monday)
     or not (p_monday = v_mon or (p_monday = v_mon - 7 and v_day = v_mon)) then
    return economy.pup_out(v_user) || jsonb_build_object('ok', false, 'reason', 'late');
  end if;
  v_key := 'W:' || p_monday || ':' || p_n;
  if exists (select 1 from economy.pup_ledger l where l.user_id = v_user and l.key = v_key) then
    return economy.pup_out(v_user) || jsonb_build_object('ok', false, 'reason', 'done');
  end if;
  if economy.pup_stamps(v_user, p_monday) < p_n then
    return economy.pup_out(v_user) || jsonb_build_object('ok', false, 'reason', 'not_ready');
  end if;
  insert into economy.pup_ledger (user_id, key, day, food, ball)
  values (v_user, v_key, v_day, economy.pup_reward_fb(v_reward, 'FOOD'), economy.pup_reward_fb(v_reward, 'BALL'));
  v_g := economy.pup_give(v_user, 'PUPW:' || p_monday || ':' || p_n, v_reward, v_day);
  return economy.pup_out(v_user) || jsonb_build_object('ok', true, 'claimed', jsonb_build_object(
    'code', 'WEEK:' || p_monday || ':' || p_n, 'day', v_day,
    'food', economy.pup_reward_fb(v_reward, 'FOOD'), 'ball', economy.pup_reward_fb(v_reward, 'BALL'),
    'reward', v_reward, 'placed', v_g -> 'placed'));
end $$;

create or replace function public.pup_quests() returns jsonb
language plpgsql stable security definer set search_path = public, economy as $$
declare
  v_user uuid := auth.uid();
  v_gate jsonb;
begin
  if v_user is null then
    raise exception '로그인이 필요합니다' using errcode = '28000';
  end if;
  v_gate := economy.pup_gate(v_user);
  if v_gate is not null then
    return v_gate;
  end if;
  return jsonb_build_object('on', true, 'economy', true) || economy.pup_quests_of(v_user);
end $$;

create or replace function public.pup_quest_claim(p_code text) returns jsonb
language plpgsql security definer set search_path = public, economy as $$
declare
  v_user uuid := auth.uid();
  v_day date := economy.game_day(now());
  v_gate jsonb;
  v_list jsonb;
  q jsonb;
  v_key text;
  v_reward text;
  v_m int;
  v_g jsonb;
  c jsonb;
begin
  if v_user is null then
    raise exception '로그인이 필요합니다' using errcode = '28000';
  end if;
  v_gate := economy.pup_gate(v_user);
  if v_gate is not null then
    return v_gate;
  end if;
  perform economy.pup_lock(v_user);
  v_list := economy.pup_quests_of(v_user);
  select x into q from jsonb_array_elements(v_list -> 'quests') x where x ->> 'code' = p_code;
  if q is not null then
    v_key := 'Q:' || p_code;
    v_reward := q ->> 'reward';
  else
    select x into q from jsonb_array_elements(v_list -> 'events') x where x ->> 'code' = p_code;
    if q is not null then
      v_key := 'EV:' || p_code || ':' || (q ->> 'from');
      v_reward := q ->> 'reward';
    else
      select x into q from jsonb_array_elements(v_list -> 'mementos') x where x ->> 'code' = p_code;
      if q is not null then
        v_key := 'MEM:' || p_code;
        v_reward := 'DECO:' || p_code;
      end if;
    end if;
  end if;
  if q is null then
    return economy.pup_out(v_user) || jsonb_build_object('ok', false, 'reason', 'unknown');
  end if;
  if (q ->> 'claimed')::boolean then
    return economy.pup_out(v_user) || jsonb_build_object('ok', false, 'reason', 'done');
  end if;
  if not (q ->> 'claimable')::boolean then
    return economy.pup_out(v_user) || jsonb_build_object('ok', false, 'reason', 'not_ready');
  end if;
  if v_key like 'MEM:%' then
    -- 기념품: 기준을 처음 넘은 그 러닝의 거리(미터) — 받은 뒤 바뀌지 않는다
    c := economy.setting('pup_mementos') -> p_code;
    if c ? 'total_m' then
      v_m := (c ->> 'total_m')::int;
    else
      select floor(s.gps_credit_m)::int into v_m from public.walk_sessions s
       where s.user_id = v_user and s.verdict in ('CLEAN', 'FLAGGED') and coalesce(s.gps_backed, false)
         and s.gps_credit_m >= (c ->> 'm')::int
       order by s.started_at limit 1;
    end if;
  end if;
  insert into economy.pup_ledger (user_id, key, day, food, ball, n)
  values (v_user, v_key, v_day, economy.pup_reward_fb(v_reward, 'FOOD'), economy.pup_reward_fb(v_reward, 'BALL'), coalesce(v_m, 0))
  on conflict do nothing;
  if not found then
    return economy.pup_out(v_user) || jsonb_build_object('ok', false, 'reason', 'done');
  end if;
  v_g := economy.pup_give(v_user, 'PUPQ:' || substr(v_key, 1, 60), v_reward, v_day);
  return economy.pup_out(v_user) || jsonb_build_object('ok', true, 'claimed', jsonb_build_object(
    'code', p_code, 'day', v_day,
    'food', economy.pup_reward_fb(v_reward, 'FOOD'), 'ball', economy.pup_reward_fb(v_reward, 'BALL'),
    'reward', v_reward, 'placed', v_g -> 'placed', 'm', v_m));
end $$;

create or replace function economy.pup_kind_class(p_code text) returns text
language sql stable security definer set search_path = public, economy as $$
  select case k.slot when 'ROOM' then 'ROOM' when 'SHELF' then 'ROOM' when 'THEME' then 'THEME' else 'DECO' end
    from economy.pup_deco_kinds k where k.code = p_code
$$;

create or replace function public.pup_exchange(p_code text, p_req uuid) returns jsonb
language plpgsql security definer set search_path = public, economy as $$
declare
  v_user uuid := auth.uid();
  v_day date := economy.game_day(now());
  v_gate jsonb;
  v_price int;
  v_ball int;
  v_was text;
  v_placed jsonb;
begin
  if v_user is null then
    raise exception '로그인이 필요합니다' using errcode = '28000';
  end if;
  v_gate := economy.pup_gate(v_user);
  if v_gate is not null then
    return v_gate;
  end if;
  if p_req is null then
    raise exception '요청 번호가 필요합니다' using errcode = '22023';
  end if;
  perform economy.pup_lock(v_user);
  select substr(l.key, length('XQ:' || p_req || ':') + 1) into v_was from economy.pup_ledger l
   where l.user_id = v_user and l.key like 'XQ:' || p_req || ':%';
  if found then
    return economy.pup_out(v_user) || jsonb_build_object('ok', true, 'replay', true,
      'got', jsonb_build_object('code', v_was, 'kind', economy.pup_kind_class(v_was), 'placed', null));
  end if;
  v_price := (economy.setting('pup_exchange') ->> p_code)::int;
  if v_price is null or v_price < 0 or not economy.pup_kind_open(p_code) then
    return economy.pup_out(v_user) || jsonb_build_object('ok', false, 'reason', 'unknown');
  end if;
  if exists (select 1 from economy.pup_deco_owned o where o.user_id = v_user and o.code = p_code) then
    return economy.pup_out(v_user) || jsonb_build_object('ok', false, 'reason', 'owned');
  end if;
  select s.ball into v_ball from economy.pup_state s where s.user_id = v_user;
  if v_ball < v_price then
    return economy.pup_out(v_user) || jsonb_build_object('ok', false, 'reason', 'short');
  end if;
  insert into economy.pup_ledger (user_id, key, day, ball) values (v_user, 'X:' || p_code, v_day, -v_price) on conflict do nothing;
  if not found then
    return economy.pup_out(v_user) || jsonb_build_object('ok', false, 'reason', 'owned');
  end if;
  insert into economy.pup_ledger (user_id, key, day) values (v_user, 'XQ:' || p_req || ':' || p_code, v_day);
  update economy.pup_state set ball = ball - v_price, updated_at = now() where user_id = v_user;
  insert into economy.pup_deco_owned (user_id, code, source) values (v_user, p_code, 'SHOP');
  v_placed := economy.pup_autoplace(v_user, p_code);
  return economy.pup_out(v_user) || jsonb_build_object('ok', true,
    'got', jsonb_build_object('code', p_code, 'kind', economy.pup_kind_class(p_code), 'placed', v_placed));
end $$;

-- 꾸미기 목록(0141 이 칸을 늘려 다시 정의한다)
create or replace function public.pup_deco_list() returns jsonb
language plpgsql stable security definer set search_path = public, economy as $$
declare
  v_user uuid := auth.uid();
  v_gate jsonb;
begin
  if v_user is null then
    raise exception '로그인이 필요합니다' using errcode = '28000';
  end if;
  v_gate := economy.pup_gate(v_user);
  if v_gate is not null then
    return v_gate;
  end if;
  return jsonb_build_object('on', true, 'economy', true, 'items', coalesce((
    select jsonb_agg(jsonb_build_object('code', k.code, 'slot', k.slot, 'owned', o.code is not null, 'source', o.source,
                                        'placed', coalesce(o.placed, false),
                                        'price', (economy.setting('pup_exchange') ->> k.code)::int) order by k.sort, k.code)
      from economy.pup_deco_kinds k
      left join economy.pup_deco_owned o on o.user_id = v_user and o.code = k.code
     where economy.pup_kind_open(k.code)), '[]'::jsonb));
end $$;

-- 입히기 · 벗기기(p_code null) · 선반과 방에 놓기(0141 이 색 · 얼굴 칸 · 자리 놓기로 다시 정의한다)
create or replace function public.pup_deco_wear(p_slot text, p_code text, p_color int default 1) returns jsonb
language plpgsql security definer set search_path = public, economy as $$
declare
  v_user uuid := auth.uid();
  v_gate jsonb;
  v_slot text;
begin
  if v_user is null then
    raise exception '로그인이 필요합니다' using errcode = '28000';
  end if;
  v_gate := economy.pup_gate(v_user);
  if v_gate is not null then
    return v_gate;
  end if;
  perform economy.pup_lock(v_user);
  if p_slot not in ('HEAD', 'NECK', 'SHELF', 'ROOM') then
    return economy.pup_out(v_user) || jsonb_build_object('ok', false, 'reason', 'bad_slot');
  end if;
  if p_code is not null then
    if not exists (select 1 from economy.pup_deco_owned o where o.user_id = v_user and o.code = p_code) then
      return economy.pup_out(v_user) || jsonb_build_object('ok', false, 'reason', 'not_owned');
    end if;
    select k.slot into v_slot from economy.pup_deco_kinds k where k.code = p_code;
    if v_slot is distinct from p_slot then
      return economy.pup_out(v_user) || jsonb_build_object('ok', false, 'reason', 'bad_slot');
    end if;
  end if;
  if p_slot = 'HEAD' then
    update economy.pup_state set deco_head = p_code, updated_at = now() where user_id = v_user;
  elsif p_slot = 'NECK' then
    update economy.pup_state set deco_neck = p_code, updated_at = now() where user_id = v_user;
  elsif p_code is not null then
    update economy.pup_deco_owned set placed = not placed where user_id = v_user and code = p_code;
  end if;
  return economy.pup_out(v_user) || jsonb_build_object('ok', true);
end $$;

create or replace function public.pup_album() returns jsonb
language plpgsql stable security definer set search_path = public, economy as $$
declare
  v_user uuid := auth.uid();
  v_gate jsonb;
begin
  if v_user is null then
    raise exception '로그인이 필요합니다' using errcode = '28000';
  end if;
  v_gate := economy.pup_gate(v_user);
  if v_gate is not null then
    return v_gate;
  end if;
  return jsonb_build_object('on', true, 'economy', true,
    'seasons', coalesce((select jsonb_agg((to_jsonb(s) - 'user_id') || jsonb_build_object(
                 'stages', coalesce((select jsonb_agg(jsonb_build_object('stage', split_part(l.key, ':', 3)::int, 'at', l.created_at)
                                                      order by split_part(l.key, ':', 3)::int)
                                       from economy.pup_ledger l where l.user_id = v_user and l.key like 'STAGE:' || s.season || ':%'), '[]'::jsonb))
               order by s.season) from economy.pup_seasons s where s.user_id = v_user), '[]'::jsonb),
    'badges', coalesce((select jsonb_agg(jsonb_build_object('season', s.season, 'name', s.name, 'at', s.graduated_at) order by s.season)
                          from economy.pup_seasons s where s.user_id = v_user and s.graduated_at is not null), '[]'::jsonb),
    'seasons_done', coalesce((select x.seasons_done from economy.pup_state x where x.user_id = v_user), 0));
end $$;

-- ════════════════════════════════════════════════════════════════════
--  9. 운영자 손잡이 — 0122 목록 + 스댕이 다섯
-- ════════════════════════════════════════════════════════════════════
create or replace function economy.ops_setting_rule(p_key text, out kind text, out lo numeric, out hi numeric, out label text)
returns record language sql immutable as $$
  select r.kind, r.lo, r.hi, r.label from (values
    ('points_per_step', 'num', 0.001, 0.05, '걸음당 SUP(효율 100 기준)'),
    ('repair_share', 'num', 0.1, 0.9, '수리비 = 걸어서 버는 돈의 몫'),
    ('reward_luck', 'luck', 0.3, 2.0, '보상 운 [가장 작게, 가장 자주, 가장 크게]'),
    ('wear_luck', 'luck', 0.3, 2.5, '닳는 양 운 [가장 작게, 가장 자주, 가장 크게]'),
    ('free_repair_hours', 'num', 0, 720, '무료 수리 간격(시간, 0 = 끔)'),
    ('boost_shop_enabled', 'bool', null, null, '부스터 판매'),
    ('daily_earn_cap', 'num', 100, 100000, '하루 적립 상한(가운데 일반 신발 기준)'),
    ('no_gps_daily_cap', 'num', 0, 10000, '경로 없는 러닝 하루 상한'),
    ('upload_daily_cap', 'num', 100, 200000, '하루에 올릴 수 있는 적립 상한(가운데 일반 기준)'),
    ('daily_free_draws', 'num', 0, 10, '하루 출석 상자'),
    ('run_box_steps', 'steps', 100, 100000, '러닝 상자 걸음(오늘 보상 걸음)'),
    ('weekly_box_steps', 'num', 0, 1000000, '주간 상급 상자 걸음(0 = 끔)'),
    ('streak_box_days', 'num', 0, 60, '연속 목표 상급 상자 날 수(0 = 끔)'),
    ('box_price', 'num', 0, 100000, '상자 값(SUP, 0 = 안 팜)'),
    ('box_daily_buy', 'num', 0, 50, '상자 하루 살 수 있는 수'),
    ('premium_box_price', 'num', 0, 1000000, '상급 상자 값(SUP, 0 = 안 팜)'),
    ('premium_box_weekly_buy', 'num', 0, 50, '상급 상자 한 주 살 수 있는 수'),
    ('forge_material_min_durability', 'num', 0, 100, '예전 강화(예전 앱) 재료 최소 내구도(%)'),
    ('app_current_version_code', 'num', 1, 999, '아이템 가방이 있는 앱 판(이 번호부터)'),
    ('forge_xp_step', 'num', 1.5, 6, '강화 경험치: 등급 한 칸의 값(배)'),
    ('forge_xp_need', 'num', 1, 3.2, '강화 경험치: Lv1 통의 크기(일반 켤레)'),
    ('forge_xp_spec', 'pair', 0.3, 2, '강화 경험치: 재료 스펙 [가장 낮게, 가장 높게]'),
    ('forge_xp_crit_chance', 'num', 0, 0.5, '강화 경험치: 대성공 확률'),
    ('forge_xp_crit_mult', 'num', 1, 5, '강화 경험치: 대성공 배수'),
    ('forge_xp_inherit', 'num', 0, 1, '강화 경험치: 강화한 재료가 물려주는 몫'),
    ('forge_xp_sup_per_unit', 'num', 1, 1000, '강화 경험치: 일반 1켤레값(SUP — 닳은 재료의 수리비를 이것으로 나눠 뺀다)'),
    ('forge_xp_max_materials', 'num', 1, 20, '강화 경험치: 한 번에 넣는 최대 켤레'),
    ('goal_min', 'num', 1000, 20000, '하루 목표 가장 낮게(걸음)'),
    ('goal_max', 'num', 4000, 100000, '하루 목표 가장 높게(걸음)'),
    ('goal_default', 'num', 1000, 100000, '새 사용자 하루 목표(걸음)'),
    ('worn_rate', 'num', 0, 0.45, '다 닳은 신발의 적립 비율(0 = 적립 없음 · 걸음도 안 셈, 0.45 를 넘기면 수리하지 않는 쪽이 이득)'),
    ('eff_wear_exp', 'num', 0, 1, '효율 포인트가 닳는 속도를 올리는 세기(0 = 끔, 1 = 버는 속도만큼)'),
    ('eff_energy_exp', 'num', 0, 1, '효율 포인트가 에너지 소모를 올리는 세기(0 = 끔, 1 = 버는 속도만큼)'),
    ('energy_per_level', 'num', 0, 5, '레벨마다 늘어나는 하루 에너지(가진 신발 중 최고 레벨 기준)'),
    ('forge_xp_level_growth', 'num', 0, 0.33, '강화 경험치: 통이 레벨마다 커지는 몫(Lv1 통의 배)'),
    ('together_min_minutes', 'num', 3, 60, '함께 달린 사람: 그 방에서 달린 시간(분) 이상'),
    ('together_min_steps', 'num', 0, 10000, '함께 달린 사람: 경로로 확인된 걸음 이상'),
    ('daily_max_hour_mult', 'num', 1, 20, '하루 최대 SUP = 그 신발 1시간 값 × 이 값'),
    ('together_goal_share', 'num', 0, 1, '함께 달린 사람: 목표 거리의 몫 이상(0.5 = 절반)'),
    ('app_min_version_code', 'num', 0, 999, '이 판보다 낮은 앱은 업데이트해야 쓴다(스토어 번호 · 0 = 끔)'),
    ('crew_blend_share', 'num', 0, 0.5, '크루 러닝 효율 가운데 함께 달린 크루원 평균의 몫(0.2 = 내 신발 8 : 평균 2 · 0 = 끔)'),
    ('runner_level_steps', 'num', 10000, 100000, '러너 레벨: 한 레벨에 필요한 러닝 걸음(낮추면 지난 걸음으로 상자가 나가 되돌릴 수 없어 10,000 아래로는 못 내린다)'),
    ('runner_energy_base', 'num', 1, 30, '러너 레벨: Lv1 하루 에너지(1 = 600보 · 5.5 = 약 20분)'),
    ('runner_energy_per_level', 'num', 0, 3, '러너 레벨: 레벨마다 늘어나는 하루 에너지(0.55 = 약 2분)'),
    ('runner_energy_cap', 'num', 1, 60, '러너 레벨: 하루 에너지 가장 많이(10 = 약 36분 · 0121 전과 같다 — 대격변과 함께 16.5 = 약 60분)'),
    ('pup_economy_rule', 'choice', null, null, '스댕이 키우기 경제(OFF · TEST · ON)'),
    ('pup_xp_day_cap', 'num', 0, 1000, '스댕이 키우기: 활동한 날 경험치 상한'),
    ('pup_xp_day_cap_base', 'num', 0, 1000, '스댕이 키우기: 활동 없는 날 경험치 상한'),
    ('pup_gift_box_min_days', 'num', 0, 365, '스댕이 키우기: 졸업 선물 상자를 고를 수 있는 가입 일수(0 = 늘)'),
    ('pup_stage_rewards', 'rewards', null, null, '스댕이 키우기: 단계 보상(단계 번호 → 보상 글)')
  ) r(key, kind, lo, hi, label) where r.key = p_key
$$;

create or replace function public.ops_economy_set(p_token text, p_setting text, p_value jsonb, p_confirm text default null)
returns jsonb
language plpgsql security definer set search_path = public, economy as $$
declare
  v_session economy.ops_sessions := economy.ops_session_of(p_token);
  r record;
  v_refuse jsonb;
  v_old jsonb;
  v_ok boolean := false;
begin
  select * into r from economy.ops_setting_rule(p_setting);
  if r.kind is null then
    return jsonb_build_object('ok', false, 'code', 'key', 'message', '여기서 바꿀 수 없는 설정입니다');
  end if;
  if p_value is null then
    v_ok := false;
  elsif r.kind = 'bool' then
    v_ok := jsonb_typeof(p_value) = 'boolean';
  elsif r.kind = 'num' then
    v_ok := jsonb_typeof(p_value) = 'number' and (p_value #>> '{}')::numeric between r.lo and r.hi;
  elsif r.kind = 'luck' then
    v_ok := jsonb_typeof(p_value) = 'array' and jsonb_array_length(p_value) = 3
            and (select bool_and(jsonb_typeof(x) = 'number' and (x #>> '{}')::numeric between r.lo and r.hi)
                   from jsonb_array_elements(p_value) x)
            and (p_value ->> 0)::numeric <= (p_value ->> 1)::numeric and (p_value ->> 1)::numeric <= (p_value ->> 2)::numeric;
  elsif r.kind = 'pair' then
    v_ok := jsonb_typeof(p_value) = 'array' and jsonb_array_length(p_value) = 2
            and (select bool_and(jsonb_typeof(x) = 'number' and (x #>> '{}')::numeric between r.lo and r.hi)
                   from jsonb_array_elements(p_value) x)
            and (p_value ->> 0)::numeric <= (p_value ->> 1)::numeric;
  elsif r.kind = 'steps' then
    v_ok := jsonb_typeof(p_value) = 'array' and jsonb_array_length(p_value) between 0 and 5
            and coalesce((select bool_and(jsonb_typeof(x) = 'number' and (x #>> '{}')::numeric between r.lo and r.hi)
                            from jsonb_array_elements(p_value) x), true);
  elsif r.kind = 'choice' then
    v_ok := jsonb_typeof(p_value) = 'string' and (p_value #>> '{}') in ('OFF', 'TEST', 'ON');
  elsif r.kind = 'rewards' then
    v_ok := jsonb_typeof(p_value) = 'object'
            and coalesce((select bool_and(k ~ '^[1-9][0-9]?$' and jsonb_typeof(v) = 'string' and economy.pup_reward_valid(v #>> '{}'))
                            from jsonb_each(p_value) e(k, v)), true);
  end if;
  if not v_ok then
    return jsonb_build_object('ok', false, 'code', 'value',
      'message', case r.kind when 'bool' then '켬 · 끔(true · false)으로 넣어 주세요'
                             when 'luck' then format('[작게, 자주, 크게] 세 숫자(%s ~ %s, 작은 것부터)', r.lo, r.hi)
                             when 'pair' then format('[가장 낮게, 가장 높게] 두 숫자(%s ~ %s, 작은 것부터)', r.lo, r.hi)
                             when 'steps' then format('걸음 수 목록(예: [2000, 4000], %s ~ %s)', r.lo, r.hi)
                             when 'choice' then '"OFF" · "TEST" · "ON" 가운데 하나'
                             when 'rewards' then '{"2":"ITEM:ENERGY_DRINK", …} 처럼 단계 번호와 보상 글'
                             else format('%s ~ %s 사이 숫자', r.lo, r.hi) end);
  end if;
  v_refuse := economy.ops_confirm(v_session, p_confirm, format('경제 설정 바꾸기(%s)', r.label), true);
  if v_refuse is not null then
    return v_refuse;
  end if;
  select s.value into v_old from public.economy_settings s where s.key = p_setting;
  insert into public.economy_settings (key, value) values (p_setting, p_value)
  on conflict (key) do update set value = excluded.value, updated_at = now();
  insert into public.admin_audit (actor, action, target, detail)
  values (null, 'ops_economy_set', p_setting, jsonb_build_object('by', v_session.label, 'old', v_old, 'new', p_value));
  return jsonb_build_object('ok', true, 'key', p_setting, 'old', v_old, 'value', p_value);
end $$;

create or replace function public.ops_economy_settings(p_token text)
returns jsonb language plpgsql security definer set search_path = public, economy as $$
declare v_actor text := economy.ops_actor(p_token);
begin
  return jsonb_build_object('ok', true, 'settings', (
    select jsonb_agg(jsonb_build_object('key', k.key, 'value', s.value, 'label', (economy.ops_setting_rule(k.key)).label,
                                        'kind', (economy.ops_setting_rule(k.key)).kind, 'updated_at', s.updated_at) order by k.o)
      from (values ('points_per_step', 1), ('repair_share', 2), ('reward_luck', 3), ('wear_luck', 4), ('free_repair_hours', 5),
                   ('boost_shop_enabled', 6), ('daily_earn_cap', 7), ('no_gps_daily_cap', 8), ('upload_daily_cap', 9),
                   ('daily_free_draws', 10), ('run_box_steps', 11), ('weekly_box_steps', 12), ('streak_box_days', 13),
                   ('box_price', 14), ('box_daily_buy', 15), ('premium_box_price', 16), ('premium_box_weekly_buy', 17),
                   ('forge_material_min_durability', 18), ('app_current_version_code', 19),
                   ('forge_xp_step', 20), ('forge_xp_need', 21), ('forge_xp_spec', 22), ('forge_xp_crit_chance', 23),
                   ('forge_xp_crit_mult', 24), ('forge_xp_inherit', 25), ('forge_xp_sup_per_unit', 26),
                   ('forge_xp_max_materials', 27), ('goal_min', 28), ('goal_max', 29), ('goal_default', 30),
                   ('worn_rate', 31), ('eff_wear_exp', 32), ('eff_energy_exp', 33), ('energy_per_level', 34),
                   ('forge_xp_level_growth', 35), ('together_min_minutes', 36), ('together_min_steps', 37),
                   ('daily_max_hour_mult', 38), ('together_goal_share', 39), ('app_min_version_code', 40),
                   ('crew_blend_share', 41), ('runner_level_steps', 42), ('runner_energy_base', 43),
                   ('runner_energy_per_level', 44), ('runner_energy_cap', 45),
                   ('pup_economy_rule', 46), ('pup_xp_day_cap', 47), ('pup_xp_day_cap_base', 48),
                   ('pup_gift_box_min_days', 49), ('pup_stage_rewards', 50)) k(key, o)
      left join public.economy_settings s on s.key = k.key));
end $$;

-- ════════════════════════════════════════════════════════════════════
--  10. 권한 — 내부 함수는 아무도, 공개 함수는 로그인한 사람만
-- ════════════════════════════════════════════════════════════════════
do $$
declare f record;
begin
  for f in select p.oid::regprocedure as sig from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'economy' and p.proname like 'pup\_%' loop
    execute format('revoke all on function %s from public, anon, authenticated', f.sig);
  end loop;
  for f in select p.oid::regprocedure as sig from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'public' and p.proname like 'pup\_%' loop
    execute format('revoke all on function %s from public, anon', f.sig);
    execute format('grant execute on function %s to authenticated', f.sig);
  end loop;
end $$;
