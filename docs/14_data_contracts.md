# 14. 데이터 모델 및 시스템 간 계약

## 1. 공통 ID 규칙

- 영속 엔티티 ID는 UUID 또는 안정적인 문자열 ID.
- 정의 ID는 사람이 읽기 쉬운 snake_case.
- 런타임 인스턴스 ID와 정적 정의 ID를 구분한다.
- 삭제된 ID를 재사용하지 않는다.
- `cell_id`(P3-1 임시안, docs/00 ADR-023): 월드 셀의 안정적인 ID. 형식은 `cell_<cx>_<cz>`이고 `cx`·`cz`는 셀 좌표(부호 있는 정수, 앞자리 0 없음. 예: `cell_-3_12`). 셀 좌표는 `floor(월드 좌표 / 셀 크기)`이므로 같은 셀 크기에서는 맵 경계가 바뀌어도 ID가 같다. 저장 파일 이름(`cells/<cell_id>.json`)과 월드 아이템의 `location_id`에 쓴다. 셀 크기가 바뀌면 같은 ID가 다른 영역을 가리키므로 저장을 새 격자로 다시 나눈다(docs/10 §6).
- 셀이 메모리에서 내려가도 그 안의 엔티티 ID는 은퇴(tombstone)하지 않는다: 엔티티는 저장 안에 그대로 있고, 다시 로딩되면 같은 ID로 돌아온다. ID 순번(`next_entity_sequence`)은 world_state에 있으므로 메모리에 없는 엔티티의 ID가 새로 발급되는 일은 없다.

## 2. 공통 타임스탬프

- `created_at_world_time`, `updated_at_world_time`는 월드 시간 단위.
- 운영 로그에는 UTC 실제 시간을 별도로 저장할 수 있다.
- 두 시간 체계를 혼동하지 않는다.

## 3. 핵심 엔티티 계약

### PlayerState
`player_id`, `peer_id`(런타임 연결 정보), `position`, `rotation`, `health`, `injuries`, `needs`, `infection`, `inventory_id`, `shelter_membership`, `last_saved_at`, `character_generation`(P2-T4 임시안: 같은 `player_id`의 몇 번째 캐릭터인지. 첫 캐릭터 1, 영구 사망 뒤 새 캐릭터마다 +1. docs/09 §14.19), `character`(P2-T9 임시안: 현재 캐릭터의 `CharacterProfile`, 아직 캐릭터를 만든 적이 없으면 null. null은 세대 1에서만 가능하다. 죽은 캐릭터의 값은 새 캐릭터가 만들어질 때까지 남는다. docs/09 §14.24).

플레이어 파일 `players/<id>.json`은 v2에 `systems`, v3에 `character_generation`, v4에 `character`를 추가했다. 현재 v5는 이전 머리 ID를 변환한다(docs/15 PL-002). `character`가 null인 접속자는 월드 밖이다(다른 플레이어에게 보이지 않고 행동할 수 없다).

### CharacterProfile (동적, PlayerState의 일부)
`name`(서버가 이름 규칙으로 정리·검증한 문자열, 1~64자), `appearance`(`{slot_id: option_id}`: 외형 항목마다 고른 선택지의 안정된 ID. 색도 팔레트의 선택지 ID이며 임의 RGB는 저장하지 않는다). 이름과 외형은 공개하고(docs/00 ADR-009) 정렬된 `traits` 목록은 본인에게만 보낸다. 외형은 복구 시 기본값을 채운다. `sex=female`이면 `beard=none`만 허용한다. 생성 요청은 위반 시 `beard_not_allowed`로 거부하고, 저장 복구는 경고 후 수염만 `none`으로 고친다.

### AppearanceSlot / AppearanceOption (정적)
`slot_id`, `display_name`, `sort_order`, `kind`(`style`/`color`/`scale`), `visual_role`(임시 캡슐에 나타나는 방식, 비어 있으면 아직 표시 불가), `default_option_id`, `options`[`option_id`, `display_name`, `color`, `scale`]. `resources/definitions/appearance/*.tres`에 항목 하나당 파일 하나. 항목과 선택지는 파일만 고쳐서 늘린다. ID는 저장과 전송에 쓰이므로 바꾸지 않는다. 이전 규칙이 없는 폐기 ID는 기본 선택지로 읽는다.

기본 13칸 중 색은 `skin_tone`, `hair_color`, `top_color`, `bottom_color`다. 배율은 `body_type` 6단계(반지름 0.85~1.25)와 `height` 7단계(높이 0.95~1.05)다. 다음 7칸은 `kind=style`이고 `visual_role`은 빈 문자열이다. 각 행의 첫 ID가 기본값이다.

| 칸 | 선택지 ID |
|---|---|
| sex | male, female |
| age | young, middle, old |
| face_shape | base, round, long, square |
| hair_style | short, buzz, long, crop, parted, afro |
| brow_style | base, arched, fine, thick, natural |
| beard | none, stubble, full, mustache, goatee |
| glasses | none, glasses |

### NPCDefinition (정적)
`NpcDefinition.definition_id`, `display_name`, `appearance`, `age_group`, 배경 태그, 성격, 능력, 특성, 직업과 장소. `validate_against`는 플레이어와 같은 외형 칸을 빠짐없이 요구하고 여성의 수염을 금지한다. 외형 나이 `age`와 배경의 `age_group`은 별도다. 프로토콜 29의 NPC 공개 행은 최대 16칸, 칸·선택지 ID 각각 최대 16자다. NPC 저장은 `definition_id`로 정의를 다시 찾아 외형을 읽는다.

### NPCState (동적)
`npc_id`, `definition_id`, `identity`, `skills`, `personality`, `needs`, `emotions`, `health`, `memories`, `relationships`, `goals`, `job`, `knowledge`, `location`, `simulation_tier`, `rng_state`.

### RelationshipState
`source_entity_id`, `target_entity_id`, `trust`, `liking`, `respect`, `fear`, `resentment`, `attraction`, `jealousy`, `dependence`, `status`, `last_interaction_time`.

source/target 순서는 의미가 있다. A→B와 B→A를 별도 레코드로 저장한다.

### WorldEvent
`event_id`, `event_type`, `world_time`, `location`, `participants`, `witnesses`, `cause_event_ids`, `evidence_ids`, `visibility`, `payload`, `seed`, `sequence_number`.

### BuildingInstance
`structure_instance_id`, `definition_id`, `shelter_id`, `cell_id`, `transform`, `state`, `health`, `construction_progress`, `owner_permissions`, `connections`.

P3-4a 임시안(docs/00 ADR-024, docs/09 §15.4): 구현된 구조물 문서(`StructureInstance`)는 docs/04 §4의 필드 이름을 쓴다. 위 목록과 `schemas/building_instance.schema.json`(초안)과는 이름이 다르다(`structure_id` ↔ `structure_instance_id`, `construction_state` ↔ `state`, `owner_shelter_id` ↔ `shelter_id`, 격자 좌표 ↔ 미터 좌표). 어느 쪽을 기준으로 할지는 미결정이다(docs/15 P3-117). `construction_progress`와 `owner_permissions`는 아직 없다(P3-5, 쉘터).

구조물 하나(셀 문서와 world_state의 `systems.building.structures[]` 항목):

| 필드 | 타입 | 뜻 |
|---|---|---|
| `structure_id` | 문자열 `structure_<번호>` | 월드에서 유일하고 재사용하지 않는 ID. 철거되면 은퇴(tombstone)한다 |
| `definition_id` | snake_case 문자열 | `StructureDefinition`의 ID. 저장에 정의 Resource는 들어가지 않는다 |
| `owner_shelter_id` | 문자열 | 쉘터가 생길 때까지 `""` |
| `cell_id` | 문자열 | 저장할 때의 월드 셀. 읽을 때는 참고만 하고 자리로 다시 정한다 |
| `transform` | `{tile: [x, z], rotation: 0~3}` | 격자 좌표(정수 타일)와 1/4바퀴 회전. 미터가 아니다 |
| `construction_state` | `blueprint`/`constructing`/`completed`/`damaged`/`destroyed` | P3-4a에서는 `completed`만 생긴다(임시 규칙을 끄면 `blueprint`) |
| `health` | 0 이상, 정의의 `max_health` 이하 | |
| `material_quality` | 0 이상 | 지금은 항상 1.0 |
| `inventory_costs` | `{아이템 정의 ID: 수량(1 이상)}` | 정의의 비용을 기록한 것. 차감 여부를 뜻하지 않는다 |
| `connections` | 구조물 ID 배열 | 지금은 항상 `[]` |
| `last_modified_at` | 숫자 | 마지막으로 바뀐 달력 월드 시간(§2) |
| `placed_by` | 문자열 | 배치한 플레이어의 `player_id`, 서버 규칙이 놓았으면 `""` |
| `door_open` | bool | 문만 true가 될 수 있다 |
| `container_id` | 문자열 `container_<번호>` 또는 `""` | P3-3b: 완공 때 이 구조물이 만든 보관함. 구조물이 링크의 수명 주인이다. 청사진과 보통 구조물은 `""` |

`systems.building` 문서는 `{schema_version: 1, structures: [...]}`다. 구조물이 없으면 문서 자체가 없다. Node 참조·RID는 들어가지 않는다.

P3-5 임시안(docs/00 ADR-025, docs/09 §15.5): `systems.building` 문서의 스키마가 **2**가 됐다(`{schema_version: 2, structures: [...]}`, 셀 문서와 world_state 양쪽). 구조물 하나에 필드 둘이 늘었다. 위 목록의 `construction_progress`가 이것이고(`owner_permissions`는 여전히 없다), 위 표의 `inventory_costs`는 이제 "그 조각이 필요로 하는 자재"다.

| 필드 | 타입 | 뜻 |
|---|---|---|
| `construction_progress` | 0~1 | 작업이 된 비율. `blueprint`는 0, `constructing`은 0 초과, 서 있는 조각(`completed`, `damaged`)은 1. 짓는 중에는 투입된 자재의 비율(`delivered_materials`의 단위 수 합 ÷ `inventory_costs`의 단위 수 합)을 넘지 않는다 |
| `delivered_materials` | `{아이템 정의 ID: 수량(1 이상)}` | 플레이어가 그 조각에 넣은 자재. 키는 `inventory_costs`의 키 중 일부이고 수량은 그 값 이하다. 넣은 것이 없으면 `{}`. 취소·철거의 환급은 이 값의 일부다. 자재는 아이템 인스턴스가 아니라 수량으로만 남는다(넣은 아이템의 ID는 은퇴한다) |

스키마 1 문서(P3-4a)는 그대로 읽는다: 필드가 없는 구조물은 서 있으면 `construction_progress` 1, 아니면 0, `delivered_materials`는 `{}`로 올린다(`StructureInstance.upgrade_v1_entry`). 다음 저장부터 스키마 2로 쓴다. 스키마 2 문서에 두 필드가 없으면 깨진 문서로 보고 그 셀을 로딩하지 않는다. 상태·진행률·자재가 서로 맞지 않는 구조물(작업이 된 청사진, 진행률 0인 `constructing`, 진행률이 1이 아닌 서 있는 조각, 자재 비율보다 큰 진행률)이 든 문서도 같다. 누가 작업 중인지는 저장하지 않는다.

P3-3b의 `container_id`는 기존 스키마 2 문서와 호환되는 선택 필드다. 없으면 `""`로 읽고 다음 저장부터 쓴다. 전선 구조물 행에는 넣지 않는다.

campfire-cook의 `burns_until_sec`(정수, 월드 시각 초, 0보다 클 때만 저장)도 스키마 2와 호환되는 선택 필드다. 장작이 다 타는 때다. 없으면 0(꺼짐)으로 읽으므로, 이 필드가 생기기 전에 지은 모닥불은 꺼진 채로 불러오고 목재를 넣으면 붙는다. 정수가 아니거나 음수면 깨진 구조물로 본다. 전선에는 이 값 대신 남은 장작 수(`fuel`)를 보낸다.

f7-farming의 `crop_id`(작물 정의 ID), `crop_sec`, `ripe_at_sec`, `dry_at_sec`(정수, 달력 초)도 스키마 2와 호환되는 선택 필드다. 앞의 셋은 무언가 자랄 때만, `dry_at_sec`은 0이 아닐 때만 저장한다. 없으면 빈 상자와 마른 흙으로 읽는다. `crop_id`와 `crop_sec`은 함께 있거나 함께 없어야 하고, 아니면 깨진 구조물로 본다. 전선에는 시각 대신 `crop`, `growth`(0~100), `water`를 보낸다(docs/09 §15.5.2).

### ContainerInstance (보관함, P3-3 임시안)
docs/00 ADR-026, docs/09 §15.3. 보관함 하나(셀 문서와 world_state의 `systems.containers.containers[]` 항목):

| 필드 | 타입 | 뜻 |
|---|---|---|
| `container_id` | 문자열 `container_<번호>` | 월드에서 유일하고 재사용하지 않는 ID |
| `definition_id` | snake_case 문자열 | `ContainerDefinition`의 ID. 저장에 정의 Resource는 들어가지 않는다 |
| `cell_id` | 문자열 | 저장할 때의 월드 셀. 읽을 때는 참고만 하고 위치로 다시 정한다 |
| `position` | `[x, y, z]` 유한한 숫자 | 월드 좌표(미터) |
| `inventory_id` | 문자열 `inventory_<번호>` | 내용물이 든 보관함 전용 인벤토리의 ID(플레이어 인벤토리 목록에는 없다) |
| `locked` | bool, 없으면 `false` | 지은 사람이 잠갔는지(F-4, docs/09 §15.8). 주인은 여기 적지 않는다: 연결된 구조물의 `placed_by`다 |
| `slot_count` | 1 이상의 정수 | 묶음 칸 수(만들 때의 정의 값) |
| `loot_table_id` | 문자열 | 첫 수색 때 굴릴 `LootTable`의 ID, `""` = 없음 |
| `searched` | bool | 한 번 루팅이 굴려졌으면(또는 테이블이 없으면) true. 다시 false가 되지 않는다 |
| `source_key` | 문자열 | 맵 콘텐츠가 놓았으면 `"<map_id>/<building_id>/<번호>"`, P3-3b 구조물이 만들었으면 `"structure/<structure_id>"`, 키 없는 서버 규칙이면 `""` |
| `created_at` | 숫자 | 만든 달력 월드 시간(§2) |
| `loot_seed` | 0 ~ 2^53-1 정수 | 만들 때의 월드 루팅 시드. 내용물은 이 값과 `container_id`로 정한다 |
| `structure_id` | 문자열 `structure_<번호>` 또는 `""` | P3-3b: 이 보관함을 만든 구조물의 역참조. 테스트 맵의 시드 보관함은 `""` |
| `items` | `ItemInstance` 배열 | 안에 든 아이템(칸 순서). 각 아이템의 `location_type`은 `inventory`, `location_id`는 위의 `inventory_id`, `slot_id`는 `slot_<0..slot_count-1>` |

`systems.containers` 문서는 `{schema_version: 1, containers: [...]}`다(셀 문서와 world_state가 같은 모양). 보관함이 없으면 문서 자체가 없다. 수색 중·열림 같은 세션 상태는 저장하지 않는다. 보관함 안의 아이템은 world_state의 `inventory` 스냅샷에 들어가지 않는다(한 아이템은 저장의 한 곳에만 있다).

P3-3b의 `structure_id`는 기존 스키마 1 문서와 호환되는 선택 필드다. 없으면 `""`로 읽고 다음 저장부터 쓴다. 공개 보관함 행에는 넣지 않는다.

corpse-loot(2026-12-19, docs/09 §15.3.6)의 시체는 정의 `body`의 보관함이고 선택 필드 둘이 늘었다. 셀 문서 `systems.containers`는 스키마 2, world_state의 것은 스키마 3이며, 이전 스키마(셀 1, world_state 1·2) 문서는 두 필드 없이 그대로 읽힌다(보통 보관함).

| 필드 | 타입 | 뜻 |
|---|---|---|
| `body` | 객체, 보통 보관함은 없음 | `kind`(`player`·`npc`·`zombie`), `owner_id`(그 `player_id`·`npc_id`·`zombie_id`), `yaw`(라디안). 플레이어 시체만 `look`(시작 외형 문서, 없으면 `{}`), `worn`(`{칸: [item_instance_id, 선택지]}`: 죽을 때 입은 것), `wear`(보이는 머리 자람·오염 단계), `appearance`(13칸 선택) |
| `remove_at` | 숫자, 없으면 -1 | 이 행동 시간이 되면 서버가 시체를 남은 것과 함께 지운다. 플레이어 시체만 쓴다(NPC·좀비 시체는 주인 몸과 함께 지워진다) |

`source_key`는 시체마다 `"body/player/<player_id>/<세대>"`, `"body/npc/<npc_id>"`, `"body/zombie/<zombie_id>"`다. ZombieState에는 선택 필드 `inventory_id`(그 좀비가 지닌 아이템의 전용 인벤토리, 사람이었던 좀비만)가 늘었고, 좀비 셀·월드 문서(스키마 2)의 그 항목에 `carried`(`{capacity, items: [ItemInstance]}`)가 함께 저장된다. 스키마 1 좀비 문서는 지닌 것 없이 그대로 읽힌다.

맵 시드 기록(world_state `systems.map_content`): `{schema_version: 1, maps: {<map_id>: {content_version: 정수, buildings: [놓은 building_id...], complete: bool}}}`. 시드한 적이 없으면 문서가 없다.

### ItemInstance
`item_instance_id`, `definition_id`, `quantity`, `condition`, `quality`, `freshness`, `location_type`, `location_id`, `slot_id`.

선택 필드(있을 때만 쓴다. `SCHEMA_VERSION`은 1 그대로): 총의 `loaded_rounds`(탄창의 탄 수), 총의 `attachments`(붙은 부착물의 아이템 정의 ID 배열, 단 순서, 서로 다르고 `ItemInstance.MAX_ATTACHMENTS`개까지. 2026-12-28, docs/09 §14.31).

P3-1 임시안: `location_type`이 `world`인 아이템의 `location_id`는 그 아이템이 놓인 위치의 `cell_id`다(P3-1 전에는 모든 아이템이 `cell_0_0`이었고, 그런 저장은 읽을 때 위치로 다시 정한다). 월드 아이템은 world_state.json이 아니라 그 셀의 문서에 저장된다.

### WorldCellDocument (cells/<cell_id>.json, P3-1 임시안)
`schema_version`(1), `cell_id`, `world_items`(`items`: 그 셀에 놓인 ItemInstance 배열, `world_item_positions`: `{item_instance_id: [x, y, z]}`. 없으면 `{}`), `systems`(`{system_id: 그 시스템의 셀 문서}`. 지금은 `zombie`: `{schema_version: 1, zombies: [ZombieState]}`와 P3-4a의 `building`: `{schema_version: 1, structures: [BuildingInstance 절의 구조물 문서]}`, P3-3의 `containers`: `{schema_version: 1, containers: [ContainerInstance 절의 보관함 문서]}`). 플레이어는 셀 문서에 들어가지 않는다. 시스템이 셀에 두는 엔티티(보관함, 구조물)는 `systems` 아래에 같은 방식으로 더한다(docs/09 §15.1).

### CropInstance
`crop_instance_id`, `crop_definition_id`, `plot_id`, `growth_progress`, `water_level`, `health`, `planted_at`, `harvest_state`.

구현(f7-farming): 따로 된 엔티티가 아니라 텃밭 상자(`StructureInstance`)의 선택 필드 네 개다. 상자 하나에 작물 하나이고, 자란 정도와 물은 저장된 시각에서 계산한다. 건강과 심은 사람은 저장하지 않는다.

### AnimalState
`animal_id`, `species_id`, `age`, `health`, `needs`, `stress`, `infection`, `relationship_scores`, `pen_id`, `production_state`, `rng_state`.

## 4. 이벤트 계약

이벤트는 과거형이며 불변 기록으로 취급한다. 예: `item_stolen`, `npc_rescued`, `relationship_changed`, `npc_infected`, `animal_attacked`, `building_destroyed`.

이벤트 핸들러는 중복 수신에 안전하도록 `event_id` 또는 sequence 기반 idempotency를 구현한다.

## 5. 명령/이벤트 분리

- Command: 요청/의도. 예: `RequestBuild`, `RequestPickupItem`, `AssignNpcJob`.
- Event: 서버가 성공적으로 발생시킨 사실. 예: `BuildingPlaced`, `ItemPickedUp`, `NpcJobAssigned`.
- Command는 실패할 수 있다. Event는 이미 승인된 사실이다.

## 6. 서비스 책임 경계

| 서비스 | 소유하는 상태 | 주요 입력 | 주요 출력 |
|---|---|---|---|
| InventoryService | 인벤토리/아이템 위치 | pickup/use/transfer/craft | ItemMoved/Consumed |
| BuildingService | 구조물/건설 | place/build/repair/destroy | BuildingChanged |
| NpcSimulationService | NPC AI 실행 상태 | tick/event/goal | NpcAction/StateChanged |
| RelationshipService | 관계 축/단계 | social interaction | RelationshipChanged |
| EventService | 사건 원장 | domain events | persisted events |
| WorldService | 셀/시간/환경 | streaming/time | cell/world state |
| SaveService | 저장 스냅샷 | save/load request | persistence result |
| NetworkService | 연결/권한/복제 | client intents | validated replication |

## 7. 설정 값

밸런스 수치는 코드에 하드코딩하지 않는다. 가능한 경우 Resource/config로 분리하고, 변수 이름/단위/범위/기본값/설명/튜닝 담당을 문서화한다.

## 8. 능력 목록 하나 (2026-11-30, 임시. 메모 notes/skills-traits.md, 임시값 docs/15 §34.1)

### SkillCatalog (정적, `scripts/domain/skills/skill_catalog.gd`)

게임의 능력은 이 표 한 곳에만 있다. NPC 정의와 플레이어 능력이 같은 id를 쓴다. id는 저장과 전송의 키라서 바꾸지 않는다. 바꿔야 하면 아래 "옛 id" 표에 한 줄을 더한다.

| 묶음(`group`) | 능력 id (표시 이름) |
|---|---|
| `body` 몸 | `fitness`(체력), `strength`(근력), `running`(달리기), `stealth`(은신) |
| `combat` 싸움 | `melee`(근접), `shooting`(사격) |
| `survival` 생존 | `foraging`(채집), `fishing`(낚시), `trapping`(함정), `tracking`(추적), `butchery`(도축), `husbandry`(축산), `farming`(농사) |
| `handcraft` 손기술 | `carpentry`(목공), `construction`(건축), `welding`(금속용접), `jewelcraft`(세공), `tailoring`(재봉술), `electrical`(전기), `vehicle_mechanics`(차량정비), `repair`(설비 수리), `crafting`(제작), `cooking`(요리), `medical`(의료) |
| `people` 사람 | `social`(사교) |

- 종류(`kind`): `trained`는 행동으로 경험치가 쌓이고 줄지 않는다. `conditioned`는 체력과 근력 둘뿐이고, 운동·노동으로 오르고 굶으면 내린다.
- 표시 이름은 화면 쪽(`SkillPresentationFormatter.SKILL_NAMES`)에 있다.
- 옛 id: 플레이어 저장의 `building` → `construction`(`LEGACY_PLAYER_IDS`). NPC 정의의 `combat` → `melee`, `maintenance` → `repair`(`LEGACY_NPC_IDS`).
- 목록에 있다고 게임이 그 능력을 쓰는 것은 아니다. 쓰는 곳은 docs/15 §34.1의 SK-003, SK-005에 적는다.

### 플레이어 능력 조각 (players/<id>.json의 `systems.skills`)

`{"schema_version": 2, "xp": {능력 id: 정수 경험치}}`. 경험치가 0인 능력은 적지 않는다. 능력이 하나도 없으면 조각 자체가 없다.

- schema 1(F-9)은 모양이 같고 id만 옛것이다. 읽을 때 `building`을 `construction`으로 옮긴다. 한 조각에 옛 id와 새 id가 함께 있으면 더하고 최대 경험치에서 자른다. 다시 저장하면 schema 2다.
- schema 2에서는 이름을 옮기지 않는다. 목록에 없는 id는 경고를 남기고 버린다(없어진 능력 때문에 저장을 못 읽는 일이 없게).
- 이 조각은 플레이어 파일의 버전과 독립적이다(현재 플레이어 v5).

### NPCDefinition의 능력

`skill_values`: `{능력 id: 0~1}`. 적지 않은 능력은 0이다. `skills()`는 목록의 25개를 목록 순서로 돌려주고, `skill(id)`는 하나를 돌려준다. 목록에 없는 id나 0~1을 벗어난 값은 `validate()`가 거부한다. 전에 있던 `skill_combat` 같은 속성 8개는 없어졌다. NPC 능력은 정의 데이터라서 저장에는 들어가지 않는다(저장에는 `definition_id`만 있다).

### SkillNet 스냅숏 (프로토콜 25)

`{"schema_version": 2, "skills": [행]}`. 행은 `{skill_id, level, xp, level_start_xp, next_level_xp}`이고 **경험치가 있는 능력만** 보낸다. 행이 없는 능력은 1레벨, 경험치 0이다. 본인에게만 간다. 클라이언트가 보내는 것은 없다.

## 9. 상태 지표 (2026-11-30, 임시. 규칙 docs/02 §10, 임시값 docs/15 §34.2)

### StatusKind (정적, `scripts/domain/survival/status/status_kind.gd`)

지표 id 17개(저장·네트워크 키, 이름을 바꾸지 않는다): `hunger`, `thirst`, `fatigue`, `stamina`, `temperature`, `stress`, `infection`, `injury`, `fear`, `depression`, `boredom`, `pain`, `bleeding`, `encumbrance`, `wetness`, `nausea`, `drunkenness`.

단계: `0` 괜찮음(ok), `1` 주의(caution), `2` 위험(danger), `3` 심각(critical).

서버가 값을 갖는 지표(`STORED_IDS`): `fear`, `stress`, `depression`, `boredom`, `wetness`, `nausea`, `drunkenness`, `temperature`. 나머지는 생존 상태에서 읽는다.

### 플레이어 상태 조각 (players/<id>.json의 `systems.status`)

`{"schema_version": 1, "values": {지표 id: 0~100}}`. `STORED_IDS`의 지표만, 0이 아닌 값만 적는다. 모두 0이면 조각 자체가 없다. 읽을 때 모르는 id는 경고와 함께 버리고, 100을 넘는 값은 100으로 낮춘다. 숫자가 아니거나 음수면 그 플레이어 파일을 거부한다. 좀비 수로 정한 공포 목표, 마지막 활동 시각, 단계는 저장하지 않는다(접속하면 다시 계산한다).

### StatusNet 스냅숏 (프로토콜 25)

`{"schema_version": 1, "levels": {지표 id: 1~3}}`. 괜찮음(0)인 지표는 적지 않는다. 본인에게만 간다. 참가 스냅숏에 들어 있고, 단계가 하나라도 바뀌면(죽음, 새 캐릭터 포함) 다시 보낸다. 값(0~100)은 어떤 메시지에도 없다. 클라이언트가 보내는 것은 없다. 클라이언트는 키 수, id, 단계 범위를 검사하고 하나라도 틀리면 메시지 전체를 버린다.

### 설정

`StatusSettings`(`data/tuning/status_settings.tres`). 서버만 쓴다. `CompositionConfig.status`.

## 10. 특성 (2026-11-30, 임시. 메모 notes/skills-traits.md §5, 임시값 docs/15 §34.3)

### TraitDefinition (`resources/definitions/traits/<trait_id>.tres`, 47개)

| 필드 | 뜻 |
|---|---|
| `trait_id` | snake_case, 48자 이하. 저장과 네트워크의 키다. 한번 정하면 바꾸지 않는다 |
| `display_name`, `description` | 화면에 보이는 이름과 한 줄 설명 |
| `kind` | `good`(좋은 특성), `skill`(능력 특성), `bad`(나쁜 특성) |
| `point_cost` | 정수. 좋은·능력 특성은 0보다 크고(포인트를 쓴다), 나쁜 특성은 0보다 작다(포인트를 받는다) |
| `excludes` | 같이 고를 수 없는 특성 id. 짝은 양쪽에 모두 적는다(카탈로그가 검사한다) |
| `effects` | `{효과 키: 실수}`. 키는 `TraitEffect`에 있는 것만 쓴다 |
| `skill_start_levels` | `{능력 id: 시작 레벨}`. 능력 id는 `SkillCatalog`(§8)의 것 |
| `skill_xp_multipliers` | `{능력 id: 경험치 배율}` |
| `job_ids` | 이 특성을 처음부터 가진 직업. 플레이어 직업 시스템이 없어서 칸만 있고 모두 비어 있다 |

효과 키는 두 종류다. 배율 키는 1.0이 "효과 없음"이고 여러 특성의 값을 곱한다. 더하기 키는 0.0이 "효과 없음"이고 여러 특성의 값을 더한다. `TraitCatalog.combined_effect(특성 id들, 키)`가 그 값을 돌려준다. 능력은 `skill_start_levels(특성 id들)`(능력마다 가장 높은 값)과 `skill_xp_multiplier(특성 id들, 능력 id)`로 읽는다.

| 키 | 종류 | 뜻 |
|---|---|---|
| `hunger_rate` | 배율 | 허기가 오르는 속도 |
| `fatigue_rate` | 배율 | 깨어 있을 때 피로가 오르는 속도 |
| `fatigue_recovery` | 배율 | 쉴 때 피로가 풀리는 속도 |
| `food_sickness_chance` | 배율 | 음식을 먹고 탈이 날 확률 |
| `fear_gain` | 배율 | 공포가 오르는 속도 |
| `wound_severity` | 배율 | 새로 생긴 상처의 심각도 |
| `wound_healing` | 배율 | 상처가 아무는 속도 |
| `infection_chance` | 배율 | 노출됐을 때 감염될 확률 |
| `zombie_visibility` | 배율 | 좀비가 이 캐릭터를 알아보는 거리 |
| `footstep_loudness` | 배율 | 발소리 크기 |
| `xp_gain` | 배율 | 모든 능력의 경험치 |
| `combat_xp_gain` | 배율 | 싸움 능력(근접, 사격)의 경험치 |
| `sprint_stamina_cost` | 배율 | 달릴 때 드는 지구력 |
| `search_speed` | 배율 | 상자를 뒤지고 물건을 옮기는 속도 |
| `work_speed` | 배율 | 제작·수리·건축 작업 속도 |
| `view_angle`, `far_vision`, `hearing_range` | 배율 | 본인 화면의 시야 폭, 먼 곳이 또렷한 거리, 소리가 들리는 거리 |
| `trip_chance` | 더하기 | 걸음마다 발이 걸려 소리를 낼 확률(0~1) |
| `attack_stress` | 더하기 | 공격 한 번에 오르는 스트레스 |
| `inventory_capacity` | 더하기 | 인벤토리 칸 수 |
| `blood_fear`, `blood_nausea` | 더하기 | 자신이 피를 흘리는 동안 실제 1초에 오르는 공포, 메스꺼움 |
| `enclosed_fear` | 더하기 | 좁고 막힌 실내에서 실제 1초에 오르는 공포 |
| `panic_speed` | 더하기 | 공포가 최대일 때 더해지는 이동 속도 비율 |
| `night_vision` | 더하기 | 본인 화면에서 밤의 어둠을 덜어내는 정도(0~1) |

키가 목록에 있다는 것은 이름이 정해졌다는 뜻일 뿐이다. 어느 키를 어느 시스템이 실제로 읽는지는 docs/15 §34.3에 적는다.

### 캐릭터의 특성 (플레이어 파일 `character.traits`)

`CharacterProfile`은 `{"name", "appearance", "traits": [특성 id]}`로 저장한다. `traits`는 id 순으로 정렬된 목록이다. 특성의 저장 형식은 플레이어 파일 v5에도 그대로 유지된다. 특성이 생기기 전에 쓴 파일에는 `traits` 키가 없고, 그 캐릭터는 특성이 없는 것으로 읽는다. 읽을 때 데이터에 없는 id와 겹친 id는 경고와 함께 버린다(`CharacterRules.restore_profile`). 포인트와 충돌은 다시 따지지 않는다. 만들 때의 규칙으로 만든 캐릭터는 그대로 둔다.

특성은 캐릭터의 것이다. 캐릭터가 죽고 새 캐릭터를 만들면 새 요청의 특성을 갖는다. 서버가 캐릭터를 스스로 시작하는 곳(만들기를 요구하지 않는 조립: 테스트, 도구)에서는 이름과 외형만 이어지고 특성은 없다.

### 만들기 요청과 복제 (CharacterNet, 프로토콜 25)

- 요청: `_rpc_request_create_character(request_id, name, appearance, traits)`. `traits`는 특성 id 문자열의 배열이다. 클라이언트는 id만 보낸다. 포인트와 효과는 보내지 않는다.
- 서버 확인 순서: 형식(배열이 아니거나 문자열이 아닌 것이 있으면 `bad_type`) → 크기(32개 초과, 48자 초과 id는 `payload_too_large`) → 요청 빈도 → 캐릭터 상태 → 이름 → 외형 → 특성(`trait_too_many`, `trait_unknown`, `trait_duplicate`, `trait_conflict`, `trait_points_negative`) → `name_taken`. 거절하면 아무것도 바뀌지 않는다.
- 포인트 규칙: 남은 포인트 = `TraitSettings.start_points` − 고른 특성의 `point_cost` 합. 0 이상이어야 한다.
- 복제: 특성은 본인에게만 간다. 본인 캐릭터의 행에만 `traits` 키가 하나 더 있다(참가 스냅숏의 행과 그 뒤의 행 모두). 다른 플레이어의 행에는 없고, 클라이언트는 남의 행에 `traits`가 있으면 그 행을 버린다. 클라이언트 거울은 `ClientCharacterState.own_traits()`로 읽는다.
- 화면 없이 만드는 클라이언트(`--character-name=`)는 특성을 보내지 않는다.

### NPC의 특성

`NpcDefinition.traits`(특성 id 목록). `validate_against(외형, 특성 데이터)`가 id가 있는지, 겹치지 않는지, 서로 못 고르는 짝이 없는지 본다. NPC에는 포인트 규칙이 없다.

### 설정

`TraitSettings`(`data/tuning/trait_settings.tres`): `start_points` 0, `max_traits` 12. 프로토콜 상한은 32개다. `CompositionConfig.trait_settings`, `CompositionConfig.traits`(카탈로그), `CompositionConfig.trait_rules()`.

## 11. 플레이어 보정 훅과 TraitService (2026-11-30, 임시. 메모 notes/skills-traits.md §6)

### 플레이어 보정 훅

`ServerSystem`에 훅 네 개를 더했다.

| 훅 | 기본값 | 뜻 |
|---|---|---|
| `provides_player_modifiers()` | false | 다른 시스템의 규칙을 플레이어마다 바꾸는 시스템이면 true. 등록할 때 한 번 묻는다 |
| `player_modifier(player_id, key)` | 1.0 | 배율. 모르는 키는 1.0 |
| `player_bonus(player_id, key)` | 0.0 | 더하는 양. 모르는 키는 0.0 |
| `on_character_created(world, player_id)` | — | `ServerWorld.create_character()`가 요청으로 만든 캐릭터가 월드에 들어온 뒤 한 번 부른다. 재접속, 재시작, 서버가 스스로 시작한 캐릭터에는 부르지 않는다 |

`ServerWorld.player_modifier(player_id, key)`는 true라고 답한 시스템들의 배율을 곱한다. 1로 자르지 않는다(올릴 수도 있다). 음수, NaN, 무한대는 로그를 남기고 무시한다. `ServerWorld.player_bonus(player_id, key)`는 더한다. 답하는 시스템이 없으면 정확히 1.0과 0.0이다.

키 이름은 `PlayerModifier`(`scripts/domain/player/player_modifier.gd`)에 있다.

| 키 | 종류 | 묻는 곳 |
|---|---|---|
| `hunger_rate`, `fatigue_rate`, `fatigue_recovery`, `wound_healing` | 배율 | `SurvivalService._advance_player`(구간마다 한 번) |
| `food_sickness_chance` | 배율 | `SurvivalService.consume_food` |
| `wound_severity` | 배율 | `SurvivalService.apply_damage` |
| `infection_chance` | 배율 | `SurvivalService.apply_infection_exposure` |
| `sprint_stamina_cost` | 배율 | `SurvivalService.try_sprint` |
| `zombie_sight_reach` | 배율(1 이상만 쓴다) | `ZombieService._sight_range_to` |
| `search_speed` | 배율(시간을 나눈다, 0.1 아래로는 안 센다) | `ContainerService.try_open` |
| `work_speed` | 배율 | `BuildingService._advance_work` |
| `skill_xp:<능력 id>` | 배율 | `SkillService._modified_xp` |
| `<상태 id>_gain` | 배율 | `StatusService._gain_scale` |
| `attack_stress` | 더하기 | `StatusService.record_attack` |
| `blood_fear`, `blood_nausea` | 더하기(실제 1초당) | `StatusService._advance_blood_reaction` |

눈에 덜 띄게 하는 것과 발소리는 전부터 있던 훅(`player_visibility_multiplier`, `player_footstep_loudness_multiplier`)을 쓴다.

### TraitService (시스템 id `traits`)

저장하는 것이 없다. 특성은 `PlayerState.character.traits`에 있고, 이 시스템은 그 특성이 무엇을 하는지만 답한다. 능력 다음, 건축 앞에 등록한다.

- `effect(player_id, key)`: 그 플레이어 캐릭터의 특성들에 걸친 `TraitEffect` 키 값(배율은 곱, 더하기는 합). 플레이어마다 기억해 두고 접속, 나감, 새 캐릭터 때 지운다.
- `player_modifier`: 위 표의 배율 키. `zombie_sight_reach`는 `zombie_visibility`가 1보다 큰 부분, `skill_xp:<id>`는 `xp_gain` × (근접·사격이면 `combat_xp_gain`) × 그 능력의 `skill_xp_multipliers`다.
- `player_bonus`: `attack_stress`, `blood_fear`, `blood_nausea`.
- `player_visibility_multiplier`: `zombie_visibility`가 1보다 작은 부분. `player_footstep_loudness_multiplier`: `footstep_loudness`.
- `on_character_created`: `skill_start_levels`를 `SkillService.set_start_level`로 넣고, 소지품 칸을 기본 칸 + `inventory_capacity`로 맞춘다.
- `on_character_started`: 소지품 칸을 새 캐릭터의 것으로 맞춘다(특성 없이 시작한 캐릭터는 기본 칸).

### 함께 더한 것

- `SkillService.set_start_level(player_id, skill_id, level)`: 그 레벨의 시작 경험치까지 올린다. 내리지는 않는다. 체력·근력에도 쓴다. 실패: `unknown_skill`, `bad_amount`, `invalid_player`.
- `InventoryService.capacity_of(inventory_id)`, `set_capacity(inventory_id, capacity)`: 새 칸 수 밖의 칸에 물건이 있으면 `slot_in_use`로 거절한다. 그 밖의 실패: `unknown_inventory`, `bad_capacity`. 칸 수는 전부터 인벤토리 저장에 들어 있다.
- `StatusService.record_attack(player_id)`: 근접 공격 한 번. 활동으로 세고 `attack_stress`만큼 스트레스를 더한다.
- 상자 수색 이벤트의 `search_sec`는 그 플레이어에게 걸린 시간이다(전에는 설정값 그대로).
- 음식 이벤트의 `sickness_chance`와 감염 이벤트의 `chance`는 보정한 뒤의 확률이다.
