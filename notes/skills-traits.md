# 능력치·특성·상태 지표 (브랜치 skills-traits)

## 1. 사용자 말 그대로 (2026-11-30)

- "앞으로 추가해야 할 능력치 - 사격, 전기, 도축, 축업, 재봉술, 차량정비, 금속용접, 세공, 목공, 낚시, 함정, 채집, 추적, 달리기, 은신, 체력, 근력"
- "https://namu.wiki/w/Project%20Zomboid/%EC%83%9D%EC%A1%B4%EC%9E%90/%ED%8A%B9%EC%84%B1 좀보이드 특성인데 참고해서 우리도 특성 좀 넣자 너무 겹치는 이름으로 쓰지는 말고"
- "https://namu.wiki/w/Project%20Zomboid/%EC%83%9D%EC%A1%B4%EC%9E%90/%EA%B8%B0%EC%88%A0 이건 능력치"
- "https://namu.wiki/w/Project%20Zomboid/%EC%83%9D%EC%A1%B4%EC%9E%90/%EB%AC%B4%EB%93%A4 생존자 정신, 육체 상태 지표"
- "https://namu.wiki/w/Project%20Zomboid 이 나무위키에 참고해 게임 제작할 때"
- (조정자 안을 보고) "특성들 이름 좀 더 그럴싸 하게 만들어줘" → (고친 안을 보고) "이렇게 진행해"

참고 문서는 구조와 수치 감각만 참고했다. 문장과 이름은 옮기지 않았다.

## 2. 총괄이 정한 뼈대 (2026-11-30, 임시 — 수치는 docs/15 §34)

- 순서: 능력치 → 상태 지표 → 특성. 단계마다 커밋 하나.
- 능력 목록은 `SkillCatalog`(스크립트 상수 표) 한 곳. NPC 정의와 플레이어 능력이 같은 id를 쓴다. 코드가 id로 능력을 가리키므로(경험치를 주는 자리) `NeedKind`·`BodyPart`처럼 스크립트 상수로 뒀다.
- 옛 id 이전: 플레이어 `building` → `construction`, NPC `combat` → `melee`, NPC `maintenance` → `repair`.
- 새 상태 지표는 `SurvivalService`의 구간 적분기에 넣지 않고 따로 된 서버 시스템에 둔다. 기존 생존 규칙과 그 테스트를 건드리지 않으려는 것이다.
- 특성 효과는 `ServerSystem`의 훅으로 다른 시스템에 전한다. 다른 시스템은 특성을 모른다.
- docs/15 번호: 능력치 SK-001~, 상태 SS-001~, 특성 TR-001~ (모두 §34 아래).

## 3. 능력치 단계 (2026-11-30)

정한 것과 이유.

- **목록은 `SkillCatalog` 상수 표.** 25개, 묶음 5개(몸·싸움·생존·손기술·사람). 능력마다 종류가 있다: 행동으로 쌓이는 `trained`, 오르내리는 `conditioned`(체력·근력).
- **플레이어 설정의 `skill_ids`는 남겼다.** 기본값이 목록 전체이고, 목록에 없는 id는 설정 검사가 거부한다. `data/tuning/skill_settings.tres`에서는 그 줄을 뺐다(목록을 두 군데에 적지 않으려고). 테스트가 일부 능력만 가진 설정을 만들 수 있는 길은 그대로다.
- **NPC는 `skill_values` 사전 하나.** 속성 25개를 늘어놓는 대신 가진 능력만 적는다. `NpcDefinition.SKILL_NAMES` 상수는 없애고 `skill_ids()`(목록 그대로)를 뒀다. NPC 능력을 읽는 행동 코드는 원래 없었다(확인: `skill_` 검색). 그래서 옮길 독자는 테스트뿐이었다.
- **장도훈의 차량정비 0.9.** 카센터 정비공이라 옛 정비 값을 그대로 넣었다. 다른 NPC는 넣지 않았다.
- **세이브.** 플레이어 능력 조각 schema 1 → 2. 옛 조각은 읽을 때 `building` → `construction`으로 옮기고, 둘 다 있으면 더한 뒤 최대치에서 자른다. NPC 능력은 저장되지 않으므로(정의 데이터) 정의 파일만 고쳤다.
- **체력·근력.** `add_xp`는 거부하고(`conditioned_skill`) `change_condition`만 바꾼다. 달리기는 `SurvivalService.player_sprinted` 신호로, 엎드려 이동은 `PostureService.player_crawled` 신호로 받는다(둘 다 능력 시스템을 모른다). 굶주림 확인은 달력 시간 1시간에 한 번만 돈다(매 틱 모든 플레이어를 보지 않는다).
- **경험치 자리.** 근접(전투가 직접 부름), 의료(아이템 사용이 직접 부름), 달리기·은신(신호). 건축은 F-9 그대로. 농사·가축·요리·제작은 게임에 그 행동이 없어 붙이지 않았다.
- **화면.** 서버가 경험치 있는 능력만 보낸다. 달리기 경험치가 10초마다 올라도 스냅숏이 작게 남는다. HUD는 한 줄에 3개.
- **프로토콜 24 → 25.** 이 브랜치의 상태·특성 단계도 25를 같이 쓴다.

다음 단계가 알아둘 것.

- 달리기 승인 자리: `ServerWorld._try_start_sprint` → `SurvivalService.try_sprint`(여기서 `player_sprinted` 신호).
- 움직였는지: `PostureService.step`이 플레이어마다 이동 거리를 재고 `is_moving()`으로 알려준다.
- 발소리·눈에 띄는 정도·이동 속도는 `ServerSystem`의 `player_footstep_loudness_multiplier`·`player_visibility_multiplier`·`player_movement_multiplier` 훅을 `ServerWorld`가 곱한다(1 이하로만).
- 음식 탈: `SurvivalService.consume_food`가 `sickness_chance`를 굴리고 결과 이벤트에 `sick`을 담는다(`ItemConsumption._use`).
- 경험치 배율을 걸 자리: `SkillService._train`(행동 경험치는 모두 여기를 지난다)과 `add_xp`.
- 농사·가축 폴더(`scripts/domain/farming`, `livestock`)는 비어 있다. 날씨·비·술·실내 판정은 찾지 못했다(단어 검색에 걸린 것은 다른 뜻이었다. 다시 확인 필요).

## 4. 상태 지표 단계 (2026-11-30)

정한 것과 이유.

- **시스템을 따로 뒀다.** `StatusService`(id `status`, `scripts/domain/survival/status/`). 생존 규칙의 구간 적분기는 건드리지 않고, 생존 상태를 읽기만 한다. 등록 순서는 생존·자세·좀비·능력 다음이다.
- **지표 17개, 단계 4개.** 허기·갈증·피로·지구력·감염·부상·통증·출혈은 생존 상태에서 바로 읽고 저장하지 않는다. 공포·스트레스·우울·지루함·메스꺼움·취함·젖음·체온은 값(0~100)을 갖고 플레이어 파일의 `systems.status` 조각(schema 1)에 저장한다.
- **체온과 스트레스는 게임에 없었다.** 티켓은 "지금 있는 것"으로 적었지만 코드에는 없었다(`PlayerVitals` 머리말에 "not yet"). 스트레스는 작은 규칙을 넣었고, 체온은 원인(날씨)이 없어 0으로 뒀다.
- **무거운 짐은 0.** 인벤토리는 칸 수만 세고 무게가 없다. 칸이 찬 것을 "무겁다"로 읽으면 가방이 가득한 보통 상태에서 느려지므로 연결하지 않았다.
- **젖음도 0.** 날씨·비가 없다.
- **술은 있었다.** `resources/definitions/items/alcohol.tres`에 손 떨림 표시와 기분 변화 값이 "아직 쓰지 않음"으로 있었다(F-1). 그 두 칸을 읽어 취함과 우울·지루함에 연결했다. 새 아이템은 만들지 않았다.
- **공포는 좀비 수.** `ZombieService.living_count_near()`를 더했다. 셀 색인으로 반경이 닿는 셀만 본다. 0.5초마다 센다.
- **본인에게 단계만.** `StatusNet` 스냅숏은 `{지표 id: 1~3}`뿐이고 값은 서버 밖으로 나가지 않는다. 프로토콜 번호는 25 그대로다(능력 단계에서 올린 것을 같이 쓴다).
- **HUD.** 생존 글 아래 아이콘 줄. 주의 이상만 보인다. 기존 생존 글의 숫자(체력·스태미나)는 그대로 뒀다. 없애면 다른 테스트와 다른 작업이 기대는 글이 바뀐다. 사용자 확인 항목으로 적었다(docs/15 SS-011).
- **페널티는 이동 속도만.** 통증과 취함이 위험·심각일 때. 기존 훅(`player_movement_multiplier`)만 썼다.

특성 단계가 알아둘 것.

- 지표가 "오르는" 양은 모두 `StatusService._gain_scale(player_id, status_id)`를 지난다(지금은 1.0). 공포 오름 속도, 스트레스·지루함·우울 오름 속도, 메스꺼움·취함의 한 번 오름이 다 여기다. 내리는 속도는 지나지 않는다.
- 다른 규칙이 값을 직접 바꾸려면 `StatusService.set_stored_value()`와 `value_of()`를 쓴다(예: 공격할 때 스트레스).
- 좁은 실내 판정, 피를 봤는지 판정은 없다. 출혈 단계(`level_of(player, "bleeding")`)는 있다.
