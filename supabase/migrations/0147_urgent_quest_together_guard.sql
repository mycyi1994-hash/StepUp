-- 긴급 퀘스트와 다른 함께 뛰기가 겹치지 않게 (2026-12-14 사용자 시험 — "참여 중에 번개를 열거나 크루 달리기에 참여 등 꼬일 일이 많음")
--
-- 1. 긴급 퀘스트에 참여한 사람은 퀘스트가 끝날 때까지(출발 + 제한 시간, 퀘스트 러닝을 올리면 그 뒤로는 풀림)
--    번개러닝(참가 · 열기) · 크루 달리기 대기실에 들어가지 못한다 — 들어가는 길이 여럿이라(번개 참가 · 바로 열기 · 글쓰기 ·
--    크루 방 열기 · 들어가기 · 예전 앱) 함수마다 고치지 않고 두 표(flash_participants · party_members)에 넣기 전에 막는다.
-- 2. 반대로 다른 함께 뛰기 대기실에 있거나(최근 10분 안에 방을 본 열린 방) 퀘스트 시간과 겹치는 번개에 참가했으면
--    긴급 퀘스트에 참여하지 못한다(urgent_quest_join — 0146 본문 + 그 검사. 이 파일이 마지막 정의다).
-- 3. 전수 점검 고침(0146 본문 + 고칠 곳 — 이 파일이 마지막 정의다):
--    economy.urgent_quest_settle(같은 사람의 퀘스트 러닝은 하나 — 동시에 두 번 올려도 상자 하나 · 완주 시간은 출발 ~ 끝 실제 시간) ·
--    public.record_session(다른 러닝이 먼저 퀘스트 러닝이 됐으면 평소대로) · economy.urgent_quest_tick(보낼 것이 없으면 잠그지 않음 ·
--    여는 푸시는 마지막으로 알린 앱 판으로 — economy.urgent_quest_push_for) · public.ops_urgent_quest_fire(오늘 저절로 열 퀘스트와 겹치면 거절).
-- 끄기: 설정 urgent_quest_guard = false.

insert into public.economy_settings (key, value) values ('urgent_quest_guard', 'true')
on conflict (key) do nothing;

-- 이 사람이 지금 묶여 있는 긴급 퀘스트(없으면 null) — 참여했고 · 거두지 않았고 · 끝나지 않았고 · 퀘스트 러닝을 아직 올리지 않음.
-- 늦은 출발 창이 지난 뒤에는 달리는 중 소식(ping — 출발 뒤 seen_at)이 있었던 사람만 — 출발을 놓친 사람을 한 시간 내내 막지 않는다
create or replace function economy.urgent_quest_busy(p_user uuid) returns bigint
language sql stable security definer set search_path = public, economy as $$
  select q.id
    from economy.urgent_quest_members m
    join economy.urgent_quests q on q.id = m.quest_id
   where m.user_id = p_user
     and q.cancelled_at is null
     and m.session_id is null and m.done_at is null
     and now() < q.start_at + make_interval(mins => q.limit_min)
     and (now() < q.start_at + make_interval(mins => q.late_min) or m.seen_at >= q.start_at)
     and coalesce(economy.setting('urgent_quest_guard') #>> '{}', 'true') = 'true'
   order by q.start_at desc
   limit 1
$$;
revoke all on function economy.urgent_quest_busy(uuid) from public, anon, authenticated;

create or replace function economy.urgent_quest_guard_together() returns trigger
language plpgsql security definer set search_path = public, economy as $$
declare
  v_quest bigint := economy.urgent_quest_busy(new.user_id);
  v_end timestamptz;
  v_meet timestamptz;
begin
  if v_quest is null then return new; end if;
  -- 이미 든 줄을 다시 쓰는 것(방 다시 열기 · 같은 번개 다시 참가 — on conflict)은 막지 않는다
  if tg_table_name = 'party_members' then
    if exists (select 1 from public.party_members x where x.party_id = new.party_id and x.user_id = new.user_id) then
      return new;
    end if;
  else
    if exists (select 1 from public.flash_participants x where x.post_id = new.post_id and x.user_id = new.user_id) then
      return new;
    end if;
    -- 퀘스트가 끝난 뒤에 모이는 번개(내일 번개 등)는 참가해 둘 수 있다
    select q.start_at + make_interval(mins => q.limit_min) into v_end from economy.urgent_quests q where q.id = v_quest;
    select p.meet_at into v_meet from public.posts p where p.id = new.post_id;
    if v_meet is not null and v_meet >= v_end then
      return new;
    end if;
  end if;
  raise exception '긴급 퀘스트에 참여 중이에요. 퀘스트가 끝난 뒤에 함께 뛰기에 들어갈 수 있어요' using errcode = '22023';
end $$;
revoke all on function economy.urgent_quest_guard_together() from public, anon, authenticated;

drop trigger if exists party_members_urgent_quest on public.party_members;
create trigger party_members_urgent_quest before insert on public.party_members
  for each row execute function economy.urgent_quest_guard_together();

drop trigger if exists flash_participants_urgent_quest on public.flash_participants;
create trigger flash_participants_urgent_quest before insert on public.flash_participants
  for each row execute function economy.urgent_quest_guard_together();

-- 참여하기 · 취소(0146 본문 + 다른 함께 뛰기 검사)
create or replace function public.urgent_quest_join(p_quest bigint, p_join boolean default true) returns jsonb
language plpgsql security definer set search_path = public, economy as $$
declare
  v_user uuid := auth.uid();
  q economy.urgent_quests;
begin
  if v_user is null then
    raise exception '로그인이 필요합니다' using errcode = '28000';
  end if;
  if not economy.urgent_quest_for(v_user) then
    raise exception '긴급 퀘스트가 없습니다' using errcode = '22023';
  end if;
  select * into q from economy.urgent_quests where id = p_quest and cancelled_at is null;
  if q.id is null or now() < q.open_at then
    raise exception '긴급 퀘스트가 없습니다' using errcode = '22023';
  end if;
  if now() >= q.start_at then
    raise exception '모집이 끝났습니다' using errcode = '23514';
  end if;
  if p_join then
    if coalesce(economy.setting('urgent_quest_guard') #>> '{}', 'true') = 'true'
       and not exists (select 1 from economy.urgent_quest_members where quest_id = q.id and user_id = v_user) then
      -- 다른 긴급 퀘스트(운영자가 연 것 · 그날 저절로 연 것)에 이미 참여함
      if economy.urgent_quest_busy(v_user) is not null then
        raise exception '다른 긴급 퀘스트에 참여 중이에요' using errcode = '23514';
      end if;
      -- 열린 크루 · 번개 대기실(최근 10분 안에 방을 본) — 나온 뒤에 참여한다
      if exists (select 1 from public.party_members pm join public.parties p on p.id = pm.party_id
                  where pm.user_id = v_user and p.status <> 'FINISHED' and pm.last_seen > now() - interval '10 minutes') then
        raise exception '다른 함께 뛰기 대기실에 있어요. 거기서 나온 뒤에 참여할 수 있어요' using errcode = '23514';
      end if;
      -- 퀘스트 시간과 겹치는 번개에 참가함(모이는 시각이 지금 1시간 전 ~ 퀘스트 끝)
      if exists (select 1 from public.flash_participants f join public.posts p on p.id = f.post_id
                  where f.user_id = v_user and p.category = 'FLASH'
                    and p.meet_at between now() - interval '1 hour' and q.start_at + make_interval(mins => q.limit_min)) then
        raise exception '이 시간에 참가한 번개러닝이 있어요. 번개 참가를 취소한 뒤에 참여할 수 있어요' using errcode = '23514';
      end if;
    end if;
    insert into economy.urgent_quest_members (quest_id, user_id) values (q.id, v_user)
    on conflict (quest_id, user_id) do nothing;
  else
    delete from economy.urgent_quest_members where quest_id = q.id and user_id = v_user;
  end if;
  return economy.urgent_quest_card(q, v_user);
end $$;
revoke all on function public.urgent_quest_join(bigint, boolean) from public, anon;
grant execute on function public.urgent_quest_join(bigint, boolean) to authenticated;

-- ════════════════════════════════════════════════════════════════════
--  전수 점검 고침 — 0146 본문을 옮겨 고칠 곳만 바꿨다(0147 이 마지막 정의)
-- ════════════════════════════════════════════════════════════════════
-- 여는 푸시를 받을 사람 — 푸시는 부른 사람의 머리글이 아니라 각자 마지막으로 알린 앱 판을 본다
create or replace function economy.urgent_quest_push_for(p_user uuid) returns boolean
language plpgsql stable security definer set search_path = public, economy as $$
declare
  v_rule text := economy.urgent_quest_rule();
begin
  if p_user is null or v_rule not in ('TEST', 'ON') then return false; end if;
  if economy.urgent_quest_tester(p_user) then return true; end if;
  if v_rule <> 'ON' then return false; end if;
  return coalesce((select c.version_code from public.app_clients c where c.user_id = p_user), 0)
         >= coalesce(economy.fx('urgent_quest_min_version', 34), 34);
end $$;
revoke all on function economy.urgent_quest_push_for(uuid) from public, anon, authenticated;

create or replace function economy.urgent_quest_settle(p_quest bigint, p_session bigint, p_snap jsonb) returns void
language plpgsql security definer set search_path = public, economy as $$
declare
  w public.walk_sessions;
  q economy.urgent_quests;
  v_need numeric;
  v_reach_sec numeric;
  v_done boolean;
  v_xp int;
  v_before int;
  v_reason text;
  v_cut text;
begin
  select * into w from public.walk_sessions where id = p_session;
  select * into q from economy.urgent_quests where id = p_quest;
  if w.id is null or q.id is null then return; end if;
  -- 0147: 한 사람의 퀘스트 러닝은 하나 — 줄을 잡고 이미 정해졌으면(같은 러닝을 동시에 두 번 · 다른 러닝이 먼저) 아무것도 하지 않는다
  perform 1 from economy.urgent_quest_members m
   where m.quest_id = q.id and m.user_id = w.user_id and m.session_id is null
   for update;
  if not found then return; end if;

  -- 되돌리기 — SUP 원장 한 줄 · 개인 에너지 · 신발(러닝 전 값으로. 과속 신고로 깎인 러닝은 신고 몫만 남긴다)
  delete from public.sup_ledger where session_id = w.id;
  if coalesce(w.energy_used, 0) > 0 and w.energy_pool = 'PERSONAL' then
    update public.energy_days set used = greatest(used - w.energy_used, 0)
     where user_id = w.user_id and day = economy.game_day(w.started_at);
  end if;
  if w.sneaker_id is not null and p_snap ? w.sneaker_id::text
     and not exists (select 1 from public.run_penalties x where x.user_id = w.user_id and x.run_started_at = w.started_at) then
    v_before := (p_snap -> w.sneaker_id::text ->> 'dur')::int;
    update public.market_sneakers set dur_now = greatest(dur_now, least(v_before, dur_max)), updated_at = now()
     where id = w.sneaker_id and status <> 'BURNED';
  end if;
  -- 적립 · 에너지 상한에 관한 까닭은 이 러닝에 맞지 않는다
  v_reason := coalesce(w.verdict_reason, '');
  foreach v_cut in array array['에너지를 다 썼습니다', '하루 최대 SUP 에 걸렸습니다', '하루 적립 금액 상한에 걸렸습니다',
                               '경로 없는 러닝의 하루 상한에 걸렸습니다', '하루에 올릴 수 있는 적립 상한에 걸렸습니다',
                               '신발이 다 닳은 뒤의 걸음은 일부만 적립했습니다', '내구도가 다 닳아 적립이 없습니다',
                               '내구도가 다 닳은 뒤의 걸음은 적립하지 않습니다'] loop
    v_reason := replace(v_reason, v_cut, '');
  end loop;
  v_reason := btrim(regexp_replace(regexp_replace(v_reason, '( · )+', ' · ', 'g'), '^ · | · $', '', 'g'));
  update public.walk_sessions
     set points_awarded = 0, energy_used = 0, energy_pool = 'QUEST', together_base = 0, verdict_reason = v_reason
   where id = w.id;

  -- 완주 — 무효가 아니고 · 거리 ≥ km · 그 거리에 닿는 시간(평균 페이스) ≤ 제한 시간
  v_need := q.km * 1000;
  v_done := w.verdict <> 'VOID' and coalesce(w.distance_meters, 0) >= v_need;
  if v_done then
    -- 0147: 앱이 보낸 달린 시간이 아니라 출발 ~ 끝 실제 시간(멈춘 시간도 든다 — "출발 뒤 1시간 안에")
    v_reach_sec := greatest(coalesce(w.duration_sec, 0), extract(epoch from (w.ended_at - w.started_at)))
                   * v_need / greatest(w.distance_meters, 1);
    v_done := v_reach_sec <= q.limit_min * 60;
  end if;
  v_xp := case when w.verdict = 'VOID' then 0
               else floor(greatest(coalesce(w.reward_steps, 0), 0)
                          * greatest(coalesce(economy.fx('urgent_quest_xp_mult', 2), 2) - 1, 0))::int end;
  update economy.urgent_quest_members
     set session_id = w.id, run_started_at = w.started_at,
         km = greatest(km, round((coalesce(w.distance_meters, 0) / 1000.0)::numeric, 3)),
         done_at = case when v_done then now() end,
         finish_at = case when v_done then w.started_at + make_interval(secs => v_reach_sec) end,
         box_given = v_done, xp_steps = v_xp
   where quest_id = q.id and user_id = w.user_id and session_id is null;
  if v_done then
    perform economy.item_add(w.user_id, 'QUEST_BOX', 1);
  end if;
  if v_xp > 0 then
    perform economy.runner_bonus_add(w.user_id, 'QUEST:' || q.id, v_xp);
  end if;
end $$;
revoke all on function economy.urgent_quest_settle(bigint, bigint, jsonb) from public, anon, authenticated;

create or replace function public.record_session(
  p_started_at timestamptz,
  p_ended_at timestamptz,
  p_steps int,
  p_duration_sec int,
  p_track text default '',
  p_boost_bps int default 0,
  p_party_size int default 1,
  p_faction text default '',
  p_mock_location boolean default false,
  p_sneaker bigint default null
)
returns table (
  session_id bigint,
  verdict text,
  points_awarded numeric,
  balance numeric,
  verdict_reason text,
  reward_luck numeric
)
language plpgsql
security definer
set search_path = public, economy
as $$
declare
  r record;
  v_snap jsonb;
  v_reason text;
  v_points numeric;
  v5 boolean := economy.stat_v5_for(auth.uid());
  v_quest bigint;
begin
  -- 0146: 긴급 퀘스트 러닝(참여한 사람의 출발 무렵 러닝, 처음 올릴 때만) — 에너지 · 내구도 · SUP 를 되돌린다
  if auth.uid() is not null
     and not exists (select 1 from public.walk_sessions w where w.user_id = auth.uid() and w.started_at = p_started_at) then
    v_quest := economy.urgent_quest_run_of(auth.uid(), p_started_at);
  end if;
  -- 5판(전체 · 시험 계정): 달리기 전 신발 상태(남은 · 최대 내구도 · 손상) — 착화감의 상태 · 손상 · 출발 버프 · 경험치 걸음을 셈한다
  if (v5 or v_quest is not null) and auth.uid() is not null then
    select coalesce(jsonb_object_agg(m.id::text, jsonb_build_object('dur', m.dur_now, 'max', m.dur_max, 'dmg', m.damaged_at is not null)), '{}'::jsonb)
      into v_snap
      from public.market_sneakers m where m.owner_id = auth.uid();
  end if;
  select * into r from economy.record_session_v4(p_started_at, p_ended_at, p_steps, p_duration_sec, p_track, p_boost_bps,
                                                 p_party_size, p_faction, p_mock_location, p_sneaker);
  if v_quest is not null and r.session_id is not null then
    perform economy.urgent_quest_settle(v_quest, r.session_id, coalesce(v_snap, '{}'::jsonb));
    -- 0147: 다른 러닝이 먼저 퀘스트 러닝이 됐으면 이 러닝은 평소대로(아래)
    if exists (select 1 from economy.urgent_quest_members m
                where m.quest_id = v_quest and m.user_id = auth.uid() and m.session_id = r.session_id) then
      select w.verdict_reason into v_reason from public.walk_sessions w where w.id = r.session_id;
      return query select r.session_id, r.verdict, 0::numeric, economy.balance_of(auth.uid()), coalesce(v_reason, ''), r.reward_luck;
      return;
    end if;
  end if;
  if v5 and r.session_id is not null then
    perform economy.v5_after_session(r.session_id, coalesce(v_snap, '{}'::jsonb));
    select w.points_awarded, w.verdict_reason into v_points, v_reason from public.walk_sessions w where w.id = r.session_id;
    return query select r.session_id, r.verdict, coalesce(v_points, r.points_awarded), economy.balance_of(auth.uid()),
                        coalesce(v_reason, r.verdict_reason), r.reward_luck;
    return;
  end if;
  return query select r.session_id, r.verdict, r.points_awarded, r.balance, r.verdict_reason, r.reward_luck;
end $$;
revoke all on function public.record_session(timestamptz, timestamptz, int, int, text, int, int, text, boolean, bigint) from public, anon;
grant execute on function public.record_session(timestamptz, timestamptz, int, int, text, int, int, text, boolean, bigint) to authenticated;

create or replace function economy.urgent_quest_tick() returns int
language plpgsql security definer set search_path = public, economy as $$
declare
  q economy.urgent_quests;
  v_user uuid;
  v_n int := 0;
  v_mins int;
begin
  if economy.urgent_quest_rule() not in ('TEST', 'ON') then return 0; end if;
  q := economy.urgent_quest_current();
  if q.id is null then return 0; end if;
  -- 0147: 보낼 것이 없으면 잠그지 않는다 · 다른 요청이 보내는 중이면 기다리지 않는다(앱이 물을 때마다 부른다)
  if (q.pushed_open_at is not null or now() >= q.start_at - interval '1 minute')
     and (q.pushed_start_at is not null or now() < q.start_at
          or now() >= q.start_at + make_interval(mins => greatest(q.late_min, 1))) then
    return 0;
  end if;
  if not pg_try_advisory_xact_lock(hashtext('urgent_quest_push:' || q.id)) then return 0; end if;
  select * into q from economy.urgent_quests where id = q.id;

  -- 여는 알림 — 모집 마감 1분 전까지만(늦게 깬 tick 이 이미 끝난 모집을 알리지 않게)
  if q.pushed_open_at is null and now() < q.start_at - interval '1 minute' then
    update economy.urgent_quests set pushed_open_at = now() where id = q.id;
    v_mins := greatest(ceil(extract(epoch from (q.start_at - now())) / 60), 1)::int;
    for v_user in select distinct t.user_id from public.push_tokens t loop
      if economy.urgent_quest_push_for(v_user) then
        perform public.push_enqueue(v_user, 'QUEST_OPEN',
                                    jsonb_build_object('km', trim_scale(q.km), 'min', v_mins), 'quest');
        v_n := v_n + 1;
      end if;
    end loop;
  end if;

  -- 출발 알림 — 참여한 사람 가운데 아직 달리는 소식이 없는 사람에게(늦게 와도 되는 창 안에서만)
  if q.pushed_start_at is null and now() >= q.start_at
     and now() < q.start_at + make_interval(mins => greatest(q.late_min, 1)) then
    update economy.urgent_quests set pushed_start_at = now() where id = q.id;
    for v_user in select m.user_id from economy.urgent_quest_members m
                   where m.quest_id = q.id and m.session_id is null
                     and (m.seen_at is null or m.seen_at < now() - interval '30 seconds') loop
      perform public.push_enqueue(v_user, 'QUEST_START', jsonb_build_object('km', trim_scale(q.km)), 'quest');
      v_n := v_n + 1;
    end loop;
  end if;
  return v_n;
end $$;
revoke all on function economy.urgent_quest_tick() from public, anon, authenticated;

create or replace function public.ops_urgent_quest_fire(p_token text, p_recruit_min int, p_confirm text default null) returns jsonb
language plpgsql security definer set search_path = public, economy as $$
declare
  v_session economy.ops_sessions := economy.ops_session_of(p_token);
  v_refuse jsonb;
  q economy.urgent_quests;
  v_n int;
begin
  v_refuse := economy.ops_confirm(v_session, p_confirm, 'urgent_quest_fire', true);
  if v_refuse is not null then return v_refuse; end if;
  if coalesce(p_recruit_min, 0) not between 1 and 60 then
    return jsonb_build_object('ok', false, 'code', 'bad_value', 'message', '모집 시간은 1 ~ 60분');
  end if;
  if economy.urgent_quest_rule() not in ('TEST', 'ON') then
    return jsonb_build_object('ok', false, 'code', 'off', 'message', '긴급 퀘스트가 꺼져 있습니다(TEST 나 ON 으로)');
  end if;
  perform pg_advisory_xact_lock(hashtext('urgent_quest_fire'));
  if exists (select 1 from economy.urgent_quests u where u.cancelled_at is null and u.open_at <= now()
               and now() < u.start_at + make_interval(mins => u.limit_min)) then
    return jsonb_build_object('ok', false, 'code', 'busy', 'message', '지금 진행 중인 긴급 퀘스트가 있습니다');
  end if;
  -- 0147: 오늘 저절로 열 퀘스트와 겹치면(지금 연 퀘스트가 끝나기 전에 열림) 열지 않는다 — 한 화면에 하나만 보인다
  q := economy.urgent_quest_today();
  if q.id is not null and q.cancelled_at is null and q.open_at > now()
     and q.open_at < date_trunc('minute', now()) + make_interval(mins => p_recruit_min + coalesce(economy.fx('urgent_quest_limit_min', 60), 60)::int + 30) then
    return jsonb_build_object('ok', false, 'code', 'overlap',
                              'message', format('오늘 %s 에 저절로 열릴 퀘스트와 겹칩니다. 그 퀘스트를 거둔 뒤에 여세요',
                                                to_char(q.open_at at time zone 'Asia/Seoul', 'HH24:MI')));
  end if;
  -- 다음 분 00초에 열고(분에 맞춘다) 그 뒤 p_recruit_min 분에 출발
  q := economy.urgent_quest_make(date_trunc('minute', now()), p_recruit_min, false, economy.ops_actor(p_token));
  if q.open_at < now() - interval '1 minute' then
    update economy.urgent_quests set open_at = date_trunc('minute', now()) where id = q.id returning * into q;
  end if;
  v_n := economy.urgent_quest_tick();
  insert into public.admin_audit (actor, action, target, detail)
  values (null, 'urgent_quest_fire', q.id::text,
          jsonb_build_object('by', economy.ops_actor(p_token), 'recruit_min', p_recruit_min, 'pushed', v_n));
  return jsonb_build_object('ok', true, 'id', q.id, 'open_at', q.open_at, 'start_at', q.start_at, 'pushed', v_n);
end $$;
revoke all on function public.ops_urgent_quest_fire(text, int, text) from public;
