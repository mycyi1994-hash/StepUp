# 러닝 탭 다듬기 — 신발 이름 · 이름 바꾸기 · 등급 내구도 바 · 천장 조명 · 하단 탭 (2026-10-17)

고친 것: 내 정보의 러닝 챌린지 줄 빼기 · 긴 신발 이름도 늘 보이게(이름 바꾸기도) · 내구도 바를 등급에 따라 꾸미기 ·
러닝 화면 위 조명이 가끔 번쩍이게 · 하단 탭 — 러닝 아이콘이 너무 위, 글자가 바닥에서 떠 있던 것, 고른 탭 글자를 조금 크고 굵게.

| 항목 | 한 것 | 코드 |
|---|---|---|
| 내 정보 › 챌린지 | 줄을 뺐다. 챌린지 기록(`Routes.CHALLENGE_HISTORY`)은 챌린지 화면(일일 · 주간 · 나이트, `Routes.EVENTS`) 맨 아래 링크로 연다. 챌린지 화면은 알림의 "챌린지 보기"로 열린다 | `ProfileHome.kt` · `EventsScreen.kt` |
| 신발 이름 | 칸 폭을 다 쓰고 세 줄까지, 그래도 길면 글자를 26sp → 10sp 까지 줄인다("…" 없음) — 360dp · 큰 글씨에서도 20자가 다 보인다 | `HomeScreen.kt` `HomeShoeInfo` |
| 이름 바꾸기 | 배지 줄 끝 연필 → 시트(20자, 원래 이름으로). **이 폰에만** 적는다(설정 저장소 `shoe_nicknames`) — 거래소 · 다른 사람에게는 원래 이름. 앱의 신발 이름(`shoeName()`)이 모두 이 이름을 쓴다. 계정을 지우면 지운다 | `domain/ShoeNickname.kt` · `LocalShoeNicknames` |
| 내구도 바 | 등급 색 채움 · 윗면 광택 · 10칸 눈금. 에픽부터 번지는 빛 · 끝 빛점, 레전더리부터 지나가는 반짝임, 레드라인 · 피니시는 테두리 빛 · 더 빠른 반짝임. 러닝 탭 · 러닝 결과 신발 칸 | `ui/components/TierDurabilityBar.kt` |
| 천장 조명 | 6초마다 끝 1.4초 동안 두 번 깜빡이고 빛이 막대를 훑는다 | `HomeShowroom.kt` `rememberCeilingFlash` |
| 하단 탭 | 아이콘 + 글자 묶음을 파란 타일 세로 가운데로(예전엔 위에 붙고 아래에 안 보이는 점 3dp). 고른 탭 글자는 1.1배 · ExtraBold — 자리 폭 · 높이는 굵은 글자로 재 줄이 흔들리지 않는다 | `StepUpRoot.kt` `VoltNavBar` · `NavTab` |

반짝임 · 번쩍임은 무한 전환이라 화면 검사 · 앱이 뒤에 있을 때 멈추고, 모션 줄이기면 돌지 않는다.

검사: `ShoeNicknameTest`(다듬기 · 저장 형식 · 조명 시간표), `RunJourneyDesignTest`(이름 바꾸기 · 긴 이름이 넘치지 않음 · 원래 이름으로),
`ProfileRunningPathTest` · `ChromeNavigationTest`(챌린지 줄 없음 · 하단 탭 줄 맞춤).
