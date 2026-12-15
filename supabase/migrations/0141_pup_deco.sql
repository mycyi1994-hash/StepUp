-- 0141 스댕이 꾸미기 — 내 색 · 몸 소품(머리 · 얼굴 · 목) · 방 색 · 방 자리 8칸 · 기념품 거리 · 달력 · 방 사진
--
-- 0140 다음, 덧붙이기만. 0140 의 고리 함수(pup_kind_open · pup_autoplace · pup_view_ext · pup_grad_snapshot)를 다시 정의하고,
-- pup_deco_wear · pup_deco_list 는 같은 인자로 넓힌다. 0140 설정 가운데 값을 바꾸는 것(pup_exchange · pup_quests · pup_events)은
-- 표시(pup_deco_0141)로 한 번만 update 한다 — 다시 올려도 운영에서 바꾼 값을 덮지 않는다.

-- ════════════════════════════════════════════════════════════════════
--  1. 표
-- ════════════════════════════════════════════════════════════════════
alter table economy.pup_state
  add column if not exists color text not null default 'BLUE',
  add column if not exists wear jsonb not null default '{}'::jsonb,
  add column if not exists room_color text not null default 'TH_BASE',
  add column if not exists room_slots jsonb not null default '{}'::jsonb;

alter table economy.pup_seasons
  add column if not exists wear jsonb,
  add column if not exists color text;

alter table economy.pup_deco_kinds drop constraint if exists pup_deco_kinds_slot_check;
alter table economy.pup_deco_kinds
  add constraint pup_deco_kinds_slot_check check (slot in ('HEAD', 'FACE', 'NECK', 'BODY', 'FEET', 'BACK', 'ROOM', 'SHELF', 'THEME')),
  add column if not exists place_kind text check (place_kind in ('big', 'small', 'stand', 'medal', 'hang', 'dual', 'mat')),
  add column if not exists colors text[] not null default '{}',
  add column if not exists stage_min int not null default 1,
  add column if not exists phase text not null default '1b' check (phase in ('1b', '2'));

create table if not exists economy.pup_photos (
  user_id uuid not null references auth.users on delete cascade,
  season int not null,
  stage int not null check (stage between 1 and 7),
  state jsonb not null,
  created_at timestamptz not null default now(),
  primary key (user_id, season, stage)
);
alter table economy.pup_photos enable row level security;
revoke all on economy.pup_photos from public, anon, authenticated;

-- 새 종류(1-b · 2차)
insert into economy.pup_deco_kinds (code, slot, sort, place_kind, colors, stage_min, phase) values
  ('RUN_CAP', 'HEAD', 11, null, '{BLUE,PINK,MINT}', 2, '1b'),
  ('TTP_HAT', 'HEAD', 12, null, '{BASE}', 2, '1b'),
  ('ROUND_GLASSES', 'FACE', 40, null, '{BLUE,PINK,PURPLE}', 2, '1b'),
  ('GOGGLE', 'FACE', 41, null, '{YELLOW,SKY,PINK}', 2, '1b'),
  ('RUN_BANDANA', 'NECK', 31, null, '{BLUE,YELLOW,PURPLE}', 2, '1b'),
  ('PAW_NECKLACE', 'NECK', 32, null, '{BLUE,PINK,MINT}', 2, '1b'),
  ('LEASH_HOOK', 'ROOM', 280, 'hang', '{BLUE,PINK,PURPLE}', 1, '1b'),
  ('TOY_BASKET', 'ROOM', 290, 'big', '{PINK,BLUE,YELLOW}', 1, '1b'),
  ('SHOE_CARE', 'ROOM', 300, 'stand', '{BLUE,YELLOW,MINT}', 1, '1b'),
  ('BOTTLE', 'ROOM', 310, 'stand', '{SKY,MINT,PINK}', 1, '1b'),
  ('PEDOMETER', 'ROOM', 320, 'stand', '{BLUE,MINT,YELLOW}', 1, '1b'),
  ('BATON', 'ROOM', 330, 'stand', '{PINK,BLUE,YELLOW}', 1, '1b'),
  ('CAL', 'ROOM', 340, 'dual', '{BASE}', 1, '1b'),
  ('PAW_MAT', 'ROOM', 350, 'mat', '{BLUE,PINK,YELLOW}', 1, '1b'),
  ('TH_SKY', 'THEME', 400, null, '{}', 1, '1b'),
  ('TH_MINT', 'THEME', 401, null, '{}', 1, '1b'),
  ('TH_LEMON', 'THEME', 402, null, '{}', 1, '1b'),
  ('TH_PEACH', 'THEME', 403, null, '{}', 1, '1b'),
  ('TH_LAVENDER', 'THEME', 404, null, '{}', 1, '1b'),
  ('EARMUFF', 'HEAD', 13, null, '{SKY,PINK,PURPLE}', 2, '2'),
  ('SAKURA_PIN', 'HEAD', 14, null, '{PINK}', 2, '2'),
  ('RAIN_HAT', 'HEAD', 15, null, '{YELLOW,SKY,PINK}', 2, '2'),
  ('RUN_VEST', 'BODY', 50, null, '{BLUE,YELLOW,MINT}', 2, '2'),
  ('DOG_SHOES', 'FEET', 60, null, '{BLUE,PINK,YELLOW}', 2, '2'),
  ('MINI_PACK', 'BACK', 70, null, '{SKY,YELLOW,PINK}', 2, '2')
on conflict (code) do nothing;

-- 0140 행의 놓는 종류 · 색(빈 칸만 채운다)
update economy.pup_deco_kinds k set place_kind = coalesce(k.place_kind, v.pk), colors = case when k.colors = '{}' then v.cs else k.colors end,
       stage_min = case when v.body then greatest(k.stage_min, 2) else k.stage_min end
  from (values ('CROWN', null, '{GOLD}'::text[], true), ('SANTA_HAT', null, '{BASE}', true), ('SCARF', null, '{SKY,PINK,YELLOW}', true),
               ('MEM_1K', 'stand', '{BASE}', false), ('MEM_5K', 'medal', '{BASE}', false), ('MEM_10K', 'medal', '{BASE}', false),
               ('MEM_HALF', 'stand', '{BASE}', false), ('MEM_100K', 'medal', '{BASE}', false), ('GRAD_FRAME', 'stand', '{BASE}', false),
               ('RUG', 'big', '{SKY,PINK,MINT}', false), ('DOGHOUSE', 'big', '{BLUE,PINK,MINT}', false), ('TTPLUSH', 'small', '{BASE}', false),
               ('BANDAGE', 'stand', '{BASE}', false), ('CHEER_FLAG', 'stand', '{SKY,YELLOW,PINK}', false),
               ('ROPE', 'small', '{BLUE,PINK,MINT}', false), ('DISC', 'small', '{BLUE,YELLOW,PINK}', false),
               ('SQUEAK', 'small', '{YELLOW,SKY,PINK}', false)) v(code, pk, cs, body)
 where k.code = v.code;

-- ════════════════════════════════════════════════════════════════════
--  2. 설정
-- ════════════════════════════════════════════════════════════════════
insert into public.economy_settings (key, value) values
  ('pup_colors', '["BLUE","SKY","MINT","YELLOW","PINK","PURPLE"]'),
  ('pup_room_colors', '{"TH_BASE":"START","TH_SKY":"SHOP","TH_MINT":"SHOP","TH_LEMON":"SHOP","TH_PEACH":"SHOP","TH_LAVENDER":"Q_GRAD2"}'),
  ('pup_photo_rule', '"ON"'),
  ('pup_shoe_rule', '"OFF"'),
  -- 단계 방마다 쓰는 자리와 받는 종류(앞에서부터 자동 진열). 손으로 놓을 때는 모든 단계의 합집합으로 검사
  ('pup_room_spots', '{
     "1":{"floor_l":["big","small","stand"],"floor_r":["big","small","stand"],"back":["small","stand"],"wall_1":["medal","hang","dual"],"wall_2":["medal","hang","dual"]},
     "2":{"floor_l":["big","small","stand"],"floor_r":["big","small","stand"],"back":["small","stand"],"wall_1":["medal","hang","dual"],"wall_2":["medal","hang","dual"]},
     "3":{"floor_l":["small","stand"],"floor_r":["big","small","stand"],"back":["small","stand"],"shelf_1":["medal","TTPLUSH"],"bowl_mat":["mat"]},
     "4":{"floor_l":["big","small","stand"],"floor_r":["big","small","stand"],"back":["small","stand"],"wall_1":["medal","hang","dual"],"bowl_mat":["mat"]},
     "5":{"floor_r":["big","small","stand"],"wall_1":["medal","hang","dual"],"shelf_1":["stand","medal","dual","TTPLUSH"],"shelf_2":["stand","medal","dual","TTPLUSH"],"bowl_mat":["mat"]},
     "6":{"floor_l":["big","small","stand"],"floor_r":["big","small","stand"],"back":["small","stand"],"wall_1":["medal","hang","dual"],"wall_2":["medal","hang","dual"],"shelf_1":["stand","medal","dual","TTPLUSH"],"shelf_2":["stand","medal","dual","TTPLUSH"],"bowl_mat":["mat"]},
     "7":{"floor_l":["big","small","stand"],"floor_r":["big","small","stand"],"wall_1":["medal","hang","dual"],"shelf_1":["stand","medal","dual","TTPLUSH"],"bowl_mat":["mat"]}}')
on conflict (key) do nothing;

do $$
begin
  if not exists (select 1 from public.economy_settings where key = 'pup_deco_0141') then
    update public.economy_settings set value = '{"ROPE":40,"BOTTLE":50,"DISC":60,"ROUND_GLASSES":80,"TH_SKY":80,"TH_MINT":80,"TH_LEMON":80,"TH_PEACH":80,"SQUEAK":100,"GOGGLE":120,"DOG_SHOES":150}'::jsonb,
           updated_at = now()
     where key = 'pup_exchange';
    update public.economy_settings set value = value || '[
        {"code":"Q_RUN10","kind":"RUN","goal":10,"reward":"DECO:RUN_CAP"},
        {"code":"Q_RUN30","kind":"RUN","goal":30,"reward":"DECO:RUN_BANDANA"},
        {"code":"Q_WALK5","kind":"WALK","goal":5,"reward":"ROOM:PEDOMETER"},
        {"code":"Q_WALK15","kind":"WALK","goal":15,"reward":"DECO:PAW_NECKLACE"},
        {"code":"Q_WALK40","kind":"WALK","goal":40,"reward":"ROOM:PAW_MAT"},
        {"code":"Q_TOGETHER3","kind":"TOGETHER","goal":3,"reward":"ROOM:LEASH_HOOK"},
        {"code":"Q_TOGETHER30","kind":"TOGETHER","goal":30,"reward":"ROOM:BATON"},
        {"code":"Q_REPAIR15","kind":"REPAIR","goal":15,"reward":"ROOM:SHOE_CARE"},
        {"code":"Q_REPAIR30","kind":"REPAIR","goal":30,"reward":"DECO:TTP_HAT"},
        {"code":"Q_WEEKFULL5","kind":"WEEKFULL","goal":5,"reward":"ROOM:TOY_BASKET"},
        {"code":"Q_GRAD2","kind":"GRAD","goal":2,"reward":"THEME:TH_LAVENDER"},
        {"code":"Q_DAYS100","kind":"DAYS","goal":100,"reward":"DECO:MINI_PACK","phase":"2"},
        {"code":"Q_KM150","kind":"KM","goal":150,"reward":"DECO:RUN_VEST","phase":"2"}]'::jsonb, updated_at = now()
     where key = 'pup_quests' and jsonb_typeof(value) = 'array';
    update public.economy_settings set value = value || '[
        {"code":"EV_WINTER2","from":"12-01","to":"02-28","kind":"RUN","goal":5,"reward":"DECO:EARMUFF","phase":"2"},
        {"code":"EV_SPRING","from":"03-15","to":"04-30","kind":"WALK6K","goal":5,"reward":"DECO:SAKURA_PIN","phase":"2"},
        {"code":"EV_RAIN","from":"06-15","to":"07-31","kind":"RUN","goal":5,"reward":"DECO:RAIN_HAT","phase":"2"}]'::jsonb, updated_at = now()
     where key = 'pup_events' and jsonb_typeof(value) = 'array';
    insert into public.economy_settings (key, value) values ('pup_deco_0141', to_jsonb(now()));
  end if;
end $$;

-- ════════════════════════════════════════════════════════════════════
--  3. 고리 함수
-- ════════════════════════════════════════════════════════════════════
create or replace function economy.pup_kind_open(p_code text) returns boolean
language sql stable security definer set search_path = public, economy as $$
  select coalesce((select k.enabled and k.phase <> '2' from economy.pup_deco_kinds k where k.code = p_code), false)
$$;

create or replace function economy.pup_spot_keys() returns text[]
language sql immutable as $$ select array['floor_l', 'floor_r', 'back', 'wall_1', 'wall_2', 'shelf_1', 'shelf_2', 'bowl_mat'] $$;

-- 자리가 받는가 — p_stage 가 null 이면 모든 단계의 합집합
create or replace function economy.pup_spot_accepts(p_spot text, p_code text, p_place text, p_stage int) returns boolean
language sql stable security definer set search_path = public, economy as $$
  select exists (
    select 1 from jsonb_each(coalesce(economy.setting('pup_room_spots'), '{}'::jsonb)) st(stage, spots),
                  jsonb_array_elements_text(st.spots -> p_spot) a
     where (p_stage is null or st.stage = p_stage::text) and (a = p_place or a = p_code))
$$;

create or replace function economy.pup_cur_stage(p_user uuid) returns int
language sql stable security definer set search_path = public, economy as $$
  select greatest(economy.pup_stage_of(coalesce((select s.points from economy.pup_state s where s.user_id = p_user), 0),
                                       economy.pup_stage_points()), 1)
$$;

-- 빈 자리에 놓기(놓인 것이 3개 미만일 때만) — {spot} 또는 null
create or replace function economy.pup_place_auto(p_user uuid, p_item jsonb, p_code text, p_place text) returns jsonb
language plpgsql security definer set search_path = public, economy as $$
declare
  v_slots jsonb;
  v_stage int := economy.pup_cur_stage(p_user);
  k text;
begin
  if p_place is null then
    return null;
  end if;
  select s.room_slots into v_slots from economy.pup_state s where s.user_id = p_user;
  if (select count(*) from jsonb_each(coalesce(v_slots, '{}')) e where jsonb_typeof(e.value) = 'object') >= 3 then
    return null;
  end if;
  foreach k in array economy.pup_spot_keys() loop
    if jsonb_typeof(v_slots -> k) is distinct from 'object' and economy.pup_spot_accepts(k, p_code, p_place, v_stage) then
      update economy.pup_state set room_slots = room_slots || jsonb_build_object(k, p_item), updated_at = now() where user_id = p_user;
      if p_code is not null then
        update economy.pup_deco_owned set placed = true where user_id = p_user and code = p_code;
      end if;
      return jsonb_build_object('spot', k);
    end if;
  end loop;
  return null;
end $$;

create or replace function economy.pup_autoplace(p_user uuid, p_code text) returns jsonb
language plpgsql security definer set search_path = public, economy as $$
declare
  v_place text;
begin
  select k.place_kind into v_place from economy.pup_deco_kinds k where k.code = p_code;
  return economy.pup_place_auto(p_user, jsonb_build_object('code', p_code, 'c', 1), p_code, v_place);
end $$;

-- 꾸미기 칸(pup_me · 친구 방 · 사진이 같이 쓴다)
create or replace function economy.pup_deco_view(p_user uuid) returns jsonb
language plpgsql stable security definer set search_path = public, economy as $$
declare
  v economy.pup_state;
  v_start timestamptz;
begin
  select * into v from economy.pup_state s where s.user_id = p_user;
  if not found then
    return jsonb_build_object('color', 'BLUE', 'wear', jsonb_build_object('head', null, 'face', null, 'neck', null),
                              'room_color', 'TH_BASE', 'room_slots', '{}'::jsonb, 'mem', '{}'::jsonb,
                              'cal', jsonb_build_object('days', 0, 'fed', '[]'::jsonb));
  end if;
  select x.started_at into v_start from economy.pup_seasons x where x.user_id = p_user and x.season = v.season;
  return jsonb_build_object(
    'color', v.color,
    'wear', jsonb_build_object('head', v.wear -> 'HEAD', 'face', v.wear -> 'FACE', 'neck', v.wear -> 'NECK'),
    'room_color', v.room_color,
    'room_slots', (select jsonb_object_agg(k, coalesce(v.room_slots -> k, 'null'::jsonb)) from unnest(economy.pup_spot_keys()) k),
    'mem', coalesce((select jsonb_object_agg(substr(l.key, 5), l.n) from economy.pup_ledger l
                      where l.user_id = p_user and l.key like 'MEM:%'), '{}'::jsonb),
    'cal', jsonb_build_object(
      'days', case when v_start is null then 0 else economy.game_day(now()) - economy.game_day(v_start) + 1 end,
      'fed', coalesce((select jsonb_agg(f.day - economy.game_day(v_start) + 1 order by f.day) from economy.pup_feeds f
                        where v_start is not null and f.user_id = p_user and f.season = v.season and f.kind = 'MEAL'), '[]'::jsonb)));
end $$;

create or replace function economy.pup_view_ext(p_user uuid) returns jsonb
language sql stable security definer set search_path = public, economy as $$
  select economy.pup_deco_view(p_user) || jsonb_build_object('photos', jsonb_build_object(
    'season', (select s.season from economy.pup_state s where s.user_id = p_user),
    'stages', coalesce((select jsonb_agg(p.stage order by p.stage) from economy.pup_photos p join economy.pup_state s on s.user_id = p.user_id
                         where p.user_id = p_user and p.season = s.season), '[]'::jsonb)))
$$;

-- 사진 · 졸업 스냅샷에 담는 상태(0142 가 넓힌다)
create or replace function economy.pup_photo_state(p_user uuid) returns jsonb
language sql stable security definer set search_path = public, economy as $$
  select jsonb_build_object('room_color', s.room_color, 'room_slots', s.room_slots, 'wear', s.wear, 'color', s.color, 'name', s.name)
    from economy.pup_state s where s.user_id = p_user
$$;

create or replace function economy.pup_grad_snapshot_deco(p_user uuid, p_season int) returns void
language plpgsql security definer set search_path = public, economy as $$
begin
  update economy.pup_seasons x set deco_head = s.deco_head, deco_neck = s.deco_neck, wear = s.wear, color = s.color
    from economy.pup_state s where s.user_id = p_user and x.user_id = p_user and x.season = p_season;
  -- 졸업 액자 — 맞는 빈 자리에(놓인 것이 3개 미만일 때만)
  perform economy.pup_place_auto(p_user, jsonb_build_object('frame', p_season), null, 'stand');
end $$;

create or replace function economy.pup_grad_snapshot(p_user uuid, p_season int) returns void
language sql security definer set search_path = public, economy as $$
  select economy.pup_grad_snapshot_deco(p_user, p_season)
$$;

-- ════════════════════════════════════════════════════════════════════
--  4. 공개 함수
-- ════════════════════════════════════════════════════════════════════
create or replace function public.pup_color_set(p_color text) returns jsonb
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
  if p_color is null or not (coalesce(economy.setting('pup_colors'), '[]'::jsonb) ? p_color) then
    return economy.pup_out(v_user) || jsonb_build_object('ok', false, 'reason', 'bad_color');
  end if;
  update economy.pup_state set color = p_color, updated_at = now() where user_id = v_user;
  return economy.pup_out(v_user) || jsonb_build_object('ok', true);
end $$;

create or replace function public.pup_deco_wear(p_slot text, p_code text, p_color int default 1) returns jsonb
language plpgsql security definer set search_path = public, economy as $$
declare
  v_user uuid := auth.uid();
  v_gate jsonb;
  k economy.pup_deco_kinds;
begin
  if v_user is null then
    raise exception '로그인이 필요합니다' using errcode = '28000';
  end if;
  v_gate := economy.pup_gate(v_user);
  if v_gate is not null then
    return v_gate;
  end if;
  perform economy.pup_lock(v_user);
  if p_slot is null or p_slot not in ('HEAD', 'FACE', 'NECK', 'BODY', 'FEET', 'BACK') then
    return economy.pup_out(v_user) || jsonb_build_object('ok', false, 'reason', 'bad_slot');
  end if;
  if p_code is not null then
    select * into k from economy.pup_deco_kinds x where x.code = p_code;
    if k.code is not null and k.phase = '2' then
      return economy.pup_out(v_user) || jsonb_build_object('ok', false, 'reason', 'phase2');
    end if;
    if k.code is null or not exists (select 1 from economy.pup_deco_owned o where o.user_id = v_user and o.code = p_code) then
      return economy.pup_out(v_user) || jsonb_build_object('ok', false, 'reason', 'not_owned');
    end if;
    if k.slot <> p_slot then
      return economy.pup_out(v_user) || jsonb_build_object('ok', false, 'reason', 'bad_slot');
    end if;
    if economy.pup_cur_stage(v_user) < k.stage_min then
      return economy.pup_out(v_user) || jsonb_build_object('ok', false, 'reason', 'lv1');
    end if;
    if p_color is null or p_color < 1 or p_color > greatest(coalesce(array_length(k.colors, 1), 1), 1) then
      return economy.pup_out(v_user) || jsonb_build_object('ok', false, 'reason', 'bad_color');
    end if;
  end if;
  update economy.pup_state set
    wear = case when p_code is null then wear - p_slot else wear || jsonb_build_object(p_slot, jsonb_build_object('code', p_code, 'c', p_color)) end,
    deco_head = case when p_slot = 'HEAD' then p_code else deco_head end,
    deco_neck = case when p_slot = 'NECK' then p_code else deco_neck end,
    updated_at = now()
   where user_id = v_user;
  return economy.pup_out(v_user) || jsonb_build_object('ok', true);
end $$;

create or replace function public.pup_room_color_set(p_color text) returns jsonb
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
  if p_color is distinct from 'TH_BASE'
     and not exists (select 1 from economy.pup_deco_owned o join economy.pup_deco_kinds k on k.code = o.code
                      where o.user_id = v_user and o.code = p_color and k.slot = 'THEME' and k.code like 'TH\_%') then
    return economy.pup_out(v_user) || jsonb_build_object('ok', false, 'reason', 'not_owned');
  end if;
  update economy.pup_state set room_color = p_color, updated_at = now() where user_id = v_user;
  return economy.pup_out(v_user) || jsonb_build_object('ok', true);
end $$;

-- 자리 놓기 · 내리기(p_item null). 같은 소품 · 같은 액자는 한 자리에만(옮긴다)
create or replace function public.pup_room_place(p_spot text, p_item jsonb) returns jsonb
language plpgsql security definer set search_path = public, economy as $$
declare
  v_user uuid := auth.uid();
  v_gate jsonb;
  v_code text;
  v_place text;
  v_colors text[];
  v_c int;
  v_frame int;
  v_item jsonb;
  v_slots jsonb;
  k text;
begin
  if v_user is null then
    raise exception '로그인이 필요합니다' using errcode = '28000';
  end if;
  v_gate := economy.pup_gate(v_user);
  if v_gate is not null then
    return v_gate;
  end if;
  perform economy.pup_lock(v_user);
  if p_spot is null or not (p_spot = any (economy.pup_spot_keys())) then
    return economy.pup_out(v_user) || jsonb_build_object('ok', false, 'reason', 'bad_spot');
  end if;
  if p_item is null or jsonb_typeof(p_item) = 'null' then
    select s.room_slots -> p_spot ->> 'code' into v_code from economy.pup_state s where s.user_id = v_user;
    update economy.pup_state set room_slots = room_slots - p_spot, updated_at = now() where user_id = v_user;
    update economy.pup_deco_owned set placed = false where user_id = v_user and code = v_code;
    return economy.pup_out(v_user) || jsonb_build_object('ok', true);
  end if;
  if p_item ? 'frame' then
    v_frame := (p_item ->> 'frame')::int;
    if not exists (select 1 from economy.pup_seasons x where x.user_id = v_user and x.season = v_frame and x.graduated_at is not null) then
      return economy.pup_out(v_user) || jsonb_build_object('ok', false, 'reason', 'not_owned');
    end if;
    if not economy.pup_spot_accepts(p_spot, 'GRAD_FRAME', 'stand', null) then
      return economy.pup_out(v_user) || jsonb_build_object('ok', false, 'reason', 'bad_kind');
    end if;
    v_item := jsonb_build_object('frame', v_frame);
  elsif p_item ? 'code' then
    v_code := p_item ->> 'code';
    if not exists (select 1 from economy.pup_deco_owned o where o.user_id = v_user and o.code = v_code) then
      return economy.pup_out(v_user) || jsonb_build_object('ok', false, 'reason', 'not_owned');
    end if;
    select x.place_kind, x.colors into v_place, v_colors from economy.pup_deco_kinds x where x.code = v_code;
    if v_place is null or not economy.pup_spot_accepts(p_spot, v_code, v_place, null) then
      return economy.pup_out(v_user) || jsonb_build_object('ok', false, 'reason', 'bad_kind');
    end if;
    v_c := coalesce((p_item ->> 'c')::int, 1);
    if v_c < 1 or v_c > greatest(coalesce(array_length(v_colors, 1), 1), 1) then
      return economy.pup_out(v_user) || jsonb_build_object('ok', false, 'reason', 'bad_color');
    end if;
    v_item := jsonb_build_object('code', v_code, 'c', v_c);
  else
    -- 신발장(2차) · 모르는 모양
    return economy.pup_out(v_user) || jsonb_build_object('ok', false, 'reason', 'bad_kind');
  end if;
  select s.room_slots into v_slots from economy.pup_state s where s.user_id = v_user;
  -- 다른 자리에 같은 것이 있으면 내린다(옮김) · 이 자리에 있던 것은 보관함으로
  foreach k in array economy.pup_spot_keys() loop
    if (v_code is not null and v_slots -> k ->> 'code' = v_code) or (v_frame is not null and (v_slots -> k ->> 'frame')::int = v_frame) then
      v_slots := v_slots - k;
    end if;
  end loop;
  if v_slots -> p_spot ->> 'code' is not null then
    update economy.pup_deco_owned set placed = false where user_id = v_user and code = v_slots -> p_spot ->> 'code';
  end if;
  v_slots := coalesce(v_slots, '{}'::jsonb) || jsonb_build_object(p_spot, v_item);
  update economy.pup_state set room_slots = v_slots, updated_at = now() where user_id = v_user;
  if v_code is not null then
    update economy.pup_deco_owned set placed = true where user_id = v_user and code = v_code;
  end if;
  return economy.pup_out(v_user) || jsonb_build_object('ok', true);
end $$;

create or replace function public.pup_photo_save() returns jsonb
language plpgsql security definer set search_path = public, economy as $$
declare
  v_user uuid := auth.uid();
  v_gate jsonb;
  v_season int;
  v_stage int;
begin
  if v_user is null then
    raise exception '로그인이 필요합니다' using errcode = '28000';
  end if;
  v_gate := economy.pup_gate(v_user);
  if v_gate is not null then
    return v_gate;
  end if;
  perform economy.pup_lock(v_user);
  if coalesce(economy.setting('pup_photo_rule') #>> '{}', 'OFF') <> 'ON' then
    return economy.pup_out(v_user) || jsonb_build_object('ok', false, 'reason', 'off');
  end if;
  select s.season into v_season from economy.pup_state s where s.user_id = v_user;
  v_stage := economy.pup_cur_stage(v_user);
  insert into economy.pup_photos (user_id, season, stage, state) values (v_user, v_season, v_stage, economy.pup_photo_state(v_user))
  on conflict (user_id, season, stage) do update set state = excluded.state, created_at = now();
  return economy.pup_out(v_user) || jsonb_build_object('ok', true, 'saved', jsonb_build_object('season', v_season, 'stage', v_stage));
end $$;

-- 모든 종류: 칸 · 놓는 종류 · 색 · 가짐 · 얻는 곳 · 진척 · 값 · 차수(2차는 보이지 않는다)
create or replace function public.pup_deco_list() returns jsonb
language plpgsql stable security definer set search_path = public, economy as $$
declare
  v_user uuid := auth.uid();
  v_gate jsonb;
  v_q jsonb;
begin
  if v_user is null then
    raise exception '로그인이 필요합니다' using errcode = '28000';
  end if;
  v_gate := economy.pup_gate(v_user);
  if v_gate is not null then
    return v_gate;
  end if;
  v_q := economy.pup_quests_of(v_user);
  return jsonb_build_object('on', true, 'economy', true, 'items', coalesce((
    select jsonb_agg(jsonb_build_object(
             'code', k.code, 'slot', k.slot, 'place_kind', k.place_kind, 'colors', to_jsonb(k.colors),
             'owned', o.code is not null, 'source', o.source, 'placed', coalesce(o.placed, false),
             'from', coalesce(
                (select jsonb_build_object('code', q ->> 'code', 'n', (q ->> 'goal')::int) from jsonb_array_elements(v_q -> 'quests') q
                  where split_part(q ->> 'reward', ':', 2) = k.code limit 1),
                (select jsonb_build_object('code', q ->> 'code', 'n', (q ->> 'goal')::int) from jsonb_array_elements(v_q -> 'events') q
                  where split_part(q ->> 'reward', ':', 2) = k.code limit 1),
                (select jsonb_build_object('code', q ->> 'code', 'n', (q ->> 'goal')::int) from jsonb_array_elements(v_q -> 'mementos') q
                  where q ->> 'code' = k.code limit 1),
                case when economy.setting('pup_exchange') ? k.code then jsonb_build_object('code', 'SHOP', 'n', (economy.setting('pup_exchange') ->> k.code)::int) end,
                case when economy.setting('pup_room_colors') ? k.code then jsonb_build_object('code', economy.setting('pup_room_colors') ->> k.code, 'n', null) end,
                case when economy.setting('pup_gift_deco_order') ? k.code
                       or exists (select 1 from jsonb_each(coalesce(economy.setting('pup_deco_sets'), '{}')) e where e.value ? k.code)
                     then jsonb_build_object('code', 'GIFT', 'n', null) end),
             'progress', coalesce(
                (select (q ->> 'progress')::int from jsonb_array_elements(v_q -> 'quests') q where split_part(q ->> 'reward', ':', 2) = k.code limit 1),
                (select (q ->> 'progress')::int from jsonb_array_elements(v_q -> 'events') q where split_part(q ->> 'reward', ':', 2) = k.code limit 1),
                (select (q ->> 'progress')::int from jsonb_array_elements(v_q -> 'mementos') q where q ->> 'code' = k.code limit 1)),
             'price', (economy.setting('pup_exchange') ->> k.code)::int,
             'phase', k.phase) order by k.sort, k.code)
      from economy.pup_deco_kinds k
      left join economy.pup_deco_owned o on o.user_id = v_user and o.code = k.code
     where economy.pup_kind_open(k.code)), '[]'::jsonb));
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
