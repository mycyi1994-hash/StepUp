-- 0142 스댕이 테마 방 · 소품 행동 점수 · 성격 · 친구 방 구경(읽기만)
--
-- 0141 다음, 덧붙이기만. 기존 함수의 인자는 그대로다(pup_visit 포함). 고리 함수(pup_view_ext · pup_give_deco ·
-- pup_grad_snapshot · pup_photo_state)를 다시 정의해 넓힌다. 0140 설정에 더하는 값(pup_exchange · pup_quests · pup_events)은
-- 표시(pup_theme_0142)로 한 번만 합친다. 친구 방 구경은 pup_friend_view_rule("OFF")이 켜질 때만,
-- 같이 놀기 · 하트는 2차라 표만 둔다.

-- ════════════════════════════════════════════════════════════════════
--  1. 표
-- ════════════════════════════════════════════════════════════════════
alter table economy.pup_state
  add column if not exists room_theme text not null default 'RT_BASE',
  add column if not exists persona text check (persona is null or persona in ('BRAVE', 'CALM', 'SHY', 'PLAYFUL')),
  add column if not exists persona_at timestamptz;

alter table economy.pup_seasons
  add column if not exists persona text,
  add column if not exists room_theme text,
  add column if not exists fav_prop text;

-- 소품 무리(성격이 좋아하는 무리 — 좋아하는 소품 동점 가르기)
alter table economy.pup_deco_kinds
  add column if not exists grp text check (grp is null or grp in ('REST', 'HIDE', 'PLAY', 'MOVE', 'CARE', 'RECORD', 'WEAR'));

create table if not exists economy.pup_prop_uses (
  user_id uuid not null references auth.users on delete cascade,
  season int not null check (season >= 1),
  code text not null references economy.pup_deco_kinds,
  day date not null,
  tap smallint not null default 0 check (tap between 0 and 2),
  self smallint not null default 0 check (self between 0 and 6),
  primary key (user_id, season, code, day)
);
alter table economy.pup_prop_uses enable row level security;
revoke all on economy.pup_prop_uses from public, anon, authenticated;

-- 2차 하트 — 표만
create table if not exists economy.pup_hearts (
  user_id uuid not null references auth.users on delete cascade,
  friend_id uuid not null references auth.users on delete cascade,
  day date not null,
  created_at timestamptz not null default now(),
  primary key (user_id, friend_id, day)
);
alter table economy.pup_hearts enable row level security;
revoke all on economy.pup_hearts from public, anon, authenticated;

insert into economy.pup_deco_kinds (code, slot, sort, place_kind, colors, stage_min, phase, enabled) values
  ('RT_RIVER', 'THEME', 500, null, '{}', 1, '1b', true),
  ('RT_FOREST', 'THEME', 501, null, '{}', 1, '1b', true),
  ('RT_SNOW', 'THEME', 502, null, '{}', 1, '1b', true),
  ('RT_BEACH', 'THEME', 503, null, '{}', 1, '1b', true),
  ('RT_RACE', 'THEME', 504, null, '{}', 1, '1b', true),
  ('RT_SAKURA', 'THEME', 505, null, '{}', 1, '2', false),
  ('TENT', 'ROOM', 360, 'big', '{BLUE,MINT,YELLOW}', 1, '1b', true),
  ('LEAF_PILE', 'ROOM', 361, 'big', '{YELLOW,PINK,MINT}', 1, '1b', true),
  ('SLED', 'ROOM', 362, 'big', '{PINK,BLUE,MINT}', 1, '1b', true),
  ('SWIM_RING', 'ROOM', 363, 'big', '{SKY,PINK,YELLOW}', 1, '1b', true),
  ('WATER_TABLE', 'ROOM', 364, 'big', '{BLUE,MINT,PINK}', 1, '1b', true),
  ('SAKURA_POT', 'ROOM', 365, 'big', '{PINK}', 1, '2', false)
on conflict (code) do nothing;

update economy.pup_deco_kinds k set grp = v.g
  from (values ('RUG', 'REST'), ('TTPLUSH', 'REST'), ('SWIM_RING', 'REST'), ('SAKURA_POT', 'REST'),
               ('DOGHOUSE', 'HIDE'), ('TENT', 'HIDE'), ('LEAF_PILE', 'HIDE'),
               ('ROPE', 'PLAY'), ('SQUEAK', 'PLAY'), ('TOY_BASKET', 'PLAY'), ('SLED', 'PLAY'),
               ('DISC', 'MOVE'), ('LEASH_HOOK', 'MOVE'), ('BATON', 'MOVE'),
               ('SHOE_CARE', 'CARE'), ('PAW_MAT', 'CARE'), ('BANDAGE', 'CARE'), ('CHEER_FLAG', 'CARE'), ('BOTTLE', 'CARE'), ('WATER_TABLE', 'CARE'),
               ('CAL', 'RECORD'), ('PEDOMETER', 'RECORD'), ('MEM_1K', 'RECORD'), ('MEM_5K', 'RECORD'), ('MEM_10K', 'RECORD'),
               ('MEM_HALF', 'RECORD'), ('MEM_100K', 'RECORD'), ('GRAD_FRAME', 'RECORD')) v(code, g)
 where k.code = v.code and k.grp is null;
update economy.pup_deco_kinds set grp = 'WEAR' where grp is null and slot in ('HEAD', 'FACE', 'NECK', 'BODY', 'FEET', 'BACK');

-- ════════════════════════════════════════════════════════════════════
--  2. 설정
-- ════════════════════════════════════════════════════════════════════
insert into public.economy_settings (key, value) values
  ('pup_room_themes', '{"RT_BASE":"START","RT_RIVER":"PICK3","RT_FOREST":"PICK3","RT_SNOW":"EV_WINTER3","RT_BEACH":"Q_WALK60","RT_RACE":"Q_RUN50"}'),
  ('pup_room_theme_items', '{"RT_RIVER":"TENT","RT_FOREST":"LEAF_PILE","RT_BEACH":"SWIM_RING","RT_SNOW":"SLED","RT_RACE":"WATER_TABLE"}'),
  ('pup_room_theme_wave', '{"1":["RT_RIVER","RT_FOREST","RT_SNOW"],"2":["RT_BEACH","RT_RACE"]}'),
  ('pup_persona_rule', '{"on":true,"from_stage":2,"change":"free"}'),
  ('pup_persona_likes', '{"BRAVE":["MOVE","RECORD"],"CALM":["REST","CARE"],"SHY":["HIDE","REST"],"PLAYFUL":["PLAY","MOVE"]}'),
  ('pup_fav_rule', '{"tap":3,"self":1,"day_cap":6,"min":10}'),
  ('pup_auto_rule', '{"on":true}'),
  ('pup_friend_view_rule', '"OFF"'),
  ('pup_heart_rule', '"OFF"')
on conflict (key) do nothing;

do $$
begin
  if not exists (select 1 from public.economy_settings where key = 'pup_theme_0142') then
    update public.economy_settings set value = value || '{"RT_RIVER":150,"RT_FOREST":150}'::jsonb, updated_at = now()
     where key = 'pup_exchange' and jsonb_typeof(value) = 'object';
    update public.economy_settings set value = value || '[
        {"code":"Q_WALK60","kind":"WALK","goal":60,"reward":"THEME:RT_BEACH"},
        {"code":"Q_RUN50","kind":"RUN","goal":50,"reward":"THEME:RT_RACE"}]'::jsonb, updated_at = now()
     where key = 'pup_quests' and jsonb_typeof(value) = 'array';
    update public.economy_settings set value = value || '[
        {"code":"EV_WINTER3","from":"12-01","to":"02-28","kind":"WALK6K","goal":10,"reward":"THEME:RT_SNOW"}]'::jsonb, updated_at = now()
     where key = 'pup_events' and jsonb_typeof(value) = 'array';
    insert into public.economy_settings (key, value) values ('pup_theme_0142', to_jsonb(now()));
  end if;
end $$;

-- ════════════════════════════════════════════════════════════════════
--  3. 안쪽 함수
-- ════════════════════════════════════════════════════════════════════
-- 좋아하는 소품 — 시즌 합이 기준 이상인 것 가운데 가장 큰 것(같으면 성격이 좋아하는 무리 → 먼저 얻은 것)
create or replace function economy.pup_fav_prop(p_user uuid, p_season int) returns text
language sql stable security definer set search_path = public, economy as $$
  with r as (select coalesce(economy.setting('pup_fav_rule'), '{}'::jsonb) as v),
  pts as (
    select u.code, sum(least(coalesce((r.v ->> 'day_cap')::int, 6),
                             coalesce((r.v ->> 'tap')::int, 3) * u.tap + coalesce((r.v ->> 'self')::int, 1) * u.self)) as score
      from economy.pup_prop_uses u, r
     where u.user_id = p_user and u.season = p_season
     group by u.code)
  select p.code from pts p
    join economy.pup_deco_kinds k on k.code = p.code
    left join economy.pup_deco_owned o on o.user_id = p_user and o.code = p.code
    left join economy.pup_state s on s.user_id = p_user, r
   where p.score >= coalesce((r.v ->> 'min')::int, 10)
   order by p.score desc,
            (coalesce(economy.setting('pup_persona_likes') -> s.persona, '[]'::jsonb) ? coalesce(k.grp, '')) desc,
            o.got_at nulls last, p.code
   limit 1
$$;

-- 평생 다다른 가장 높은 단계
create or replace function economy.pup_best_stage(p_user uuid) returns int
language sql stable security definer set search_path = public, economy as $$
  select case when exists (select 1 from economy.pup_seasons x where x.user_id = p_user and x.graduated_at is not null)
                   or coalesce((select s.seasons_done from economy.pup_state s where s.user_id = p_user), 0) > 0
              then array_length(economy.pup_stage_points(), 1)
              else economy.pup_stage_of(coalesce((select s.points from economy.pup_state s where s.user_id = p_user), 0),
                                        economy.pup_stage_points()) end
$$;

create or replace function economy.pup_theme_view(p_user uuid) returns jsonb
language sql stable security definer set search_path = public, economy as $$
  select jsonb_build_object(
    'room_theme', coalesce(s.room_theme, 'RT_BASE'),
    'persona', s.persona,
    'fav_prop', economy.pup_fav_prop(p_user, coalesce(s.season, 1)),
    'last_persona', (select x.persona from economy.pup_seasons x where x.user_id = p_user and x.persona is not null
                      order by x.season desc limit 1),
    'theme_pick_ready', economy.pup_best_stage(p_user) >= 3
                        and not exists (select 1 from economy.pup_ledger l where l.user_id = p_user and l.key = 'RTPICK'))
    from (select 1) one left join economy.pup_state s on s.user_id = p_user
$$;

create or replace function economy.pup_view_ext(p_user uuid) returns jsonb
language sql stable security definer set search_path = public, economy as $$
  select economy.pup_deco_view(p_user) || economy.pup_theme_view(p_user) || jsonb_build_object('photos', jsonb_build_object(
    'season', (select s.season from economy.pup_state s where s.user_id = p_user),
    'stages', coalesce((select jsonb_agg(p.stage order by p.stage) from economy.pup_photos p join economy.pup_state s on s.user_id = p.user_id
                         where p.user_id = p_user and p.season = s.season), '[]'::jsonb)))
$$;

create or replace function economy.pup_photo_state(p_user uuid) returns jsonb
language sql stable security definer set search_path = public, economy as $$
  select jsonb_build_object('room_color', s.room_color, 'room_slots', s.room_slots, 'wear', s.wear, 'color', s.color, 'name', s.name,
                            'room_theme', s.room_theme, 'persona', s.persona)
    from economy.pup_state s where s.user_id = p_user
$$;

create or replace function economy.pup_grad_snapshot(p_user uuid, p_season int) returns void
language plpgsql security definer set search_path = public, economy as $$
begin
  perform economy.pup_grad_snapshot_deco(p_user, p_season);
  update economy.pup_seasons x set persona = s.persona, room_theme = s.room_theme, fav_prop = economy.pup_fav_prop(p_user, p_season)
    from economy.pup_state s where s.user_id = p_user and x.user_id = p_user and x.season = p_season;
end $$;

-- 꾸미기 주기 — RT_ 테마는 대표 소품도 같이(빈 큰 바닥 자리가 있고 놓인 것이 3개 미만이면 바로 놓는다)
create or replace function economy.pup_give_deco(p_user uuid, p_code text, p_source text) returns jsonb
language plpgsql security definer set search_path = public, economy as $$
declare
  v_prop text;
  v_placed jsonb;
begin
  if not economy.pup_kind_open(p_code) then
    return jsonb_build_object('code', p_code, 'substituted', true, 'fallback', economy.pup_fallback(p_user));
  end if;
  insert into economy.pup_deco_owned (user_id, code, source) values (p_user, p_code, p_source) on conflict do nothing;
  if not found then
    return jsonb_build_object('code', p_code, 'substituted', true, 'fallback', economy.pup_fallback(p_user));
  end if;
  if p_code like 'RT\_%' then
    v_prop := economy.setting('pup_room_theme_items') ->> p_code;
    if v_prop is not null and economy.pup_kind_open(v_prop) then
      insert into economy.pup_deco_owned (user_id, code, source) values (p_user, v_prop, p_source) on conflict do nothing;
      if found then
        v_placed := economy.pup_autoplace(p_user, v_prop);
      end if;
    end if;
    return jsonb_build_object('code', p_code, 'substituted', false, 'prop', v_prop, 'placed', v_placed);
  end if;
  return jsonb_build_object('code', p_code, 'substituted', false, 'placed', economy.pup_autoplace(p_user, p_code));
end $$;

-- 같이 달린 사람(최근 며칠, 같은 방에서 함께 달림 · 서로 막지 않음 · 가입 24시간이 지난 사람)
create or replace function economy.pup_friend_ids(p_user uuid) returns table (friend_id uuid)
language sql stable security definer set search_path = public, economy as $$
  select distinct o.user_id
    from public.walk_sessions m
    join public.walk_sessions o on o.party_id = m.party_id and o.user_id <> m.user_id
    join public.profiles p on p.id = o.user_id
   where m.user_id = p_user and m.party_id is not null
     and coalesce(m.together_n, 0) >= 2 and coalesce(o.together_n, 0) >= 2
     and m.verdict <> 'VOID' and o.verdict <> 'VOID'
     and m.started_at >= now() - make_interval(days => greatest(coalesce(economy.setting_num('pup_friend_days'), 14), 1)::int)
     and p.created_at <= now() - make_interval(hours => greatest(coalesce(economy.setting_num('pup_min_account_hours'), 24), 0)::int)
     and not exists (select 1 from public.user_blocks b
                      where (b.blocker_id = p_user and b.blocked_id = o.user_id) or (b.blocker_id = o.user_id and b.blocked_id = p_user))
$$;

-- 친구 방에 보이는 것 — 점수 · 재화 · 하트 수 · 러닝 기록(기념품 거리 포함)은 넣지 않는다
create or replace function economy.pup_friend_card(p_friend uuid) returns jsonb
language sql stable security definer set search_path = public, economy as $$
  select jsonb_build_object(
    'user_id', p_friend,
    'name', (select p.display_name from public.profiles p where p.id = p_friend),
    'pup_name', s.name,
    'stage', economy.pup_cur_stage(p_friend),
    'room_theme', coalesce(s.room_theme, 'RT_BASE'),
    'persona', s.persona,
    'fav_prop', economy.pup_fav_prop(p_friend, coalesce(s.season, 1)),
    'gift', (select x.gift from economy.pup_seasons x where x.user_id = p_friend and x.season = s.season))
    || (economy.pup_deco_view(p_friend) - 'cal' - 'mem')
    -- 기념품은 가진 코드만(그리기용) — 달린 거리는 보내지 않는다
    || jsonb_build_object('mem', coalesce((select jsonb_agg(substr(l.key, 5) order by l.key) from economy.pup_ledger l
                                            where l.user_id = p_friend and l.key like 'MEM:%'), '[]'::jsonb))
    from economy.pup_state s where s.user_id = p_friend
$$;

-- ════════════════════════════════════════════════════════════════════
--  4. 공개 함수
-- ════════════════════════════════════════════════════════════════════
create or replace function public.pup_room_theme_set(p_theme text) returns jsonb
language plpgsql security definer set search_path = public, economy as $$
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
  perform economy.pup_lock(v_user);
  if p_theme is null or not (coalesce(economy.setting('pup_room_themes'), '{}'::jsonb) ? p_theme) then
    return economy.pup_out(v_user) || jsonb_build_object('ok', false, 'reason', 'bad_theme');
  end if;
  if p_theme <> 'RT_BASE' and not exists (select 1 from economy.pup_deco_owned o where o.user_id = v_user and o.code = p_theme) then
    return economy.pup_out(v_user) || jsonb_build_object('ok', false, 'reason', 'not_owned');
  end if;
  update economy.pup_state set room_theme = p_theme, updated_at = now() where user_id = v_user;
  return economy.pup_out(v_user) || jsonb_build_object('ok', true);
end $$;

-- 3단계 첫 고르기 — 고르는 줄(PICK3)의 테마 하나와 대표 소품, 평생 한 번
create or replace function public.pup_room_theme_pick(p_theme text) returns jsonb
language plpgsql security definer set search_path = public, economy as $$
declare
  v_user uuid := auth.uid();
  v_day date := economy.game_day(now());
  v_gate jsonb;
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
  if p_theme is null or coalesce(economy.setting('pup_room_themes') ->> p_theme, '') <> 'PICK3' then
    return economy.pup_out(v_user) || jsonb_build_object('ok', false, 'reason', 'bad_theme');
  end if;
  if exists (select 1 from economy.pup_ledger l where l.user_id = v_user and l.key = 'RTPICK') then
    return economy.pup_out(v_user) || jsonb_build_object('ok', false, 'reason', 'done');
  end if;
  if economy.pup_best_stage(v_user) < 3 then
    return economy.pup_out(v_user) || jsonb_build_object('ok', false, 'reason', 'stage');
  end if;
  insert into economy.pup_ledger (user_id, key, day) values (v_user, 'RTPICK', v_day);
  v_g := economy.pup_give_deco(v_user, p_theme, 'RTPICK');
  return economy.pup_out(v_user) || jsonb_build_object('ok', true,
    'got', jsonb_build_object('code', p_theme, 'kind', 'THEME', 'prop', v_g ->> 'prop', 'placed', v_g -> 'placed'));
end $$;

create or replace function public.pup_persona_set(p_persona text) returns jsonb
language plpgsql security definer set search_path = public, economy as $$
declare
  v_user uuid := auth.uid();
  v_gate jsonb;
  v_rule jsonb := coalesce(economy.setting('pup_persona_rule'), '{}'::jsonb);
  v_season int;
  v_new boolean;
begin
  if v_user is null then
    raise exception '로그인이 필요합니다' using errcode = '28000';
  end if;
  v_gate := economy.pup_gate(v_user);
  if v_gate is not null then
    return v_gate;
  end if;
  perform economy.pup_lock(v_user);
  if not coalesce((v_rule ->> 'on')::boolean, true) then
    return economy.pup_out(v_user) || jsonb_build_object('ok', false, 'reason', 'off');
  end if;
  if p_persona is null or p_persona not in ('BRAVE', 'CALM', 'SHY', 'PLAYFUL') then
    return economy.pup_out(v_user) || jsonb_build_object('ok', false, 'reason', 'bad_persona');
  end if;
  select s.season into v_season from economy.pup_state s where s.user_id = v_user;
  -- 새 시즌을 고르는 동안(지난 시즌 졸업 뒤)에는 미리 고를 수 있다
  v_new := not exists (select 1 from economy.pup_seasons x where x.user_id = v_user and x.season = v_season and x.graduated_at is null)
           and exists (select 1 from economy.pup_seasons x where x.user_id = v_user);
  if not v_new and economy.pup_cur_stage(v_user) < coalesce((v_rule ->> 'from_stage')::int, 2) then
    return economy.pup_out(v_user) || jsonb_build_object('ok', false, 'reason', 'lv1');
  end if;
  update economy.pup_state set persona = p_persona, persona_at = now(), updated_at = now() where user_id = v_user;
  return economy.pup_out(v_user) || jsonb_build_object('ok', true);
end $$;

-- 소품 행동 점수 {code: {tap, self}} — 같은 날은 큰 값만, 상한, 가진 소품만, 모르는 코드는 버린다
create or replace function public.pup_prop_log(p_day date, p_uses jsonb) returns jsonb
language plpgsql security definer set search_path = public, economy as $$
declare
  v_user uuid := auth.uid();
  v_today date := economy.game_day(now());
  v_gate jsonb;
  v_season int;
  v_codes text[] := '{}';
  k text;
  u jsonb;
begin
  if v_user is null then
    raise exception '로그인이 필요합니다' using errcode = '28000';
  end if;
  v_gate := economy.pup_gate(v_user);
  if v_gate is not null then
    return v_gate;
  end if;
  if p_day is null or p_day not in (v_today, v_today - 1) then
    return jsonb_build_object('ok', false, 'reason', 'bad_day');
  end if;
  perform economy.pup_lock(v_user);
  select s.season into v_season from economy.pup_state s where s.user_id = v_user;
  if jsonb_typeof(p_uses) = 'object' then
    for k, u in select * from jsonb_each(p_uses) loop
      continue when jsonb_typeof(u) <> 'object';
      continue when not exists (select 1 from economy.pup_deco_owned o where o.user_id = v_user and o.code = k);
      insert into economy.pup_prop_uses (user_id, season, code, day, tap, self)
      values (v_user, v_season, k, p_day,
              least(greatest(coalesce((u ->> 'tap')::numeric, 0), 0), 2)::smallint,
              least(greatest(coalesce((u ->> 'self')::numeric, 0), 0), 6)::smallint)
      on conflict (user_id, season, code, day) do update
        set tap = greatest(economy.pup_prop_uses.tap, excluded.tap), self = greatest(economy.pup_prop_uses.self, excluded.self);
      v_codes := v_codes || k;
    end loop;
  end if;
  return jsonb_build_object('ok', true, 'saved', coalesce((
    select jsonb_agg(jsonb_build_object('code', x.code, 'tap', x.tap, 'self', x.self) order by x.code)
      from economy.pup_prop_uses x
     where x.user_id = v_user and x.season = v_season and x.day = p_day and x.code = any (v_codes)), '[]'::jsonb));
end $$;

-- 같이 달린 사람 목록(구경) — 점수 · 재화 · 하트 수 없음
create or replace function public.pup_friends() returns jsonb
language plpgsql security definer set search_path = public, economy as $$
declare
  v_user uuid := auth.uid();
  v_day date := economy.game_day(now());
  v_gate jsonb;
begin
  if v_user is null then
    raise exception '로그인이 필요합니다' using errcode = '28000';
  end if;
  v_gate := economy.pup_gate(v_user);
  if v_gate is not null then
    return v_gate;
  end if;
  if coalesce(economy.setting('pup_friend_view_rule') #>> '{}', 'OFF') <> 'ON' then
    return jsonb_build_object('on', true, 'economy', true, 'ok', false, 'reason', 'off');
  end if;
  return jsonb_build_object('on', true, 'economy', true, 'ok', true, 'friends', coalesce((
    select jsonb_agg((economy.pup_friend_card(f.friend_id) - 'wear' - 'color' - 'mem' - 'gift')
                     || jsonb_build_object('visited_today', exists (select 1 from economy.pup_ledger l
                                                                     where l.user_id = v_user and l.key = 'V:' || v_day || ':' || f.friend_id)))
      from economy.pup_friend_ids(v_user) f
     where exists (select 1 from economy.pup_state s where s.user_id = f.friend_id and s.econ)), '[]'::jsonb));
end $$;

create or replace function public.pup_friend_room(p_friend uuid) returns jsonb
language plpgsql security definer set search_path = public, economy as $$
declare
  v_user uuid := auth.uid();
  v_day date := economy.game_day(now());
  v_gate jsonb;
begin
  if v_user is null then
    raise exception '로그인이 필요합니다' using errcode = '28000';
  end if;
  v_gate := economy.pup_gate(v_user);
  if v_gate is not null then
    return v_gate;
  end if;
  if coalesce(economy.setting('pup_friend_view_rule') #>> '{}', 'OFF') <> 'ON' then
    return jsonb_build_object('on', true, 'economy', true, 'ok', false, 'reason', 'off');
  end if;
  if p_friend is null
     or not exists (select 1 from economy.pup_friend_ids(v_user) f where f.friend_id = p_friend)
     or not exists (select 1 from economy.pup_state s where s.user_id = p_friend and s.econ) then
    return jsonb_build_object('on', true, 'economy', true, 'ok', false, 'reason', 'not_friend');
  end if;
  insert into economy.pup_ledger (user_id, key, day) values (v_user, 'V:' || v_day || ':' || p_friend, v_day) on conflict do nothing;
  return jsonb_build_object('on', true, 'economy', true, 'ok', true, 'room', economy.pup_friend_card(p_friend)
    || jsonb_build_object('cal', economy.pup_deco_view(p_friend) -> 'cal'));
end $$;

-- ════════════════════════════════════════════════════════════════════
--  5. 권한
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
