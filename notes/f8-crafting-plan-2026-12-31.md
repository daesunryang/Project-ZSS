# F-8 제작·요리 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 주운 재료로 음식 넷과 근접 무기 셋을 만드는 서버 규칙, 복제, 제작 창, 동작.

**Architecture:** 새 서버 시스템 `CraftingService`가 진행과 완성을 정하고, `CraftingNetModule`이 의도와 상태를 나르고, 클라이언트는 거울 `ClientCraftingState`를 보고 창과 자세를 그린다. 요리법은 `.tres` 자료이고, "무엇이 모자란가"를 세는 순수 함수 하나(`CraftingRules`)를 서버와 창이 함께 쓴다.

**Tech Stack:** Godot 4.7.2 Stable, 정적 타입 GDScript, Blender 5.3(창 없이), Node.js.

**Spec:** `notes/f8-crafting-design-2026-12-31.md` (2026-12-31 사용자 승인 "그대로").

**실행 방법:** 이 세션이 차례대로 만들고, 마지막에 새 검토자가 브랜치 전체를 본다. 여섯 작업이 앞 작업의 이름에 매여 있어 나누면 넘겨주는 일이 더 크다.

## Global Constraints

- Godot 4.7.2 Stable. 새 의존성 없음. 클라이언트는 요리법 이름과 요청 번호만 보낸다.
- 수치는 설계 §4 표 그대로, 모두 PROVISIONAL(docs/15 §56).
- 화면 글은 한국어. 코드와 주석은 기존처럼 영어.
- 커밋마다 시험이 통과한다. 커밋 작성자 `Claude <noreply@anthropic.com>`. `.import` 줄 끝 잡음은 커밋하지 않는다(새 파일의 `.import`는 커밋한다).
- 기존 파일은 CRLF다. `sed -i`로 고치지 않는다.
- 시험 출력에서 `SCRIPT ERROR`를 함께 센다(시험 실행기는 끊긴 시험을 통과로 센다).
- `PROTOCOL_VERSION` 41 → 42는 작업 3에서 한 번.

## Review Focus

1. 완성되는 틱에 재료가 이미 없다(건넴, 먹음, 내려놓음): 결과도 안 생기고 남은 재료도 그대로. → 작업 2
2. 재료가 여러 묶음으로 나뉘어 있다(못 6 + 4): 만들 수 있고 정확히 10개만 준다. → 작업 2
3. 가방이 가득 차 결과가 들어갈 칸이 없다: 결과가 발밑에 놓이고, 다른 사람 화면에도 보인다. → 작업 2(규칙), 작업 3(두 클라이언트)
4. 만들기를 두 번 누르거나 늦게 도착한다: 둘째는 `already_crafting`, 첫째는 이어진다. → 작업 3
5. 창을 연 채 죽거나, 접속이 끊기거나, 설정 창·대화가 열린다: 제작 창이 닫히고 마우스가 원래대로 돌아간다. → 작업 4

---

### Task 1: 새 물건 모델 6개

**Files:**
- Create: `tools/blender/crafting_items.py`, `assets/models/style_a/items/{stew,fried_rice,jam,salad,cooking_pot,wire}.glb`(+ `.import`와 Godot이 뽑는 그림)
- Create: `art/samples/crafting/items.png`(게임 조명에서 찍은 여섯 개)
- Modify: `CREDITS.md`
- Test: `tests/unit/crafting_item_models_test.gd`

**Interfaces:**
- Produces: `StyleAModels.mesh_for("items/<id>")`가 여섯 id 모두에서 표면 하나짜리 메시를 준다. 원점은 바닥 가운데, 위가 +Y.

냄비는 Poly Haven `pot_enamel_01`(CC0)을 줄인 것, 나머지는 Blender에서 만들어 1K 이하 그림(색, 노멀, ORM)으로 굽는다. 삼각형: 하나에 3,000 이하. 크기: 그릇 너비 0.15~0.19 m, 병 높이 0.09~0.12 m, 냄비 손잡이까지 0.24~0.32 m, 철사 뭉치 너비 0.13~0.20 m.

- [x] **Step 1:** 시험 `test_each_new_item_has_a_single_surface_model_of_its_size`: 여섯 id마다 표면 1, 삼각형 ≤ 3000, 바닥 `aabb.position.y` 0 ± 0.002, 가로·세로 중심 0 ± 0.01, 위 크기 범위. 환경 모델 묶음 `style_a`와 `realpilot` 둘 다에서.
- [x] **Step 2:** 돌려서 모델이 없다는 실패를 본다.
- [x] **Step 3:** 만들고 굽고 불러온다. 게임 조명 사진을 찍어 하나씩 연다.
- [x] **Step 4:** 시험 통과. 커밋. 사진을 사용자에게 보여 드리고 이어 간다.

### Task 2: 자료와 서버 규칙

**Files:**
- Create: `scripts/domain/crafting/{recipe_definition,recipe_catalog,crafting_rules,crafting_service}.gd`, `resources/definitions/recipes/*.tres`(7), `resources/definitions/items/{stew,fried_rice,jam,salad,cooking_pot,wire}.tres`
- Modify: `resources/definitions/loot_tables/{dev_house,dev_store,gen_supermarket,gen_materials,gen_factory,dev_warehouse}.tres`, `scripts/domain/player/skills/{skill_service,skill_settings}.gd`, `scripts/domain/building/building_service.gd`, `scripts/domain/combat/throwable/grenade_service.gd`, `scripts/core/{composition_config,server_composition}.gd`
- Test: `tests/unit/crafting_rules_test.gd`, `tests/unit/crafting_service_test.gd`, `tests/test_tiers.cfg`

**Interfaces:**
- Produces:
  - `RecipeDefinition`(Resource): `recipe_id: String`, `order: int`, `result_id: String`, `result_quantity: int`, `ingredients: Dictionary[String, int]`, `any_tool_of: PackedStringArray`, `needs_fire: bool`, `work_sec: float`, `skill_id: String`, `xp: int`, `wear_from: String`(결과가 닳은 정도를 이어받는 재료, 없으면 ""), `validate() -> PackedStringArray`
  - `RecipeCatalog`: `static load_directory(directory := DEFAULT_DIRECTORY) -> RecipeCatalog`, `get_recipe(recipe_id) -> RecipeDefinition`, `all() -> Array[RecipeDefinition]`(order 순), `validate_against(items: ItemCatalog, skills: SkillSettings) -> PackedStringArray`
  - `CraftingRules.missing(recipe, carried: Dictionary[String, int], fire_near: bool) -> String`: "", `fire_out`, `tool_missing`, `materials_missing`(이 차례)
  - `CraftingRules.materials_of(recipe, items: Array[ItemInstance]) -> Array`: `exchange_items`용 제안, 모자라면 []. 묶음은 칸 번호 순, `wear_from` 재료는 가장 덜 닳은 것부터
  - `CraftingService`: `SYSTEM_ID = "crafting"`, `try_start(world, player_id, recipe_id) -> ActionResult`, `try_stop(world, player_id) -> ActionResult`, `rows() -> Array[Dictionary]`, `drain_events() -> Array[Dictionary]`, `on_player_damaged(player_id)`
  - 행과 이벤트의 모양: `{player_id, recipe_id, fire_id, done (0..1), left_sec, reason}`. `recipe_id` ""이면 끝난 것이고 `reason`에 까닭(`finished` 포함)이 있다
  - `BuildingService.nearest_burning_fire(position: Vector3) -> String`(작업 거리 안, 없으면 ""), `is_burning(structure_id) -> bool`
  - `GrenadeService.cooldown_remaining(player_id) -> float`
  - `SkillService.record_crafted(player_id, skill_id, amount: int) -> void`, `SkillSettings.cooking_xp_per_grilled_item: int = 2`

다른 일을 하는지는 신호가 아니라 물어서 안다: `CraftingService._other_work(world, player_id) -> bool`이 건축 작업, 보관함, 거래, 장전·부착물, 근접·총·수류탄 대기 시간을 한 번에 본다. 시작할 때는 `busy`, 진행 중에는 `switched`. 새 연결이 하나도 필요 없다. 맨 마지막 시스템으로 등록한다(이번 틱에 일어난 일을 모두 본 뒤).

- [x] **Step 1:** `crafting_rules_test.gd`를 쓴다: 일곱 요리법의 값이 설계 §4와 같다. 자료 검사 오류 0. 없는 아이템·기술 이름은 `validate_against`가 잡는다. `missing` 차례(불 → 도구 → 재료). 못 6+4 두 묶음에서 10개. 방망이 0.3과 0.8 가운데 0.8을 고른다.
- [x] **Step 2:** 실패를 보고, 자료와 순수 규칙을 만들고, 통과를 본다.
- [x] **Step 3:** `crafting_service_test.gd`를 쓴다: 요리법마다 시작해서 끝까지(재료가 정확히 줄고 결과가 생기고 경험치가 오른다). 까닭마다 하나: `moved` `interrupted` `player_dead` `player_resting` `player_prone` `not_online` `stopped` `fire_out` `materials_missing` `tool_missing` `switched`(건축·보관함·거래·장전·휘두르기). 거부: `unknown_recipe` `already_crafting` `busy`. 가득 찬 가방(재료 칸이 비는 경우 / 안 비는 경우 → 발밑). 닳은 정도 0.4 → 0.4. 상처로 느려짐. 완성 틱에 재료가 사라짐. 전체 아이템 수 보존(만들기 전 − 재료 + 결과). 굽기 한 번에 요리 경험치 2.
- [x] **Step 4:** 실패를 보고, 서비스를 만들고, 통과를 본다.
- [x] **Step 5:** 루팅 표. 시험: 설계 §4의 가중치와 개수가 표에 있다. 기존 루팅 시험이 통과한다.
- [x] **Step 6:** 결함을 하나씩 넣어(재료를 안 줄임, 움직임 검사 빼기, 닳은 정도 빼기, 불 검사 빼기) 시험이 잡는지 본다. 커밋.

### Task 3: 통신과 거울

**Files:**
- Create: `scripts/services/multiplayer/{crafting_net_module,client_crafting_state}.gd`
- Modify: `scripts/core/{build_info,server_composition}.gd`
- Test: `tests/unit/client_crafting_state_test.gd`, `tests/integration/crafting_net_test.gd`, `tests/test_tiers.cfg`

**Interfaces:**
- Consumes: 작업 2의 `CraftingService`, 행 모양.
- Produces: `CraftingNetModule`: `request_start(recipe_id: String) -> int`, `request_stop() -> int`, 신호 `craft_result(request_id: int, ok: bool, reason: String)`, `client_state: ClientCraftingState`. `ClientCraftingState`: `recipe_of(player_id) -> String`, `fire_of(player_id) -> String`, `share_of(player_id) -> float`(지금 진행 0..1), 신호 `crafting_changed(player_id: String)`, `crafting_ended(player_id: String, recipe_id: String, reason: String)`

- [x] **Step 1:** 거울 시험: 접속 조각, 행 검증(칸 이름, 형, 범위, 길이), 시간이 흐르면 진행이 1을 넘지 않는다, 떠난 사람을 잊는다. 실패 → 구현 → 통과.
- [x] **Step 2:** 두 클라이언트 시험(기존 자세 시험의 틀): 갑이 만들면 을이 본다. 만드는 중에 병이 접속하면 본다. 두 번 누르면 `already_crafting`, 첫째는 끝까지. 잘못된 형 → `bad_type`, 모르는 요리법 → `unknown_recipe`, 속도 제한. 완성 뒤 두 클라이언트의 소지품·바닥 거울이 서버와 같다(가득 찬 가방 포함). 실패 → 구현 → 통과.
- [x] **Step 3:** `PROTOCOL_VERSION` 42, 버전 주석. 커밋.

### Task 4: 제작 창, HUD 막대, 키

**Files:**
- Create: `scripts/presentation/crafting_window.gd`
- Modify: `scripts/presentation/{client_view,client_input_actions,client_presentation_settings,key_binding_catalog,client_presentation_formatter}.gd`, `resources/`의 표현 설정, 키 총개수를 적은 시험
- Test: `tests/unit/crafting_window_test.gd`

**Interfaces:**
- Consumes: 작업 3의 모듈과 거울, `CraftingRules.missing`, `RecipeCatalog`.
- Produces: `CraftingWindow`(Control): `setup(recipes: RecipeCatalog, items: ItemCatalog)`, `open()`, `close()`, `is_open() -> bool`, `refresh(carried: Dictionary[String, int], fire_near: bool, working_recipe: String, share: float)`, 신호 `start_requested(recipe_id)`, `stop_requested`, `opened`, `closed`

- [x] **Step 1:** 시험: 일곱 줄이 늘 보인다. 못 만드는 줄에 첫 까닭이 글자로 있다(`달걀 없음`, `냄비 없음`, `불 없음`). 일곱 요리법 × 재료 있음/하나 모자람/도구 없음/불 없음에서 창의 가능 여부가 서버 `try_start`와 같다. 만들기 → `start_requested`. 만드는 중에는 막대와 그만두기. `Tab`·`Esc`·✕로 닫힌다. 맞으면, 죽으면, 접속이 끊기면 닫힌다. 열린 동안 게임 조작이 막힌다. 닫혀 있으면 SubViewport가 그리지 않는다.
- [x] **Step 2:** 실패 → 구현 → 통과. 서버 까닭의 한국어 글. HUD 막대.
- [x] **Step 3:** 실제 창 1280×720과 1920×1080 사진. 커밋.

### Task 5: 만드는 동작

**Files:**
- Modify: `scripts/presentation/{cook_pose,style_a_actor,client_view}.gd`
- Test: `tests/unit/campfire_cook_pose_test.gd`(또는 옆에 새 파일)

- [x] **Step 1:** 시험: 불에서 만들면 냄비가 불 위에 똑바로 놓인다(막대 없음). 불이 없으면 두 손이 가슴 앞에 모이고 매 프레임 튀지 않는다(프레임당 5 cm 이하). 끝나면 일어선다. 900프레임 뒤 자세가 처음과 같다.
- [x] **Step 2:** 실패 → 구현 → 통과. 남녀 사진. 커밋.

### Task 6: 문서, 실제 창, 전체 검사

- [x] docs/09 §14.33, docs/11, docs/12, docs/15 §56, CREDITS, `notes/f8-crafting.md`.
- [x] 실제 서버와 창 둘에서 스튜와 못 박힌 방망이를 키와 마우스로 끝까지 만든다. 사진.
- [x] 새 검토자(읽기만)가 브랜치 전체를 본다. 지적을 코드에서 확인하고 고친다.
- [x] `tools/check.sh` 종료 코드 0, "resources still in use" 없음 → main에 fast-forward, push.
