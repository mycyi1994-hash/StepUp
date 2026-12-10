# 스댕이 키우기 0140 ~ 0143 — 서버 ↔ 앱 약속 (2026-12)

서버 마이그레이션 `0140_pup_economy.sql`(경제 · 미션 · 상한 · 졸업 · 도전 과제 · 교환대) ·
`0141_pup_deco.sql`(꾸미기 · 내 색 · 방 자리 · 사진) · `0142_pup_theme.sql`(테마 방 · 성격 · 좋아하는 소품 · 친구 방 보기) ·
`0143_pup_more.sql`(졸업 선물 고르기 칸 · 주 보상 표 · 게이지 반 넘김 · 방 사진 앨범 — 10장)이
앱에 주는 함수와 답의 모양. 숫자는 서버 설정에서 읽는다 — 앱은 셈하지 않고 받은 값을 그린다.
검사는 `supabase/tests/pup_test.sql`(run.sh 가 돌린다).

## 0. 스위치 · 문

| 설정 | 기본 | 뜻 |
|---|---|---|
| `pup_rule` | `"ON"`(0129) | 스댕이 전체. 아니면 모든 함수가 `{"on": false}` |
| `pup_economy_rule` | `"OFF"` | `OFF` 0129 규칙 그대로 · `TEST` 시험 계정(`economy.test_accounts`)만 새 경제 · `ON` 모두(일부는 `pup_holdout` 비율로 빠짐) |
| `pup_new_app_version` | `33` | 이 판(머리글 `x-stepup-version`, iOS 는 늘 새 판) 아래의 앱이 부르는 `pup_feed` 는 0129 규칙 |
| `pup_photo_rule` | `"ON"` | 사진 저장(`pup_photo_save`) |
| `pup_persona_rule` · `pup_auto_rule` · `pup_fav_rule` | 켬 | 성격 · 자동 진열 · 좋아하는 소품 |
| `pup_friend_view_rule` | `"OFF"` | 친구 방 보기(`pup_friends` · `pup_friend_room`) |
| `pup_friend_rule` · `pup_heart_rule` · `pup_shoe_rule` | `"OFF"` | 2차(함수 없음 — 표만 있다) |

새 경제가 꺼진 사람에게 새 함수는 아무것도 쓰지 않고 이것만 돌려준다.

```json
{"on": true, "economy": false, "holdout": false}
```

`holdout` 은 `ON` 인데 비교군으로 빠진 사람만 true.

공통:
- 로그인 안 하면 `28000`.
- 요청 번호(`p_req`)가 비면 `22023`.
- 거절은 예외가 아니라 `{"ok": false, "reason": "..."}` 이고, 그 위에 지금 상태(`pup_me` 와 같은 칸)가 함께 온다.
- 같은 요청 번호로 다시 부르면 처음 답과 같은 결과에 `"replay": true` 가 붙는다(두 번 쓰지 않는다).

## 1. 상태 — `pup_me() → jsonb`

읽기만 한다(행을 만들지 않는다). 쓰기 함수는 모두 이 칸들 위에 자기 칸을 더해 돌려준다(`pup_out`).

```json
{
  "on": true, "economy": true, "holdout": false,
  "server_now": "…", "day": "YYYY-MM-DD", "night": false,
  "need_season": false, "season": 1, "seasons_done": 0, "season_started_at": "…",
  "name": "이름", "gift": "BOX|ITEM|DECO", "gift_reward_planned": "BOX:GIFT",
  "account_new": false, "account_ready_at": "…",
  "stage": 3, "stages": [1,3,7,12,18,24,30], "points": 7, "grown": false, "ready_to_graduate": false,
  "gauge": {"pct": 40, "from_stage": 3, "to_stage": 4},
  "stages_reached": [{"stage": 1, "at": "…"}],
  "rewards": [{"stage": 2, "at": 3, "reward": "ITEM:ENERGY_DRINK", "got": true}],
  "xp": 700, "xp_day": 120, "cap": 200, "cap_tier": "FIRST|FULL|BASE", "base_cap_hit": false,
  "food": 6, "ball": 12, "fullness": 40, "fullness_max": 100, "bowl": 0, "mood": "HUNGRY|…",
  "can_eat": true, "can_play": true, "play_done_today": false,
  "fed_today": false, "snack_today": false, "snack_ready": false, "goal_met": false, "next_at": null,
  "attend": {"claimed": false},
  "today": {"food_got": 0, "ball_got": 0, "left_food": 1, "left_ball": 2, "claimable": 2},
  "yesterday": {"food": 1, "ball": 2, "codes": ["RUN"]},
  "missions": [{"code": "RUN", "day": "…", "food": 2, "ball": 6, "goal": 10, "progress": 0,
                "ready": false, "claimed": false, "visible": true}],
  "pile": {"ready_n": 0, "got_today": 0, "next_at": "…"},
  "week": {"monday": "…", "stamps": [true,false,…], "claimed": [3], "claimable": [5],
           "prev": {"monday": "…", "claimable": [7]}},
  "cal": {"days": 3, "fed": ["YYYY-MM-DD"]},
  "mem": {"MEM_1K": 2500},
  "quests_claimable": 1,
  "client": {"assets_version": 1, "sound_lead": 1, "stage_rays": true, "auto_sfx": false},
  "color": "BLUE", "wear": {"head": null, "face": null, "neck": {"code": "SCARF", "c": 2}},
  "deco": {"head": null, "neck": "SCARF", "room": ["RUG"], "shelf": []},
  "room_color": "TH_BASE",
  "room_slots": {"floor_l": {"code": "RUG", "c": 1}, "floor_r": null, "back": null, "wall_1": null,
                 "wall_2": null, "shelf_1": null, "shelf_2": null, "bowl_mat": null},
  "photos": {"season": 1, "stages": [2, 3]},
  "room_theme": "RT_BASE", "persona": null, "last_persona": null, "fav_prop": null, "theme_pick_ready": false
}
```

- `missions[].code` 는 `ATTEND` · `WALK2K` · `WALK6K` · `WALK10K` · `RUN` · `RUN2` · `RUN_STEPS` · `GOAL` · `TOGETHER` · `REPAIR_W` 이다(설정 `pup_missions`).
  - `visible` false 는 그리지 않는다.
  - `REPAIR_W` 는 주마다 한 번이고, 신발을 가진 사람에게만 보인다.
- `room_slots` 의 자리 이름은 그 단계의 방(`pup_room_spots`)에 따른다. 졸업 액자는 `{"frame": 시즌}`.
- `deco` 는 예전 앱을 위한 칸이다(0129 모양).

## 2. 받기 · 밥 · 놀기

`pup_feed() → jsonb`
- 새 판(위 0 절)이고 새 경제면 오늘 출석(`ATTEND`)을 받는다.

  ```json
  {"fed": "MEAL", "reason": null, "claimed": {"code": "ATTEND", "day": "…", "food": 1, "ball": 2}, "new_rewards": []}
  ```

- 예전 판이면 0129 모양 그대로다.
  - 새 경제 밖이면 0129 규칙이다.
  - 새 경제인 사람이면 밥은 오늘 출석 열쇠(`M:<날>:ATTEND`), 간식은 목표 열쇠(`M:<날>:GOAL`)를 함께 쓴다. 새 판에서 이미 받았으면 `fed` null · `reason` `done`, 예전 판으로 먼저 줬으면 새 판 `pup_claim` 이 `done` 이다(사료 · 공은 주지 않는다).
  - 자라는 것(경험치 100)은 하루 경험치 상한(`xp_day` · `cap`) 안에서만이다.
  - 시즌을 넘기지 않고 마지막 단계(졸업 선물)도 주지 않는다. 다 컸거나 시즌이 없으면 `fed` null · `reason` `grown`(다 큼) 또는 `done`(시즌 없음), `completed` 는 늘 false. 졸업 · 새 시즌은 새 판의 `pup_graduate` · `pup_season_start` 만.
- 하루 경험치(`xp_day`)는 시즌이 바뀌어도 그대로다. 새 날에만 0 부터다.

`pup_visit(p_petted_on date default null) → jsonb`
- 들렀다는 표시와 밀린 단계 보상이다.
- `{"walked_since_visit": {"kind": "RUN|WALK", "session": 123} | null, "new_rewards": [...]}`
- `p_petted_on` 은 쓰다듬은 날이다(하루 한 번 기록).

`pup_claim(p_code text, p_day date default null) → jsonb`
- 미션 하나를 받는다. `p_day` 가 없으면 오늘이고, 어제까지 받을 수 있다(`pup_late_claim_days`).
- `p_code` 는 위 미션 코드, `PILE`(쌓이는 공), 주간 미션(`pup_week_missions`, 기본은 비어 있다)의 코드 가운데 하나다.
- 성공: `{"ok": true, "claimed": {"code": "RUN", "day": "…", "food": 2, "ball": 6}}`
- 거절 `reason`:
  - `not_ready`: 아직 못 채움
  - `done`: 받음
  - `late`: 기한 지남 · 내일 날짜
  - `off`: 꺼진 미션

`pup_claim_all() → jsonb`
- 받을 수 있는 것을 모두 받는다. `{"ok": true, "claimed": [{"code", "day", "food", "ball"}, …]}`

`pup_eat(p_count int, p_req uuid) → jsonb`
- 사료를 먹인다. 배부름이 차고 사료가 준다.
- 성공: `{"ok": true, "ate": {"n": 1}}`
- 거절 `reason`: `no_food` · `full` · `bad_count`

`pup_play(p_count int, p_req uuid) → jsonb`
- 공으로 놀아 준다. 공을 쓰고 경험치를 얻는다. 배부름이 있으면 경험치가 늘고 배부름을 쓴다.
- 성공:

  ```json
  {"ok": true, "played": {"n": 1, "doubled": 1, "xp": 20}, "stage_before": 2,
   "new_rewards": [...], "reached_last": false, "cap_tier": "FIRST|FULL|BASE"}
  ```

- 거절 `reason`:
  - `no_season`
  - `grown`: 다 큼
  - `no_ball`
  - `cap`: 오늘 상한
  - `base_cap`: 활동 없이 받는 상한
  - `bad_count`
- 하루 상한은 다음 셋 가운데 하나다(`cap_tier`).
  - `FIRST`: 첫날 상한
  - `FULL`: 그날 활동(러닝 · 목표 등 `pup_activity_codes`)이 있으면 높은 상한
  - `BASE`: 활동이 없으면 낮은 상한
- 어제 활동하고 높은 상한을 다 못 쓴 몫은 오늘 한 번 더 높은 상한으로 받는다.

`new_rewards[]` 한 줄:

```json
{"stage": 3, "reward": "BOX:FREE", "substituted": false, "placed": {"spot": "shelf_1"} | null}
```

- 가입 24시간 전 계정은 상자 · 아이템을 기다렸다가 다음 쓰기에서 준다.

## 3. 시즌

`pup_season_start(p_name text, p_gift text) → jsonb`
- 새 스댕이를 시작한다. `p_gift` 는 `pup_gift_options` 의 키(`BOX` · `ITEM` · `DECO`)다.
- 첫 시즌이면 첫 만남 선물(`pup_first_meet_gift`)을 한 번 준다.
- 성공: `{"ok": true, "season": 2}`
- 거절 `reason`:
  - 이름: `name_empty` · `name_long` · `name_char`
  - `bad_gift`
  - `box_days`: 가입 뒤 날짜 제한. 이때 `"box_ready_at"` 이 함께 온다.
  - `not_ready`: 지금 시즌이 다 크지 않음

`pup_rename(p_name text) → jsonb`
- 성공: `{"ok": true}`
- 거절 `reason`: 이름 거절 셋 · `no_season`

`pup_graduate() → jsonb`
- 다 큰 스댕이를 졸업시킨다. 마지막 단계의 선물을 주고 스냅샷을 남긴다.

  ```json
  {"ok": true, "gift": {"code": "BOX", "reward": "BOX:GIFT", "got": true, "substituted": false, "placed": null}}
  ```

- 두 번째부터는 같은 모양에 `"replay": true` 가 붙는다.
- 거절 `reason`: `no_season` · `not_ready` · `account_new`(24시간 전)

`pup_album() → jsonb`

```json
{"seasons_done": 1,
 "seasons": [{"season": 1, "name": "…", "gift": "BOX", "gift_reward": "BOX:GIFT", "gift_reward_planned": null,
              "gift_substituted": false, "started_at": "…", "graduated_at": "…", "plays": 0, "pet_days": 0,
              "stages": [], "deco_head": null, "deco_neck": null, "wear": {}, "color": "BLUE",
              "persona": "BRAVE", "room_theme": "RT_RIVER", "fav_prop": "TENT"}],
 "badges": [{"season": 1, "name": "…", "at": "…"}]}
```

## 4. 주 보상 · 도전 과제 · 기념품 · 이벤트

`pup_week_claim(p_monday date, p_n int) → jsonb`
- 그 주 도장 `p_n`(3 · 5 · 7)개 보상을 받는다. 지난주 보상은 다음 주 월요일에만 받는다(그 밖의 요일엔 `late`, `week.prev.claimable` 도 월요일에만 찬다).
- 도장은 그 날 출석했거나 활동 신호가 있으면 찍힌다.
- 성공: `{"ok": true, "claimed": {"code": "WEEK:<월요일>:<n>", "day": "…", "food": …, "ball": …, "reward": "FOOD:2", "placed": null}}`
- 거절 `reason`:
  - `bad_n`
  - `not_ready`
  - `done`
  - `late`: 두 주 전, 또는 월요일이 지난 지난주

`pup_quests() → jsonb`

```json
{"quests":   [{"code": "Q_RUN3", "kind": "RUN", "goal": 3, "reward": "DECO:SCARF", "progress": 0, "claimed": false, "claimable": false}],
 "mementos": [{"code": "MEM_1K", "goal": 1000, "progress": 1000, "m": null, "claimed": false, "claimable": true}],
 "events":   [{"code": "EV_WINTER", "kind": "TOGETHER", "goal": 3, "reward": "DECO:SANTA_HAT", "from": "…", "to": "…",
               "progress": 1, "claimed": false, "claimable": false}]}
```

- 도전 과제는 첫 시즌을 시작한 뒤부터 센다.
- 기념품은 평생 기준이고, `m` 은 처음 넘은 러닝의 거리(m)다.
- 이벤트는 그 기간 안만 센다.
- 2차 줄은 오지 않는다.

`pup_quest_claim(p_code text) → jsonb`
- 도전 과제 · 기념품 · 이벤트 하나를 받는다.

  ```json
  {"ok": true, "claimed": {"code", "day", "food", "ball", "reward", "m"?, "placed"?}}
  ```

- 거절 `reason`: `not_ready` · `done` · `unknown`

`pup_exchange(p_code text, p_req uuid) → jsonb`
- 공으로 교환대의 것을 산다(값은 `pup_exchange`).
- 성공: `{"ok": true, "got": {"code": "SQUEAK", "kind": "ROOM|DECO|THEME", "placed": {"spot": …} | null}}`
- 거절 `reason`: `owned` · `short`(공 모자람) · `unknown`

## 5. 보상 글자

`pup_stage_rewards` · 선물 · 과제 보상의 모양:
- `FOOD:n`
- `BALL:n`
- `ITEM:<아이템 종류>`
- `BOX:FREE|GIFT`
- `DECO:<코드>`
- `ROOM:<코드>`
- `THEME:<코드>`

쉼표로 여럿을 묶을 수 있다. 꺼진 아이템이나 이미 가진 꾸미기는 대체 보상(`pup_reward_fallback`)으로 주고, 그때 `substituted` 가 true 다.

## 6. 꾸미기 · 방 (0141)

`pup_deco_list() → jsonb`
- `{"items": [{"code", "slot", "place_kind", "colors": [...], "phase": "1b", "owned", "placed", "source", "from": {"code", "n"} | null, "progress", "price"}]}`
- 2차 소품은 빠진다.

`pup_deco_wear(p_slot text, p_code text, p_color int default 1) → jsonb`
- 입힌다. `p_code` 가 null 이면 벗긴다.
- `p_slot` 은 `HEAD` · `FACE` · `NECK` · `BODY` · `FEET` · `BACK` 가운데 하나다.
- 성공: `{"ok": true}`
- 거절 `reason`:
  - `bad_slot`
  - `phase2`
  - `not_owned`
  - `lv1`: 2단계부터
  - `bad_color`: 1 ~ 3

`pup_color_set(p_color text) → jsonb`
- 스댕이 색(`pup_colors`)을 바꾼다. 성공 `{"ok": true}`, 거절 `bad_color`.

`pup_room_color_set(p_color text) → jsonb`
- 방 색을 바꾼다. 가진 `TH_*` 만 되고 `TH_BASE` 는 늘 된다. 성공 `{"ok": true}`, 거절 `not_owned`.

`pup_room_place(p_spot text, p_item jsonb) → jsonb`
- 방 자리에 놓는다. `p_item` 은 `{"code": "RUG", "c": 1}` 이고, null 이면 치운다.
- 같은 소품을 다른 자리에 놓으면 옮긴다.
- 성공: `{"ok": true}`
- 거절 `reason`:
  - `bad_spot`
  - `not_owned`
  - `bad_kind`: 그 자리에 못 놓는 종류
  - `bad_color`

`pup_photo_save() → jsonb`
- 지금 단계의 모습을 남긴다. 단계마다 한 줄이고 덮어쓴다.
- 성공: `{"ok": true, "saved": {"season": 1, "stage": 3}}`
- 거절: `off`

새로 얻은 방 소품은 놓인 것이 셋보다 적을 때만 빈 자리에 저절로 놓인다(`placed`).

## 7. 테마 방 · 성격 · 좋아하는 소품 (0142)

`pup_room_theme_set(p_theme text) → jsonb`
- 가진 `RT_*` 로 바꾼다. `RT_BASE` 는 늘 된다. 성공 `{"ok": true}`.
- 거절 `reason`: `bad_theme` · `not_owned`

`pup_room_theme_pick(p_theme text) → jsonb`
- 3단계에 처음 이르면 평생 한 번 강변 · 숲(`RT_RIVER` · `RT_FOREST`) 가운데 하나를 고른다.
- 성공:

  ```json
  {"ok": true, "got": {"code": "RT_RIVER", "kind": "THEME", "prop": "TENT", "placed": {"spot": …} | null}}
  ```

- 거절 `reason`:
  - `bad_theme`
  - `done`
  - `stage`: 3단계 전

`pup_persona_set(p_persona text) → jsonb`
- 성격을 고른다: `BRAVE` · `SHY` · `CALM` · `PLAYFUL`(설정 `pup_persona_likes` 의 키).
- 2단계부터이고, 시즌 사이에는 미리 고를 수 있다.
- 성공 `{"ok": true}`
- 거절 `reason`: `off` · `bad_persona` · `lv1`

`pup_prop_log(p_day date, p_uses jsonb) → jsonb`
- 소품을 쓴 횟수를 보낸다. `p_uses` 는 `{"TENT": {"tap": 1, "self": 2}}` 모양이다.
- 오늘 · 어제만 받는다.
- 같은 날은 큰 값만 남기고, 하루 상한이 있다.
- 가진 소품만 받는다.
- 성공: `{"ok": true, "saved": [{"code": "TENT", "tap": 1, "self": 2}]}`
- 거절: `bad_day`

좋아하는 소품(`fav_prop`)은 서버가 정한다.
- 이번 시즌 점수가 문턱을 넘은 가장 큰 것이 된다.
- 동점이면 성격이 좋아하는 무리, 그다음은 먼저 얻은 것 순이다.

## 8. 친구 방 보기 (0142, `pup_friend_view_rule`)

친구 = 최근 `pup_friend_days` 일 안에 같은 방에서 함께 달린 사람이다. 다만 서로 막았거나 가입 24시간 전인 사람은 빠진다.

`pup_friends() → jsonb`

```json
{"ok": true, "friends": [{"user_id", "name", "pup_name", "stage", "persona", "fav_prop",
                           "room_color", "room_theme", "room_slots", "visited_today"}]}
```

- 거절: `off`

`pup_friend_room(p_friend uuid) → jsonb`

```json
{"ok": true, "room": {"user_id", "name", "pup_name", "stage", "persona", "fav_prop", "color", "wear",
                      "gift", "cal", "mem", "room_color", "room_theme", "room_slots"}}
```

- `mem` 은 가진 기념품 코드 목록이다(`["MEM_1K"]` — 그리기용). 내 방(`pup_me`)과 달리 달린 거리는 보내지 않는다.

- 거절: `off` · `not_friend`

점수 · 경험치 · 사료 · 공 · 하트 수는 보내지 않는다.

## 9. 운영자 손잡이

운영자 페이지 "경제"에 다섯 개를 더했다.
- `pup_economy_rule`: 고르기 `OFF` / `TEST` / `ON`
- `pup_xp_day_cap`
- `pup_xp_day_cap_base`
- `pup_gift_box_min_days`
- `pup_stage_rewards`: 단계 → 보상 글자 표

`pup_economy_rule` 과 `pup_stage_rewards` 는 새 종류(`choice` · `rewards`)라 페이지에 입력 칸이 필요할 수 있다.

## 10. 2차 보강 (0143)

새 설정 · 표 · 스위치는 없다. 예전 앱이 깨지지 않게 칸과 함수만 더했다.
`pup_me()` 와 새 경제 쓰기 함수의 모든 응답(`economy.pup_out`)에 세 칸이 붙는다. 새 경제 밖(`economy:false`)의 답에는 없다 — 칸이 없으면 앱은 그 줄을 숨긴다.

`gift_options` — 졸업 선물 고르기(시즌 시작 화면)

```json
"gift_options": [{"gift": "BOX",  "reward": "BOX:GIFT", "locked_until": "2026-12-31T06:20:43.961544+00:00"},
                 {"gift": "PACK", "reward": "PACK:RUN_BOOSTER=2,ENERGY_DRINK=2,DURABILITY_RESET=1", "locked_until": null},
                 {"gift": "DECO", "reward": "DECO_ORDER", "locked_until": null}]
```

- 차례는 늘 `BOX` · `PACK` · `DECO`(설정 `pup_gift_options` 에 있는 것만 — jsonb 는 키 차례를 지키지 않아 서버가 고정한다). `reward` 는 설정 값 그대로.
- `locked_until`: `BOX` 만, 가입 뒤 `pup_gift_box_min_days` 일이 안 됐으면 가입 시각 + 그 날 수(`pup_season_start` 의 `box_days` 거절 · `box_ready_at` 과 같은 값). 아니면 null.

`week.rewards` — 주 보상 표

- `"week": {…예전 칸…, "rewards": {"3": "FOOD:2", "5": "BALL:5", "7": "FOOD:3,BALL:5"}}` — 설정 `pup_week_rewards` 그대로.

`half` — 게이지 반 넘김

- `{"stage": 3, "ready": true}` — 지금 단계(`stage`)의 게이지(`gauge.pct`)가 50 이상이고 원장 `HALF:<시즌>:<단계>` 가 없으면 `ready` true, 본 뒤에는 false.
- 1단계 이하 · 다 자람(`grown` · 다음 단계 없음) · 시즌 전(`need_season`)이면 `null`.

`pup_half_seen(p_stage int) → jsonb`
- 반 넘김을 봤다고 남긴다(원장 `HALF:<시즌>:<단계>`, 보상 없음). 다시 불러도 `{"ok": true}`.
- 성공: `pup_out` + `{"ok": true}`(그 뒤 `half.ready` 는 false)
- 거절 `reason`:
  - `stage`: 지금 단계가 아님(1단계 · 다 자람 · 시즌 전 · null 포함)
  - `not_ready`: 50% 전
- 새 경제 밖이면 다른 함수처럼 `{"on": true, "economy": false, …}`.

`pup_photos(p_season int default null) → jsonb`
- 내 방 사진(`pup_photo_save` 가 남긴 것) 읽기. null 이면 지금 시즌. 내 사진만 나온다.

```json
{"on": true, "economy": true, "ok": true, "season": 1, "seasons": [1],
 "photos": [{"stage": 2, "at": "2026-12-08T06:20:43+00:00", "state": {…}}]}
```

- `seasons`: 사진이 있는 내 시즌 목록(앨범 고르기용). `photos` 는 단계 차례.
- 거절 `reason`: `off`(`pup_photo_rule` 이 ON 아님) · `season`(1 보다 작거나 지금 시즌보다 큼)
- `state` 는 사진을 남긴 때의 `economy.pup_photo_state`(0142 가 마지막 정의) 그대로 — 키는 일곱:

| 키 | 모양 | 뜻 |
|---|---|---|
| `color` | `"BLUE"` | 스댕이 색(`pup_colors`) |
| `name` | `"콩이"` \| null | 스댕이 이름 |
| `wear` | `{"HEAD": {"code": "RUN_CAP", "c": 2}, "FACE": {…}, "NECK": {…}}` | 입은 소품(없는 칸은 키가 없다). `c` 는 색 번호 1 ~ 3 |
| `room_color` | `"TH_BASE"` | 방 색 |
| `room_theme` | `"RT_BASE"` | 테마 방 |
| `room_slots` | `{"floor_l": {"code": "RUG", "c": 1}, "back": {"frame": 1}, "wall_1": null}` | 방 자리 → 소품(`code` · `c`) 또는 졸업 액자(`frame` = 시즌). 빈 자리는 키가 없거나 null |
| `persona` | `"BRAVE"` \| null | 성격 |

- 0141 때 남긴 사진에는 `room_theme` · `persona` 가 없을 수 있다(0142 전 저장) — 없으면 `RT_BASE` · null 로 그린다.

소품 이름은 서버에 없다(코드만). `ROUND_GLASSES` 의 화면 이름 「뿔테 안경」은 앱 글이다.
