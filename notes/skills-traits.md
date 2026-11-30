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

## 5. 특성 단계 (데이터·고르기) (2026-11-30)

이 단계는 특성의 데이터, 고르는 규칙, 서버 확인, 저장, 본인에게 알리기, 만들기 화면, NPC 칸까지다. 효과를 다른 시스템에 붙이는 일은 다음 단계다.

정한 것과 이유.

- **특성 하나에 파일 하나.** `resources/definitions/traits/<id>.tres`(`TraitDefinition`) 47개를 `TraitCatalog`가 읽는다. NPC·무기 카탈로그와 같은 방식이다. 포인트와 효과 값을 Godot 편집기에서 고칠 수 있다.
- **효과는 키와 값.** 특성은 `effects`(`{키: 값}`)만 갖고, 키 이름은 `TraitEffect` 한 곳에 있다. 규칙을 가진 시스템이 `TraitCatalog.combined_effect(특성들, 키)`로 값을 읽는다. 배율 키는 곱하고 더하기 키는 더한다.
- **꾸준한 운동과 장사 체격은 능력 시작 레벨로.** 따로 효과 키를 두지 않고 `skill_start_levels`의 `fitness`, `strength`에 적었다.
- **포인트.** 남은 포인트 = 시작 포인트(0) − 고른 특성의 포인트 합. 0 이상이어야 한다. 사용자 말 "좋은 특성은 포인트를 쓰고 나쁜 특성은 포인트를 받음, 합계 0 이상" 그대로다.
- **서버 확인.** `TraitRules.check_selection`이 형식 → 개수 → 모르는 id → 겹침 → 충돌 → 포인트 순으로 본다. `CharacterRules.check_request`가 이름, 외형 다음에 부른다. 화면도 같은 객체를 쓴다.
- **저장.** `CharacterProfile.traits`. 플레이어 파일 schema는 그대로(4)이고 `traits` 키가 없으면 특성 없음이다. 옛 파일을 고쳐 쓰는 이전 단계는 필요 없었다.
- **본인에게만.** 본인 캐릭터의 행에만 `traits`가 붙는다. 프로토콜 번호는 25 그대로다(능력 단계에서 한 번 올린 것을 같이 쓴다). 만들기 RPC는 인자가 하나 늘었다.
- **화면.** 만들기 화면 오른쪽 칸. 충돌하는 특성은 꺼지고 이유가 나온다. 포인트가 0 아래면 "만들기"가 꺼진다.
- **NPC.** `NpcDefinition.traits`. 친구 셋에 사용자가 정한 특성을 붙였다. 효과는 없다.
- **id.** 영어 snake_case로 뜻을 적었다. 참고 문서의 이름을 옮기지 않았다.

다음 단계(효과 붙이기)가 알아둘 것.

- 서버에서 플레이어의 특성 읽기: `world.get_player(player_id).character.traits`(`PackedStringArray`, 캐릭터가 없으면 `character`가 null). 카탈로그는 `world.character_rules.traits.catalog`(`TraitCatalog`), 조립할 때는 `config.traits`.
- 값 읽기: `catalog.combined_effect(traits, TraitEffect.HUNGER_RATE)`, `catalog.skill_xp_multiplier(traits, skill_id)`, `catalog.skill_start_levels(traits)`.
- 시작 레벨을 넣을 때: 첫 캐릭터는 `ServerWorld.create_character` → `_enter_world` → 시스템의 `on_player_online`, 다음 캐릭터는 `start_new_character` → `on_character_started`. 두 경우 모두 그때 `state.character`에는 이미 새 특성이 들어 있다. `SkillService.on_character_started`가 능력을 비우므로 그 뒤에 넣어야 한다. 첫 캐릭터는 `on_character_started`가 불리지 않는다.
- 저장에서 돌아온 캐릭터에 시작 레벨을 다시 넣으면 안 된다(재접속 때도 `on_player_online`이 불린다).
- `zombie_visibility`가 1보다 큰 특성(존재감 과다 1.2)은 지금 훅으로는 못 건다. `ServerWorld`가 눈에 띔 배율의 곱을 0~1로 자른다. 발소리 배율은 자르지 않는다.
- `panic_speed`도 같은 이유로 이동 속도 훅(0~1)으로는 못 올린다.
- 본인 화면 쪽 키(`night_vision`, `view_angle`, `far_vision`, `hearing_range`)는 클라이언트에 받을 곳이 없다.

특성 표(포인트는 쓰는 양. 음수는 받는 양). 모두 임시값이다.

| id | 이름 | 종류 | 포인트 | 효과 (키 값) | 같이 못 고름 |
|---|---|---|---|---|---|
| `night_vision` | 야간 시력 | 좋은 | 2 | night_vision 0.3 | `short_sighted` |
| `cat_step` | 고양이 걸음 | 좋은 | 3 | footstep_loudness 0.75 | `clumsy` |
| `grey_presence` | 무채색 인간 | 좋은 | 4 | zombie_visibility 0.85 | `loud_presence` |
| `steady_nerves` | 담력 | 좋은 | 3 | fear_gain 0.75 | `faint_hearted` |
| `iron_gut` | 강철 내장 | 좋은 | 2 | food_sickness_chance 0.6 | `sensitive_gut` |
| `short_sleeper` | 단잠 | 좋은 | 2 | fatigue_recovery 1.25 | `heavy_sleeper`, `restless_sleeper` |
| `light_eater` | 소식 체질 | 좋은 | 3 | hunger_rate 0.8 | `bottomless_stomach` |
| `quick_hands` | 날랜 손 | 좋은 | 2 | search_speed 1.25 | `clumsy_hands` |
| `packing_expert` | 수납의 달인 | 좋은 | 4 | inventory_capacity 2 |  |
| `fast_learner` | 빠른 습득 | 좋은 | 5 | xp_gain 1.2 | `late_bloomer` |
| `quick_healer` | 회복 체질 | 좋은 | 3 | wound_healing 1.25 | `slow_healer` |
| `tough_skin` | 질긴 피부 | 좋은 | 4 | wound_severity 0.85 | `thin_skin` |
| `keen_ears` | 밝은 귀 | 좋은 | 2 | hearing_range 1.3 | `hard_of_hearing` |
| `wide_view` | 넓은 시야 | 좋은 | 2 | view_angle 1.15 | `short_sighted` |
| `regular_exercise` | 꾸준한 운동 | 좋은 | 4 | 시작 레벨: fitness 3 | `asthmatic` |
| `strong_build` | 장사 체격 | 좋은 | 4 | 시작 레벨: strength 3 |  |
| `cornered_sprint` | 벼랑 끝 질주 | 좋은 | 2 | panic_speed 0.1 |  |
| `camping_expert` | 야영 전문가 | 능력 | 3 | 시작 레벨: foraging 2, trapping 2 / 경험치 배율: foraging 1.25, trapping 1.25 |  |
| `angler` | 강태공 | 능력 | 2 | 시작 레벨: fishing 3 / 경험치 배율: fishing 1.25 |  |
| `handy` | 손재주꾼 | 능력 | 4 | 시작 레벨: carpentry 2, construction 2 / 경험치 배율: carpentry 1.25, construction 1.25 |  |
| `cooks_touch` | 손맛 | 능력 | 2 | 시작 레벨: cooking 3 / 경험치 배율: cooking 1.25 |  |
| `first_aid_course` | 응급구조 수료 | 능력 | 3 | 시작 레벨: medical 3 / 경험치 배율: medical 1.25 |  |
| `farm_raised` | 시골 농장 출신 | 능력 | 3 | 시작 레벨: husbandry 2, butchery 2 / 경험치 배율: husbandry 1.25, butchery 1.25 |  |
| `reserve_marksman` | 예비군 사격 우수 | 능력 | 4 | 시작 레벨: shooting 3 / 경험치 배율: shooting 1.25 |  |
| `electrician_certificate` | 전기기능사 | 능력 | 2 | 시작 레벨: electrical 3 / 경험치 배율: electrical 1.25 |  |
| `grease_monkey` | 기름밥 10년 | 능력 | 3 | 시작 레벨: vehicle_mechanics 3 / 경험치 배율: vehicle_mechanics 1.25 |  |
| `tracker` | 추적꾼 | 능력 | 2 | 시작 레벨: tracking 3 / 경험치 배율: tracking 1.25 |  |
| `needlework` | 바느질 솜씨 | 능력 | 2 | 시작 레벨: tailoring 3 / 경험치 배율: tailoring 1.25 |  |
| `former_welder` | 용접공 출신 | 능력 | 2 | 시작 레벨: welding 3 / 경험치 배율: welding 1.25 |  |
| `faint_hearted` | 새가슴 | 나쁜 | -3 | fear_gain 1.3 | `steady_nerves` |
| `clumsy` | 덜렁이 | 나쁜 | -3 | footstep_loudness 1.25, trip_chance 0.02 | `cat_step` |
| `loud_presence` | 존재감 과다 | 나쁜 | -4 | zombie_visibility 1.2 | `grey_presence` |
| `heavy_sleeper` | 잠꾸러기 | 나쁜 | -2 | fatigue_rate 1.2 | `short_sleeper` |
| `restless_sleeper` | 선잠 | 나쁜 | -2 | fatigue_recovery 0.8 | `short_sleeper` |
| `bottomless_stomach` | 밑 빠진 위 | 나쁜 | -3 | hunger_rate 1.25 | `light_eater` |
| `sensitive_gut` | 예민한 장 | 나쁜 | -2 | food_sickness_chance 1.5 | `iron_gut` |
| `late_bloomer` | 늦깎이 | 나쁜 | -5 | xp_gain 0.8 | `fast_learner` |
| `blood_squeamish` | 피 울렁증 | 나쁜 | -2 | blood_fear 2, blood_nausea 1 |  |
| `claustrophobic` | 폐소 공포 | 나쁜 | -2 | enclosed_fear 2 |  |
| `short_sighted` | 근시 | 나쁜 | -2 | far_vision 0.7 | `night_vision`, `wide_view` |
| `hard_of_hearing` | 가는 귀 | 나쁜 | -2 | hearing_range 0.7 | `keen_ears` |
| `frail` | 허약 체질 | 나쁜 | -4 | infection_chance 1.3, food_sickness_chance 1.15 |  |
| `slow_healer` | 더딘 회복 | 나쁜 | -3 | wound_healing 0.75 | `quick_healer` |
| `thin_skin` | 얇은 피부 | 나쁜 | -4 | wound_severity 1.2 | `tough_skin` |
| `pacifist` | 평화주의자 | 나쁜 | -4 | combat_xp_gain 0.5, attack_stress 2 |  |
| `asthmatic` | 천식 | 나쁜 | -4 | sprint_stamina_cost 1.3 | `regular_exercise` |
| `clumsy_hands` | 곰손 | 나쁜 | -3 | work_speed 0.8, search_speed 0.8 | `quick_hands` |

## 6. 특성 효과 단계 (2026-11-30)

정한 것과 이유.

- **특성을 아는 것은 TraitService 하나.** 생존·능력·상태·좀비·상자·건축은 월드에 "이 플레이어의 이 값 배율"을 묻고(`ServerWorld.player_modifier`, `player_bonus`), TraitService가 답한다. 답하는 시스템이 없는 월드(기존 테스트 대부분)는 전과 똑같다.
- **키 이름은 `PlayerModifier`에.** 규칙 쪽이 `TraitEffect`를 직접 쓰지 않게 했다. 나중에 직업·병·장비가 같은 훅으로 답할 수 있다.
- **묻는 비용.** 보정을 주는 시스템만 따로 모아 두고 묻는다(등록할 때 `provides_player_modifiers()`를 한 번 본다). TraitService는 플레이어마다 값을 기억한다.
- **생존 적분기.** 허기·피로·상처 회복 배율은 `_step_resting`처럼 플레이어를 계산하기 시작할 때 읽는다. 틱 크기에 결과가 달라지지 않는다(테스트: 1초와 60초 틱).
- **시작 레벨은 만들 때 한 번.** `ServerWorld.create_character`가 끝에 새 훅 `on_character_created`를 부르고, TraitService가 `SkillService.set_start_level`로 넣는다. 재접속(`on_player_online`)과 저장 복원은 이 훅을 지나지 않으므로 다시 주지 않는다. 저장 조각에 깃발을 두지 않아도 된다.
- **소지품 칸.** 만들 때 기본 칸 + 특성 칸으로 맞춘다. 칸 수는 전부터 인벤토리 저장에 들어 있어서 새 저장 필드가 없다. 물건이 든 칸을 없애는 변경은 거절한다.
- **존재감 과다.** 눈에 띔 훅은 0~1로 잘려서 좀비 쪽에 `zombie_sight_reach`(1 이상) 하나를 더 읽게 했다.
- **경험치 소수점.** 2 × 1.25처럼 정수가 아닌 양은 남는 소수를 능력마다 기억해 다음 번에 더한다(접속 중에만).
- **대신 넣지 않은 것.** 벼랑 끝 질주를 "지구력 비용 감소"로 바꿔 넣지 않았다. 사용자가 말한 효과(빨라짐)가 아니다. 질문으로 남겼다(TR-032).
- **HUD.** 능력 줄 아래에 자기 특성 이름 한 줄.

특성별 상태(연결됨 22, 일부 18, 대기 7).

| 이름 | 상태 | 내용 |
|---|---|---|
| 야간 시력 | 대기 | 화면에 어둠·시야 표현이 없음 |
| 고양이 걸음 | 연결됨 | 발소리 × 0.75 |
| 무채색 인간 | 연결됨 | 좀비 시야 거리 × 0.85 |
| 담력 | 연결됨 | 공포 오름 × 0.75 |
| 강철 내장 | 연결됨 | 음식 탈 확률 × 0.6 |
| 단잠 | 연결됨 | 쉴 때 피로 풀림 × 1.25 |
| 소식 체질 | 연결됨 | 허기 × 0.8 |
| 날랜 손 | 일부 | 상자 수색 시간 ÷ 1.25. 줍기·옮기기는 원래 즉시 |
| 수납의 달인 | 일부 | 소지품 +2칸. 상자·가방은 그대로 |
| 빠른 습득 | 연결됨 | 경험치 × 1.2 |
| 회복 체질 | 연결됨 | 상처 아묾 × 1.25 |
| 질긴 피부 | 연결됨 | 상처 심각도 × 0.85 |
| 밝은 귀 | 대기 | 화면에 청각 표현이 없음 |
| 넓은 시야 | 대기 | 화면에 시야각 표현이 없음 |
| 꾸준한 운동 | 일부 | 체력 시작 레벨 3. 체력 자체가 아직 효과 없음 |
| 장사 체격 | 일부 | 근력 시작 레벨 3. 근력 자체가 아직 효과 없음 |
| 벼랑 끝 질주 | 대기 | 이동 속도를 올릴 훅이 없음 |
| 야영 전문가 | 일부 | 채집·함정 시작 레벨 2, 경험치 × 1.25. 그 능력을 쓰는 기능 없음 |
| 강태공 | 일부 | 낚시 시작 레벨 3, 경험치 × 1.25. 쓰는 기능 없음 |
| 손재주꾼 | 일부 | 건축 시작 레벨 2(재료 감소가 실제로 걸림), 건축 경험치 × 1.25. 목공은 쓰는 기능 없음 |
| 손맛 | 일부 | 요리 시작 레벨 3, 경험치 × 1.25. 쓰는 기능 없음 |
| 응급구조 수료 | 일부 | 의료 시작 레벨 3, 치료 경험치 × 1.25. 의료 레벨의 효과는 없음 |
| 시골 농장 출신 | 일부 | 축산·도축 시작 레벨 2, 경험치 × 1.25. 쓰는 기능 없음 |
| 예비군 사격 우수 | 일부 | 사격 시작 레벨 3, 경험치 × 1.25. 쓰는 기능 없음 |
| 전기기능사 | 일부 | 전기 시작 레벨 3, 경험치 × 1.25. 쓰는 기능 없음 |
| 기름밥 10년 | 일부 | 차량정비 시작 레벨 3, 경험치 × 1.25. 쓰는 기능 없음 |
| 추적꾼 | 일부 | 추적 시작 레벨 3, 경험치 × 1.25. 쓰는 기능 없음 |
| 바느질 솜씨 | 일부 | 재봉술 시작 레벨 3, 경험치 × 1.25. 쓰는 기능 없음 |
| 용접공 출신 | 일부 | 금속용접 시작 레벨 3, 경험치 × 1.25. 쓰는 기능 없음 |
| 새가슴 | 연결됨 | 공포 오름 × 1.3 |
| 덜렁이 | 일부 | 발소리 × 1.25. 걸려 넘어짐은 대기 |
| 존재감 과다 | 연결됨 | 좀비 시야 거리 × 1.2 |
| 잠꾸러기 | 연결됨 | 깨어 있을 때 피로 × 1.2 |
| 선잠 | 연결됨 | 쉴 때 피로 풀림 × 0.8 |
| 밑 빠진 위 | 연결됨 | 허기 × 1.25 |
| 예민한 장 | 연결됨 | 음식 탈 확률 × 1.5 |
| 늦깎이 | 연결됨 | 경험치 × 0.8 |
| 피 울렁증 | 연결됨 | 자기 출혈 중 공포 +2/초, 메스꺼움 +1/초 |
| 폐소 공포 | 대기 | 실내·방 판정이 없음 |
| 근시 | 대기 | 화면에 시야 거리 표현이 없음 |
| 가는 귀 | 대기 | 화면에 청각 표현이 없음 |
| 허약 체질 | 연결됨 | 감염 확률 × 1.3, 음식 탈 확률 × 1.15 |
| 더딘 회복 | 연결됨 | 상처 아묾 × 0.75 |
| 얇은 피부 | 연결됨 | 상처 심각도 × 1.2 |
| 평화주의자 | 연결됨 | 근접 경험치 × 0.5, 휘두를 때마다 스트레스 +2 |
| 천식 | 연결됨 | 달리기 지구력 비용 × 1.3 |
| 곰손 | 일부 | 건축 작업 × 0.8, 상자 수색 시간 ÷ 0.8. 제작·수리 기능 없음 |

NPC(친구 셋 포함)의 특성은 효과가 없다.

캡처: `art/samples/skills_traits/hud_status_icons.png`(1280×720, 실제 창). 임시 저장 폴더(`user://` 아래, 찍은 뒤 지움)에 캐릭터를 만들고 그 저장 파일의 허기·갈증·피로와 상태 값, 특성 셋을 손으로 올린 뒤 서버를 다시 띄워 찍었다. 게임에 치트를 넣지 않았다. 상태 아이콘 여덟 개와 "특성: 밑 빠진 위, 손맛, 담력" 줄이 보인다.

## 7. 인계 (2026-11-30, 사용량 상한으로 여기서 멈춤)

사용자 지시: "사용량 85퍼 까지만 작업해". 그래서 마지막 전체 검사(`tools/check.sh` 두 번)는 시작하지 않았다.

- 끝난 것: 능력치(1단계), 상태 지표(2단계), 특성 데이터·고르기·서버 검증·화면(3a), 특성 효과 연결(3b). 모두 `skills-traits`에 커밋했다.
- 확인한 것: 3b 작업 뒤 전체 테스트 한 번(`tools/run_tests.sh`, 1702 통과 / 0 실패), `tools/test_changed_selftest.sh` 통과. 그 뒤로 바뀐 것은 문서와 메모뿐이다.
- 확인하지 않은 것: `tools/check.sh` 두 번(스모크 포함), 실제 창에서 특성을 눌러 고르기, 실제 플레이에서의 느낌.
- 반쯤 된 것: 없음. 효과 대기 7개 특성과 쓰는 곳 없는 능력은 docs/15 §34와 이 메모 §3·§6에 있다.
- 다음에 할 일:
  1. 잠금을 잡고 전체 검사 두 번: `until mkdir C:/Users/박서준/Desktop/클로드/Project-ZSS-checklock; do sleep 20; done` → `GODOT="$G" bash tools/check.sh` 두 번 → `rmdir C:/Users/박서준/Desktop/클로드/Project-ZSS-checklock`.
  2. `npc-friends`가 main에 들어가면 `skills-traits`를 main 위로 옮기고 다시 검사한다. `BuildInfo.PROTOCOL_VERSION`(25)이 다른 브랜치와 겹치는지 본다.
  3. docs/15 §34의 [사용자 확인 필요] 항목(특성 포인트·효과 값, 기존 HUD에 남은 숫자, 감염 잠복 표시, 피 울렁증 상한, 벼랑 끝 질주 대안)을 사용자에게 묻는다.
  4. `docs/09`의 옛 문장(NPC 능력 8개, 만들기 요청 인자 3개, 훅 목록)은 덧붙이기 규칙 때문에 그대로다. 병합할 때 고친다.
