-- 0143 스댕이 2차 보강 — 졸업 선물 고르기 칸 · 주 보상 표 · 게이지 반 넘김 · 방 사진 앨범 읽기
--
-- 0142 다음, 덧붙이기만. 예전 앱이 깨지지 않게 칸만 늘린다(모양 · 인자는 그대로).
-- - pup_me() · 모든 쓰기 응답(economy.pup_out)에 gift_options · week.rewards · half 를 더한다.
--   **economy.pup_out 은 0143 이 마지막 정의다**(0140 은 pup_view_econ 을 그대로 돌려줬다) — 다시 고칠 때 0143 을 복사한다.
--   pup_me 는 0140 에서 pup_view_econ 을 바로 불렀다 — 같은 칸이 붙게 pup_out 을 부르도록 다시 정의한다(0143 이 마지막 정의).
-- - pup_half_seen(단계) — 게이지 반 넘김을 본 것으로(원장 HALF:<시즌>:<단계>, 보상 없음 · 다시 불러도 같음).
-- - pup_photos(시즌) — 내 방 사진(economy.pup_photos) 읽기. pup_photo_rule 이 ON 일 때만.
-- 새 설정 · 표 · 스위치는 없다. 소품 이름은 서버에 없다(코드만 — 「뿔테 안경」은 앱 글, 코드 ROUND_GLASSES 그대로).

-- ════════════════════════════════════════════════════════════════════
--  1. 안쪽 함수
-- ════════════════════════════════════════════════════════════════════
-- 졸업 선물 고르기 칸 — BOX · PACK · DECO 차례(설정 pup_gift_options 에 있는 것만). 상자는 가입 뒤 pup_gift_box_min_days 가
-- 안 됐으면 잠긴 때까지(pup_season_start 의 box_days 거절과 같은 값 · 같은 셈)
create or replace function economy.pup_gift_options(p_user uuid) returns jsonb
language sql stable security definer set search_path = public, economy as $$
  with o as (select coalesce(economy.setting('pup_gift_options'), '{}'::jsonb) as v),
  m as (select greatest(coalesce(economy.setting_num('pup_gift_box_min_days'), 0), 0)::int as d),
  c as (select coalesce((select p.created_at from public.profiles p where p.id = p_user), now()) as at)
  select coalesce(jsonb_agg(jsonb_build_object(
           'gift', g.code,
           'reward', o.v ->> g.code,
           'locked_until', case when g.code = 'BOX' and m.d > 0 and c.at > now() - make_interval(days => m.d)
                                then to_jsonb(c.at + make_interval(days => m.d)) else 'null'::jsonb end)
         order by g.ord), '[]'::jsonb)
    from (values ('BOX', 1), ('PACK', 2), ('DECO', 3)) g(code, ord), o, m, c
   where o.v ? g.code
$$;

-- 게이지 반 넘김 — 지금 단계(2단계부터, 다 자라기 전)의 게이지가 50% 이상이고 HALF 원장이 없으면 ready
create or replace function economy.pup_half_of(p_user uuid, p_view jsonb) returns jsonb
language sql stable security definer set search_path = public, economy as $$
  select case
    when coalesce((p_view ->> 'stage')::int, 0) <= 1 or coalesce((p_view ->> 'grown')::boolean, false)
         or coalesce((p_view ->> 'need_season')::boolean, false) or p_view -> 'gauge' ->> 'to_stage' is null then 'null'::jsonb
    else jsonb_build_object(
      'stage', (p_view ->> 'stage')::int,
      'ready', coalesce((p_view -> 'gauge' ->> 'pct')::int, 0) >= 50
               and not exists (select 1 from economy.pup_ledger l
                                where l.user_id = p_user and l.key = 'HALF:' || (p_view ->> 'season') || ':' || (p_view ->> 'stage')))
    end
$$;

-- 보기 · 응답에 늘 붙이는 것(0143 이 마지막 정의 — 0140 본문 + 세 칸)
create or replace function economy.pup_out(p_user uuid) returns jsonb
language plpgsql stable security definer set search_path = public, economy as $$
declare
  v jsonb := economy.pup_view_econ(p_user);
begin
  return v || jsonb_build_object(
    'gift_options', economy.pup_gift_options(p_user),
    'week', coalesce(v -> 'week', '{}'::jsonb) || jsonb_build_object('rewards', coalesce(economy.setting('pup_week_rewards'), '{}'::jsonb)),
    'half', economy.pup_half_of(p_user, v));
end $$;

-- ════════════════════════════════════════════════════════════════════
--  2. 공개 함수
-- ════════════════════════════════════════════════════════════════════
-- 0140 본문 그대로, 새 경제면 pup_out 으로(0143 이 마지막 정의)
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
  return economy.pup_out(v_user);
end $$;

-- 게이지 반 넘김을 봤다 — 원장 한 줄(보상 없음). 다시 불러도 같은 답
create or replace function public.pup_half_seen(p_stage int) returns jsonb
language plpgsql security definer set search_path = public, economy as $$
declare
  v_user uuid := auth.uid();
  v_day date := economy.game_day(now());
  v_gate jsonb;
  v jsonb;
  v_key text;
begin
  if v_user is null then
    raise exception '로그인이 필요합니다' using errcode = '28000';
  end if;
  v_gate := economy.pup_gate(v_user);
  if v_gate is not null then
    return v_gate;
  end if;
  perform economy.pup_lock(v_user);
  v := economy.pup_view_econ(v_user);
  if p_stage is null or economy.pup_half_of(v_user, v) = 'null'::jsonb or (v ->> 'stage')::int <> p_stage then
    return economy.pup_out(v_user) || jsonb_build_object('ok', false, 'reason', 'stage');
  end if;
  v_key := 'HALF:' || (v ->> 'season') || ':' || p_stage;
  if not exists (select 1 from economy.pup_ledger l where l.user_id = v_user and l.key = v_key) then
    if coalesce((v -> 'gauge' ->> 'pct')::int, 0) < 50 then
      return economy.pup_out(v_user) || jsonb_build_object('ok', false, 'reason', 'not_ready');
    end if;
    insert into economy.pup_ledger (user_id, key, day) values (v_user, v_key, v_day) on conflict do nothing;
  end if;
  return economy.pup_out(v_user) || jsonb_build_object('ok', true);
end $$;

-- 내 방 사진 — 시즌(null 이면 지금 시즌)의 단계별 사진과 그때의 방 상태(economy.pup_photo_state 그대로)
create or replace function public.pup_photos(p_season int default null) returns jsonb
language plpgsql stable security definer set search_path = public, economy as $$
declare
  v_user uuid := auth.uid();
  v_gate jsonb;
  v_cur int;
  v_season int;
begin
  if v_user is null then
    raise exception '로그인이 필요합니다' using errcode = '28000';
  end if;
  v_gate := economy.pup_gate(v_user);
  if v_gate is not null then
    return v_gate;
  end if;
  if coalesce(economy.setting('pup_photo_rule') #>> '{}', 'OFF') <> 'ON' then
    return jsonb_build_object('on', true, 'economy', true, 'ok', false, 'reason', 'off');
  end if;
  v_cur := coalesce((select s.season from economy.pup_state s where s.user_id = v_user), 1);
  v_season := coalesce(p_season, v_cur);
  if v_season < 1 or v_season > v_cur then
    return jsonb_build_object('on', true, 'economy', true, 'ok', false, 'reason', 'season');
  end if;
  return jsonb_build_object('on', true, 'economy', true, 'ok', true, 'season', v_season,
    'seasons', coalesce((select jsonb_agg(distinct p.season order by p.season) from economy.pup_photos p where p.user_id = v_user), '[]'::jsonb),
    'photos', coalesce((select jsonb_agg(jsonb_build_object('stage', p.stage, 'at', p.created_at, 'state', p.state) order by p.stage)
                          from economy.pup_photos p where p.user_id = v_user and p.season = v_season), '[]'::jsonb));
end $$;

-- ════════════════════════════════════════════════════════════════════
--  3. 권한(0141 · 0142 와 같다 — 안쪽은 거두고 공개는 앱 역할만)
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
