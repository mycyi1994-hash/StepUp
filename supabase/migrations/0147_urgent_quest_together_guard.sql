-- 긴급 퀘스트와 다른 함께 뛰기가 겹치지 않게 (2026-12-14 사용자 시험 — "참여 중에 번개를 열거나 크루 달리기에 참여 등 꼬일 일이 많음")
--
-- 1. 긴급 퀘스트에 참여한 사람은 퀘스트가 끝날 때까지(출발 + 제한 시간, 퀘스트 러닝을 올리면 그 뒤로는 풀림)
--    번개러닝(참가 · 열기) · 크루 달리기 대기실에 들어가지 못한다 — 들어가는 길이 여럿이라(번개 참가 · 바로 열기 · 글쓰기 ·
--    크루 방 열기 · 들어가기 · 예전 앱) 함수마다 고치지 않고 두 표(flash_participants · party_members)에 넣기 전에 막는다.
-- 2. 반대로 다른 함께 뛰기 대기실에 있거나(최근 10분 안에 방을 본 열린 방) 퀘스트 시간과 겹치는 번개에 참가했으면
--    긴급 퀘스트에 참여하지 못한다(urgent_quest_join — 0146 본문 + 그 검사. 이 파일이 마지막 정의다).
-- 끄기: 설정 urgent_quest_guard = false.

insert into public.economy_settings (key, value) values ('urgent_quest_guard', 'true')
on conflict (key) do nothing;

-- 이 사람이 지금 묶여 있는 긴급 퀘스트(없으면 null) — 참여했고 · 거두지 않았고 · 끝나지 않았고 · 퀘스트 러닝을 아직 올리지 않음
create or replace function economy.urgent_quest_busy(p_user uuid) returns bigint
language sql stable security definer set search_path = public, economy as $$
  select q.id
    from economy.urgent_quest_members m
    join economy.urgent_quests q on q.id = m.quest_id
   where m.user_id = p_user
     and q.cancelled_at is null
     and m.session_id is null and m.done_at is null
     and now() < q.start_at + make_interval(mins => q.limit_min)
     and coalesce(economy.setting('urgent_quest_guard') #>> '{}', 'true') = 'true'
   order by q.start_at desc
   limit 1
$$;
revoke all on function economy.urgent_quest_busy(uuid) from public, anon, authenticated;

create or replace function economy.urgent_quest_guard_together() returns trigger
language plpgsql security definer set search_path = public, economy as $$
begin
  if economy.urgent_quest_busy(new.user_id) is not null then
    raise exception '긴급 퀘스트에 참여 중이에요. 퀘스트가 끝난 뒤에 함께 뛰기에 들어갈 수 있어요' using errcode = '22023';
  end if;
  return new;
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
