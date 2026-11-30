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
